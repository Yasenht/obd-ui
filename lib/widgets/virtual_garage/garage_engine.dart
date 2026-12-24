import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../models/garage_model.dart';

enum GarageEngineStatus {
  starting,
  ready,

  /// لا WebGL، أو توقف المحرّك ولم ينجح استئنافه: يُستخدم الرسّام المدمج.
  unsupported,
}

/// محرّك عرض المرآب. الشاشة لا تعرف التقنية خلفه، فيمكن استبداله (مثلاً
/// بـ flutter_scene عند ترقية Flutter) دون تغيير الواجهة.
abstract class GarageEngine extends ChangeNotifier {
  GarageEngineStatus get status;
  GarageCapabilities get capabilities;

  /// النموذج ظاهر ويقبل الأوامر.
  bool get modelReady;

  /// الملف وصل إلى المحرّك لكنه لم يستطع قراءته.
  bool get modelFailed;

  /// سبب [modelFailed] كما أرسله المحرّك (بالإنجليزية، للتشخيص)، إن وُجد.
  String? get modelError => null;

  set onHotspot(ValueChanged<String>? value);

  Widget buildView(BuildContext context);

  /// [fit]: لملفات المزوّدين: `length` الطول الحقيقي بالمتر، و`normalize`
  /// لضبط مادة واحدة بلا أسماء (معدنية خاطئة، بلا اتجاهات سطح). لا يمس
  /// الصور ولا علامة المزوّد.
  Future<void> loadModel(Uint8List bytes,
      {Map<String, List<String>> materialMapping = const {},
      Map<String, Object?>? fit});

  void send(String command, [Map<String, Object?> data = const {}]);

  /// توقف عن الرسم (شاشة أخرى فوقنا أو التطبيق في الخلفية).
  void setActive(bool active);

  /// أرقام الأداء الحالية من المحرّك، أو null إن لم يجب.
  Future<Map<String, Object?>?> stats();
}

/// Three.js داخل WebView معزول.
///
/// - الصفحة من ملفات التطبيق، وسياسة المحتوى فيها تمنع أي اتصال شبكي.
/// - كل تنقّل مرفوض، وأذونات الكاميرا والميكروفون مرفوضة.
/// - القناة الوحيدة رسائل JSON بأنواع معروفة، ولا تصل إلى OBD ولا إلى ملفات
///   المستخدم. انهيار الصفحة لا يوقف التطبيق ولا المراقبة.
class WebGarageEngine extends GarageEngine {
  WebGarageEngine({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle {
    unawaited(_start());
  }

  static const String pageAsset = 'assets/virtual_garage/engine.html';
  static const Duration startTimeout = Duration(seconds: 15);
  static const Duration replyTimeout = Duration(seconds: 4);
  static const int maxRestarts = 2;

  /// base64 على دفعات: رسالة واحدة ضخمة تجمّد الواجهة.
  static const int _chunkBytes = 192 * 1024;

  final AssetBundle _bundle;
  WebViewController? _web;
  GarageEngineStatus _status = GarageEngineStatus.starting;
  GarageCapabilities _capabilities = GarageCapabilities.none;
  bool _modelReady = false;
  bool _modelFailed = false;
  String? _modelError;
  bool _active = true;
  bool _disposed = false;
  int _restarts = 0;
  int _crashes = 0;
  DateTime? _readyAt;
  int _token = 0;
  Timer? _watchdog;
  Uint8List? _bytes;
  Map<String, List<String>> _mapping = const {};
  Map<String, Object?>? _fit;

  /// آخر قيمة لكل أمر حالة، لتُعاد بعد استئناف المحرّك.
  final Map<String, Map<String, Object?>> _state = {};
  static const Set<String> _stateful = {
    'config', 'customize', 'setEnvironment', 'setHotspots', 'enable', //
    'frameInset',
    'motion',
  };
  final Map<int, Completer<Map<String, Object?>?>> _replies = {};
  int _nextReply = 0;
  ValueChanged<String>? _onHotspot;

  @override
  GarageEngineStatus get status => _status;
  @override
  GarageCapabilities get capabilities => _capabilities;
  @override
  bool get modelReady => _modelReady;
  @override
  bool get modelFailed => _modelFailed;
  @override
  String? get modelError => _modelError;
  @override
  set onHotspot(ValueChanged<String>? value) => _onHotspot = value;

  Future<void> _start() async {
    _watchdog?.cancel();
    _watchdog = Timer(startTimeout, _fail);
    try {
      final page = await _bundle.loadString(pageAsset, cache: false);
      if (_disposed) return;
      final web = _web ??= WebViewController(
        onPermissionRequest: (request) => unawaited(request.deny()),
      );
      if (_restarts == 0) {
        await web.setJavaScriptMode(JavaScriptMode.unrestricted);
        await web.setNavigationDelegate(NavigationDelegate(
          onNavigationRequest: (request) => request.url == 'about:blank'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ));
        await web.addJavaScriptChannel('GarageBridge',
            onMessageReceived: (message) => _receive(message.message));
        await web.enableZoom(false);
      }
      await web.loadHtmlString(page);
      _notify();
    } on Object catch (error) {
      // منصة بلا WebView (الاختبارات، سطح المكتب) أو فشل الإنشاء.
      debugPrint('WebGarageEngine: $error');
      _fail();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _fail() {
    _watchdog?.cancel();
    if (_disposed || _status == GarageEngineStatus.unsupported) return;
    _status = GarageEngineStatus.unsupported;
    _modelReady = false;
    _notify();
  }

  /// يعيد تشغيل الصفحة بحالتها نفسها، مرتين على الأكثر.
  void _restart() {
    if (_disposed) return;
    // انهياران متقاربان يعنيان جهازاً لا يحتمل؛ المتباعدان لا.
    final ran =
        _readyAt == null ? Duration.zero : DateTime.now().difference(_readyAt!);
    if (ran > const Duration(minutes: 2)) _crashes = 0;
    if (++_crashes > maxRestarts) return _fail();
    _restarts++;
    _status = GarageEngineStatus.starting;
    _modelReady = false;
    unawaited(_start());
  }

  void _receive(String raw) {
    if (_disposed || raw.length > 64 * 1024) return;
    final Object? message;
    try {
      message = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (message is! Map) return;
    switch (message['type']) {
      case 'ready':
        _watchdog?.cancel();
        _status = GarageEngineStatus.ready;
        _readyAt = DateTime.now();
        for (final MapEntry(:key, :value) in _state.entries) {
          _run(key, value);
        }
        if (!_active) _run('pause', const {});
        if (_bytes case final bytes?) {
          unawaited(loadModel(bytes, materialMapping: _mapping, fit: _fit));
        }
        _notify();
      case 'unsupported':
        _fail();
      case 'loaded' when message['token'] == '$_token':
        _capabilities = GarageCapabilities.fromJson(message['capabilities']);
        _modelReady = true;
        _modelFailed = false;
        _modelError = null;
        _notify();
      case 'loadFailed' when message['token'] == '$_token':
        debugPrint('WebGarageEngine: ${message['message']}');
        final reason = message['message'];
        _modelError = reason is String
            ? reason.substring(0, math.min(reason.length, 300))
            : null;
        _modelFailed = true;
        _notify();
      case 'need':
        if (message['file'] case final String file) unawaited(_provide(file));
      case 'contextLost':
        _watchdog?.cancel();
        _watchdog = Timer(const Duration(seconds: 5), _restart);
      case 'contextRestored':
        _watchdog?.cancel();
      case 'hotspot':
        final id = message['id'];
        if (id is String && _capabilities.hotspots.contains(id)) {
          _onHotspot?.call(id);
        }
      case 'stats':
        final stats = message['stats'];
        _replies
            .remove(message['id'])
            ?.complete(stats is Map ? Map<String, Object?>.from(stats) : null);
      case 'error':
        debugPrint('WebGarageEngine: ${message['message']}');
    }
  }

  static final RegExp _placeFile = RegExp(r'^places/[a-z0-9_]+\.(webp|hdr)$');

  /// صور الأماكن وإضاءتها: الصفحة لا تفتح أي ملف بنفسها، فتطلبها بالاسم.
  /// أسماء خارج مجلد الأماكن تُرفض.
  Future<void> _provide(String file) async {
    Uint8List? bytes;
    if (_placeFile.hasMatch(file)) {
      try {
        final data = await _bundle.load('assets/virtual_garage/$file');
        bytes = Uint8List.sublistView(data);
      } on Object catch (error) {
        debugPrint('WebGarageEngine: $error');
      }
    }
    if (_disposed) return;
    for (var i = 0; i < (bytes?.length ?? 0); i += _chunkBytes) {
      _run('fileChunk', {
        'file': file,
        'data': base64Encode(Uint8List.sublistView(
            bytes!, i, math.min(bytes.length, i + _chunkBytes))),
      });
      await Future<void>.delayed(Duration.zero);
      if (_disposed) return;
    }
    _run('endFile', {'file': file, 'found': bytes != null});
  }

  void _run(String command, Map<String, Object?> data) {
    final web = _web;
    if (web == null || _status != GarageEngineStatus.ready) return;
    // jsonEncode يهرّب كل نص، فلا تُحقن شيفرة عبر اسم أو لون.
    final json = jsonEncode(data)
        .replaceAll('\u2028', r'\u2028')
        .replaceAll('\u2029', r'\u2029');
    unawaited(_evaluate(web, 'garageCommand(${jsonEncode(command)}, $json)'));
  }

  Future<void> _evaluate(WebViewController web, String script) async {
    try {
      await web.runJavaScript(script);
    } on Object catch (error) {
      // الصفحة ماتت (أنهاها النظام): تحقّق ثم أعد التشغيل.
      debugPrint('WebGarageEngine: $error');
      unawaited(_ping());
    }
  }

  @override
  void send(String command, [Map<String, Object?> data = const {}]) {
    if (_stateful.contains(command)) {
      _state[command] = {...?_state[command], ...data};
    }
    _run(command, data);
    _checkAlive();
  }

  @override
  Future<void> loadModel(Uint8List bytes,
      {Map<String, List<String>> materialMapping = const {},
      Map<String, Object?>? fit}) async {
    _bytes = bytes;
    _mapping = materialMapping;
    _fit = fit;
    _modelReady = false;
    _modelFailed = false;
    _modelError = null;
    final token = '${++_token}';
    if (_status != GarageEngineStatus.ready) return;
    _run('beginLoad', {'token': token});
    for (var i = 0; i < bytes.length; i += _chunkBytes) {
      // نموذج أحدث طُلب أثناء الإرسال: يُترك هذا.
      if (token != '$_token' || _disposed) return;
      _run('chunk', {
        'token': token,
        'data': base64Encode(Uint8List.sublistView(
            bytes, i, math.min(bytes.length, i + _chunkBytes))),
      });
      await Future<void>.delayed(Duration.zero);
    }
    _run('endLoad', {
      'token': token,
      'mapping': materialMapping,
      if (fit != null) 'fit': fit,
    });
  }

  @override
  void setActive(bool active) {
    if (active == _active) return;
    _active = active;
    _run(active ? 'resume' : 'pause', const {});
    if (active && _status == GarageEngineStatus.ready) unawaited(_ping());
  }

  bool _pinging = false;
  DateTime _lastPing = DateTime.fromMillisecondsSinceEpoch(0);

  /// هل الصفحة حية؟ قد ينهي النظام عمليتها لتوفير الذاكرة دون إشعار.
  Future<void> _ping() async {
    if (_pinging || _disposed || _status != GarageEngineStatus.ready) return;
    _pinging = true;
    _lastPing = DateTime.now();
    final reply = await stats();
    _pinging = false;
    if (reply == null && _active && !_disposed) _restart();
  }

  /// عند كل أمر أو لمسة، مرة كل بضع ثوانٍ: النظام لا يبلّغ عن موت الصفحة، ولا
  /// مؤقت دائم يوقظ الهاتف لأجلها.
  void _checkAlive() {
    if (DateTime.now().difference(_lastPing) > const Duration(seconds: 6)) {
      unawaited(_ping());
    }
  }

  @override
  Future<Map<String, Object?>?> stats() {
    if (_status != GarageEngineStatus.ready) return Future.value();
    final id = _nextReply++;
    final reply = Completer<Map<String, Object?>?>();
    _replies[id] = reply;
    _run('requestStats', {'id': id});
    return reply.future.timeout(replyTimeout, onTimeout: () {
      _replies.remove(id);
      return null;
    });
  }

  @override
  Widget buildView(BuildContext context) {
    final web = _web;
    if (web == null) return const SizedBox.expand();
    return Listener(
        onPointerDown: (_) => _checkAlive(),
        child: WebViewWidget(controller: web));
  }

  @override
  void dispose() {
    _run('dispose', const {});
    _disposed = true;
    _watchdog?.cancel();
    for (final reply in _replies.values) {
      if (!reply.isCompleted) reply.complete(null);
    }
    _bytes = null;
    super.dispose();
  }
}
