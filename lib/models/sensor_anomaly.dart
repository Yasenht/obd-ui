/// نماذج شذوذ الحساسات: نوع الشذوذ، دورة حياته، حالة كل حساس في الواجهة،
/// تفاصيل الشذوذ المرفقة بالإشعار، وسجل الشذوذ التاريخي لكل مركبة.
///
/// الشذوذ وصف لسلوك قراءة لا حكم بعطل الحساس: السبب قد يكون نظاماً آخر،
/// ظروف التشغيل، خطأ اتصال، أو حدود القياس نفسها.
library;

import 'vehicle_notification.dart';

/// نوع السلوك غير الطبيعي المرصود.
enum SensorAnomalyType {
  aboveRange,
  belowRange,
  fluctuation,
  rapidIncrease,
  rapidDecrease,
  relationship,
  frozen,
  invalid,
  baselineDeviation,
  gradualChange,
}

extension SensorAnomalyTypeX on SensorAnomalyType {
  String get label {
    switch (this) {
      case SensorAnomalyType.aboveRange:
        return 'أعلى من المتوقع';
      case SensorAnomalyType.belowRange:
        return 'أقل من المتوقع';
      case SensorAnomalyType.fluctuation:
        return 'تذبذب غير طبيعي';
      case SensorAnomalyType.rapidIncrease:
        return 'ارتفاع سريع غير متوقع';
      case SensorAnomalyType.rapidDecrease:
        return 'انخفاض سريع غير متوقع';
      case SensorAnomalyType.relationship:
        return 'علاقة غير متسقة بين القراءات';
      case SensorAnomalyType.frozen:
        return 'قيمة ثابتة بشكل مريب';
      case SensorAnomalyType.invalid:
        return 'قراءة غير صالحة';
      case SensorAnomalyType.baselineDeviation:
        return 'انحراف عن خط الأساس';
      case SensorAnomalyType.gradualChange:
        return 'تغيّر تدريجي في السلوك';
    }
  }

  static SensorAnomalyType? tryParse(Object? raw) {
    for (final value in SensorAnomalyType.values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

/// دورة حياة الشذوذ (مواصفة §9).
enum SensorAnomalyStatus {
  normal,
  potential,
  confirmed,
  persistent,
  escalated,
  recovered,
}

extension SensorAnomalyStatusX on SensorAnomalyStatus {
  String get label {
    switch (this) {
      case SensorAnomalyStatus.normal:
        return 'طبيعي';
      case SensorAnomalyStatus.potential:
        return 'شذوذ محتمل';
      case SensorAnomalyStatus.confirmed:
        return 'شذوذ مؤكد';
      case SensorAnomalyStatus.persistent:
        return 'شذوذ مستمر';
      case SensorAnomalyStatus.escalated:
        return 'شذوذ متصاعد';
      case SensorAnomalyStatus.recovered:
        return 'عاد طبيعياً';
    }
  }

  bool get open =>
      this == SensorAnomalyStatus.confirmed ||
      this == SensorAnomalyStatus.persistent ||
      this == SensorAnomalyStatus.escalated;

  static SensorAnomalyStatus? tryParse(Object? raw) {
    for (final value in SensorAnomalyStatus.values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

/// حالة الحساس كما تُعرض في لوحة البيانات الحية (مواصفة §13).
enum SensorStatus {
  normal,
  monitoring,
  abnormalFluctuation,
  belowExpected,
  aboveExpected,
  warning,
  critical,
  insufficientData,
  unavailable,
  stale,
}

extension SensorStatusX on SensorStatus {
  String get label {
    switch (this) {
      case SensorStatus.normal:
        return 'طبيعي';
      case SensorStatus.monitoring:
        return 'قيد المراقبة';
      case SensorStatus.abnormalFluctuation:
        return 'تذبذب غير طبيعي';
      case SensorStatus.belowExpected:
        return 'أقل من المتوقع';
      case SensorStatus.aboveExpected:
        return 'أعلى من المتوقع';
      case SensorStatus.warning:
        return 'تحذير';
      case SensorStatus.critical:
        return 'حرج';
      case SensorStatus.insufficientData:
        return 'بيانات غير كافية';
      case SensorStatus.unavailable:
        return 'غير متاح';
      case SensorStatus.stale:
        return 'قديمة';
    }
  }

  bool get abnormal =>
      this == SensorStatus.abnormalFluctuation ||
      this == SensorStatus.belowExpected ||
      this == SensorStatus.aboveExpected ||
      this == SensorStatus.warning ||
      this == SensorStatus.critical;
}

/// تفاصيل الشذوذ المرفقة بإشعار الحساس (مواصفة §8.1). كل الحقول من بيانات
/// فعلية؛ الغائب يبقى null ولا يُختلق.
class SensorAnomalyDetails {
  const SensorAnomalyDetails({
    required this.sensorKey,
    required this.type,
    this.pid,
    this.expectedMin,
    this.expectedMax,
    this.previousValue,
    this.baselineValue,
    this.deviation,
    this.operatingCondition,
    this.relatedDtcs = const <String>[],
    this.anomalyId,
    this.rangeSource,
  });

  final String sensorKey;
  final SensorAnomalyType type;
  final int? pid;

  /// النطاق المتوقع حين يُعرف (حد عام أو خاص بالمركبة — انظر [rangeSource]).
  final double? expectedMin;
  final double? expectedMax;
  final double? previousValue;
  final double? baselineValue;

  /// الفرق عن أقرب حد للنطاق المتوقع (أو عدد الانحرافات المعيارية لخط
  /// الأساس) — بالقيمة المطلقة.
  final double? deviation;
  final String? operatingCondition;
  final List<String> relatedDtcs;

  /// معرّف سجل الشذوذ المرتبط (لعرض الحالة والمدة الحاليتين).
  final String? anomalyId;

  /// مصدر النطاق: `generic`، `manufacturer`، `ai`، `user`، `baseline`.
  final String? rangeSource;

  SensorAnomalyDetails copyWith({
    List<String>? relatedDtcs,
    String? anomalyId,
  }) {
    return SensorAnomalyDetails(
      sensorKey: sensorKey,
      type: type,
      pid: pid,
      expectedMin: expectedMin,
      expectedMax: expectedMax,
      previousValue: previousValue,
      baselineValue: baselineValue,
      deviation: deviation,
      operatingCondition: operatingCondition,
      relatedDtcs: relatedDtcs ?? this.relatedDtcs,
      anomalyId: anomalyId ?? this.anomalyId,
      rangeSource: rangeSource,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sensorKey': sensorKey,
        'type': type.name,
        if (pid != null) 'pid': pid,
        if (expectedMin != null) 'expectedMin': expectedMin,
        if (expectedMax != null) 'expectedMax': expectedMax,
        if (previousValue != null) 'previousValue': previousValue,
        if (baselineValue != null) 'baselineValue': baselineValue,
        if (deviation != null) 'deviation': deviation,
        if (operatingCondition != null)
          'operatingCondition': operatingCondition,
        if (relatedDtcs.isNotEmpty) 'relatedDtcs': relatedDtcs,
        if (anomalyId != null) 'anomalyId': anomalyId,
        if (rangeSource != null) 'rangeSource': rangeSource,
      };

  static SensorAnomalyDetails? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['sensorKey'];
    final type = SensorAnomalyTypeX.tryParse(raw['type']);
    if (key is! String || key.isEmpty || type == null) return null;
    double? num_(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    final dtcs = raw['relatedDtcs'];
    return SensorAnomalyDetails(
      sensorKey: key,
      type: type,
      pid: raw['pid'] is int ? raw['pid'] as int : null,
      expectedMin: num_(raw['expectedMin']),
      expectedMax: num_(raw['expectedMax']),
      previousValue: num_(raw['previousValue']),
      baselineValue: num_(raw['baselineValue']),
      deviation: num_(raw['deviation']),
      operatingCondition: raw['operatingCondition'] as String?,
      relatedDtcs: dtcs is List
          ? dtcs.whereType<String>().toList(growable: false)
          : const <String>[],
      anomalyId: raw['anomalyId'] as String?,
      rangeSource: raw['rangeSource'] as String?,
    );
  }
}

/// سجل شذوذ واحد (حلقة من بدء التأكيد حتى التعافي) لمركبة واحدة — يُحدَّث
/// في مكانه طوال الحلقة؛ لا سجل لكل قراءة (مواصفة §10).
class SensorAnomalyRecord {
  SensorAnomalyRecord({
    required this.id,
    required this.vehicleId,
    required this.sensorKey,
    required this.conditionKey,
    required this.type,
    required this.severity,
    required this.firstDetectedAt,
    required this.lastDetectedAt,
    required this.status,
    this.pid,
    this.unit,
    this.maxSeverity,
    this.minValue,
    this.maxValue,
    this.valueSum = 0,
    this.valueCount = 0,
    this.maxDeviation,
    this.operatingCondition,
    List<String>? relatedDtcs,
    this.relatedScanId,
    List<String>? notificationIds,
    this.occurrences = 1,
    this.recoveredAt,
    this.title,
    this.dedupeKey,
  })  : relatedDtcs = relatedDtcs ?? <String>[],
        notificationIds = notificationIds ?? <String>[];

  final String id;
  final String vehicleId;
  final String sensorKey;
  final String conditionKey;
  SensorAnomalyType type;
  NotificationSeverity severity;
  NotificationSeverity? maxSeverity;
  final DateTime firstDetectedAt;
  DateTime lastDetectedAt;
  SensorAnomalyStatus status;
  final int? pid;
  String? unit;
  double? minValue;
  double? maxValue;
  double valueSum;
  int valueCount;
  double? maxDeviation;
  String? operatingCondition;
  final List<String> relatedDtcs;
  String? relatedScanId;
  final List<String> notificationIds;

  /// رقم الحلقة لهذه الحالة على هذه المركبة (1 = أول مرة).
  int occurrences;
  DateTime? recoveredAt;
  String? title;

  /// مفتاح قاعدة الكشف الأشد في الحلقة (لإعادة تسليح التعافي بعد إعادة
  /// الاتصال).
  String? dedupeKey;

  double? get averageValue => valueCount == 0 ? null : valueSum / valueCount;

  Duration durationAt(DateTime now) =>
      (recoveredAt ?? now).difference(firstDetectedAt);

  void addValue(double value) {
    minValue = minValue == null || value < minValue! ? value : minValue;
    maxValue = maxValue == null || value > maxValue! ? value : maxValue;
    valueSum += value;
    valueCount++;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'vehicleId': vehicleId,
        'sensorKey': sensorKey,
        if (pid != null) 'pid': pid,
        'conditionKey': conditionKey,
        'anomalyType': type.name,
        'severity': severity.name,
        'maxSeverity': (maxSeverity ?? severity).name,
        'status': status.name,
        'firstDetectedAt': firstDetectedAt.toUtc().toIso8601String(),
        'lastDetectedAt': lastDetectedAt.toUtc().toIso8601String(),
        if (recoveredAt != null)
          'recoveredAt': recoveredAt!.toUtc().toIso8601String(),
        'durationSeconds': (recoveredAt ?? lastDetectedAt)
            .difference(firstDetectedAt)
            .inSeconds,
        if (unit != null) 'unit': unit,
        if (minValue != null) 'minValue': minValue,
        if (maxValue != null) 'maxValue': maxValue,
        if (averageValue != null) 'averageValue': averageValue,
        'valueCount': valueCount,
        if (maxDeviation != null) 'maxDeviation': maxDeviation,
        if (operatingCondition != null)
          'operatingCondition': operatingCondition,
        'relatedDtcs': relatedDtcs,
        if (relatedScanId != null) 'relatedScanId': relatedScanId,
        'notificationIds': notificationIds,
        'occurrences': occurrences,
        if (title != null) 'title': title,
        if (dedupeKey != null) 'dedupeKey': dedupeKey,
      };

  static SensorAnomalyRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final vehicle = raw['vehicleId'];
    final sensor = raw['sensorKey'];
    final condition = raw['conditionKey'];
    final type = SensorAnomalyTypeX.tryParse(raw['anomalyType']);
    final severity = NotificationSeverityX.tryParse(raw['severity']);
    final status = SensorAnomalyStatusX.tryParse(raw['status']);
    final first = DateTime.tryParse('${raw['firstDetectedAt']}');
    final last = DateTime.tryParse('${raw['lastDetectedAt']}');
    if (id is! String ||
        vehicle is! String ||
        sensor is! String ||
        condition is! String ||
        type == null ||
        severity == null ||
        status == null ||
        first == null ||
        last == null) {
      return null;
    }
    double? num_(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    List<String> list(Object? v) =>
        v is List ? v.whereType<String>().toList() : <String>[];
    final average = num_(raw['averageValue']);
    final count = raw['valueCount'] is int ? raw['valueCount'] as int : 0;
    return SensorAnomalyRecord(
      id: id,
      vehicleId: vehicle,
      sensorKey: sensor,
      conditionKey: condition,
      type: type,
      severity: severity,
      maxSeverity: NotificationSeverityX.tryParse(raw['maxSeverity']),
      firstDetectedAt: first.toUtc(),
      lastDetectedAt: last.toUtc(),
      status: status,
      pid: raw['pid'] is int ? raw['pid'] as int : null,
      unit: raw['unit'] as String?,
      minValue: num_(raw['minValue']),
      maxValue: num_(raw['maxValue']),
      valueSum: average == null ? 0 : average * count,
      valueCount: count,
      maxDeviation: num_(raw['maxDeviation']),
      operatingCondition: raw['operatingCondition'] as String?,
      relatedDtcs: list(raw['relatedDtcs']),
      relatedScanId: raw['relatedScanId'] as String?,
      notificationIds: list(raw['notificationIds']),
      occurrences: raw['occurrences'] is int ? raw['occurrences'] as int : 1,
      recoveredAt: DateTime.tryParse('${raw['recoveredAt']}')?.toUtc(),
      title: raw['title'] as String?,
      dedupeKey: raw['dedupeKey'] as String?,
    );
  }
}

/// نطاق مرجعي لقراءة حساس يُعرض كـ"النطاق المتوقع" — مع مصدره دائماً.
///
/// المصادر: `generic` (إرشاد عام موثّق)، `manufacturer` (مواصفات موثّقة من
/// الخادم)، `ai` (مقترح بالذكاء الاصطناعي على الخادم — ليس مواصفات الشركة
/// المصنّعة)، `baseline` (سلوك هذه المركبة نفسها).
class SensorReferenceRange {
  const SensorReferenceRange({
    required this.sensorKey,
    required this.source,
    this.normalMin,
    this.normalMax,
    this.unit,
    this.condition,
    this.note,
    this.confidence,
  });

  final String sensorKey;
  final String source;
  final double? normalMin;
  final double? normalMax;
  final String? unit;

  /// ظرف التشغيل الذي يصح فيه النطاق (مثل "خمول ساخن") إن حُدّد.
  final String? condition;
  final String? note;

  /// ثقة المصدر (0..1) إن أرسلها الخادم.
  final double? confidence;

  String get sourceLabel => switch (source) {
        'manufacturer' => 'مواصفات الشركة المصنّعة',
        'ai' => 'مقترح بالذكاء الاصطناعي (ليس مواصفات المصنّع)',
        'baseline' => 'المعتاد لهذه المركبة (خط الأساس)',
        'user' => 'حد ضبطته أنت',
        _ => 'إرشاد عام لمعظم المركبات',
      };

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sensorKey': sensorKey,
        'source': source,
        if (normalMin != null) 'normalMin': normalMin,
        if (normalMax != null) 'normalMax': normalMax,
        if (unit != null) 'unit': unit,
        if (condition != null) 'condition': condition,
        if (note != null) 'note': note,
        if (confidence != null) 'confidence': confidence,
      };

  /// يرفض النطاق المعكوس أو الفارغ أو غير الرقمي.
  static SensorReferenceRange? fromJson(Object? raw, {String? forceSource}) {
    if (raw is! Map) return null;
    final key = raw['sensorKey'] ?? raw['sensor_key'];
    double? num_(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    final min = num_(raw['normalMin'] ?? raw['normal_min']);
    final max = num_(raw['normalMax'] ?? raw['normal_max']);
    if (key is! String || key.isEmpty || (min == null && max == null)) {
      return null;
    }
    if (min != null && max != null && min > max) return null;
    final confidence = num_(raw['confidence']);
    return SensorReferenceRange(
      sensorKey: key,
      source: forceSource ?? '${raw['source'] ?? 'generic'}',
      normalMin: min,
      normalMax: max,
      unit: raw['unit'] as String?,
      condition: raw['condition'] as String?,
      note: raw['note'] as String?,
      confidence: confidence?.clamp(0, 1).toDouble(),
    );
  }
}
