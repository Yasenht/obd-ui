/// فحص «عرض سياراتي»: يمر بسيارة واحدة على فهرس الخادم الأحدث خطوة خطوة،
/// ويحدد عند أي خطوة توقف ولماذا.
///
/// لا يستخدم المجسّمات المضمّنة ولا النسخ المخزّنة على الهاتف: ما يظهر هنا
/// وصل من `GET /api/garage/models/` الآن، ونُزّل ملفه الآن.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'garage_controller.dart';
import '../data/garage_model_library.dart';
import '../models/garage_model.dart';
import '../widgets/virtual_garage/garage_engine.dart';
import '../services/garage_model_matcher.dart';
import '../services/health_backend_api.dart';

/// خطوات الفحص بترتيب تنفيذها.
enum GarageProbeStage { setup, catalog, records, match, download, display }

enum GarageProbeState { waiting, running, passed, warning, failed, skipped }

/// سبب توقف الفحص. لكل سبب شرح وحل وجهة مسؤولة في `GarageProbeStrings`.
enum GarageProbeIssue {
  // التجهيز
  apiDisabled,
  signedOut,
  noVehicle,
  missingMakeModel,
  // الفهرس
  offline,
  timeout,
  unauthorized,
  forbidden,
  routeMissing,
  rateLimited,
  serverError,
  unexpectedStatus,
  badReply,
  emptyCatalog,
  // السجلات
  allRejected,
  // المطابقة
  noMatch,
  placeholderOnly,
  underReview,
  approximate,
  // الملف
  linkExpired,
  fileUnauthorized,
  fileForbidden,
  fileRateLimited,
  fileHost,
  fileStatus,
  fileOffline,
  fileTooBig,
  fileSize,
  fileChecksum,
  fileNotGlb,
  // العرض
  engineUnsupported,
  engineRejected,
  engineTimeout,
}

@immutable
class GarageProbeStep {
  const GarageProbeStep(this.stage,
      {this.state = GarageProbeState.waiting,
      this.issue,
      this.detail,
      this.facts = const []});

  final GarageProbeStage stage;
  final GarageProbeState state;
  final GarageProbeIssue? issue;

  /// تفصيل تقني لفريق الخادم (رمز HTTP، الرمز من الرد، السبب بالإنجليزية).
  final String? detail;

  /// ما تحقق منه هذا الفحص (أرقام ومعرّفات، بلا روابط ولا رموز دخول).
  final List<String> facts;
}

/// سجل واحد من رد الفهرس وحكم التطبيق عليه.
@immutable
class GarageProbeRecord {
  const GarageProbeRecord(
      {required this.id, this.problem, this.host, this.covers});

  final String id;

  /// سبب الرفض من شكل السجل.
  final GarageRecordProblem? problem;

  /// مضيف الملف حين يكون السجل سليماً لكن مضيفه غير مسموح.
  final String? host;

  /// ما يغطيه السجل (الشركة والموديل والسنوات)، للمقارنة بسيارتك.
  final String? covers;

  bool get accepted => problem == null && host == null;
}

/// يجري الفحص ويحتفظ بنتيجته. يستمع إليه الشاشة.
class GarageCatalogProbe extends ChangeNotifier {
  GarageCatalogProbe({
    required this.library,
    required this.signedIn,
    GarageEngine Function()? engineFactory,
    AssetBundle? bundle,
    this.displayTimeout = const Duration(seconds: 40),
  })  : _engineFactory = engineFactory,
        _bundle = bundle ?? rootBundle;

  final GarageModelLibrary library;

  /// جلسة الحساب قائمة. null = التطبيق بلا حسابات (الاختبارات).
  final bool? Function() signedIn;

  final GarageEngine Function()? _engineFactory;
  final AssetBundle _bundle;
  final Duration displayTimeout;

  GarageVehicleQuery? _query;
  GarageVehicleQuery? get query => _query;

  List<GarageProbeStep> _steps = _fresh();
  List<GarageProbeStep> get steps => List.unmodifiable(_steps);

  List<GarageProbeRecord> _records = const [];
  List<GarageProbeRecord> get records => _records;

  GarageMatch? _match;
  GarageMatch? get match => _match;

  double? _progress;

  /// تقدّم التنزيل 0..1، أو null خارج التنزيل.
  double? get progress => _progress;

  GarageEngine? _engine;

  /// المحرّك الذي يعرض السيارة، بعد نجاح التنزيل.
  GarageEngine? get engine => _engine;

  bool _running = false;
  bool get running => _running;

  bool get started => _query != null;

  /// أول خطوة فشلت، أو null.
  GarageProbeStep? get failure =>
      _steps.where((s) => s.state == GarageProbeState.failed).firstOrNull;

  bool get shown =>
      _steps.last.state == GarageProbeState.passed ||
      _steps.last.state == GarageProbeState.warning;

  int _generation = 0;
  GarageModelRequest? _request;
  bool _disposed = false;

  static List<GarageProbeStep> _fresh() =>
      [for (final stage in GarageProbeStage.values) GarageProbeStep(stage)];

  void _set(GarageProbeStep step) {
    _steps = [
      for (final s in _steps) s.stage == step.stage ? step : s,
    ];
    if (!_disposed) notifyListeners();
  }

  void _skipRest(GarageProbeStage after) {
    _steps = [
      for (final s in _steps)
        s.stage.index > after.index
            ? GarageProbeStep(s.stage, state: GarageProbeState.skipped)
            : s,
    ];
  }

  void _releaseEngine() {
    _engine?.dispose();
    _engine = null;
  }

  /// يبدأ فحصاً جديداً ويلغي السابق. [query] null = لا سيارة مختارة.
  Future<void> run(GarageVehicleQuery? query) async {
    final generation = ++_generation;
    bool stale() => _disposed || generation != _generation;
    _request?.cancel();
    _request = null;
    _releaseEngine();
    _query = query ?? const GarageVehicleQuery();
    _steps = _fresh();
    _records = const [];
    _match = null;
    _progress = null;
    _running = true;
    notifyListeners();
    try {
      await _run(_query!, stale);
    } finally {
      if (!stale()) {
        _running = false;
        _progress = null;
        notifyListeners();
      }
    }
  }

  Future<void> _run(GarageVehicleQuery query, bool Function() stale) async {
    // ---- 1. التجهيز ----
    final stage = GarageProbeStage.setup;
    final remote = library.remote;
    final facts = [
      'make=${query.make ?? '-'} model=${query.model ?? '-'} '
          'year=${query.year ?? '-'} bodyType=${query.bodyType?.code ?? '-'}',
      if (query.generationId != null) 'generationId=${query.generationId}',
    ];
    GarageProbeIssue? setupIssue;
    if (remote == null) {
      setupIssue = GarageProbeIssue.apiDisabled;
    } else if (signedIn() == false) {
      setupIssue = GarageProbeIssue.signedOut;
    } else if (query.make == null && query.model == null) {
      setupIssue = GarageProbeIssue.noVehicle;
    } else if (query.make == null || query.model == null) {
      setupIssue = GarageProbeIssue.missingMakeModel;
    }
    if (setupIssue != null) {
      _skipRest(stage);
      return _set(GarageProbeStep(stage,
          state: GarageProbeState.failed, issue: setupIssue, facts: facts));
    }
    _set(GarageProbeStep(stage, state: GarageProbeState.passed, facts: facts));

    // ---- 2. الفهرس ----
    _set(const GarageProbeStep(GarageProbeStage.catalog,
        state: GarageProbeState.running));
    final Object? data;
    try {
      data = await remote!.api.fetchGarageCatalog(query);
    } on Exception catch (error) {
      if (stale()) return;
      final (issue, detail) = _catalogIssue(error);
      _skipRest(GarageProbeStage.catalog);
      return _set(GarageProbeStep(GarageProbeStage.catalog,
          state: GarageProbeState.failed, issue: issue, detail: detail));
    }
    if (stale()) return;
    final raw = HealthBackendApi.garageModelsIn(data);
    if (raw == null) {
      _skipRest(GarageProbeStage.catalog);
      return _set(GarageProbeStep(GarageProbeStage.catalog,
          state: GarageProbeState.failed,
          issue: GarageProbeIssue.badReply,
          detail: _shape(data)));
    }
    if (raw.isEmpty) {
      _skipRest(GarageProbeStage.catalog);
      return _set(GarageProbeStep(GarageProbeStage.catalog,
          state: GarageProbeState.failed,
          issue: GarageProbeIssue.emptyCatalog,
          detail: 'HTTP 200, models: []'));
    }
    _set(GarageProbeStep(GarageProbeStage.catalog,
        state: GarageProbeState.passed,
        facts: ['HTTP 200', 'records=${raw.length}']));

    // ---- 3. السجلات ----
    final accepted = <GarageModelInfo>[];
    final records = <GarageProbeRecord>[];
    for (final item in raw.map(remote.absolute)) {
      final id = item is Map ? '${item['id'] ?? '?'}' : '?';
      final model = GarageModelInfo.fromJson(item);
      if (model == null) {
        records.add(GarageProbeRecord(
            id: id,
            problem: GarageModelInfo.problemOf(item) ??
                GarageRecordProblem.notObject));
      } else if (!remote.allowedHosts.contains(model.url!.host)) {
        records.add(GarageProbeRecord(
            id: id, host: model.url!.host, covers: _covers(model)));
      } else {
        accepted.add(model);
        records.add(GarageProbeRecord(id: id, covers: _covers(model)));
      }
    }
    _records = records;
    final rejected = records.length - accepted.length;
    if (accepted.isEmpty) {
      _skipRest(GarageProbeStage.records);
      return _set(GarageProbeStep(GarageProbeStage.records,
          state: GarageProbeState.failed,
          issue: GarageProbeIssue.allRejected,
          detail: [
            for (final r in records)
              '${r.id}: ${r.problem?.reason ?? 'file host ${r.host} not allowed'}'
          ].join('\n')));
    }
    _set(GarageProbeStep(GarageProbeStage.records,
        state: rejected == 0 ? GarageProbeState.passed : GarageProbeState.warning,
        facts: ['accepted=${accepted.length}', 'rejected=$rejected']));

    // ---- 4. المطابقة ----
    final match = GarageModelMatcher(accepted).match(query);
    _match = match;
    final model = match.model;
    final matchFacts = [
      'kind=${match.kind.name}',
      if (model != null) 'model=${model.id} v${model.version}',
      for (final d in match.differences) 'difference=${d.name}',
    ];
    if (model == null || match.kind == GarageMatchKind.underReview) {
      _skipRest(GarageProbeStage.match);
      final issue = match.kind == GarageMatchKind.underReview
          ? GarageProbeIssue.underReview
          : accepted.every((m) => m.provider?.placeholder ?? false)
              ? GarageProbeIssue.placeholderOnly
              : GarageProbeIssue.noMatch;
      return _set(GarageProbeStep(GarageProbeStage.match,
          state: GarageProbeState.failed,
          issue: issue,
          facts: matchFacts,
          detail: [
            'car: ${query.make} ${query.model} ${query.year ?? ''}'.trim(),
            for (final m in accepted) '${m.id} covers ${_covers(m)}',
          ].join('\n')));
    }
    _set(GarageProbeStep(GarageProbeStage.match,
        state: match.kind == GarageMatchKind.approximate
            ? GarageProbeState.warning
            : GarageProbeState.passed,
        issue: match.kind == GarageMatchKind.approximate
            ? GarageProbeIssue.approximate
            : null,
        facts: matchFacts));

    // ---- 5. الملف ----
    _set(const GarageProbeStep(GarageProbeStage.download,
        state: GarageProbeState.running));
    final request = library.load(model, fresh: true, onProgress: (value) {
      _progress = value.clamp(0, 1).toDouble();
      if (!_disposed) notifyListeners();
    });
    _request = request;
    final Uint8List bytes;
    try {
      bytes = await request.result;
    } on Exception catch (error) {
      if (stale()) return;
      final (issue, detail) = _fileIssue(error, model);
      _skipRest(GarageProbeStage.download);
      return _set(GarageProbeStep(GarageProbeStage.download,
          state: GarageProbeState.failed, issue: issue, detail: detail));
    } finally {
      if (identical(_request, request)) _request = null;
    }
    if (stale()) return;
    _progress = null;
    _set(GarageProbeStep(GarageProbeStage.download,
        state: GarageProbeState.passed,
        facts: [
          'bytes=${bytes.length}',
          'sha256=${model.sha256.substring(0, 12)}…',
          'host=${model.url!.host}',
        ]));

    // ---- 6. العرض ----
    final factory = _engineFactory;
    if (factory == null) {
      return _set(const GarageProbeStep(GarageProbeStage.display,
          state: GarageProbeState.skipped));
    }
    _set(const GarageProbeStep(GarageProbeStage.display,
        state: GarageProbeState.running));
    final engine = factory();
    _engine = engine;
    notifyListeners();
    engine
      ..send('config',
          {'quality': 'medium', 'reducedMotion': false, 'freeOrbit': true})
      ..send('enable', {'on': true});
    try {
      final places = await GarageEnvironment.load(_bundle);
      final showroom = places
              .where((e) => e.id == GarageEnvironment.fallbackId)
              .firstOrNull ??
          places.firstOrNull;
      if (showroom != null) {
        engine.send(
            'setEnvironment', {'definition': showroom.data, 'fade': false});
      }
    } on Object catch (error) {
      // المكان تجميل فقط؛ السيارة تُعرض بدونه.
      debugPrint('GarageCatalogProbe: $error');
    }
    if (stale()) return;
    final outcome = Completer<GarageProbeStep>();
    void check() {
      if (outcome.isCompleted) return;
      if (engine.status == GarageEngineStatus.unsupported) {
        outcome.complete(const GarageProbeStep(GarageProbeStage.display,
            state: GarageProbeState.failed,
            issue: GarageProbeIssue.engineUnsupported));
      } else if (engine.modelFailed) {
        outcome.complete(GarageProbeStep(GarageProbeStage.display,
            state: GarageProbeState.failed,
            issue: GarageProbeIssue.engineRejected,
            detail: engine.modelError));
      } else if (engine.modelReady) {
        final provider = model.provider;
        outcome.complete(GarageProbeStep(GarageProbeStage.display,
            state: match.kind == GarageMatchKind.approximate
                ? GarageProbeState.warning
                : GarageProbeState.passed,
            facts: [
              'source=${model.source}',
              if (provider != null) 'provider=${provider.id}',
              if (provider?.watermarked ?? false) 'watermarked',
              if (provider?.fromPhoto ?? false) 'generatedFromImage',
              if (!engine.capabilities.wheelSpin) 'wheelSpin=false (rigid)',
            ]));
      }
    }

    engine.addListener(check);
    unawaited(engine.loadModel(bytes,
        materialMapping: model.materialMapping,
        fit: GarageController.fitFor(model, query.bodyType)));
    check();
    final step = await outcome.future.timeout(displayTimeout,
        onTimeout: () => GarageProbeStep(GarageProbeStage.display,
            state: GarageProbeState.failed,
            issue: GarageProbeIssue.engineTimeout,
            detail: 'status=${engine.status.name}, '
                '${displayTimeout.inSeconds}s'));
    engine.removeListener(check);
    if (stale()) return;
    _set(step);
  }

  static (GarageProbeIssue, String?) _catalogIssue(Exception error) {
    if (error is HealthApiException) {
      final code = error.statusCode;
      final detail = [
        if (code != null) 'HTTP $code',
        if (error.code != null) 'code=${error.code}',
        ...error.serverMessages.take(2),
        if (code == null) error.kind.name,
      ].join(', ');
      final issue = switch (code) {
        401 => GarageProbeIssue.unauthorized,
        403 => GarageProbeIssue.forbidden,
        404 || 405 || 501 => GarageProbeIssue.routeMissing,
        429 => GarageProbeIssue.rateLimited,
        final int c when c >= 500 => GarageProbeIssue.serverError,
        null when error.kind == HealthApiErrorKind.timeout =>
          GarageProbeIssue.timeout,
        null when error.kind == HealthApiErrorKind.network =>
          GarageProbeIssue.offline,
        408 => GarageProbeIssue.timeout,
        _ => GarageProbeIssue.unexpectedStatus,
      };
      return (issue, detail);
    }
    if (error is TimeoutException) {
      return (GarageProbeIssue.timeout, 'TimeoutException');
    }
    if (error is SocketException || error is HttpException) {
      return (GarageProbeIssue.offline, error.runtimeType.toString());
    }
    if (error is FormatException) {
      return (GarageProbeIssue.badReply, 'FormatException');
    }
    return (GarageProbeIssue.unexpectedStatus, error.runtimeType.toString());
  }

  static (GarageProbeIssue, String?) _fileIssue(
      Exception error, GarageModelInfo model) {
    if (error is! GarageModelException) {
      return (GarageProbeIssue.fileOffline, error.runtimeType.toString());
    }
    final detail = error.detail?.trim();
    final declared = 'sizeBytes=${model.sizeBytes}';
    return switch (error.failure) {
      GarageModelFailure.expired when detail == '403' =>
        (GarageProbeIssue.fileForbidden, 'HTTP 403'),
      GarageModelFailure.expired => (
          GarageProbeIssue.linkExpired,
          detail == null
              ? 'urlExpiresAt=${model.provider?.urlExpiresAt?.toIso8601String()}'
              : 'HTTP $detail'
        ),
      GarageModelFailure.unauthorized => (
          GarageProbeIssue.fileUnauthorized,
          'HTTP ${detail ?? 401}'
        ),
      GarageModelFailure.rateLimited => (
          GarageProbeIssue.fileRateLimited,
          'HTTP ${detail ?? 429}'
        ),
      GarageModelFailure.server when detail == 'host' =>
        (GarageProbeIssue.fileHost, 'host=${model.url?.host}'),
      GarageModelFailure.server => (GarageProbeIssue.fileStatus, 'HTTP $detail'),
      GarageModelFailure.offline ||
      GarageModelFailure.cancelled =>
        (GarageProbeIssue.fileOffline, detail),
      GarageModelFailure.corrupted when detail == 'limit' =>
        (GarageProbeIssue.fileTooBig, declared),
      GarageModelFailure.corrupted when detail == 'checksum' =>
        (GarageProbeIssue.fileChecksum, 'sha256=${model.sha256}'),
      GarageModelFailure.corrupted
          when detail == 'size' || (detail?.startsWith('size ') ?? false) =>
        (
          GarageProbeIssue.fileSize,
          '$declared, received=${detail == 'size' ? '>${model.sizeBytes}' : detail!.substring(5)}'
        ),
      GarageModelFailure.corrupted => (GarageProbeIssue.fileNotGlb, detail),
    };
  }

  static String _covers(GarageModelInfo model) {
    final c = model.coverage;
    final years = c.yearFrom == null && c.yearTo == null
        ? ''
        : ' ${c.yearFrom ?? '…'}–${c.yearTo ?? '…'}';
    return c.generic
        ? 'bodyType ${c.bodyType?.code}'
        : '${c.make} ${c.model}$years';
  }

  static String _shape(Object? data) => switch (data) {
        null => 'data: null',
        Map() => 'data: object, keys: ${data.keys.take(8).join(', ')}',
        _ => 'data: ${data.runtimeType}',
      };

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _request?.cancel();
    _releaseEngine();
    super.dispose();
  }
}
