/// جامع بيانات خط الأساس على الجهاز (المواصفة §12.4، الخطوات 1–3).
///
/// يصنّف كل لقطة حية بظرف تشغيلها عبر [OperatingConditionClassifier]،
/// ويستبعد القيم غير المعقولة فيزيائياً، ويعزل القراءات المأخوذة أثناء
/// وجود أكواد أعطال عن المرجع السليم، ثم يجمّع الباقي إحصائياً (Welford)
/// لكل حساس × ظرف × نطاق حرارة خارجية.
///
/// لا يُنشئ هذا الجامع خط أساس نهائياً ولا يُعيد ضبط المرجع تلقائياً:
/// - [snapshot] / [beginSubmission] تُنتج دفعة للإرسال إلى الخادم.
/// - [markSubmitted] يبدأ نافذة جمع جديدة صراحةً؛ النوافذ السابقة يحفظها
///   الخادم ولا تُدمج محلياً في المرجع الجديد (منع "تطبيع" التدهور التدريجي).
library;

import '../models/baseline.dart';
import '../models/live_sample.dart';
import '../models/odometer.dart';
import '../models/vehicle_health.dart';
import 'operating_condition.dart';

/// الحساسات المتتبَّعة افتراضياً. القيمة null تعني "كل الظروف المؤهلة"،
/// ومجموعة الظروف تحصر الحساس فيها (دورات المحرك في الخمول فقط).
const Map<String, Set<OperatingCondition>?> kDefaultBaselineTrackedKeys =
    <String, Set<OperatingCondition>?>{
  HealthSensorKeys.rpm: <OperatingCondition>{OperatingCondition.idle},
  HealthSensorKeys.coolant: null,
  HealthSensorKeys.intakeAir: null,
  HealthSensorKeys.battery: null,
  HealthSensorKeys.controlVoltage: null,
  HealthSensorKeys.stft: null,
  HealthSensorKeys.ltft: null,
  HealthSensorKeys.maf: null,
  HealthSensorKeys.map: null,
  HealthSensorKeys.engineLoad: null,
  HealthSensorKeys.fuelRate: null,
  HealthSensorKeys.throttle: null,
};

/// حدود المعقولية الفيزيائية (شاملة للطرفين). ليست حدوداً "طبيعية":
/// ما خارجها قراءة تالفة أو خطأ نقل، لا عطل.
class PlausibleRange {
  const PlausibleRange(this.min, this.max);
  final double min;
  final double max;

  bool contains(num value) {
    final x = value.toDouble();
    if (x.isNaN || x.isInfinite) return false;
    return x >= min && x <= max;
  }
}

const Map<String, PlausibleRange> kBaselinePlausibleRanges =
    <String, PlausibleRange>{
  HealthSensorKeys.coolant: PlausibleRange(-40, 215),
  HealthSensorKeys.intakeAir: PlausibleRange(-40, 120),
  HealthSensorKeys.ambientAir: PlausibleRange(-40, 120),
  HealthSensorKeys.battery: PlausibleRange(5, 20),
  HealthSensorKeys.controlVoltage: PlausibleRange(5, 20),
  HealthSensorKeys.rpm: PlausibleRange(0, 10000),
  HealthSensorKeys.speed: PlausibleRange(0, 300),
  HealthSensorKeys.stft: PlausibleRange(-100, 100),
  HealthSensorKeys.ltft: PlausibleRange(-100, 100),
  HealthSensorKeys.engineLoad: PlausibleRange(0, 100),
  HealthSensorKeys.throttle: PlausibleRange(0, 100),
  HealthSensorKeys.maf: PlausibleRange(0, 700),
  HealthSensorKeys.map: PlausibleRange(10, 255),
  HealthSensorKeys.fuelRate: PlausibleRange(0, 100),
  HealthSensorKeys.timingAdvance: PlausibleRange(-64, 64),
};

class BaselineCollectorConfig {
  const BaselineCollectorConfig({
    this.trackedKeys = kDefaultBaselineTrackedKeys,
    this.targetSamples = 300,
    this.targetDays = 3,
    this.minReferenceSamples = 60,
    this.sufficientThreshold = 0.8,
    this.minKeysForSufficient = 3,
    this.classifier = const OperatingConditionClassifier(),
  });

  final Map<String, Set<OperatingCondition>?> trackedKeys;

  /// عدد العينات المستهدف لكل حساس × ظرف.
  final int targetSamples;

  /// عدد الأيام المميزة المستهدف لكل حساس × ظرف.
  final int targetDays;

  /// أدنى عدد عينات مرجعية لإظهار مقارنة محلية أولية.
  final int minReferenceSamples;

  /// الاكتمال الإجمالي اللازم لاعتبار الجمع المحلي كافياً للإرسال.
  final double sufficientThreshold;

  /// أدنى عدد حساسات ذات بيانات في النافذة لاعتبار الجمع كافياً.
  final int minKeysForSufficient;
  final OperatingConditionClassifier classifier;

  bool tracks(String key, OperatingCondition condition) {
    if (!trackedKeys.containsKey(key)) return false;
    final allowed = trackedKeys[key];
    return allowed == null || allowed.contains(condition);
  }
}

/// ما حدث لِلقطة واحدة داخل الجامع (مفيد للاختبارات والتشخيص).
class BaselineSampleOutcome {
  const BaselineSampleOutcome({
    required this.condition,
    required this.ambient,
    this.acceptedValues = 0,
    this.faultContextValues = 0,
    this.invalidValues = 0,
    this.ineligibleCondition = false,
    this.duplicate = false,
  });

  final OperatingCondition condition;
  final AmbientBand ambient;
  final int acceptedValues;
  final int faultContextValues;
  final int invalidValues;
  final bool ineligibleCondition;
  final bool duplicate;
}

/// نافذة جمع واحدة (من بدء الجمع حتى الإرسال أو إعادة الضبط).
class _Window {
  _Window(this.startedAt);

  final DateTime startedAt;
  final Map<String, SensorConditionStats> aggregates =
      <String, SensorConditionStats>{};
  final Map<String, SensorConditionStats> faultAggregates =
      <String, SensorConditionStats>{};
  final Set<String> faultCodesSeen = <String>{};
  int excludedInvalid = 0;
  int excludedDuringFault = 0;
  int excludedIneligible = 0;
  int accepted = 0;

  DateTime? get collectedFrom {
    DateTime? result;
    for (final item in aggregates.values) {
      final at = item.firstAt;
      if (at != null && (result == null || at.isBefore(result))) result = at;
    }
    return result;
  }

  DateTime? get collectedTo {
    DateTime? result;
    for (final item in aggregates.values) {
      final at = item.lastAt;
      if (at != null && (result == null || at.isAfter(result))) result = at;
    }
    return result;
  }

  /// يدمج نافذة أحدث في هذه النافذة (تُستخدم عند فشل الإرسال).
  void absorb(_Window newer) {
    _mergeMap(aggregates, newer.aggregates);
    _mergeMap(faultAggregates, newer.faultAggregates);
    faultCodesSeen.addAll(newer.faultCodesSeen);
    excludedInvalid += newer.excludedInvalid;
    excludedDuringFault += newer.excludedDuringFault;
    excludedIneligible += newer.excludedIneligible;
    accepted += newer.accepted;
  }

  static void _mergeMap(
    Map<String, SensorConditionStats> into,
    Map<String, SensorConditionStats> from,
  ) {
    for (final entry in from.entries) {
      final existing = into[entry.key];
      if (existing == null) {
        into[entry.key] = entry.value.copy();
      } else {
        existing.merge(entry.value);
      }
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'startedAt': startedAt.toUtc().toIso8601String(),
        'aggregates': aggregates.values.map((item) => item.toJson()).toList(),
        'faultAggregates':
            faultAggregates.values.map((item) => item.toJson()).toList(),
        'faultCodesSeen': faultCodesSeen.toList()..sort(),
        'excludedInvalidCount': excludedInvalid,
        'excludedDuringFaultCount': excludedDuringFault,
        'excludedIneligibleConditionCount': excludedIneligible,
        'acceptedSampleCount': accepted,
      };

  /// يعيد null إن كانت بنية النافذة نفسها تالفة؛ البنود التالفة تُتخطى
  /// وتُعدّ في [dropped].
  static _Window? fromJson(Object? raw, _DropCounter dropped) {
    if (raw is! Map) return null;
    final startedAt = DateTime.tryParse('${raw['startedAt']}');
    if (startedAt == null) return null;
    final window = _Window(startedAt.toUtc());
    _readStats(raw['aggregates'], window.aggregates, dropped);
    _readStats(raw['faultAggregates'], window.faultAggregates, dropped);
    final codes = raw['faultCodesSeen'];
    if (codes is List) {
      window.faultCodesSeen.addAll(codes.whereType<String>());
    }
    window.excludedInvalid = _count(raw['excludedInvalidCount']);
    window.excludedDuringFault = _count(raw['excludedDuringFaultCount']);
    window.excludedIneligible =
        _count(raw['excludedIneligibleConditionCount']);
    window.accepted = _count(raw['acceptedSampleCount']);
    return window;
  }
}

class _DropCounter {
  int value = 0;
}

void _readStats(
  Object? raw,
  Map<String, SensorConditionStats> into,
  _DropCounter dropped,
) {
  if (raw is! List) return;
  for (final item in raw) {
    final parsed = SensorConditionStats.fromJson(item);
    if (parsed == null) {
      dropped.value += 1;
      continue;
    }
    final existing = into[parsed.groupKey];
    if (existing == null) {
      into[parsed.groupKey] = parsed;
    } else {
      existing.merge(parsed);
    }
  }
}

int _count(Object? raw) => raw is int && raw >= 0 ? raw : 0;

/// نتيجة استعادة حالة الجامع من JSON.
class BaselineCollectorRestore {
  const BaselineCollectorRestore(this.collector, this.droppedEntries);
  final BaselineCollector collector;

  /// عدد البنود التالفة التي تُخطّيت (لا تُحذف من التخزين بصمت).
  final int droppedEntries;
}

class BaselineCollector {
  BaselineCollector({
    required this.vehicleId,
    this.config = const BaselineCollectorConfig(),
    DateTime? windowStartedAt,
  }) : _current = _Window((windowStartedAt ?? DateTime.now()).toUtc());

  final String vehicleId;
  final BaselineCollectorConfig config;

  _Window _current;

  /// نافذة مختومة قيد الإرسال (null إن لم يكن هناك إرسال جارٍ).
  _Window? _pending;

  List<SensorConditionStats> _lastSubmittedReference =
      <SensorConditionStats>[];
  DateTime? _lastSubmittedAt;
  String? _lastSubmittedCollectionId;

  List<String> _activeFaultCodes = <String>[];
  DateTime? _faultContextSince;
  DateTime? _lastSampleAt;

  // ---------------------------------------------------------------- getters

  DateTime get windowStartedAt => _current.startedAt;
  String get collectionId => collectionIdFor(_current.startedAt);
  String collectionIdFor(DateTime startedAt) =>
      '$vehicleId@${startedAt.toUtc().toIso8601String()}';

  List<SensorConditionStats> get aggregates =>
      List<SensorConditionStats>.unmodifiable(_sorted(_current.aggregates));
  List<SensorConditionStats> get faultContextAggregates =>
      List<SensorConditionStats>.unmodifiable(
          _sorted(_current.faultAggregates));
  List<SensorConditionStats> get lastSubmittedReference =>
      List<SensorConditionStats>.unmodifiable(_lastSubmittedReference);
  DateTime? get lastSubmittedAt => _lastSubmittedAt;
  String? get lastSubmittedCollectionId => _lastSubmittedCollectionId;

  int get excludedInvalidCount => _current.excludedInvalid;
  int get excludedDuringFaultCount => _current.excludedDuringFault;
  int get excludedIneligibleConditionCount => _current.excludedIneligible;
  int get acceptedSampleCount => _current.accepted;
  DateTime? get collectedFrom => _current.collectedFrom;
  DateTime? get collectedTo => _current.collectedTo;

  List<String> get activeFaultCodes =>
      List<String>.unmodifiable(_activeFaultCodes);
  bool get faultContextActive => _activeFaultCodes.isNotEmpty;
  DateTime? get faultContextSince => _faultContextSince;
  List<String> get faultCodesSeenInWindow =>
      List<String>.unmodifiable(_current.faultCodesSeen.toList()..sort());

  bool get hasPendingSubmission => _pending != null;

  // ------------------------------------------------------------- collection

  /// يصنّف اللقطة على نسخة منقّاة من القيم غير المعقولة (حتى لا تُفسد
  /// قراءة تالفة تصنيف الظرف).
  OperatingConditionResult classify(LiveSample sample, {LiveSample? previous}) {
    return config.classifier.classify(
      _sanitize(sample),
      previous: previous == null ? null : _sanitize(previous),
    );
  }

  BaselineSampleOutcome addSample(
    LiveSample sample, {
    LiveSample? previous,
    String? sessionId,
  }) {
    final result = classify(sample, previous: previous);
    final condition = result.condition;
    final ambient = result.ambient;
    if (_lastSampleAt != null && sample.at.isAtSameMomentAs(_lastSampleAt!)) {
      return BaselineSampleOutcome(
        condition: condition,
        ambient: ambient,
        duplicate: true,
      );
    }
    _lastSampleAt = sample.at;

    // 1) المعقولية الفيزيائية: كل قيمة ذات حدود معروفة خارجها تُستبعد وتُعدّ.
    var invalid = 0;
    final valid = <String, double>{};
    for (final entry in sample.values.entries) {
      final range = kBaselinePlausibleRanges[entry.key];
      if (range == null) continue; // مفاتيح غير معروفة تُتجاهل.
      if (!range.contains(entry.value)) {
        invalid += 1;
        continue;
      }
      valid[entry.key] = entry.value.toDouble();
    }
    _current.excludedInvalid += invalid;

    // 2) الظروف غير المستقرة لا تصلح مرجعاً.
    if (!condition.baselineEligible) {
      _current.excludedIneligible += 1;
      return BaselineSampleOutcome(
        condition: condition,
        ambient: ambient,
        invalidValues: invalid,
        ineligibleCondition: true,
      );
    }

    final usable = <String, double>{
      for (final entry in valid.entries)
        if (config.tracks(entry.key, condition)) entry.key: entry.value,
    };
    if (usable.isEmpty) {
      return BaselineSampleOutcome(
        condition: condition,
        ambient: ambient,
        invalidValues: invalid,
      );
    }

    // 3) أثناء وجود أكواد أعطال: تُعزل القراءات ولا تدخل المرجع السليم.
    final faultActive = _activeFaultCodes.isNotEmpty;
    final target = faultActive ? _current.faultAggregates : _current.aggregates;
    for (final entry in usable.entries) {
      final key = SensorConditionStats.groupKeyOf(entry.key, condition, ambient);
      final stats = target.putIfAbsent(
        key,
        () => SensorConditionStats(
          sensorKey: entry.key,
          condition: condition,
          ambient: ambient,
        ),
      );
      stats.add(entry.value, sample.at, sessionId);
    }
    if (faultActive) {
      _current.excludedDuringFault += 1;
      _current.faultCodesSeen.addAll(_activeFaultCodes);
    } else {
      _current.accepted += 1;
    }
    return BaselineSampleOutcome(
      condition: condition,
      ambient: ambient,
      acceptedValues: faultActive ? 0 : usable.length,
      faultContextValues: faultActive ? usable.length : 0,
      invalidValues: invalid,
    );
  }

  /// يضبط سياق الأعطال النشطة. ما دامت القائمة غير فارغة لا تُدمج القراءات
  /// في المرجع السليم. يعيد true إن تغيّرت القائمة.
  bool setActiveFaultContext(List<String> codes, {DateTime? at}) {
    final normalized = normalizeFaultCodes(codes);
    if (_listEquals(normalized, _activeFaultCodes)) return false;
    final wasActive = _activeFaultCodes.isNotEmpty;
    _activeFaultCodes = normalized;
    if (normalized.isEmpty) {
      _faultContextSince = null;
    } else if (!wasActive) {
      _faultContextSince = (at ?? DateTime.now()).toUtc();
    }
    return true;
  }

  static List<String> normalizeFaultCodes(List<String> codes) {
    final set = <String>{
      for (final code in codes)
        if (code.trim().isNotEmpty) code.trim().toUpperCase(),
    };
    return set.toList()..sort();
  }

  // ------------------------------------------------------------ completeness

  double progressOf(SensorConditionStats stats) {
    final samples = config.targetSamples <= 0
        ? 1.0
        : (stats.count / config.targetSamples).clamp(0.0, 1.0);
    final days = config.targetDays <= 0
        ? 1.0
        : (stats.distinctDays / config.targetDays).clamp(0.0, 1.0);
    return samples * days;
  }

  BaselineCompleteness completeness() {
    final entries = <BaselineCompletenessEntry>[];
    final perKey = <String, double>{};
    final keysInWindow = <String>{};
    for (final stats in _sorted(_current.aggregates)) {
      if (stats.count == 0) continue;
      final progress = progressOf(stats);
      entries.add(BaselineCompletenessEntry(
        sensorKey: stats.sensorKey,
        condition: stats.condition,
        ambient: stats.ambient,
        count: stats.count,
        distinctDays: stats.distinctDays,
        progress: progress,
      ));
      keysInWindow.add(stats.sensorKey);
      final best = perKey[stats.sensorKey];
      if (best == null || progress > best) perKey[stats.sensorKey] = progress;
    }
    // الحساسات التي ظهرت سابقاً (في آخر دفعة مُرسلة) تُحسب بصفر إن غابت
    // عن النافذة الحالية، فلا يبدو الاكتمال أعلى من حقيقته.
    for (final stats in _lastSubmittedReference) {
      if (!config.trackedKeys.containsKey(stats.sensorKey)) continue;
      perKey.putIfAbsent(stats.sensorKey, () => 0);
    }
    final overall = perKey.isEmpty
        ? 0.0
        : perKey.values.reduce((a, b) => a + b) / perKey.length;

    BaselineLocalStatus status;
    if (_current.accepted == 0) {
      status = BaselineLocalStatus.notStarted;
    } else if (overall >= config.sufficientThreshold &&
        keysInWindow.length >= config.minKeysForSufficient) {
      status = BaselineLocalStatus.sufficientForSubmission;
    } else if (entries.any((e) => e.count >= config.minReferenceSamples)) {
      status = BaselineLocalStatus.provisional;
    } else {
      status = BaselineLocalStatus.collecting;
    }
    return BaselineCompleteness(
      overall: overall,
      perKey: perKey,
      entries: entries,
      localStatus: status,
      targetSamples: config.targetSamples,
      targetDays: config.targetDays,
    );
  }

  BaselineLocalStatus get localStatus => completeness().localStatus;

  // -------------------------------------------------------------- submission

  /// دفعة من النافذة الحالية دون تغيير الحالة.
  BaselineCollectionBatch snapshot({
    DateTime? now,
    OdometerReading? odometer,
    String? appVersion,
  }) {
    return _batchOf(
      _current,
      now: now,
      odometer: odometer,
      appVersion: appVersion,
    );
  }

  /// يختم النافذة الحالية للإرسال ويبدأ نافذة جديدة فوراً حتى لا تضيع
  /// القراءات الواردة أثناء الإرسال. يجب أن يتبعها [markSubmitted] أو
  /// [abortSubmission].
  BaselineCollectionBatch beginSubmission({
    required DateTime now,
    OdometerReading? odometer,
    String? appVersion,
  }) {
    if (_pending != null) {
      // إرسال سابق لم يُحسم: يُعاد دمجه أولاً حتى لا تُفقد بياناته.
      abortSubmission();
    }
    final batch = _batchOf(
      _current,
      now: now,
      odometer: odometer,
      appVersion: appVersion,
    );
    _pending = _current;
    _current = _Window(now.toUtc());
    return batch;
  }

  /// يعتمد الإرسال: النافذة المُرسلة تصبح [lastSubmittedReference] وتبدأ
  /// نافذة جديدة. لا يُعاد ضبط المرجع تلقائياً في أي مكان آخر.
  void markSubmitted(DateTime at) {
    final submitted = _pending ?? _current;
    _lastSubmittedReference = <SensorConditionStats>[
      for (final stats in _sorted(submitted.aggregates)) stats.copy(),
    ];
    _lastSubmittedAt = at.toUtc();
    _lastSubmittedCollectionId = collectionIdFor(submitted.startedAt);
    if (_pending != null) {
      _pending = null;
    } else {
      _current = _Window(at.toUtc());
    }
  }

  /// فشل الإرسال: تُعاد بيانات النافذة المختومة وتُدمج مع ما جُمع بعدها
  /// (يبقى معرّف النافذة كما هو لتمكين الخادم من إزالة التكرار).
  void abortSubmission() {
    final pending = _pending;
    if (pending == null) return;
    pending.absorb(_current);
    _current = pending;
    _pending = null;
  }

  /// يتجاهل النافذة الحالية ويبدأ نافذة جديدة. لا يمس المرجع المُرسل.
  void resetCurrentWindow(DateTime at) {
    _current = _Window(at.toUtc());
  }

  BaselineCollectionBatch _batchOf(
    _Window window, {
    DateTime? now,
    OdometerReading? odometer,
    String? appVersion,
  }) {
    final completeness = identical(window, _current) ? this.completeness() : null;
    return BaselineCollectionBatch(
      collectionId: collectionIdFor(window.startedAt),
      vehicleId: vehicleId,
      windowStartedAt: window.startedAt,
      generatedAt: (now ?? DateTime.now()).toUtc(),
      collectedFrom: window.collectedFrom,
      collectedTo: window.collectedTo,
      aggregates: <SensorConditionStats>[
        for (final stats in _sorted(window.aggregates)) stats.copy(),
      ],
      faultContextAggregates: <SensorConditionStats>[
        for (final stats in _sorted(window.faultAggregates)) stats.copy(),
      ],
      excludedInvalidCount: window.excludedInvalid,
      excludedDuringFaultCount: window.excludedDuringFault,
      excludedIneligibleConditionCount: window.excludedIneligible,
      acceptedSampleCount: window.accepted,
      activeFaultCodes: List<String>.of(_activeFaultCodes),
      faultCodesSeenInWindow: window.faultCodesSeen.toList()..sort(),
      localCompleteness: completeness?.overall ?? 0,
      localStatus:
          completeness?.localStatus ?? BaselineLocalStatus.notStarted,
      targetSamples: config.targetSamples,
      targetDays: config.targetDays,
      minReferenceSamples: config.minReferenceSamples,
      odometer: odometer,
      appVersion: appVersion,
    );
  }

  // ------------------------------------------------- preliminary comparison

  /// مقارنة محلية أولية — ليست حكم خط الأساس.
  ///
  /// تُعرض فقط للحساسات التي لها ≥ [BaselineCollectorConfig.minReferenceSamples]
  /// عينة مرجعية تحت **نفس** ظرف التشغيل ونفس نطاق الحرارة الخارجية
  /// (النطاق "غير معروف" يُطابق "غير معروف" فقط). المرجع هو آخر دفعة
  /// مُرسلة إن وُجد فيها البند، وإلا نافذة الجمع الحالية. القراءات المأخوذة
  /// أثناء الأعطال لا تُستخدم مرجعاً أبداً.
  List<PreliminaryComparisonItem> preliminaryComparison(
    LiveSample current, {
    LiveSample? previous,
  }) {
    final result = classify(current, previous: previous);
    if (!result.condition.baselineEligible) {
      return const <PreliminaryComparisonItem>[];
    }
    final submitted = <String, SensorConditionStats>{
      for (final stats in _lastSubmittedReference) stats.groupKey: stats,
    };
    final items = <PreliminaryComparisonItem>[];
    for (final key in config.trackedKeys.keys) {
      if (!config.tracks(key, result.condition)) continue;
      final value = current[key];
      final range = kBaselinePlausibleRanges[key];
      if (value == null || range == null || !range.contains(value)) continue;
      final group =
          SensorConditionStats.groupKeyOf(key, result.condition, result.ambient);
      SensorConditionStats? reference;
      PreliminaryReferenceSource? source;
      final fromSubmitted = submitted[group];
      if (fromSubmitted != null &&
          fromSubmitted.count >= config.minReferenceSamples) {
        reference = fromSubmitted;
        source = PreliminaryReferenceSource.lastSubmitted;
      } else {
        final fromWindow = _current.aggregates[group];
        if (fromWindow != null &&
            fromWindow.count >= config.minReferenceSamples) {
          reference = fromWindow;
          source = PreliminaryReferenceSource.currentWindow;
        }
      }
      if (reference == null || source == null) continue;
      final currentValue = value.toDouble();
      final mean = reference.mean;
      items.add(PreliminaryComparisonItem(
        sensorKey: key,
        condition: result.condition,
        ambient: result.ambient,
        referenceMean: mean,
        referenceStdDev: reference.stdDev,
        currentValue: currentValue,
        deviationPct:
            mean.abs() < 1e-9 ? null : (currentValue - mean) / mean.abs() * 100,
        sampleCount: reference.count,
        distinctDays: reference.distinctDays,
        source: source,
      ));
    }
    return items;
  }

  // ------------------------------------------------------------ persistence

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': kBaselineSchemaVersion,
        'vehicleId': vehicleId,
        'current': _current.toJson(),
        if (_pending != null) 'pending': _pending!.toJson(),
        'lastSubmittedReference':
            _lastSubmittedReference.map((item) => item.toJson()).toList(),
        'lastSubmittedAt': _lastSubmittedAt?.toUtc().toIso8601String(),
        'lastSubmittedCollectionId': _lastSubmittedCollectionId,
        'activeFaultCodes': _activeFaultCodes,
        'faultContextSince': _faultContextSince?.toUtc().toIso8601String(),
      };

  /// يعيد null إن كانت البنية الأساسية تالفة أو لمركبة أخرى أو بإصدار مخطط
  /// أحدث من المعروف. نافذة "قيد الإرسال" المحفوظة تُدمج في الحالية لأن
  /// نتيجة إرسالها غير معروفة (الخادم يزيل التكرار بمعرّف النافذة).
  static BaselineCollectorRestore? fromJson(
    Object? raw, {
    required String vehicleId,
    BaselineCollectorConfig config = const BaselineCollectorConfig(),
  }) {
    if (raw is! Map) return null;
    final version = raw['schemaVersion'];
    if (version is! int || version > kBaselineSchemaVersion) return null;
    if (raw['vehicleId'] != vehicleId) return null;
    final dropped = _DropCounter();
    final current = _Window.fromJson(raw['current'], dropped);
    if (current == null) return null;
    final collector = BaselineCollector(
      vehicleId: vehicleId,
      config: config,
      windowStartedAt: current.startedAt,
    );
    collector._current = current;
    if (raw['pending'] != null) {
      final pending = _Window.fromJson(raw['pending'], dropped);
      if (pending == null) {
        dropped.value += 1;
      } else {
        collector._pending = pending;
        collector.abortSubmission();
      }
    }
    final reference = <String, SensorConditionStats>{};
    _readStats(raw['lastSubmittedReference'], reference, dropped);
    collector._lastSubmittedReference = collector._sorted(reference);
    collector._lastSubmittedAt =
        DateTime.tryParse('${raw['lastSubmittedAt']}')?.toUtc();
    final lastId = raw['lastSubmittedCollectionId'];
    collector._lastSubmittedCollectionId = lastId is String ? lastId : null;
    final codes = raw['activeFaultCodes'];
    if (codes is List) {
      collector._activeFaultCodes =
          normalizeFaultCodes(codes.whereType<String>().toList());
    }
    collector._faultContextSince =
        DateTime.tryParse('${raw['faultContextSince']}')?.toUtc();
    return BaselineCollectorRestore(collector, dropped.value);
  }

  // ---------------------------------------------------------------- helpers

  List<SensorConditionStats> _sorted(Map<String, SensorConditionStats> map) {
    final order = config.trackedKeys.keys.toList();
    int rank(String key) {
      final index = order.indexOf(key);
      return index < 0 ? order.length : index;
    }

    final list = map.values.toList()
      ..sort((a, b) {
        final byKey = rank(a.sensorKey).compareTo(rank(b.sensorKey));
        if (byKey != 0) return byKey;
        final byName = a.sensorKey.compareTo(b.sensorKey);
        if (byName != 0) return byName;
        final byCondition = a.condition.index.compareTo(b.condition.index);
        if (byCondition != 0) return byCondition;
        return a.ambient.index.compareTo(b.ambient.index);
      });
    return list;
  }

  static LiveSample _sanitize(LiveSample sample) {
    var clean = true;
    for (final entry in sample.values.entries) {
      final range = kBaselinePlausibleRanges[entry.key];
      if (range != null && !range.contains(entry.value)) {
        clean = false;
        break;
      }
    }
    if (clean) return sample;
    return LiveSample(
      at: sample.at,
      values: <String, num>{
        for (final entry in sample.values.entries)
          if (kBaselinePlausibleRanges[entry.key]?.contains(entry.value) ??
              true)
            entry.key: entry.value,
      },
    );
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
