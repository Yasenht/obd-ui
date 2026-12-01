import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/baseline_store.dart';
import '../models/baseline.dart';
import '../models/live_sample.dart';
import '../models/odometer.dart';
import 'baseline_collector.dart';
import 'operating_condition.dart';

/// حالة نتيجة خط الأساس من الخادم كما تُعرض للمستخدم.
enum BaselineRemoteState {
  /// لا توجد دالة جلب مُعدّة (نقطة النهاية غير مربوطة).
  notConfigured,

  /// لم تُجلب نتيجة بعد ولا توجد نسخة محفوظة.
  neverFetched,
  loading,

  /// توجد نتيجة من الخادم (حديثة أو آخر نسخة محفوظة، انظر
  /// [BaselineController.remoteFromCache]).
  available,

  /// فشل الجلب أو أرجع الخادم لا شيء؛ السبب في
  /// [BaselineController.remoteError]. لا تُخترع نتيجة بديلة.
  unavailable,
}

/// يربط [BaselineCollector] بالتخزين المحلي والخادم ويعرض الحالة للواجهة.
///
/// - [onLiveSample] يُستدعى لكل لقطة حية للمركبة المحمّلة حالياً.
/// - [setActiveFaultContext] يُستدعى بعد كل قراءة ناجحة لأكواد الأعطال.
/// - [submitNow] يرسل نافذة الجمع إلى الخادم عبر [submit] المحقونة.
/// - [refreshRemote] يجلب نتيجة الخادم عبر [fetchRemote] المحقونة.
class BaselineController extends ChangeNotifier {
  BaselineController({
    required BaselineStore store,
    Future<void> Function(BaselineCollectionBatch batch)? submit,
    Future<BaselineComparison?> Function(String vehicleId)? fetchRemote,
    DateTime Function()? clock,
    this.config = const BaselineCollectorConfig(),
    this.persistEverySamples = 30,
    this.persistInterval = const Duration(seconds: 60),
    this.sessionGap = const Duration(minutes: 10),
    this.staleSampleAfter = const Duration(minutes: 2),
    this.recentValuesLimit = 60,
    this.appVersion,
    OdometerReading? Function()? odometer,
  })  : _store = store,
        _submit = submit,
        _fetchRemote = fetchRemote,
        _clock = clock ?? DateTime.now,
        _odometer = odometer,
        _remoteState = fetchRemote == null
            ? BaselineRemoteState.notConfigured
            : BaselineRemoteState.neverFetched;

  final BaselineStore _store;
  final Future<void> Function(BaselineCollectionBatch batch)? _submit;
  final Future<BaselineComparison?> Function(String vehicleId)? _fetchRemote;
  final DateTime Function() _clock;
  final OdometerReading? Function()? _odometer;

  final BaselineCollectorConfig config;
  final int persistEverySamples;
  final Duration persistInterval;

  /// فجوة زمنية بين لقطتين تبدأ بعدها جلسة تلقائية جديدة.
  final Duration sessionGap;

  /// بعدها تُعتبر آخر لقطة حية قديمة ولا تُعرض المقارنة الأولية.
  final Duration staleSampleAfter;
  final int recentValuesLimit;
  final String? appVersion;

  static const String notConfiguredSubmitMessage =
      'نقطة نهاية خط الأساس في الخادم غير مُعدّة — لم يُرسل شيء.';
  static const String notConfiguredRemoteMessage =
      'نقطة نهاية مقارنة خط الأساس في الخادم غير مُعدّة.';
  static const String nullRemoteMessage =
      'لم يُرجع الخادم نتيجة مقارنة لهذه المركبة.';

  // ------------------------------------------------------------------ state

  String? _vehicleId;
  int _generation = 0;
  bool _loading = false;
  BaselineCollector? _collector;
  String? _loadWarning;
  String? _loadError;
  List<String>? _pendingFaultCodes;

  int _samplesSinceSave = 0;
  DateTime? _lastSavedAt;
  bool _dirty = false;

  LiveSample? _latestSample;
  LiveSample? _previousSample;
  String? _autoSessionId;
  final Map<String, List<double>> _recent = <String, List<double>>{};

  bool _submitting = false;
  String? _submitError;
  DateTime? _lastSubmitSucceededAt;

  BaselineRemoteState _remoteState;
  String? _remoteError;
  BaselineComparison? _remote;
  DateTime? _remoteFetchedAt;
  bool _remoteFromCache = false;

  bool _disposed = false;

  // ---------------------------------------------------------------- getters

  String? get vehicleId => _vehicleId;
  bool get loading => _loading;
  bool get loaded => _collector != null;
  String? get loadWarning => _loadWarning;
  String? get loadError => _loadError;
  BaselineCollector? get collector => _collector;

  bool get submitConfigured => _submit != null;
  bool get remoteConfigured => _fetchRemote != null;

  BaselineCompleteness? get completeness => _collector?.completeness();
  BaselineLocalStatus get localStatus =>
      _collector?.completeness().localStatus ?? BaselineLocalStatus.notStarted;
  List<SensorConditionStats> get aggregates =>
      _collector?.aggregates ?? const <SensorConditionStats>[];
  List<SensorConditionStats> get faultContextAggregates =>
      _collector?.faultContextAggregates ?? const <SensorConditionStats>[];
  List<SensorConditionStats> get lastSubmittedReference =>
      _collector?.lastSubmittedReference ?? const <SensorConditionStats>[];
  int get excludedInvalidCount => _collector?.excludedInvalidCount ?? 0;
  int get excludedDuringFaultCount => _collector?.excludedDuringFaultCount ?? 0;
  int get excludedIneligibleConditionCount =>
      _collector?.excludedIneligibleConditionCount ?? 0;
  int get acceptedSampleCount => _collector?.acceptedSampleCount ?? 0;
  List<String> get activeFaultCodes =>
      _collector?.activeFaultCodes ?? const <String>[];
  DateTime? get faultContextSince => _collector?.faultContextSince;
  DateTime? get windowStartedAt => _collector?.windowStartedAt;
  DateTime? get lastSubmittedAt => _collector?.lastSubmittedAt;

  LiveSample? get latestSample => _latestSample;
  bool get latestSampleIsStale {
    final sample = _latestSample;
    if (sample == null) return true;
    return _clock().toUtc().difference(sample.at.toUtc()) > staleSampleAfter;
  }

  /// ظرف التشغيل لآخر لقطة حية (null عند عدم وجودها).
  OperatingConditionResult? get currentCondition {
    final sample = _latestSample;
    final collector = _collector;
    if (sample == null || collector == null) return null;
    return collector.classify(sample, previous: _previousSample);
  }

  /// مقارنة محلية أولية لآخر لقطة حية — ليست حكم خط الأساس.
  List<PreliminaryComparisonItem> get preliminary {
    final sample = _latestSample;
    final collector = _collector;
    if (sample == null || collector == null || latestSampleIsStale) {
      return const <PreliminaryComparisonItem>[];
    }
    return collector.preliminaryComparison(sample, previous: _previousSample);
  }

  /// آخر القيم الحية المعقولة لحساس (في الذاكرة فقط، للرسم المصغّر).
  List<double> recentValues(String key) =>
      List<double>.unmodifiable(_recent[key] ?? const <double>[]);

  bool get submitting => _submitting;
  String? get submitError => _submitError;
  DateTime? get lastSubmitSucceededAt => _lastSubmitSucceededAt;
  bool get canSubmit =>
      _collector != null && !_submitting && acceptedSampleCount > 0;

  BaselineRemoteState get remoteState => _remoteState;
  String? get remoteError => _remoteError;
  BaselineComparison? get remote => _remote;
  DateTime? get remoteFetchedAt => _remoteFetchedAt;
  bool get remoteFromCache => _remoteFromCache;

  // ---------------------------------------------------------------- loading

  /// يحمّل حالة الجمع ونتيجة الخادم المحفوظة لمركبة. يحفظ حالة المركبة
  /// السابقة أولاً.
  Future<void> load(String vehicleId) async {
    if (_vehicleId == vehicleId && (_collector != null || _loading)) return;
    await flush();
    final generation = ++_generation;
    _vehicleId = vehicleId;
    _collector = null;
    _loading = true;
    _loadWarning = null;
    _loadError = null;
    _latestSample = null;
    _previousSample = null;
    _autoSessionId = null;
    _recent.clear();
    _submitError = null;
    _lastSubmitSucceededAt = null;
    _remote = null;
    _remoteFetchedAt = null;
    _remoteFromCache = false;
    _remoteError = null;
    _remoteState = _fetchRemote == null
        ? BaselineRemoteState.notConfigured
        : BaselineRemoteState.neverFetched;
    _notify();

    BaselineStoreLoadResult result;
    try {
      result = await _store.loadCollector(
        vehicleId,
        config: config,
        now: _clock(),
      );
    } catch (error) {
      if (generation != _generation) return;
      // لا يُنشأ جامع جديد هنا: الكتابة لاحقاً قد تطمس بيانات لم تُقرأ.
      _loading = false;
      _loadError = 'تعذّر تحميل بيانات جمع خط الأساس: ${_describe(error)}';
      _notify();
      return;
    }
    CachedBaselineComparison? cached;
    try {
      cached = await _store.loadRemote(vehicleId);
    } catch (_) {
      cached = null;
    }
    if (generation != _generation) return;

    _collector = result.collector;
    _loadWarning = result.warning;
    _lastSavedAt = _clock();
    _samplesSinceSave = 0;
    _dirty = result.droppedEntries > 0;
    if (_pendingFaultCodes != null) {
      if (result.collector
          .setActiveFaultContext(_pendingFaultCodes!, at: _clock())) {
        _dirty = true;
      }
      _pendingFaultCodes = null;
    }
    if (cached != null) {
      _remote = cached.comparison;
      _remoteFetchedAt = cached.fetchedAt;
      _remoteFromCache = true;
      if (_fetchRemote != null) _remoteState = BaselineRemoteState.available;
    }
    _loading = false;
    if (_dirty) await _persist();
    _notify();
  }

  // -------------------------------------------------------------- live data

  /// يضيف لقطة حية للمركبة المحمّلة. تُتجاهل قبل اكتمال [load].
  void onLiveSample(LiveSample sample, {String? sessionId}) {
    final collector = _collector;
    if (collector == null) return;
    final previous = _latestSample;
    final id = sessionId ?? _autoSession(sample.at);
    final outcome =
        collector.addSample(sample, previous: previous, sessionId: id);
    if (outcome.duplicate) return;
    _previousSample = previous;
    _latestSample = sample;
    for (final key in config.trackedKeys.keys) {
      final value = sample[key];
      final range = kBaselinePlausibleRanges[key];
      if (value == null || range == null || !range.contains(value)) continue;
      final list = _recent.putIfAbsent(key, () => <double>[]);
      list.add(value.toDouble());
      if (list.length > recentValuesLimit) list.removeAt(0);
    }
    _dirty = true;
    _samplesSinceSave += 1;
    final now = _clock();
    final due = _samplesSinceSave >= persistEverySamples ||
        _lastSavedAt == null ||
        now.difference(_lastSavedAt!) >= persistInterval;
    if (due) unawaited(_persist());
    _notify();
  }

  String _autoSession(DateTime at) {
    final last = _latestSample?.at;
    if (_autoSessionId == null ||
        last == null ||
        at.difference(last).abs() > sessionGap) {
      _autoSessionId = 'auto-${at.toUtc().millisecondsSinceEpoch}';
    }
    return _autoSessionId!;
  }

  /// يضبط أكواد الأعطال النشطة للمركبة المحمّلة. القائمة الفارغة تعني أن
  /// آخر قراءة ناجحة لم تجد أكواداً. لا تُستدعى عند فشل القراءة أو قطع الاتصال.
  void setActiveFaultContext(List<String> codes) {
    final collector = _collector;
    if (collector == null) {
      _pendingFaultCodes = List<String>.of(codes);
      return;
    }
    if (collector.setActiveFaultContext(codes, at: _clock())) {
      _dirty = true;
      unawaited(_persist());
      _notify();
    }
  }

  // ------------------------------------------------------------- submission

  /// يرسل نافذة الجمع الحالية. يعيد true عند النجاح فقط.
  Future<bool> submitNow() async {
    if (_submitting) return false;
    final collector = _collector;
    if (collector == null) {
      _submitError = 'لم تُحمَّل بيانات جمع خط الأساس لهذه المركبة بعد.';
      _notify();
      return false;
    }
    final submit = _submit;
    if (submit == null) {
      _submitError = notConfiguredSubmitMessage;
      _notify();
      return false;
    }
    if (collector.acceptedSampleCount == 0) {
      _submitError =
          'لا توجد قراءات سليمة مقبولة في نافذة الجمع الحالية لإرسالها.';
      _notify();
      return false;
    }

    _submitting = true;
    _submitError = null;
    _notify();

    OdometerReading? odometer;
    try {
      odometer = _odometer?.call();
    } catch (_) {
      odometer = null;
    }
    final batch = collector.beginSubmission(
      now: _clock(),
      odometer: odometer,
      appVersion: appVersion,
    );
    await _saveCollector(collector);

    var ok = false;
    try {
      await submit(batch);
      collector.markSubmitted(_clock());
      ok = true;
    } catch (error) {
      collector.abortSubmission();
      if (identical(collector, _collector)) {
        _submitError =
            'تعذّر إرسال بيانات الجمع إلى الخادم: ${_describe(error)}';
      }
    }
    await _saveCollector(collector);
    if (identical(collector, _collector)) {
      _submitting = false;
      if (ok) _lastSubmitSucceededAt = _clock();
      _notify();
    } else {
      _submitting = false;
    }
    return ok;
  }

  void clearSubmitError() {
    if (_submitError == null) return;
    _submitError = null;
    _notify();
  }

  void clearLoadWarning() {
    if (_loadWarning == null) return;
    _loadWarning = null;
    _notify();
  }

  // ----------------------------------------------------------------- remote

  /// يجلب نتيجة خط الأساس من الخادم. لا يعرض أي نتيجة بديلة عند الفشل.
  Future<void> refreshRemote() async {
    final fetch = _fetchRemote;
    if (fetch == null) {
      _remoteState = BaselineRemoteState.notConfigured;
      _remoteError = notConfiguredRemoteMessage;
      _notify();
      return;
    }
    final vehicleId = _vehicleId;
    if (vehicleId == null || _remoteState == BaselineRemoteState.loading) {
      return;
    }
    final generation = _generation;
    _remoteState = BaselineRemoteState.loading;
    _remoteError = null;
    _notify();

    BaselineComparison? result;
    Object? failure;
    try {
      result = await fetch(vehicleId);
    } catch (error) {
      failure = error;
    }
    if (generation != _generation || _disposed) return;

    if (failure != null) {
      _remoteState = BaselineRemoteState.unavailable;
      _remoteError = _describe(failure);
    } else if (result == null) {
      _remoteState = BaselineRemoteState.unavailable;
      _remoteError = nullRemoteMessage;
    } else if (result.vehicleId != null &&
        !_sameVehicle(result.vehicleId!, vehicleId)) {
      _remoteState = BaselineRemoteState.unavailable;
      _remoteError = 'أرجع الخادم نتيجة لمركبة أخرى (${result.vehicleId}) '
          '— لم تُعرض.';
    } else {
      final fetchedAt = _clock();
      _remote = result;
      _remoteFetchedAt = fetchedAt;
      _remoteFromCache = false;
      _remoteState = BaselineRemoteState.available;
      try {
        await _store.saveRemote(vehicleId, result, fetchedAt);
      } catch (_) {
        // فشل التخزين المؤقت لا يغيّر النتيجة المعروضة.
      }
      if (generation != _generation || _disposed) return;
    }
    _notify();
  }

  static bool _sameVehicle(String a, String b) =>
      a == b || a.endsWith(':$b') || b.endsWith(':$a');

  // ------------------------------------------------------------------ reset

  /// يتجاهل نافذة الجمع الحالية ويبدأ نافذة جديدة (يجب أن تؤكده الواجهة).
  /// لا يمس آخر دفعة مُرسلة ولا ما يحفظه الخادم.
  Future<void> resetCurrentWindow() async {
    final collector = _collector;
    if (collector == null) return;
    collector.resetCurrentWindow(_clock());
    _dirty = true;
    await _persist();
    _notify();
  }

  // ------------------------------------------------------------ persistence

  Future<void> flush() async {
    if (_dirty) await _persist();
  }

  Future<void> _persist() async {
    final collector = _collector;
    if (collector == null) return;
    _samplesSinceSave = 0;
    _lastSavedAt = _clock();
    _dirty = false;
    await _saveCollector(collector);
  }

  Future<void> _saveCollector(BaselineCollector collector) async {
    try {
      await _store.saveCollector(collector);
    } catch (error) {
      if (identical(collector, _collector)) {
        _dirty = true;
        _loadWarning =
            'تعذّر حفظ بيانات جمع خط الأساس محلياً: ${_describe(error)}';
      }
    }
  }

  static String _describe(Object error) {
    final text = error.toString().trim();
    const prefix = 'Exception: ';
    return text.startsWith(prefix) ? text.substring(prefix.length) : text;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_dirty) unawaited(_persist());
    _disposed = true;
    super.dispose();
  }
}
