/// يستقبل حالة الأبواب والأضواء من الجهاز، ويتعلم رموزها لكل مركبة.
///
/// استقبال فقط: أوامر `MON…` تجعل الجهاز يستمع إلى ما تبثه السيارة أصلاً، ولا
/// يُرسل شيء إليها. لا مؤقت هنا: القراءة ضمن دورة البيانات الحية الموجودة.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/body_signals.dart';

/// لماذا لا تصل الأبواب والأضواء.
enum BodySignalIssue {
  /// لا اتصال بالجهاز أو بالسيارة.
  disconnected,

  /// برنامج الجهاز أقدم من 5.3.0.
  firmware,

  /// السيارة لا تستخدم CAN على منفذ OBD.
  notCan,

  /// لا رسائل على المنفذ: بوابة السيارة تحجبها.
  silent,

  /// وصلت رسائل بشكل لا يُقرأ.
  format,

  /// أوقفها الجهاز لحماية القراءات الأساسية.
  stopped,
  moving,

  /// لم يرد الجهاز أو رد بخطأ.
  failed,
}

class BodySignalException implements Exception {
  const BodySignalException(this.issue);
  final BodySignalIssue issue;

  @override
  String toString() => 'BodySignalException(${issue.name})';
}

@immutable
class BodySignalReading {
  const BodySignalReading(this.on, this.at);
  final bool on;
  final DateTime at;
}

typedef MonitorSend = Future<String> Function(String command);

class BodySignalService extends ChangeNotifier {
  BodySignalService({
    required MonitorSend send,
    Future<SharedPreferences> Function()? preferences,
    DateTime Function()? clock,
    this.scanPoll = const Duration(milliseconds: 500),
  })  : _send = send,
        _preferences = preferences ?? SharedPreferences.getInstance,
        _now = clock ?? DateTime.now;

  static const String storageKey = 'body_signals_v1';
  static const int maxVehicles = 200;

  /// حد الجهاز (`MON_MAX_WATCH`).
  static const int maxWatched = 6;
  static const Duration scanTime = Duration(milliseconds: 3000);

  /// أقدم من هذا لا يُعرض: باب «مفتوح» منذ دقيقة ليس معلومة.
  static const Duration staleAfter = Duration(seconds: 10);

  /// الإشارة تومض: نافذة الاستماع قد تقع كلها وهي مطفأة.
  static const Duration blinkHold = Duration(seconds: 4);

  final MonitorSend _send;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _now;
  final Duration scanPoll;

  final Map<String, Map<BodySignal, List<CanBit>>> _vehicles = {};
  Future<void>? _loading;
  String? _vehicle;
  bool _disposed = false;

  int _watchers = 0;
  bool _scanning = false;
  bool get scanning => _scanning;
  BodySignalIssue? _issue;
  BodySignalIssue? get issue => _issue;

  List<int>? _armed;
  int _window = 0;
  int _emptyPolls = 0;
  final Map<BodySignal, BodySignalReading> _readings = {};
  final Map<BodySignal, bool> _unconfirmed = {};

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---- ما تعلّمه التطبيق ----

  Map<BodySignal, List<CanBit>> get learned =>
      _vehicles[_vehicle] ?? const <BodySignal, List<CanBit>>{};

  Map<BodySignal, CanBit?> get bits => BodySignalLearning.resolve(learned);

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final raw = (await _preferences()).get(storageKey);
    if (raw is String) {
      try {
        final json = jsonDecode(raw);
        if (json is Map) {
          for (final MapEntry(key: vehicle, value: signals) in json.entries) {
            if (signals is! Map) continue;
            final parsed = <BodySignal, List<CanBit>>{};
            for (final MapEntry(key: name, value: bits) in signals.entries) {
              final signal = BodySignal.byName(name);
              if (signal == null || bits is! List) continue;
              final list = bits.map(CanBit.decode).nonNulls.toList();
              if (list.isNotEmpty) parsed[signal] = list;
            }
            if (parsed.isNotEmpty) _vehicles['$vehicle'] = parsed;
          }
        }
      } on FormatException {
        // قيمة تالفة: تُعرَّف الإشارات من جديد.
      }
    }
    _notify();
  }

  Future<void> _persist() async {
    while (_vehicles.length > maxVehicles) {
      _vehicles.remove(_vehicles.keys.first);
    }
    await (await _preferences()).setString(
      storageKey,
      jsonEncode({
        for (final MapEntry(key: vehicle, value: signals) in _vehicles.entries)
          vehicle: {
            for (final MapEntry(:key, :value) in signals.entries)
              key.name: [for (final bit in value) bit.encode()],
          },
      }),
    );
  }

  /// مركبة أخرى أو انقطاع: لا تبقى حالة باب من قبل.
  void setVehicle(String? vehicleId) {
    if (vehicleId == _vehicle) return;
    _vehicle = vehicleId;
    _clearReadings();
    _issue = null;
    _notify();
  }

  void onDisconnected() {
    if (_armed == null && _readings.isEmpty && _issue == null) return;
    _clearReadings();
    _issue = null;
    _notify();
  }

  void _clearReadings() {
    _armed = null;
    _window = 0;
    _emptyPolls = 0;
    _readings.clear();
    _unconfirmed.clear();
  }

  // ---- القراءة ----

  bool get watching => _watchers > 0;

  /// شاشة تعرض الأبواب: بلا شاشة لا يستمع الجهاز إطلاقاً.
  void watch() => _watchers++;

  void unwatch() {
    if (_watchers == 0) return;
    if (--_watchers > 0) return;
    // يتوقف الجهاز وحده بعد 15 ثانية بلا طلب.
    _clearReadings();
    if (_issue == BodySignalIssue.stopped) _issue = null;
  }

  /// الحالات المعروفة الآن. الغائب غير معروف، وليس «مغلقاً».
  Map<BodySignal, bool> get states {
    final now = _now();
    return {
      for (final MapEntry(:key, :value) in _readings.entries)
        if (now.difference(value.at) <= staleAfter) key: value.on,
    };
  }

  /// دورة واحدة ضمن البيانات الحية. لا ترمي خطأ: فشلها لا يمس القراءات.
  Future<void> poll() async {
    if (!watching || _scanning || _issue == BodySignalIssue.stopped) return;
    if (_issue == BodySignalIssue.notCan) return;
    await load();
    final wanted = <int>{
      for (final bit in bits.values)
        if (bit != null) bit.id,
    }.take(maxWatched).toList();
    if (wanted.isEmpty) return;
    try {
      if (!listEquals(wanted, _armed)) await _arm(wanted);
      _apply(MonitorReply.parse(await _ask('MONV?')));
    } on BodySignalException catch (error) {
      if (error.issue != BodySignalIssue.disconnected) _issue = error.issue;
      _armed = null;
    }
    _notify();
  }

  Future<void> _arm(List<int> ids) async {
    await _ask('MON=0');
    for (final id in ids) {
      await _ask('MON+${id.toRadixString(16).toUpperCase()}');
    }
    _armed = ids;
    _window = 0;
    _emptyPolls = 0;
  }

  void _apply(MonitorReply reply) {
    final window = reply.number('N') ?? 0;
    final error = _issueOf(reply.fields['ERR']);
    if (window == 0) {
      // لم تُفتح نافذة بعد، أو أعاد الجهاز التشغيل ونسي القائمة.
      if (error == BodySignalIssue.stopped) {
        _issue = error;
      } else if (++_emptyPolls >= 3) {
        _armed = null;
      }
      return;
    }
    _emptyPolls = 0;
    _issue = error;
    if (window == _window) return;
    _window = window;
    final at =
        _now().subtract(Duration(milliseconds: reply.number('AGE') ?? 0));
    final frames = {for (final frame in reply.frames) frame.id: frame};
    for (final MapEntry(key: signal, value: bit) in bits.entries) {
      final frame = bit == null ? null : frames[bit.id];
      if (bit == null || frame == null || !frame.seen) continue;
      _read(signal, bit, frame, at);
    }
  }

  void _read(BodySignal signal, CanBit bit, CanFrame frame, DateTime at) {
    final current = _readings[signal];
    if (signal.blinks) {
      if (frame.touched(bit)) {
        _readings[signal] = BodySignalReading(true, at);
      } else if (current == null ||
          !current.on ||
          at.difference(current.at) >= blinkHold) {
        _readings[signal] = BodySignalReading(false, at);
      }
      return;
    }
    final level = frame.steady(bit);
    // تبدّل أثناء النافذة نفسها: النافذة التالية تحسم.
    if (level == null) return;
    final on = level == bit.onHigh;
    // رسالة واحدة تخالف الحالة المعروضة تنتظر تأكيداً: سطر تالف لا يفتح باباً.
    if (frame.count < 2 && current?.on != on && _unconfirmed[signal] != on) {
      _unconfirmed[signal] = on;
      return;
    }
    _unconfirmed.remove(signal);
    _readings[signal] = BodySignalReading(on, at);
  }

  static BodySignalIssue? _issueOf(String? error) => switch (error) {
        'SILENT' => BodySignalIssue.silent,
        'FORMAT' => BodySignalIssue.format,
        'LINK' || 'CONFLICT' => BodySignalIssue.stopped,
        _ => null,
      };

  Future<String> _ask(String command) async {
    final String reply;
    try {
      reply = (await _send(command)).trim();
    } on Exception {
      throw const BodySignalException(BodySignalIssue.failed);
    }
    if (!reply.startsWith('ERR')) return reply;
    throw BodySignalException(switch (reply) {
      'ERR:NOT_CAN' => BodySignalIssue.notCan,
      'ERR:NO_OBD' => BodySignalIssue.disconnected,
      'ERR:MOVING' => BodySignalIssue.moving,
      'ERROR' => BodySignalIssue.firmware,
      _ => BodySignalIssue.failed,
    });
  }

  // ---- التعلّم ----

  /// يسأل الجهاز هل يمكن الاستماع في هذه السيارة أصلاً.
  Future<void> probe() async {
    try {
      final reply = MonitorReply.parse(await _ask('MON?'));
      _issue = reply.number('BITS') == 0
          ? BodySignalIssue.notCan
          : _issueOf(reply.fields['ERR']);
    } on BodySignalException catch (error) {
      _issue = error.issue;
    }
    _notify();
  }

  /// يستمع ثلاث ثوانٍ ويعيد كل الرسائل التي تبثها السيارة.
  Future<List<CanFrame>> scan() async {
    if (_scanning) throw const BodySignalException(BodySignalIssue.failed);
    _scanning = true;
    _notify();
    try {
      await _ask('MONSCAN=${scanTime.inMilliseconds}');
      MonitorReply status;
      var tries = 0;
      do {
        await Future<void>.delayed(scanPoll);
        status = MonitorReply.parse(await _ask('MON?'));
      } while (status.fields['SCAN'] == 'RUN' && ++tries < 30);
      if (status.fields['SCAN'] != 'DONE') {
        throw const BodySignalException(BodySignalIssue.failed);
      }
      if (_issueOf(status.fields['ERR']) case final problem?) {
        throw BodySignalException(problem);
      }
      final frames = <CanFrame>[];
      var next = 0;
      for (var page = 0; next >= 0 && page < 40; page++) {
        final reply = MonitorReply.parse(await _ask('MONP=$next'));
        frames.addAll(reply.frames);
        final following = reply.number('NEXT');
        if (following == null || (following >= 0 && following <= next)) {
          throw const BodySignalException(BodySignalIssue.failed);
        }
        next = following;
      }
      return frames;
    } finally {
      _scanning = false;
      _notify();
    }
  }

  /// يحفظ نتيجة التعلّم. false = لم يتغير شيء يمكن الاعتماد عليه.
  Future<bool> learn(
    BodySignal signal, {
    required List<CanFrame> before,
    required List<CanFrame> during,
    required List<CanFrame> after,
  }) async {
    await load();
    final vehicle = _vehicle;
    if (vehicle == null) return false;
    var found = BodySignalLearning.candidates(
        before: before, during: during, after: after, blinks: signal.blinks);
    if (found.isEmpty) return false;
    // إعادة التعريف تضيّق المرشحين السابقين بدل أن تبدأ من الصفر.
    final known = learned[signal] ?? const <CanBit>[];
    final both = found.where(known.contains).toList();
    if (both.isNotEmpty) found = both;
    (_vehicles[vehicle] ??= {})[signal] = found;
    _clearReadings();
    _notify();
    await _persist();
    return true;
  }

  Future<void> forget(BodySignal signal) async {
    final signals = _vehicles[_vehicle];
    if (signals == null || signals.remove(signal) == null) return;
    if (signals.isEmpty) _vehicles.remove(_vehicle);
    _clearReadings();
    _notify();
    await _persist();
  }

  /// الأسطر كما وصلت من الجهاز، للتشخيص فقط.
  Future<String> rawLines() async {
    final reply = await _ask('MONRAW?');
    return reply.startsWith('RAW=') ? reply.substring(4) : reply;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
