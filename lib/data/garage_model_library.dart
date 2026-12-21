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
import '../models/vehicle_catalog_data.dart' show VehicleBodyType;
import '../services/garage_model_matcher.dart';
import '../services/glb_validator.dart';
import '../services/health_backend_api.dart';

/// سبب تعذّر الحصول على نموذج؛ الشاشة تشرح كلاً منها بعبارة مختلفة.
enum GarageModelFailure {
  offline,
  server,
  corrupted,
  cancelled,

  /// رابط التنزيل الموقَّع انتهى (أو رفضه المضيف بـ403/410).
  expired,

  /// حد الطلبات (429).
  rateLimited,

  /// رُفض الوصول (401): إعداد الخادم أو اشتراك المزوّد.
  unauthorized,
}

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
              ..._cdn,
            };

  /// مفعّل افتراضياً منذ 2026-12-20: الخادم ينشر `/api/garage/models`. يُطفأ
  /// بـ `--dart-define=GARAGE_MODEL_API=false`، فلا يُرسل أي طلب.
  static const bool enabled =
      bool.fromEnvironment('GARAGE_MODEL_API', defaultValue: true);

  /// مضيف أو أكثر مفصولة بفواصل، مثل `cdn.example.com,cdn.carimagesapi.com`.
  static const String _cdnHosts = String.fromEnvironment('GARAGE_CDN_HOST');
  static Iterable<String> get _cdn => _cdnHosts
      .split(',')
      .map((host) => host.trim().toLowerCase())
      .where((host) => host.isNotEmpty);

  final HealthBackendApi api;
  final http.Client Function() _clientFactory;

  /// لا تنزيل إلا من خادمنا أو شبكة التوزيع المعلنة له.
  final Set<String> allowedHosts;

  /// آخر رد للفهرس كما فحصه التطبيق، للتشخيص.
  GarageCatalogReport? lastReport;

  /// رابط نسبي (`/api/garage/files/…`) يُكمَّل بمضيف الخادم.
  Object? absolute(Object? item) {
    if (item is! Map) return item;
    final base = Uri.parse(api.baseUrl);
    String? fix(Object? value) => value is String && value.startsWith('/')
        ? base.resolve(value).toString()
        : value as String?;
    final copy = Map<String, Object?>.from(item);
    if (copy['url'] is String) copy['url'] = fix(copy['url']);
    final provider = copy['provider'];
    if (provider is Map) {
      final p = Map<String, Object?>.from(provider);
      if (p['previewUrl'] is String) p['previewUrl'] = fix(p['previewUrl']);
      final colours = p['previewUrls'];
      if (colours is Map) {
        p['previewUrls'] = {
          for (final MapEntry(:key, :value) in colours.entries)
            '$key': value is String ? fix(value) : value,
        };
      }
      copy['provider'] = p;
    }
    return copy;
  }

  Future<List<GarageModelInfo>> candidates(GarageVehicleQuery query) async {
    final raw = [
      for (final item in await api.fetchGarageModels(query)) absolute(item)
    ];
    final models = <GarageModelInfo>[];
    final rejected = <(String, String)>[];
    for (final item in raw) {
      final name = item is Map ? '${item['id'] ?? '?'}' : '?';
      final model = GarageModelInfo.fromJson(item);
      if (model == null) {
        rejected.add((name, GarageModelInfo.problem(item) ?? 'invalid'));
      } else if (!allowedHosts.contains(model.url!.host)) {
        rejected.add((name, 'file host ${model.url!.host} not allowed'));
      } else {
        models.add(model);
      }
    }
    lastReport = GarageCatalogReport(
      at: DateTime.now(),
      returned: raw.length,
      accepted: [for (final m in models) m.id],
      fromProvider: models.where((m) => m.provider != null).length,
      rejected: rejected,
    );
    // للتحقق من التكامل في سجل التشغيل: معرّفات وأسباب فقط، بلا روابط.
    debugPrint('GarageModelRemote: $lastReport');
    return models;
  }

  Future<void> requestModel(GarageVehicleQuery query) =>
      api.requestGarageModel(query);

  /// صورة معاينة من مضيف مسموح فقط.
  bool allows(Uri url) =>
      url.isScheme('https') && allowedHosts.contains(url.host);

  static GarageCatalogIssue issueOf(Object error) {
    if (error is HealthApiException) {
      return switch (error.statusCode) {
        429 => GarageCatalogIssue.rateLimited,
        401 || 403 => GarageCatalogIssue.unauthorized,
        _
            when error.kind == HealthApiErrorKind.network ||
                error.kind == HealthApiErrorKind.timeout =>
          GarageCatalogIssue.offline,
        _ => GarageCatalogIssue.unavailable,
      };
    }
    if (error is SocketException || error is TimeoutException) {
      return GarageCatalogIssue.offline;
    }
    return GarageCatalogIssue.unavailable;
  }
}

/// ما وصل من فهرس الخادم وما قبله التطبيق ولماذا رُفض الباقي.
@immutable
class GarageCatalogReport {
  const GarageCatalogReport({
    required this.at,
    required this.returned,
    required this.accepted,
    required this.fromProvider,
    required this.rejected,
    this.error,
  });

  final DateTime at;
  final int returned;
  final List<String> accepted;
  final int fromProvider;

  /// (المعرّف، السبب).
  final List<(String, String)> rejected;

  /// الفهرس لم يُجب (اسم الحالة فقط).
  final String? error;

  @override
  String toString() => error != null
      ? 'الفهرس لم يُجب ($error)'
      : 'الفهرس أعاد $returned، قُبل ${accepted.length} '
          '(من المزوّد $fromProvider)'
          '${rejected.isEmpty ? '' : '؛ رُفض: ${[
              for (final (id, why) in rejected) '$id: $why'
            ].join('، ')}'}';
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

  /// سجل النسخة المخزّنة: مدة الإذن بها، وبيانات النموذج للعرض بلا إنترنت.
  /// خاص بنماذج المزوّدين؛ ترخيصهم يحدّد مدة الاحتفاظ.
  Future<File> _record(GarageModelInfo model) async {
    final file = await _file(model);
    return File('${file.path.substring(0, file.path.length - 4)}.json');
  }

  /// لا تحتفظ بنسخة بعد انتهاء الإذن: تُحذف عند أول قراءة.
  Future<bool> _expired(GarageModelInfo model, DateTime now) async {
    if (model.provider == null) return false;
    final record = await _record(model);
    DateTime? until;
    if (record.existsSync()) {
      try {
        final raw = jsonDecode(await record.readAsString());
        until = raw is Map ? DateTime.tryParse('${raw['cacheUntil']}') : null;
      } on FormatException {
        until = null;
      }
    }
    // الأحدث من الخادم يغلب: إن قصّر المدة أو ألغاها، يُطبَّق فوراً.
    final latest = model.provider!.cacheUntil;
    if (latest != null && (until == null || latest.isBefore(until))) {
      until = latest;
    }
    return until == null || !now.isBefore(until);
  }

  Future<void> _forget(GarageModelInfo model) async {
    for (final file in [await _file(model), await _record(model)]) {
      if (file.existsSync()) await file.delete();
    }
  }

  /// نماذج مزوّدين ما زال حفظها مسموحاً، للعرض حين لا يجيب الخادم.
  Future<List<GarageModelInfo>> stored({DateTime? now}) async {
    final at = now ?? DateTime.now().toUtc();
    final dir = Directory('${(await _root()).path}/virtual_garage');
    if (!dir.existsSync()) return const [];
    final result = <GarageModelInfo>[];
    for (final entry in dir.listSync()) {
      if (entry is! File || !entry.path.endsWith('.json')) continue;
      try {
        final raw = jsonDecode(await entry.readAsString());
        final model =
            raw is Map ? GarageModelInfo.fromJson(raw['model']) : null;
        final until =
            raw is Map ? DateTime.tryParse('${raw['cacheUntil']}') : null;
        final glb =
            File('${entry.path.substring(0, entry.path.length - 5)}.glb');
        if (model == null || until == null || !at.isBefore(until)) {
          await entry.delete();
          if (glb.existsSync()) await glb.delete();
          continue;
        }
        if (glb.existsSync()) result.add(model);
      } on FormatException {
        await entry.delete();
      }
    }
    return result;
  }

  Future<Uint8List?> read(GarageModelInfo model) async {
    final file = await _file(model);
    if (!file.existsSync()) return null;
    if (await _expired(model, DateTime.now().toUtc())) {
      await _forget(model);
      return null;
    }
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
    final provider = model.provider;
    // نموذج مزوّد بلا إذن حفظ صالح لا يبقى على الهاتف.
    if (provider != null && !provider.cacheAllowed(DateTime.now().toUtc())) {
      return;
    }
    final file = await _file(model);
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
    if (provider != null) {
      await (await _record(model)).writeAsString(jsonEncode({
        'cacheUntil': provider.cacheUntil!.toIso8601String(),
        'model': model.record,
      }));
    }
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
        final record =
            File('${file.path.substring(0, file.path.length - 4)}.json');
        if (record.existsSync()) await record.delete();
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

  /// أفضل نموذج للمركبة. فشل الخادم لا يمنع النموذج المضمّن، ولا نسخة
  /// مزوّد مخزّنة ما زال حفظها مسموحاً (عرض بلا إنترنت).
  Future<GarageMatch> match(GarageVehicleQuery query) async {
    final models = [...await bundled()];
    GarageCatalogIssue? issue;
    if (remote case final remote?) {
      try {
        models.addAll(await remote.candidates(query).timeout(timeout));
      } on Exception catch (error) {
        issue = GarageModelRemote.issueOf(error);
        remote.lastReport = GarageCatalogReport(
          at: DateTime.now(),
          returned: 0,
          accepted: const [],
          fromProvider: 0,
          rejected: const [],
          error: error is HealthApiException && error.statusCode != null
              ? '${issue.name}, HTTP ${error.statusCode}'
              : issue.name,
        );
        // بلا تفاصيل الخطأ: قد تحمل رابطاً أو رداً من الخادم.
        debugPrint('GarageModelLibrary: تعذر فهرس الخادم (${issue.name})');
        try {
          models.addAll(await _cache.stored());
        } on Exception catch (error) {
          debugPrint('GarageModelLibrary: تعذر قراءة المخزّن: $error');
        }
      }
    }
    return GarageModelMatcher(models).match(query).withIssue(issue);
  }

  /// نموذج نوع الهيكل المضمّن، بديل القيادة حين لا تدور عجلات المطابق.
  Future<GarageModelInfo?> animatedFor(VehicleBodyType? bodyType) async =>
      GarageModelMatcher(await bundled())
          .match(GarageVehicleQuery(bodyType: bodyType))
          .model;

  /// [fresh]: من الخادم دائماً، بلا النسخة المخزّنة (نافذة «عرض سياراتي»).
  GarageModelRequest load(GarageModelInfo model,
      {ValueChanged<double>? onProgress, bool fresh = false}) {
    if (model.asset case final asset?) {
      return GarageModelRequest._(() async {
        final data = await _bundle.load(asset);
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      }(), () {});
    }
    // طلبان للنموذج نفسه يتشاركان تنزيلاً واحداً.
    final key = fresh ? '${model.cacheKey}#fresh' : model.cacheKey;
    final download = _downloads.putIfAbsent(key, () {
      final created = _Download(remote?._clientFactory() ?? http.Client());
      created.result = _fetch(model, created, fresh: fresh).whenComplete(() {
        _downloads.remove(key);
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
      if (identical(_downloads[key], download)) _downloads.remove(key);
    });
  }

  Future<Uint8List> _fetch(GarageModelInfo model, _Download download,
      {bool fresh = false}) async {
    Never fail(GarageModelFailure failure, [Object? detail]) =>
        throw GarageModelException(
            download.cancelled ? GarageModelFailure.cancelled : failure,
            detail?.toString());
    // التخزين المؤقت تحسين فقط: تعذّره لا يمنع العرض.
    try {
      final cached = fresh ? null : await _cache.read(model);
      if (cached != null) return cached;
    } on Exception catch (error) {
      debugPrint('GarageModelLibrary: تعذر قراءة المخزّن: $error');
    }
    final allowed = remote?.allowedHosts ?? const <String>{};
    final url = model.url!;
    // رابط موقَّع منتهٍ: لا طلب محكوم بالرفض؛ يُطلب رابط جديد من الخادم.
    if (model.provider?.urlExpired(DateTime.now().toUtc()) ?? false) {
      fail(GarageModelFailure.expired);
    }
    if (!url.isScheme('https') || !allowed.contains(url.host)) {
      fail(GarageModelFailure.server, 'host');
    }
    if (model.sizeBytes > GlbValidator.maxBytes) {
      fail(GarageModelFailure.corrupted, 'limit');
    }
    final buffer = BytesBuilder(copy: false);
    try {
      // بلا متابعة تحويلات: التحويل قد يخرج من المضيف المسموح.
      final request = http.Request('GET', url)..followRedirects = false;
      final response = await download.client.send(request).timeout(timeout);
      if (response.statusCode != 200) {
        fail(
            switch (response.statusCode) {
              401 => GarageModelFailure.unauthorized,
              403 || 410 => GarageModelFailure.expired,
              429 => GarageModelFailure.rateLimited,
              _ => GarageModelFailure.server,
            },
            response.statusCode);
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
    if (bytes.length != model.sizeBytes) {
      fail(GarageModelFailure.corrupted, 'size ${bytes.length}');
    }
    if ('${sha256.convert(bytes)}' != model.sha256) {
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
