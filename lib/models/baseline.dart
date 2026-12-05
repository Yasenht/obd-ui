/// نماذج خط الأساس الصحي للمركبة (المواصفة §12).
///
/// تقسيم المسؤوليات:
/// - **الخادم** يُنشئ خط الأساس النهائي ويُصدر نسخه ويحفظها ويحلّل الانحرافات
///   ([BaselineComparison] و[BaselineDeviation] نماذج لاستجابته فقط).
/// - **التطبيق** يجمع القراءات ويصنّف ظروف التشغيل ويتحقق منها ويجمّعها
///   ([SensorConditionStats] و[BaselineCollectionBatch]) ثم يرسلها ويعرض
///   نتائج الخادم.
///
/// [BaselineLocalStatus] و[PreliminaryComparisonItem] محليان بالكامل:
/// يصفان جاهزية الجمع على هذا الجهاز ومقارنة أولية، ولا يُعرضان أبداً
/// كحكم خط الأساس.
library;

import 'dart:collection';
import 'dart:math' as math;

import '../services/operating_condition.dart';
import 'odometer.dart';
import 'vehicle_health.dart';

/// رقم إصدار مخطط JSON المُرسل إلى الخادم والمحفوظ محلياً.
const int kBaselineSchemaVersion = 1;

// ============================================================
// إحصاءات حساس واحد تحت ظرف تشغيل واحد (Welford)
// ============================================================

/// إحصاءات تراكمية لحساس واحد ضمن ظرف تشغيل ونطاق حرارة خارجية محددين.
///
/// تُحدَّث بخوارزمية Welford (ثابتة عددياً، دون حفظ القراءات الخام).
class SensorConditionStats {
  SensorConditionStats({
    required this.sensorKey,
    required this.condition,
    this.ambient = AmbientBand.unknown,
    this.count = 0,
    this.mean = 0,
    this.m2 = 0,
    this.min,
    this.max,
    this.firstAt,
    this.lastAt,
    Iterable<String> sessionIds = const <String>[],
    Iterable<String> dayKeys = const <String>[],
  })  : sessionIds = LinkedHashSet<String>.of(sessionIds),
        dayKeys = LinkedHashSet<String>.of(dayKeys) {
    _trim(this.sessionIds, maxSessionIds);
    _trim(this.dayKeys, maxDayKeys);
  }

  /// أقصى عدد معرّفات جلسات محفوظة (الأحدث).
  static const int maxSessionIds = 50;

  /// أقصى عدد أيام مميزة محفوظة (الأحدث).
  static const int maxDayKeys = 60;

  final String sensorKey;
  final OperatingCondition condition;
  final AmbientBand ambient;

  int count;
  double mean;

  /// مجموع مربعات الفروق عن المتوسط (M2 في Welford).
  double m2;
  double? min;
  double? max;
  DateTime? firstAt;
  DateTime? lastAt;

  /// معرّفات الجلسات التي ساهمت (حتى [maxSessionIds]، الأحدث أخيراً).
  final Set<String> sessionIds;

  /// الأيام المميزة بصيغة `yyyy-MM-dd` (بالتوقيت المحلي، حتى [maxDayKeys]).
  final Set<String> dayKeys;

  /// مفتاح فريد للتجميع: الحساس × الظرف × نطاق الحرارة الخارجية.
  String get groupKey => groupKeyOf(sensorKey, condition, ambient);

  static String groupKeyOf(
    String sensorKey,
    OperatingCondition condition,
    AmbientBand ambient,
  ) =>
      '$sensorKey|${condition.name}|${ambient.name}';

  int get distinctDays => dayKeys.length;
  int get distinctSessions => sessionIds.length;

  /// التباين العيّني (n−1)؛ null عند أقل من قراءتين.
  double? get variance => count < 2 ? null : m2 / (count - 1);

  /// التباين السكاني (n)؛ null عند عدم وجود قراءات.
  double? get populationVariance => count < 1 ? null : m2 / count;

  /// الانحراف المعياري العيّني؛ null عند أقل من قراءتين.
  double? get stdDev {
    final v = variance;
    if (v == null) return null;
    return v <= 0 ? 0 : math.sqrt(v);
  }

  /// يضيف قراءة واحدة (تحديث Welford).
  void add(num value, DateTime at, [String? sessionId]) {
    final x = value.toDouble();
    if (x.isNaN || x.isInfinite) return;
    count += 1;
    final delta = x - mean;
    mean += delta / count;
    m2 += delta * (x - mean);
    if (min == null || x < min!) min = x;
    if (max == null || x > max!) max = x;
    final utc = at.toUtc();
    if (firstAt == null || utc.isBefore(firstAt!)) firstAt = utc;
    if (lastAt == null || utc.isAfter(lastAt!)) lastAt = utc;
    if (sessionId != null && sessionId.isNotEmpty) {
      _touch(sessionIds, sessionId, maxSessionIds);
    }
    _touch(dayKeys, dayKeyOf(at), maxDayKeys);
  }

  /// يدمج إحصاءات أخرى لنفس المجموعة (خوارزمية Chan المتوازية).
  void merge(SensorConditionStats other) {
    if (other.count == 0) return;
    if (count == 0) {
      count = other.count;
      mean = other.mean;
      m2 = other.m2;
    } else {
      final n = count + other.count;
      final delta = other.mean - mean;
      mean = mean + delta * other.count / n;
      m2 = m2 + other.m2 + delta * delta * count * other.count / n;
      count = n;
    }
    if (other.min != null && (min == null || other.min! < min!)) {
      min = other.min;
    }
    if (other.max != null && (max == null || other.max! > max!)) {
      max = other.max;
    }
    if (other.firstAt != null &&
        (firstAt == null || other.firstAt!.isBefore(firstAt!))) {
      firstAt = other.firstAt;
    }
    if (other.lastAt != null &&
        (lastAt == null || other.lastAt!.isAfter(lastAt!))) {
      lastAt = other.lastAt;
    }
    for (final id in other.sessionIds) {
      _touch(sessionIds, id, maxSessionIds);
    }
    for (final day in other.dayKeys) {
      _touch(dayKeys, day, maxDayKeys);
    }
  }

  SensorConditionStats copy() => SensorConditionStats(
        sensorKey: sensorKey,
        condition: condition,
        ambient: ambient,
        count: count,
        mean: mean,
        m2: m2,
        min: min,
        max: max,
        firstAt: firstAt,
        lastAt: lastAt,
        sessionIds: sessionIds,
        dayKeys: dayKeys,
      );

  static String dayKeyOf(DateTime at) {
    final local = at.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sensorKey': sensorKey,
        'unit': HealthSensorKeys.unit(sensorKey),
        'condition': condition.name,
        'ambient': ambient.name,
        'count': count,
        'mean': count == 0 ? null : mean,
        'm2': m2,
        'variance': variance,
        'stdDev': stdDev,
        'min': min,
        'max': max,
        'firstAt': firstAt?.toUtc().toIso8601String(),
        'lastAt': lastAt?.toUtc().toIso8601String(),
        'sessionIds': sessionIds.toList(),
        'dayKeys': dayKeys.toList(),
        'sessionCount': sessionIds.length,
        'dayCount': dayKeys.length,
      };

  /// يعيد null لأي سجل ناقص أو غير متسق بدل تخمين قيمه.
  static SensorConditionStats? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['sensorKey'];
    if (key is! String || key.isEmpty) return null;
    final condition = _enumByName(OperatingCondition.values, raw['condition']);
    if (condition == null) return null;
    final ambient = raw['ambient'] == null
        ? AmbientBand.unknown
        : _enumByName(AmbientBand.values, raw['ambient']);
    if (ambient == null) return null;
    final count = raw['count'];
    if (count is! int || count < 0) return null;
    final mean = _finite(raw['mean']);
    final m2 = _finite(raw['m2']);
    if (count > 0 && (mean == null || m2 == null || m2 < 0)) return null;
    return SensorConditionStats(
      sensorKey: key,
      condition: condition,
      ambient: ambient,
      count: count,
      mean: count == 0 ? 0 : mean!,
      m2: count == 0 ? 0 : m2!,
      min: count == 0 ? null : _finite(raw['min']),
      max: count == 0 ? null : _finite(raw['max']),
      firstAt: _date(raw['firstAt']),
      lastAt: _date(raw['lastAt']),
      sessionIds: _stringList(raw['sessionIds']),
      dayKeys: _stringList(raw['dayKeys']),
    );
  }

  static void _touch(Set<String> set, String value, int cap) {
    // نقل العنصر لنهاية الترتيب ليبقى "الأحدث" محفوظاً عند القص.
    set.remove(value);
    set.add(value);
    _trim(set, cap);
  }

  static void _trim(Set<String> set, int cap) {
    while (set.length > cap) {
      set.remove(set.first);
    }
  }
}

// ============================================================
// حالة الجمع المحلي (ليست حالة خط الأساس لدى الخادم)
// ============================================================

/// جاهزية الجمع على هذا الجهاز فقط. لا تعني وجود خط أساس معتمد.
enum BaselineLocalStatus {
  notStarted,
  collecting,
  provisional,
  sufficientForSubmission,
}

extension BaselineLocalStatusX on BaselineLocalStatus {
  String get label {
    switch (this) {
      case BaselineLocalStatus.notStarted:
        return 'الجمع المحلي: لم يبدأ';
      case BaselineLocalStatus.collecting:
        return 'الجمع المحلي: جارٍ';
      case BaselineLocalStatus.provisional:
        return 'الجمع المحلي: أولي وغير كافٍ بعد';
      case BaselineLocalStatus.sufficientForSubmission:
        return 'الجمع المحلي: كافٍ للإرسال';
    }
  }

  String get description {
    switch (this) {
      case BaselineLocalStatus.notStarted:
        return 'لم تُجمع بعد قراءات صالحة في ظروف تشغيل مستقرة على هذا الجهاز.';
      case BaselineLocalStatus.collecting:
        return 'يجري جمع قراءات في ظروف مستقرة؛ العدد غير كافٍ لأي مقارنة بعد.';
      case BaselineLocalStatus.provisional:
        return 'توجد عينات كافية لمقارنة محلية أولية لبعض الحساسات، '
            'لكنها غير كافية للإرسال.';
      case BaselineLocalStatus.sufficientForSubmission:
        return 'البيانات المجموعة محلياً كافية لإرسالها إلى الخادم. '
            'الخادم وحده يقرر إنشاء خط الأساس واعتماده.';
    }
  }
}

/// تقدم الجمع لحساس واحد ضمن ظرف ونطاق حرارة محددين.
class BaselineCompletenessEntry {
  const BaselineCompletenessEntry({
    required this.sensorKey,
    required this.condition,
    required this.ambient,
    required this.count,
    required this.distinctDays,
    required this.progress,
  });

  final String sensorKey;
  final OperatingCondition condition;
  final AmbientBand ambient;
  final int count;
  final int distinctDays;

  /// min(1, count/targetSamples) × min(1, days/targetDays).
  final double progress;
}

/// ملخص اكتمال الجمع المحلي للنافذة الحالية.
class BaselineCompleteness {
  const BaselineCompleteness({
    required this.overall,
    required this.perKey,
    required this.entries,
    required this.localStatus,
    required this.targetSamples,
    required this.targetDays,
  });

  /// متوسط [perKey] على الحساسات التي ظهرت فعلاً (0 عند عدم وجودها).
  final double overall;

  /// أفضل تقدّم لكل حساس متتبَّع ظهر في النافذة الحالية أو المرجع المرسل.
  final Map<String, double> perKey;

  /// تقدّم كل حساس × ظرف × نطاق حرارة في النافذة الحالية.
  final List<BaselineCompletenessEntry> entries;
  final BaselineLocalStatus localStatus;
  final int targetSamples;
  final int targetDays;
}

// ============================================================
// دفعة الجمع المُرسلة إلى الخادم
// ============================================================

/// حمولة `POST` لبيانات جمع خط الأساس. الخادم يُنشئ خط الأساس ويُصدر نسخه.
class BaselineCollectionBatch {
  const BaselineCollectionBatch({
    required this.collectionId,
    required this.vehicleId,
    required this.windowStartedAt,
    required this.generatedAt,
    required this.collectedFrom,
    required this.collectedTo,
    required this.aggregates,
    required this.faultContextAggregates,
    required this.excludedInvalidCount,
    required this.excludedDuringFaultCount,
    required this.excludedIneligibleConditionCount,
    required this.acceptedSampleCount,
    required this.activeFaultCodes,
    required this.faultCodesSeenInWindow,
    required this.localCompleteness,
    required this.localStatus,
    required this.targetSamples,
    required this.targetDays,
    required this.minReferenceSamples,
    this.odometer,
    this.appVersion,
  });

  /// معرّف ثابت لنافذة الجمع؛ يسمح للخادم بإزالة التكرار عند إعادة الإرسال.
  final String collectionId;
  final String vehicleId;
  final DateTime windowStartedAt;
  final DateTime generatedAt;

  /// أول/آخر قراءة مقبولة في المرجع السليم (null إن لم توجد).
  final DateTime? collectedFrom;
  final DateTime? collectedTo;
  final List<SensorConditionStats> aggregates;

  /// قراءات جُمعت أثناء وجود أكواد أعطال: لا تُعتبر مرجعاً سليماً، وتُرسل
  /// منفصلة ليقيّمها الخادم.
  final List<SensorConditionStats> faultContextAggregates;

  /// عدد **القيم** المستبعدة لخروجها عن الحدود الفيزيائية المعقولة.
  final int excludedInvalidCount;

  /// عدد **اللقطات** المستبعدة من المرجع السليم لوجود أكواد أعطال نشطة.
  final int excludedDuringFaultCount;

  /// عدد **اللقطات** المستبعدة لأن ظرف التشغيل غير مستقر/غير مؤهل.
  final int excludedIneligibleConditionCount;

  /// عدد اللقطات التي أضافت قيمة واحدة على الأقل إلى المرجع السليم.
  final int acceptedSampleCount;
  final List<String> activeFaultCodes;
  final List<String> faultCodesSeenInWindow;
  final double localCompleteness;
  final BaselineLocalStatus localStatus;
  final int targetSamples;
  final int targetDays;
  final int minReferenceSamples;
  final OdometerReading? odometer;
  final String? appVersion;

  double? get odometerKm => odometer?.km;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': kBaselineSchemaVersion,
        'collectionId': collectionId,
        'vehicleId': vehicleId,
        'windowStartedAt': windowStartedAt.toUtc().toIso8601String(),
        'generatedAt': generatedAt.toUtc().toIso8601String(),
        'collectedFrom': collectedFrom?.toUtc().toIso8601String(),
        'collectedTo': collectedTo?.toUtc().toIso8601String(),
        'odometerKm': odometer?.km,
        'odometerSource': odometer?.source.name,
        'odometerRecordedAt': odometer?.recordedAt.toUtc().toIso8601String(),
        if (appVersion != null) 'appVersion': appVersion,
        'aggregates': aggregates.map((item) => item.toJson()).toList(),
        'faultContextAggregates':
            faultContextAggregates.map((item) => item.toJson()).toList(),
        'excludedInvalidCount': excludedInvalidCount,
        'excludedDuringFaultCount': excludedDuringFaultCount,
        'excludedIneligibleConditionCount': excludedIneligibleConditionCount,
        'acceptedSampleCount': acceptedSampleCount,
        'activeFaultCodes': activeFaultCodes,
        'faultCodesSeenInWindow': faultCodesSeenInWindow,
        'localCompleteness': localCompleteness,
        'localStatus': localStatus.name,
        'collectionTargets': <String, dynamic>{
          'targetSamples': targetSamples,
          'targetDays': targetDays,
          'minReferenceSamples': minReferenceSamples,
        },
      };
}

// ============================================================
// مقارنة محلية أولية (ليست حكم خط الأساس)
// ============================================================

/// مصدر المرجع في المقارنة المحلية الأولية.
enum PreliminaryReferenceSource { lastSubmitted, currentWindow }

extension PreliminaryReferenceSourceX on PreliminaryReferenceSource {
  String get label {
    switch (this) {
      case PreliminaryReferenceSource.lastSubmitted:
        return 'آخر دفعة مُرسلة';
      case PreliminaryReferenceSource.currentWindow:
        return 'نافذة الجمع الحالية';
    }
  }
}

/// بند مقارنة محلية أولية بين مرجع مجموع والقيمة الحالية تحت **نفس**
/// ظرف التشغيل (ونفس نطاق الحرارة الخارجية). لا يحمل أي حكم خطورة.
class PreliminaryComparisonItem {
  const PreliminaryComparisonItem({
    required this.sensorKey,
    required this.condition,
    required this.ambient,
    required this.referenceMean,
    required this.referenceStdDev,
    required this.currentValue,
    required this.deviationPct,
    required this.sampleCount,
    required this.distinctDays,
    required this.source,
  });

  final String sensorKey;
  final OperatingCondition condition;
  final AmbientBand ambient;
  final double referenceMean;
  final double? referenceStdDev;
  final double currentValue;

  /// null عندما يكون المتوسط المرجعي صفراً تقريباً (النسبة غير ذات معنى).
  final double? deviationPct;
  final int sampleCount;
  final int distinctDays;
  final PreliminaryReferenceSource source;

  /// عدد الانحرافات المعيارية عن المتوسط (null إن تعذر حسابه).
  double? get zScore {
    final sd = referenceStdDev;
    if (sd == null || sd <= 0) return null;
    return (currentValue - referenceMean) / sd;
  }
}

// ============================================================
// استجابة الخادم: الانحرافات ونتيجة المقارنة
// ============================================================

/// مستويات الخطورة المقبولة من الخادم.
const List<String> kBaselineSeverities = <String>[
  'critical',
  'high',
  'medium',
  'low',
  'info',
];

String baselineSeverityLabel(String? severity) {
  switch (severity) {
    case 'critical':
      return 'حرج';
    case 'high':
      return 'مرتفع';
    case 'medium':
      return 'متوسط';
    case 'low':
      return 'منخفض';
    case 'info':
      return 'معلومة';
    default:
      return 'غير مصنّف';
  }
}

/// انحراف واحد كما حلّله الخادم. الأرقام الغائبة تبقى null.
class BaselineDeviation {
  const BaselineDeviation({
    required this.sensorKey,
    this.condition,
    this.conditionName,
    this.ambient,
    this.referenceMean,
    this.currentMean,
    this.deviationPct,
    this.severity,
    this.confidence,
    this.note,
  });

  final String sensorKey;

  /// الظرف المُحلَّل إن كان من القيم المعروفة في التطبيق.
  final OperatingCondition? condition;

  /// الاسم الخام كما أرسله الخادم (يُعرض إن لم يُعرف [condition]).
  final String? conditionName;
  final AmbientBand? ambient;
  final double? referenceMean;
  final double? currentMean;
  final double? deviationPct;

  /// critical/high/medium/low/info أو null إن كانت غير معروفة.
  final String? severity;

  /// 0..1 أو null.
  final double? confidence;
  final String? note;

  String get conditionLabel =>
      condition?.label ?? conditionName ?? 'ظرف غير محدد';

  static BaselineDeviation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final key = _str(_pick(map, 'sensorKey'));
    if (key == null) return null;
    final conditionName = _str(_pick(map, 'condition'));
    final ambientName = _str(_pick(map, 'ambient'));
    final severity = _str(_pick(map, 'severity'))?.toLowerCase();
    return BaselineDeviation(
      sensorKey: key,
      condition: _enumByName(OperatingCondition.values, conditionName),
      conditionName: conditionName,
      ambient: _enumByName(AmbientBand.values, ambientName),
      referenceMean: _finite(_pick(map, 'referenceMean')),
      currentMean: _finite(_pick(map, 'currentMean')),
      deviationPct: _finite(_pick(map, 'deviationPct')),
      severity: kBaselineSeverities.contains(severity) ? severity : null,
      confidence: _unit(_pick(map, 'confidence')),
      note: _str(_pick(map, 'note')),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sensorKey': sensorKey,
        'condition': condition?.name ?? conditionName,
        'ambient': ambient?.name,
        'referenceMean': referenceMean,
        'currentMean': currentMean,
        'deviationPct': deviationPct,
        'severity': severity,
        'confidence': confidence,
        'note': note,
      };
}

/// بند مقارنة قبل/بعد الإصلاح كما أرسله الخادم.
class BaselineRepairItem {
  const BaselineRepairItem({
    required this.sensorKey,
    this.condition,
    this.conditionName,
    this.preRepairMean,
    this.postRepairMean,
    this.changePct,
    this.note,
  });

  final String sensorKey;
  final OperatingCondition? condition;
  final String? conditionName;
  final double? preRepairMean;
  final double? postRepairMean;
  final double? changePct;
  final String? note;

  String get conditionLabel =>
      condition?.label ?? conditionName ?? 'ظرف غير محدد';

  static BaselineRepairItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final key = _str(_pick(map, 'sensorKey'));
    if (key == null) return null;
    final conditionName = _str(_pick(map, 'condition'));
    return BaselineRepairItem(
      sensorKey: key,
      condition: _enumByName(OperatingCondition.values, conditionName),
      conditionName: conditionName,
      preRepairMean: _finite(_pick(map, 'preRepairMean')),
      postRepairMean: _finite(_pick(map, 'postRepairMean')),
      changePct: _finite(_pick(map, 'changePct')),
      note: _str(_pick(map, 'note')),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sensorKey': sensorKey,
        'condition': condition?.name ?? conditionName,
        'preRepairMean': preRepairMean,
        'postRepairMean': postRepairMean,
        'changePct': changePct,
        'note': note,
      };
}

/// مقارنة قبل/بعد صيانة محددة (اختيارية في استجابة الخادم).
class BaselineRepairComparison {
  const BaselineRepairComparison({
    this.maintenanceId,
    this.repairedAt,
    this.description,
    this.items = const <BaselineRepairItem>[],
  });

  final String? maintenanceId;
  final DateTime? repairedAt;
  final String? description;
  final List<BaselineRepairItem> items;

  bool get isEmpty =>
      items.isEmpty && description == null && repairedAt == null;

  static BaselineRepairComparison? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final items = <BaselineRepairItem>[];
    final rawItems = _pick(map, 'items');
    if (rawItems is List) {
      for (final item in rawItems) {
        final parsed = BaselineRepairItem.fromJson(item);
        if (parsed != null) items.add(parsed);
      }
    }
    final result = BaselineRepairComparison(
      maintenanceId: _str(_pick(map, 'maintenanceId')),
      repairedAt: _date(_pick(map, 'repairedAt')),
      description: _str(_pick(map, 'description')),
      items: items,
    );
    return result.isEmpty && result.maintenanceId == null ? null : result;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'maintenanceId': maintenanceId,
        'repairedAt': repairedAt?.toUtc().toIso8601String(),
        'description': description,
        'items': items.map((item) => item.toJson()).toList(),
      };
}

/// نتيجة خط الأساس والمقارنة كما يُرجعها الخادم.
///
/// التحليل متسامح مع الحقول الغائبة أو null، ولا يخترع قيماً رقمية
/// افتراضية: كل رقم غائب أو خارج نطاقه يبقى null.
class BaselineComparison {
  const BaselineComparison({
    this.vehicleId,
    this.baselineVersion,
    this.status,
    this.completeness,
    this.confidence,
    this.updatedAt,
    this.deviations = const <BaselineDeviation>[],
    this.recommendations = const <String>[],
    this.repairComparison,
  });

  static const String statusEstablishing = 'establishing';
  static const String statusEstablished = 'established';
  static const String statusInsufficientData = 'insufficient_data';

  final String? vehicleId;
  final String? baselineVersion;

  /// 'establishing' | 'established' | 'insufficient_data' | قيمة أخرى من الخادم.
  final String? status;

  /// 0..1 أو null.
  final double? completeness;

  /// 0..1 أو null.
  final double? confidence;
  final DateTime? updatedAt;
  final List<BaselineDeviation> deviations;
  final List<String> recommendations;
  final BaselineRepairComparison? repairComparison;

  bool get isInsufficientData => status == statusInsufficientData;
  bool get isEstablished => status == statusEstablished;

  String get statusLabel {
    switch (status) {
      case statusEstablishing:
        return 'قيد الإنشاء لدى الخادم';
      case statusEstablished:
        return 'معتمد لدى الخادم';
      case statusInsufficientData:
        return 'بيانات غير كافية لدى الخادم';
      case null:
        return 'حالة غير مُعلنة من الخادم';
      default:
        return status!;
    }
  }

  static BaselineComparison? fromJson(Object? raw) {
    if (raw is! Map) return null;
    var map = Map<String, dynamic>.from(raw);
    // غلاف الباك إند المعتاد: {"status": "success", "data": {...}}.
    final data = map['data'];
    if (data is Map &&
        !map.containsKey('deviations') &&
        !map.containsKey('baselineVersion') &&
        !map.containsKey('baseline_version')) {
      map = Map<String, dynamic>.from(data);
    }

    final deviations = <BaselineDeviation>[];
    final rawDeviations = _pick(map, 'deviations');
    if (rawDeviations is List) {
      for (final item in rawDeviations) {
        final parsed = BaselineDeviation.fromJson(item);
        if (parsed != null) deviations.add(parsed);
      }
    }
    final recommendations = <String>[];
    final rawRecommendations = _pick(map, 'recommendations');
    if (rawRecommendations is List) {
      for (final item in rawRecommendations) {
        final text = item is Map ? _str(item['text']) : _str(item);
        if (text != null) recommendations.add(text);
      }
    }
    final version = _pick(map, 'baselineVersion');
    final status = _pick(map, 'status');
    return BaselineComparison(
      vehicleId: _str(_pick(map, 'vehicleId')),
      baselineVersion: version is String || version is num
          ? _str(version.toString())
          : null,
      status: status is String ? _str(status)?.toLowerCase() : null,
      completeness: _unit(_pick(map, 'completeness')),
      confidence: _unit(_pick(map, 'confidence')),
      updatedAt: _date(_pick(map, 'updatedAt')),
      deviations: deviations,
      recommendations: recommendations,
      repairComparison:
          BaselineRepairComparison.fromJson(_pick(map, 'repairComparison')),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'vehicleId': vehicleId,
        'baselineVersion': baselineVersion,
        'status': status,
        'completeness': completeness,
        'confidence': confidence,
        'updatedAt': updatedAt?.toUtc().toIso8601String(),
        'deviations': deviations.map((item) => item.toJson()).toList(),
        'recommendations': recommendations,
        if (repairComparison != null)
          'repairComparison': repairComparison!.toJson(),
      };
}

// ============================================================
// أدوات تحليل داخلية
// ============================================================

/// يقرأ المفتاح بصيغة camelCase ثم snake_case.
Object? _pick(Map<String, dynamic> map, String camelKey) {
  if (map.containsKey(camelKey)) return map[camelKey];
  final snake = camelKey.replaceAllMapped(
    RegExp('[A-Z]'),
    (match) => '_${match.group(0)!.toLowerCase()}',
  );
  return map[snake];
}

String? _str(Object? raw) {
  if (raw == null) return null;
  final text = raw.toString().trim();
  return text.isEmpty ? null : text;
}

double? _finite(Object? raw) {
  double? value;
  if (raw is num) {
    value = raw.toDouble();
  } else if (raw is String) {
    value = double.tryParse(raw.trim());
  }
  if (value == null || value.isNaN || value.isInfinite) return null;
  return value;
}

/// قيمة نسبية 0..1؛ ما هو خارج النطاق يُعاد null (لا تحويل تخميني من %).
double? _unit(Object? raw) {
  final value = _finite(raw);
  if (value == null) return null;
  const epsilon = 1e-9;
  if (value < -epsilon || value > 1 + epsilon) return null;
  return value.clamp(0.0, 1.0).toDouble();
}

DateTime? _date(Object? raw) {
  if (raw is! String) return null;
  return DateTime.tryParse(raw)?.toUtc();
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return <String>[
    for (final item in raw)
      if (item is String && item.isNotEmpty) item,
  ];
}

T? _enumByName<T extends Enum>(List<T> values, Object? name) {
  if (name is! String) return null;
  for (final value in values) {
    if (value.name == name) return value;
  }
  return null;
}
