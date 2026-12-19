/// مكتبة نماذج المرآب: فهرس مضمّن، وفهرس الخادم متى توفّر، وتنزيل متحقَّق
/// منه، وتخزين مؤقت محدود الحجم.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/garage_model.dart';
import '../services/garage_model_matcher.dart';
import '../services/glb_validator.dart';
import '../services/health_backend_api.dart';

/// سبب تعذّر الحصول على نموذج؛ الشاشة تشرح كلاً منها بعبارة مختلفة.
enum GarageModelFailure { offline, server, corrupted, cancelled }

class GarageModelException implements Exception {
  const GarageModelException(this.failure, [this.detail]);
  final GarageModelFailure failure;
  final String? detail;

  @override
  String toString() => 'GarageModelException(${failure.name}) ${detail ?? ''}';
}

/// مصدر النماذج على الخادم.
///
/// نقاط النهاية غير موجودة على الخادم الحالي، فالمصدر معطّل افتراضياً ولا
/// يُرسل أي طلب. يُفعَّل عند توفرها بـ `--dart-define=GARAGE_MODEL_API=true`.
class GarageModelRemote {
  GarageModelRemote({
    required this.api,
    http.Client Function()? clientFactory,
    Set<String>? allowedHosts,
  })  : _clientFactory = clientFactory ?? http.Client.new,
        allowedHosts = allowedHosts ??
            {
              Uri.parse(api.baseUrl).host,
              if (_cdnHost.isNotEmpty) _cdnHost,
            };

  static const bool enabled = bool.fromEnvironment('GARAGE_MODEL_API');
  static const String _cdnHost = String.fromEnvironment('GARAGE_CDN_HOST');

  final HealthBackendApi api;
  final http.Client Function() _clientFactory;

  /// لا تنزيل إلا من خادمنا أو شبكة التوزيع المعلنة له.
  final Set<String> allowedHosts;

  Future<List<GarageModelInfo>> candidates(GarageVehicleQuery query) async => [
        for (final raw in await api.fetchGarageModels(query))
          if (GarageModelInfo.fromJson(raw) case final model?)
            if (allowedHosts.contains(model.url!.host)) model,
      ];

  Future<void> requestModel(GarageVehicleQuery query) =>
      api.requestGarageModel(query);
}

/// ملفات النماذج المنزّلة، داخل مجلد خاص بالتطبيق وبحد أقصى للحجم.
class GarageModelCache {
  GarageModelCache({
    Future<Directory> Function()? directory,
    this.maxBytes = 120 * 1024 * 1024,
  }) : _root = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _root;
  final int maxBytes;

  Future<File> _file(GarageModelInfo model) async {
    final dir = Directory('${(await _root()).path}/virtual_garage');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    // المعرّف والإصدار مقيّدان بأحرف آمنة في GarageModelInfo.fromJson.
    return File('${dir.path}/${model.cacheKey}.glb');
  }

  Future<Uint8List?> read(GarageModelInfo model) async {
    final file = await _file(model);
    if (!file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    if ('${sha256.convert(bytes)}' != model.sha256) {
      // ملف تلف على القرص: يُحذف ويُنزَّل من جديد.
      await file.delete();
      return null;
    }
    await file.setLastModified(DateTime.now());
    return bytes;
  }

  Future<void> write(GarageModelInfo model, Uint8List bytes) async {
    final file = await _file(model);
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
    await _trim(file);
  }

  /// الأقدم استخداماً يُحذف أولاً، والإصدارات القديمة من النموذج نفسه دائماً.
  Future<void> _trim(File keep) async {
    final id = keep.uri.pathSegments.last.split('@').first;
    final files = [
      for (final entry in keep.parent.listSync())
        if (entry is File && entry.path.endsWith('.glb')) entry,
    ]..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    var total = keep.lengthSync();
    for (final file in files) {
      if (file.path == keep.path) continue;
      final old = file.uri.pathSegments.last.split('@').first == id;
      total += file.lengthSync();
      if (old || total > maxBytes) {
        total -= file.lengthSync();
        await file.delete();
      }
    }
  }
}

class _Download {
  _Download(this.client);

  final http.Client client;
  late final Future<Uint8List> result;
  final List<ValueChanged<double>> listeners = [];
  int users = 0;
  bool cancelled = false;

  void report(double progress) {
    for (final listener in List.of(listeners)) {
      listener(progress);
    }
  }
}

/// طلب نموذج قابل للإلغاء (تبديل المركبة أو مغادرة الشاشة).
class GarageModelRequest {
  GarageModelRequest._(this.result, this._cancel);

  final Future<Uint8List> result;
  final VoidCallback _cancel;
  bool _done = false;

  void cancel() {
    if (_done) return;
    _done = true;
    _cancel();
  }
}

class GarageModelLibrary {
  GarageModelLibrary(
      {AssetBundle? bundle, this.remote, GarageModelCache? cache})
      : _bundle = bundle ?? rootBundle,
        _cache = cache ?? GarageModelCache();

  static const String indexAsset = 'assets/virtual_garage/library.json';
  static const Duration timeout = Duration(seconds: 25);

  final AssetBundle _bundle;
  final GarageModelRemote? remote;
  final GarageModelCache _cache;
  final Map<String, _Download> _downloads = {};
  Future<List<GarageModelInfo>>? _bundled;

  Future<List<GarageModelInfo>> bundled() => _bundled ??= () async {
        final json = jsonDecode(await _bundle.loadString(indexAsset));
        return [
          for (final raw in (json as Map)['models'] as List)
            if (GarageModelInfo.fromJson(raw, trusted: true) case final model?)
              model,
        ];
      }();

  /// أفضل نموذج للمركبة. فشل الخادم لا يمنع النموذج المضمّن.
  Future<GarageMatch> match(GarageVehicleQuery query) async {
    final models = [...await bundled()];
    if (remote case final remote?) {
      try {
        models.addAll(await remote.candidates(query).timeout(timeout));
      } on Exception catch (error) {
        debugPrint('GarageModelLibrary: تعذر فهرس الخادم: $error');
      }
    }
    return GarageModelMatcher(models).match(query);
  }

  GarageModelRequest load(GarageModelInfo model,
      {ValueChanged<double>? onProgress}) {
    if (model.asset case final asset?) {
      return GarageModelRequest._(() async {
        final data = await _bundle.load(asset);
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      }(), () {});
    }
    // طلبان للنموذج نفسه يتشاركان تنزيلاً واحداً.
    final download = _downloads.putIfAbsent(model.cacheKey, () {
      final created = _Download(remote?._clientFactory() ?? http.Client());
      created.result = _fetch(model, created).whenComplete(() {
        _downloads.remove(model.cacheKey);
        created.client.close();
      });
      // الخطأ يصل إلى الطالبين؛ هذا يمنع تسجيله خطأً غير معالج إن ألغوا كلهم.
      created.result.ignore();
      return created;
    });
    download.users++;
    if (onProgress != null) download.listeners.add(onProgress);
    return GarageModelRequest._(download.result, () {
      download.listeners.remove(onProgress);
      if (--download.users > 0) return;
      download
        ..cancelled = true
        ..client.close();
      if (identical(_downloads[model.cacheKey], download)) {
        _downloads.remove(model.cacheKey);
      }
    });
  }

  Future<Uint8List> _fetch(GarageModelInfo model, _Download download) async {
    Never fail(GarageModelFailure failure, [Object? detail]) =>
        throw GarageModelException(
            download.cancelled ? GarageModelFailure.cancelled : failure,
            detail?.toString());
    // التخزين المؤقت تحسين فقط: تعذّره لا يمنع العرض.
    try {
      final cached = await _cache.read(model);
      if (cached != null) return cached;
    } on Exception catch (error) {
      debugPrint('GarageModelLibrary: تعذر قراءة المخزّن: $error');
    }
    final allowed = remote?.allowedHosts ?? const <String>{};
    final url = model.url!;
    if (!url.isScheme('https') || !allowed.contains(url.host)) {
      fail(GarageModelFailure.server, 'host');
    }
    if (model.sizeBytes > GlbValidator.maxBytes) {
      fail(GarageModelFailure.corrupted, 'size');
    }
    final buffer = BytesBuilder(copy: false);
    try {
      // بلا متابعة تحويلات: التحويل قد يخرج من المضيف المسموح.
      final request = http.Request('GET', url)..followRedirects = false;
      final response = await download.client.send(request).timeout(timeout);
      if (response.statusCode != 200) {
        fail(GarageModelFailure.server, response.statusCode);
      }
      await for (final chunk in response.stream.timeout(timeout)) {
        if (download.cancelled) fail(GarageModelFailure.cancelled);
        buffer.add(chunk);
        if (buffer.length > model.sizeBytes) {
          fail(GarageModelFailure.corrupted, 'size');
        }
        download.report(buffer.length / model.sizeBytes);
      }
    } on GarageModelException {
      rethrow;
    } on Exception catch (error) {
      fail(GarageModelFailure.offline, error.runtimeType);
    }
    final bytes = buffer.takeBytes();
    if (bytes.length != model.sizeBytes ||
        '${sha256.convert(bytes)}' != model.sha256) {
      fail(GarageModelFailure.corrupted, 'checksum');
    }
    try {
      GlbValidator.validate(bytes);
    } on GlbFormatException catch (error) {
      fail(GarageModelFailure.corrupted, error.reason);
    }
    try {
      await _cache.write(model, bytes);
    } on Exception catch (error) {
      debugPrint('GarageModelLibrary: تعذر التخزين: $error');
    }
    return bytes;
  }
}
