/// قواعد التنبيه المحلية (مواصفة §13).
///
/// هذه الدوال **تُنتج مرشّحات** تنبيه فقط ولا تنشرها؛ النشر ومنع التكرار
/// وحدّ المعدّل مسؤولية `NotificationCenter`. كل مرشّح مبني حصراً على
/// المدخلات الممرَّرة — لا قيم مفترضة.
///
/// ## تنبيه مهم بشأن العتبات
/// القيم في [AlertThresholds] **حدود أمان عامة** تصلح لمعظم المركبات
/// كحارس ضد الحالات الواضحة فقط. ليست "النطاق الطبيعي" الخاص بمركبة
/// المستخدم ولا يجوز عرضها على أنها كذلك؛ المقارنة بسلوك المركبة نفسها
/// (خط الأساس) تتطلب تحليل الخادم — انظر [LocalAlertRules.baselineDeviation].
library;

import 'dart:math' as math;

import '../models/baseline.dart'
    show PreliminaryComparisonItem, SensorConditionStats;
import '../models/live_sample.dart';
import '../models/sensor_anomaly.dart';
import '../obd_pid_catalog.dart';
import 'operating_condition.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_notification.dart';
import 'dtc_change_detector.dart' show dtcStateRank;
import 'dtc_classifier.dart';

/// حدود أمان عامة قابلة للضبط — **ليست نطاقات طبيعية خاصة بالمركبة**.
///
/// القيم الافتراضية حدود محافظة تصلح لمعظم المركبات. يمكن استبدالها لكل
/// مركبة بقيم يضبطها المستخدم أو يوفرها الخادم من مواصفات الشركة المصنّعة
/// (انظر `MonitoringPreferences`)؛ القيم القادمة من مصدر خارجي تُمرَّر عبر
/// [AlertThresholds.fromJson] الذي يتجاهل أي قيمة خارج نطاقها المعقول.
class AlertThresholds {
  const AlertThresholds({
    this.coolantHighC = 112,
    this.lowBatteryRestingV = 11.8,
    this.chargingLowRunningV = 13.0,
    this.highVoltageV = 15.2,
    this.runningRpmMin = 600,
    this.consecutiveSamplesRequired = 3,
    this.coolantWarnC = 105,
    this.coolantCriticalC = 120,
    this.coolantRiseC = 8,
    this.coolantRiseFloorC = 95,
    this.criticalBatteryRestingV = 11.0,
    this.voltageFluctuationV = 1.5,
    this.lowFuelPct = 15,
    this.criticalFuelPct = 7,
    this.fuelDropPct = 15,
    this.oilTempHighC = 135,
    this.oilTempCriticalC = 150,
    this.overRevRpm = 6500,
    this.highIdleRpm = 1400,
    this.idleInstabilityRpm = 400,
    this.recoverySamplesRequired = 3,
  });

  /// حرارة سائل التبريد (°م) التي يُنبَّه عند بلوغها أو تجاوزها.
  /// حد عام: بعض المحركات تعمل طبيعياً قرب 105–110°م تحت الحمل.
  final double coolantHighC;

  /// جهد السكون الأدنى (فولت). يُطبَّق فقط حين تكون دورات المحرك غائبة
  /// عن اللقطة أو تساوي 0 (المحرك متوقف) — جهد البطارية أثناء الدوران
  /// يعكس المولد لا حالة البطارية.
  final double lowBatteryRestingV;

  /// الجهد الأدنى المتوقع أثناء الدوران (فولت) — يُطبَّق فقط حين
  /// rpm ≥ [runningRpmMin]. انخفاضه قد يشير لضعف نظام الشحن.
  final double chargingLowRunningV;

  /// الجهد الأعلى المقبول أثناء الدوران (فولت) — يُطبَّق فقط حين
  /// rpm ≥ [runningRpmMin].
  final double highVoltageV;

  /// دورات المحرك التي نعدّ عندها المحرك "دائراً" لقواعد الشحن.
  final double runningRpmMin;

  /// عدد اللقطات المتتالية المطلوبة قبل أي تنبيه حي — قراءة شاذة واحدة
  /// لا تُنتج تنبيهاً أبداً.
  final int consecutiveSamplesRequired;

  /// بداية "فوق النطاق المعتاد" لحرارة سائل التبريد (خطورة متوسطة).
  final double coolantWarnC;

  /// حرارة سائل التبريد الحرجة (خطورة حرجة، قراءتان متتاليتان تكفيان).
  final double coolantCriticalC;

  /// ارتفاع غير طبيعي: زيادة بهذا القدر خلال دقيقة والمحرك فوق
  /// [coolantRiseFloorC] (حيث يُفترض أن يثبّت منظّم الحرارة القيمة).
  final double coolantRiseC;
  final double coolantRiseFloorC;

  /// جهد سكون حرج (فولت) — خطورة مرتفعة.
  final double criticalBatteryRestingV;

  /// مدى تذبذب الجهد (أعلى − أدنى خلال دقيقة) أثناء الدوران.
  final double voltageFluctuationV;

  /// حدا الوقود (٪) — يضبطهما المستخدم.
  final double lowFuelPct;
  final double criticalFuelPct;

  /// هبوط مستوى الوقود (نقاط مئوية) خلال 5 دقائق يُعدّ غير طبيعي.
  final double fuelDropPct;

  /// حرارة زيت المحرك (°م).
  final double oilTempHighC;
  final double oilTempCriticalC;

  /// دورات مفرطة، دورات خمول مرتفعة، ومدى تذبذب الخمول.
  final double overRevRpm;
  final double highIdleRpm;
  final double idleInstabilityRpm;

  /// قراءات متتالية على الجانب الآمن (بعد هامش التخلّف) لتأكيد التعافي.
  final int recoverySamplesRequired;

  /// نص يُرفق بكل تنبيه حي وبواجهة التفضيلات.
  static const String genericNotice =
      'هذا حد أمان عام لمعظم المركبات وليس النطاق الطبيعي الخاص بمركبتك.';

  int get _required =>
      consecutiveSamplesRequired < 1 ? 1 : consecutiveSamplesRequired;

  /// القواعد الحرجة تكتفي بقراءة أقل (لا تقل عن واحدة).
  int get _requiredCritical => _required > 1 ? _required - 1 : 1;

  int get _recovery =>
      recoverySamplesRequired < 1 ? 1 : recoverySamplesRequired;

  /// النطاقات المقبولة لكل حد قابل للضبط (للتحقق من مدخلات المستخدم
  /// والخادم). القيمة خارج نطاقها تُتجاهل ويبقى الافتراضي.
  static const Map<String, (double, double)> ranges =
      <String, (double, double)>{
    'coolantWarnC': (90, 125),
    'coolantHighC': (95, 130),
    'coolantCriticalC': (100, 140),
    'lowBatteryRestingV': (10.5, 12.6),
    'criticalBatteryRestingV': (9.5, 12.2),
    'chargingLowRunningV': (12.0, 13.8),
    'highVoltageV': (14.4, 16.5),
    'lowFuelPct': (3, 40),
    'criticalFuelPct': (1, 25),
    'oilTempHighC': (100, 160),
    'oilTempCriticalC': (110, 180),
    'overRevRpm': (3000, 10000),
  };

  Map<String, dynamic> toJson() => <String, dynamic>{
        'coolantWarnC': coolantWarnC,
        'coolantHighC': coolantHighC,
        'coolantCriticalC': coolantCriticalC,
        'lowBatteryRestingV': lowBatteryRestingV,
        'criticalBatteryRestingV': criticalBatteryRestingV,
        'chargingLowRunningV': chargingLowRunningV,
        'highVoltageV': highVoltageV,
        'lowFuelPct': lowFuelPct,
        'criticalFuelPct': criticalFuelPct,
        'oilTempHighC': oilTempHighC,
        'oilTempCriticalC': oilTempCriticalC,
        'overRevRpm': overRevRpm,
      };

  /// يقرأ الحدود القابلة للضبط فوق [base]؛ يتجاهل المفاتيح المجهولة والقيم
  /// غير الرقمية أو الخارجة عن النطاق، ويرفض أي ترتيب متناقض (مثل حرج ≤
  /// مرتفع) بالإبقاء على قيم [base] لتلك المجموعة.
  static AlertThresholds fromJson(Object? raw,
      {AlertThresholds base = const AlertThresholds()}) {
    if (raw is! Map) return base;
    double pick(String key, double fallback) {
      final value = raw[key];
      final range = ranges[key];
      if (value is! num || range == null || !value.isFinite) return fallback;
      final v = value.toDouble();
      return v < range.$1 || v > range.$2 ? fallback : v;
    }

    var warn = pick('coolantWarnC', base.coolantWarnC);
    var high = pick('coolantHighC', base.coolantHighC);
    var critical = pick('coolantCriticalC', base.coolantCriticalC);
    if (!(warn < high && high < critical)) {
      warn = base.coolantWarnC;
      high = base.coolantHighC;
      critical = base.coolantCriticalC;
    }
    var lowFuel = pick('lowFuelPct', base.lowFuelPct);
    var criticalFuel = pick('criticalFuelPct', base.criticalFuelPct);
    if (criticalFuel >= lowFuel) {
      lowFuel = base.lowFuelPct;
      criticalFuel = base.criticalFuelPct;
    }
    var oilHigh = pick('oilTempHighC', base.oilTempHighC);
    var oilCritical = pick('oilTempCriticalC', base.oilTempCriticalC);
    if (oilCritical <= oilHigh) {
      oilHigh = base.oilTempHighC;
      oilCritical = base.oilTempCriticalC;
    }
    var lowRest = pick('lowBatteryRestingV', base.lowBatteryRestingV);
    var criticalRest =
        pick('criticalBatteryRestingV', base.criticalBatteryRestingV);
    if (criticalRest >= lowRest) {
      lowRest = base.lowBatteryRestingV;
      criticalRest = base.criticalBatteryRestingV;
    }
    var chargingLow = pick('chargingLowRunningV', base.chargingLowRunningV);
    var highV = pick('highVoltageV', base.highVoltageV);
    if (chargingLow >= highV) {
      chargingLow = base.chargingLowRunningV;
      highV = base.highVoltageV;
    }
    return base.copyWith(
      coolantWarnC: warn,
      coolantHighC: high,
      coolantCriticalC: critical,
      lowFuelPct: lowFuel,
      criticalFuelPct: criticalFuel,
      oilTempHighC: oilHigh,
      oilTempCriticalC: oilCritical,
      lowBatteryRestingV: lowRest,
      criticalBatteryRestingV: criticalRest,
      chargingLowRunningV: chargingLow,
      highVoltageV: highV,
      overRevRpm: pick('overRevRpm', base.overRevRpm),
    );
  }

  /// حدود مقترحة بالذكاء الاصطناعي (على الخادم) — سياسة أمان: تُقبل فقط
  /// ضمن النطاقات المسموحة والترتيب الصحيح، **ولا تُرخى حدود السلامة
  /// الحرجة** أكثر من هامش صغير فوق الحد العام (حرارة المحرك والزيت
  /// والجهد)، ولا تمس حدود الوقود (تفضيل المستخدم).
  static AlertThresholds fromAiSuggestion(Object? raw,
      {AlertThresholds base = const AlertThresholds()}) {
    if (raw is! Map) return base;
    final safe = Map<String, dynamic>.from(raw)
      ..remove('lowFuelPct')
      ..remove('criticalFuelPct');
    final t = fromJson(safe, base: base);
    return t.copyWith(
      coolantWarnC: math.min(t.coolantWarnC, base.coolantWarnC + 5),
      coolantHighC: math.min(t.coolantHighC, base.coolantHighC + 6),
      coolantCriticalC: math.min(t.coolantCriticalC, base.coolantCriticalC + 5),
      oilTempHighC: math.min(t.oilTempHighC, base.oilTempHighC + 5),
      oilTempCriticalC: math.min(t.oilTempCriticalC, base.oilTempCriticalC + 5),
      highVoltageV: math.min(t.highVoltageV, base.highVoltageV + 0.3),
      chargingLowRunningV:
          math.max(t.chargingLowRunningV, base.chargingLowRunningV - 0.4),
      lowBatteryRestingV:
          math.max(t.lowBatteryRestingV, base.lowBatteryRestingV - 0.3),
      criticalBatteryRestingV: math.max(
          t.criticalBatteryRestingV, base.criticalBatteryRestingV - 0.5),
    );
  }

  AlertThresholds copyWith({
    double? coolantHighC,
    double? lowBatteryRestingV,
    double? chargingLowRunningV,
    double? highVoltageV,
    double? coolantWarnC,
    double? coolantCriticalC,
    double? criticalBatteryRestingV,
    double? lowFuelPct,
    double? criticalFuelPct,
    double? oilTempHighC,
    double? oilTempCriticalC,
    double? overRevRpm,
  }) {
    return AlertThresholds(
      coolantHighC: coolantHighC ?? this.coolantHighC,
      lowBatteryRestingV: lowBatteryRestingV ?? this.lowBatteryRestingV,
      chargingLowRunningV: chargingLowRunningV ?? this.chargingLowRunningV,
      highVoltageV: highVoltageV ?? this.highVoltageV,
      runningRpmMin: runningRpmMin,
      consecutiveSamplesRequired: consecutiveSamplesRequired,
      coolantWarnC: coolantWarnC ?? this.coolantWarnC,
      coolantCriticalC: coolantCriticalC ?? this.coolantCriticalC,
      coolantRiseC: coolantRiseC,
      coolantRiseFloorC: coolantRiseFloorC,
      criticalBatteryRestingV:
          criticalBatteryRestingV ?? this.criticalBatteryRestingV,
      voltageFluctuationV: voltageFluctuationV,
      lowFuelPct: lowFuelPct ?? this.lowFuelPct,
      criticalFuelPct: criticalFuelPct ?? this.criticalFuelPct,
      fuelDropPct: fuelDropPct,
      oilTempHighC: oilTempHighC ?? this.oilTempHighC,
      oilTempCriticalC: oilTempCriticalC ?? this.oilTempCriticalC,
      overRevRpm: overRevRpm ?? this.overRevRpm,
      highIdleRpm: highIdleRpm,
      idleInstabilityRpm: idleInstabilityRpm,
      recoverySamplesRequired: recoverySamplesRequired,
    );
  }
}

/// بند صيانة كما يحسبه مصدر حالة الصيانة في التطبيق.
typedef MaintenanceAlertItem = ({
  String itemId,
  String title,
  bool overdue,
  double? remainingKm,
  int? remainingDays,
});

int _idSequence = 0;

String _newId(String prefix, String? vehicleId, DateTime at) {
  _idSequence = (_idSequence + 1) & 0xFFFFFF;
  return '$prefix:${vehicleId ?? 'device'}:${at.microsecondsSinceEpoch}:'
      '$_idSequence';
}

String _fmt(num value, int digits) => value.toStringAsFixed(digits);

// ============================================================
// القواعد الحية (لقطة بعد لقطة)
// ============================================================

/// قواعد التقييم الحي. كل قاعدة تنتمي إلى "حالة" ([conditionKey]) — داخل
/// الحالة الواحدة يُرسل فقط مرشّح القاعدة الأشد في كل لقطة، فيصل التصاعد
/// (متوسط → مرتفع → حرج) دون تكرار.
enum _LiveRule {
  coolantWarn('coolant', NotificationSeverity.medium, 'sensor:coolant_warn',
      HealthSensorKeys.coolant, SensorAnomalyType.aboveRange),
  coolantHigh('coolant', NotificationSeverity.high, 'sensor:coolant_high',
      HealthSensorKeys.coolant, SensorAnomalyType.aboveRange),
  coolantCritical(
      'coolant',
      NotificationSeverity.critical,
      'sensor:coolant_critical',
      HealthSensorKeys.coolant,
      SensorAnomalyType.aboveRange),
  coolantRising(
      'coolant_rise',
      NotificationSeverity.high,
      'sensor:coolant_rising',
      HealthSensorKeys.coolant,
      SensorAnomalyType.rapidIncrease),
  coolantSensorFault(
      'coolant_sensor',
      NotificationSeverity.medium,
      'sensor:coolant_sensor',
      HealthSensorKeys.coolant,
      SensorAnomalyType.invalid),
  thermostat('thermostat', NotificationSeverity.low, 'sensor:thermostat',
      HealthSensorKeys.coolant, SensorAnomalyType.belowRange),
  batteryLowResting('battery_resting', NotificationSeverity.medium,
      'sensor:battery_low_resting', null, SensorAnomalyType.belowRange),
  batteryCriticalResting('battery_resting', NotificationSeverity.high,
      'sensor:battery_critical_resting', null, SensorAnomalyType.belowRange),
  chargingLowRunning('charging_low', NotificationSeverity.high,
      'charging:low_running', null, SensorAnomalyType.belowRange),
  voltageHigh('voltage_high', NotificationSeverity.high, 'sensor:voltage_high',
      null, SensorAnomalyType.aboveRange),
  voltageFluctuation('voltage_fluctuation', NotificationSeverity.medium,
      'charging:fluctuation', null, SensorAnomalyType.fluctuation),
  fuelLow('fuel', NotificationSeverity.medium, 'sensor:fuel_low',
      HealthSensorKeys.fuelLevel, SensorAnomalyType.belowRange),
  fuelCritical('fuel', NotificationSeverity.high, 'sensor:fuel_critical',
      HealthSensorKeys.fuelLevel, SensorAnomalyType.belowRange),
  fuelDrop('fuel_drop', NotificationSeverity.medium, 'sensor:fuel_drop',
      HealthSensorKeys.fuelLevel, SensorAnomalyType.rapidDecrease),
  oilHigh('oil_temp', NotificationSeverity.high, 'sensor:oil_temp_high',
      HealthSensorKeys.oilTemperature, SensorAnomalyType.aboveRange),
  oilCritical(
      'oil_temp',
      NotificationSeverity.critical,
      'sensor:oil_temp_critical',
      HealthSensorKeys.oilTemperature,
      SensorAnomalyType.aboveRange),
  rpmOverRev('rpm_over', NotificationSeverity.high, 'sensor:rpm_over',
      HealthSensorKeys.rpm, SensorAnomalyType.aboveRange),
  idleHigh('idle_high', NotificationSeverity.medium, 'sensor:rpm_idle_high',
      HealthSensorKeys.rpm, SensorAnomalyType.aboveRange),
  idleUnstable(
      'idle_unstable',
      NotificationSeverity.medium,
      'sensor:rpm_idle_unstable',
      HealthSensorKeys.rpm,
      SensorAnomalyType.fluctuation),
  fuelPressureZero('fuel_pressure', NotificationSeverity.high,
      'sensor:fuel_pressure_zero', null, SensorAnomalyType.belowRange),
  fuelPressureUnstable('fuel_pressure_unstable', NotificationSeverity.low,
      'sensor:fuel_pressure_unstable', null, SensorAnomalyType.fluctuation),
  trimLean(
      'fuel_trim_lean',
      NotificationSeverity.medium,
      'sensor:fuel_trim_lean',
      HealthSensorKeys.ltft,
      SensorAnomalyType.aboveRange),
  trimLeanSevere(
      'fuel_trim_lean',
      NotificationSeverity.high,
      'sensor:fuel_trim_lean_severe',
      HealthSensorKeys.ltft,
      SensorAnomalyType.aboveRange),
  trimRich(
      'fuel_trim_rich',
      NotificationSeverity.medium,
      'sensor:fuel_trim_rich',
      HealthSensorKeys.ltft,
      SensorAnomalyType.belowRange),
  trimRichSevere(
      'fuel_trim_rich',
      NotificationSeverity.high,
      'sensor:fuel_trim_rich_severe',
      HealthSensorKeys.ltft,
      SensorAnomalyType.belowRange),
  mafNoFlow('maf_relation', NotificationSeverity.medium, 'sensor:maf_relation',
      HealthSensorKeys.maf, SensorAnomalyType.relationship);

  const _LiveRule(this.conditionKey, this.severity, this.dedupeKey,
      this.sensorKey, this.type);

  final String conditionKey;
  final NotificationSeverity severity;
  final String dedupeKey;

  /// الحساس الأساسي للقاعدة؛ null = يُحدَّد وقت التقييم (مصدر الجهد أو مفتاح
  /// ضغط الوقود المتاح).
  final String? sensorKey;
  final SensorAnomalyType type;

  static const Set<_LiveRule> voltageRules = <_LiveRule>{
    batteryLowResting,
    batteryCriticalResting,
    chargingLowRunning,
    voltageHigh,
    voltageFluctuation,
  };

  static _LiveRule? byDedupeKey(String key) {
    for (final rule in values) {
      if (rule.dedupeKey == key) return rule;
    }
    return null;
  }
}

/// المفاتيح التي تُفحص بحثاً عن قيمة "عالقة": قيم تتغيّر طبيعياً مع الحمل،
/// فثباتها التام مع تغيّر الدوران مريب. حرارة التبريد مستبعدة عمداً (تثبت
/// طبيعياً عند حرارة التشغيل).
const List<String> kFrozenWatchKeys = <String>[
  HealthSensorKeys.maf,
  HealthSensorKeys.map,
  HealthSensorKeys.throttle,
  HealthSensorKeys.engineLoad,
  HealthSensorKeys.stft,
  HealthSensorKeys.o2B1S1,
];

/// شذوذ لم يتأكد بعد (بدأ العدّ ولم يبلغ العدد المطلوب).
class PotentialAnomaly {
  const PotentialAnomaly(this.conditionKey, this.sensorKey, this.type);
  final String conditionKey;
  final String sensorKey;
  final SensorAnomalyType type;
}

/// حالة زالت بتأكيد (هامش تخلّف + عدة قراءات) — يُعلَّم تنبيهها محلولاً.
class RecoveredCondition {
  const RecoveredCondition({
    required this.dedupeKey,
    required this.conditionKey,
    required this.note,
  });

  final String dedupeKey;
  final String conditionKey;
  final String note;

  @override
  String toString() => 'RecoveredCondition($dedupeKey)';
}

/// ناتج تقييم لقطة واحدة.
class LiveAlertEvaluation {
  const LiveAlertEvaluation({
    this.candidates = const <VehicleNotification>[],
    this.recovered = const <RecoveredCondition>[],
    this.potential = const <PotentialAnomaly>[],
    this.activeConditions = const <String>{},
    this.operatingCondition,
  });

  final List<VehicleNotification> candidates;
  final List<RecoveredCondition> recovered;

  /// شذوذ محتمل: بدأ العدّ ولم يتأكد (حالة "قيد المراقبة" في الواجهة).
  final List<PotentialAnomaly> potential;

  /// كل الحالات النشطة الآن لهذه المركبة (بما فيها داخل هامش التخلّف).
  final Set<String> activeConditions;

  /// ظرف التشغيل المصنّف لهذه اللقطة (null إن تعذّر).
  final OperatingCondition? operatingCondition;
}

class _Point {
  const _Point(this.at, this.value);
  final DateTime at;
  final double value;
}

class _LiveState {
  final Map<_LiveRule, int> counters = <_LiveRule, int>{};
  final Set<_LiveRule> active = <_LiveRule>{};
  final Map<_LiveRule, int> exitCounters = <_LiveRule, int>{};
  DateTime? lastAt;
  String? lastVoltageKey;
  DateTime? runningSince;

  /// آخر قيمة مقبولة لكل حساس (لكشف القفزات غير المعقولة).
  final Map<String, _Point> lastAccepted = <String, _Point>{};

  /// قراءات خارج النطاق الفيزيائي المتتالية لكل حساس.
  final Map<String, int> outOfRange = <String, int>{};
  final Set<String> dataQualityActive = <String>{};

  /// نوافذ زمنية قصيرة لقواعد الاتجاه/التذبذب.
  final Map<String, List<_Point>> windows = <String, List<_Point>>{};

  final Map<String, int> baselineCounters = <String, int>{};
  final Map<String, int> baselineExit = <String, int>{};
  final Set<String> baselineActive = <String>{};

  /// القيمة المقبولة السابقة لكل حساس (للعرض: "القيمة السابقة").
  final Map<String, double> previousAccepted = <String, double>{};

  /// بداية ثبات القيمة لكل مفتاح مراقَب + مدى الدوران خلال الثبات.
  final Map<String,
          ({DateTime since, double value, double rpmMin, double rpmMax})>
      frozen = <String,
          ({DateTime since, double value, double rpmMin, double rpmMax})>{};
  final Set<String> frozenActive = <String>{};
  LiveSample? previousSample;
}

/// مقيّم حيّ بحالة لكل مركبة: يعدّ اللقطات المتتالية التي تحقق كل قاعدة.
///
/// - لقطة لا تحتوي القيمة المطلوبة (لم تُقرأ) أو لا تحقق شرط القاعدة
///   تُصفّر عدّاد تلك القاعدة: "متتالية" تعني متتالية فعلاً.
/// - فجوة زمنية أكبر من [maxSampleGap] بين لقطتين تُصفّر كل العدّادات.
/// - تغيّر مصدر الجهد (battery_v ↔ control_voltage_v) يُصفّر قواعد الجهد،
///   لأن المصدرين ليسا متطابقين.
/// - بعد بلوغ العدد المطلوب يُعاد المرشّح مع كل لقطة ما دام الشرط قائماً؛
///   `NotificationCenter` يمنع التكرار (تهدئة + "الحالة قائمة").
/// - **التحقق من القراءة**: قيمة خارج النطاق الفيزيائي للحساس، أو قفزة غير
///   معقولة عن القراءة السابقة خلال ثوانٍ، تُعامل كقراءة مفقودة.
/// - **التعافي مع هامش تخلّف**: القاعدة النشطة لا تُعدّ زائلة إلا بعد
///   [AlertThresholds.recoverySamplesRequired] قراءات متتالية على الجانب
///   الآمن من حد خروج أدنى من حد الدخول — فلا يتذبذب التنبيه حول الحد.
///   الزوال يُعاد في [LiveAlertEvaluation.recovered].
class LiveAlertEvaluator {
  LiveAlertEvaluator({
    this.thresholds = const AlertThresholds(),
    this.maxSampleGap = const Duration(seconds: 30),
    this.thresholdsFor,
    this.thresholdSourceFor,
  });

  /// مصدر الحدود لكل مركبة (`generic`/`manufacturer`/`ai`/`user`) — يُرفق
  /// بتفاصيل الشذوذ حتى يعرف المستخدم من أين جاء "النطاق المتوقع".
  final String Function(String vehicleId)? thresholdSourceFor;

  static const OperatingConditionClassifier _classifier =
      OperatingConditionClassifier();

  /// مدة الثبات التام التي تجعل القيمة "عالقة" (مع تغيّر الدوران).
  static const Duration frozenAfter = Duration(seconds: 90);

  /// مدة الدوران التي يُتوقع بعدها بلوغ حرارة التشغيل.
  static const Duration warmUpExpected = Duration(minutes: 15);

  final AlertThresholds thresholds;
  final Duration maxSampleGap;

  /// حدود خاصة بكل مركبة (يضبطها المستخدم أو يوفرها الخادم)؛ null = العامة.
  final AlertThresholds? Function(String vehicleId)? thresholdsFor;
  final Map<String, _LiveState> _states = <String, _LiveState>{};

  static const Duration _trendWindow = Duration(seconds: 60);
  static const Duration _fuelWindow = Duration(minutes: 5);

  /// النطاق الفيزيائي المعقول لكل حساس (خارجه = قراءة غير صالحة).
  static const Map<String, (double, double)> plausibleRanges =
      <String, (double, double)>{
    HealthSensorKeys.coolant: (-40, 200),
    HealthSensorKeys.oilTemperature: (-40, 210),
    HealthSensorKeys.battery: (6, 18),
    HealthSensorKeys.controlVoltage: (6, 18),
    HealthSensorKeys.fuelLevel: (0, 100),
    HealthSensorKeys.rpm: (0, 9000),
    HealthSensorKeys.speed: (0, 255),
    HealthSensorKeys.fuelPressure: (0, 765),
    HealthSensorKeys.fuelRailPressure: (0, 655350),
  };

  /// أقصى تغيّر معقول بين قراءتين متقاربتين (≤ 15 ث).
  static const Map<String, double> _maxStep = <String, double>{
    HealthSensorKeys.coolant: 25,
    HealthSensorKeys.oilTemperature: 25,
    HealthSensorKeys.battery: 4,
    HealthSensorKeys.controlVoltage: 4,
    HealthSensorKeys.fuelLevel: 30,
  };

  /// تصفير الحالة (عند إيقاف القراءة الحية أو تغيير المركبة).
  void reset([String? vehicleId]) {
    if (vehicleId == null) {
      _states.clear();
    } else {
      _states.remove(vehicleId);
    }
  }

  /// إعادة تسليح التعافي بعد إعادة الاتصال: الحالات التي ما زالت غير
  /// محلولة في مركز الإشعارات تُعلَّم نشطة، فتُرصد عودتها للطبيعي بالقراءات
  /// الجديدة (بدل أن تبقى معلّقة للأبد). مفاتيح مجهولة تُتجاهل.
  void markActive(String vehicleId, Iterable<String> dedupeKeys) {
    final state = _states.putIfAbsent(vehicleId, _LiveState.new);
    for (final key in dedupeKeys) {
      final rule = _LiveRule.byDedupeKey(key);
      if (rule != null) {
        state.active.add(rule);
      } else if (key.startsWith('baseline:local:')) {
        state.baselineActive.add(key.substring('baseline:local:'.length));
      } else if (key.startsWith('sensor:implausible:')) {
        state.dataQualityActive
            .add(key.substring('sensor:implausible:'.length));
      } else if (key.startsWith('sensor:frozen:')) {
        state.frozenActive.add(key.substring('sensor:frozen:'.length));
      }
    }
  }

  List<VehicleNotification> evaluate(String vehicleId, LiveSample sample) =>
      evaluateDetailed(vehicleId, sample).candidates;

  /// تقييم لقطة مع حالات التعافي. [baseline] مقارنة خط الأساس المحلي
  /// لنفس اللقطة (من `BaselineController.preliminary`) إن توفرت.
  LiveAlertEvaluation evaluateDetailed(
    String vehicleId,
    LiveSample sample, {
    List<PreliminaryComparisonItem> baseline =
        const <PreliminaryComparisonItem>[],
  }) {
    final t = thresholdsFor?.call(vehicleId) ?? thresholds;
    final state = _states.putIfAbsent(vehicleId, _LiveState.new);
    final last = state.lastAt;
    if (last != null && sample.at.difference(last).abs() > maxSampleGap) {
      state.counters.clear();
      state.exitCounters.clear();
      state.windows.clear();
      state.lastAccepted.clear();
      state.baselineCounters.clear();
      state.baselineExit.clear();
      state.runningSince = null;
      state.frozen.clear();
      state.previousSample = null;
    }
    state.lastAt = sample.at;

    final at = sample.at.toUtc();
    final values = _validated(state, sample, at);
    final required = t._required;
    final requiredCritical = t._requiredCritical;
    final emitted = <_LiveRule>[];
    final recovered = <RecoveredCondition>[];
    final extras = <VehicleNotification>[];
    final potentialRules = <_LiveRule>[];
    final validatedSample = LiveSample(at: at, values: values);
    final condition = _classifier
        .classify(validatedSample, previous: state.previousSample)
        .condition;
    state.previousSample = validatedSample;

    /// [met]: الشرط متحقق (null = غير قابل للتقييم في هذه اللقطة).
    /// [cleared]: القيمة على الجانب الآمن من حد الخروج (للتعافي).
    bool step(_LiveRule rule, bool? met,
        {bool? cleared, int? need, String note = ''}) {
      final needed = need ?? required;
      if (met == true) {
        final next = (state.counters[rule] ?? 0) + 1;
        state.counters[rule] = next > needed ? needed : next;
        state.exitCounters.remove(rule);
        if (next >= needed) {
          state.active.add(rule);
          emitted.add(rule);
          return true;
        }
        if (!state.active.contains(rule)) potentialRules.add(rule);
        return false;
      }
      state.counters.remove(rule);
      if (state.active.contains(rule)) {
        if (cleared == true) {
          final exits = (state.exitCounters[rule] ?? 0) + 1;
          state.exitCounters[rule] = exits;
          if (exits >= t._recovery) {
            state.active.remove(rule);
            state.exitCounters.remove(rule);
            recovered.add(RecoveredCondition(
              dedupeKey: rule.dedupeKey,
              conditionKey: rule.conditionKey,
              note: note,
            ));
          }
        } else {
          state.exitCounters.remove(rule);
        }
      }
      return false;
    }

    final rpm = values[HealthSensorKeys.rpm];
    final speed = values[HealthSensorKeys.speed];
    final engineResting = rpm == null || rpm == 0;
    final engineRunning = rpm != null && rpm >= t.runningRpmMin;

    // ---- حرارة سائل التبريد: معتاد ← مرتفع ← حرج، وارتفاع سريع ----
    final coolant = values[HealthSensorKeys.coolant];
    final coolantNote = coolant == null
        ? ''
        : 'عادت حرارة سائل التبريد إلى ${_fmt(coolant, 0)}°م.';
    step(_LiveRule.coolantCritical,
        coolant == null ? null : coolant >= t.coolantCriticalC,
        cleared: coolant == null ? null : coolant < t.coolantCriticalC - 4,
        need: requiredCritical,
        note: coolantNote);
    step(_LiveRule.coolantHigh,
        coolant == null ? null : coolant >= t.coolantHighC,
        cleared: coolant == null ? null : coolant < t.coolantHighC - 4,
        note: coolantNote);
    step(_LiveRule.coolantWarn,
        coolant == null ? null : coolant >= t.coolantWarnC,
        cleared: coolant == null ? null : coolant < t.coolantWarnC - 4,
        note: coolantNote);
    final coolantWindow =
        _window(state, HealthSensorKeys.coolant, at, coolant, _trendWindow);
    double? coolantRise;
    double? coolantWindowMin;
    if (coolant != null && coolantWindow.length >= 3) {
      coolantWindowMin = coolantWindow.map((p) => p.value).reduce(math.min);
      coolantRise = coolant - coolantWindowMin;
    }
    step(
      _LiveRule.coolantRising,
      coolant == null || coolantRise == null
          ? null
          // النافذة كلها فوق الحد: لا يُحتسب الإحماء الطبيعي من البرودة.
          : coolantWindowMin! >= t.coolantRiseFloorC &&
              coolantRise >= t.coolantRiseC &&
              _nonDecreasing(coolantWindow, 3),
      cleared: coolantRise == null ? null : coolantRise < t.coolantRiseC / 3,
      note: 'استقرت حرارة سائل التبريد.',
    );
    step(
      _LiveRule.coolantSensorFault,
      coolant == null || rpm == null ? null : coolant <= -39.5 && rpm > 0,
      cleared: coolant == null ? null : coolant > -39,
      note: 'عاد حساس حرارة سائل التبريد يرسل قراءات معقولة.',
    );

    // ---- الجهد: battery_v (قياس المحوّل) وإلا control_voltage_v (ECU) ----
    String? voltageKey;
    double? voltage;
    if (values.containsKey(HealthSensorKeys.battery)) {
      voltageKey = HealthSensorKeys.battery;
      voltage = values[HealthSensorKeys.battery];
    } else if (values.containsKey(HealthSensorKeys.controlVoltage)) {
      voltageKey = HealthSensorKeys.controlVoltage;
      voltage = values[HealthSensorKeys.controlVoltage];
    } else if (sample.has(HealthSensorKeys.battery)) {
      voltageKey = HealthSensorKeys.battery;
    } else if (sample.has(HealthSensorKeys.controlVoltage)) {
      voltageKey = HealthSensorKeys.controlVoltage;
    }
    if (voltageKey != null &&
        state.lastVoltageKey != null &&
        voltageKey != state.lastVoltageKey) {
      for (final rule in _LiveRule.voltageRules) {
        state.counters.remove(rule);
        state.exitCounters.remove(rule);
      }
      state.windows.remove('voltage');
    }
    if (voltageKey != null) state.lastVoltageKey = voltageKey;

    final voltageNote =
        voltage == null ? '' : 'عاد الجهد إلى ${_fmt(voltage, 1)} فولت.';
    step(
      _LiveRule.batteryCriticalResting,
      voltage == null || !engineResting
          ? (voltage == null ? null : false)
          : voltage < t.criticalBatteryRestingV,
      cleared: voltage == null || !engineResting
          ? null
          : voltage >= t.criticalBatteryRestingV + 0.3,
      note: voltageNote,
    );
    step(
      _LiveRule.batteryLowResting,
      voltage == null ? null : engineResting && voltage < t.lowBatteryRestingV,
      cleared: voltage == null || !engineResting
          ? null
          : voltage >= t.lowBatteryRestingV + 0.3,
      note: voltageNote,
    );
    step(
      _LiveRule.chargingLowRunning,
      voltage == null ? null : engineRunning && voltage < t.chargingLowRunningV,
      cleared: voltage == null || !engineRunning
          ? null
          : voltage >= t.chargingLowRunningV + 0.3,
      note: voltageNote,
    );
    step(
      _LiveRule.voltageHigh,
      voltage == null ? null : engineRunning && voltage > t.highVoltageV,
      cleared: voltage == null || !engineRunning
          ? null
          : voltage <= t.highVoltageV - 0.3,
      note: voltageNote,
    );
    // التذبذب يُقيَّم فقط بعد 30 ث من الدوران المتواصل (تجاوز هبوط بدء
    // التشغيل ثم صعود المولد)، ويتطلب تأرجحاً فعلياً (عدة انعكاسات) لا
    // مجرد انتقال بين مستويين كما تفعل أنظمة الشحن الذكية.
    if (!engineRunning) {
      state.runningSince = null;
    } else {
      state.runningSince ??= at;
    }
    final settled = engineRunning &&
        at.difference(state.runningSince!) >= const Duration(seconds: 30);
    final voltageWindow = _window(
        state, 'voltage', at, settled ? voltage : null, _trendWindow,
        clearOnNull: !settled);
    double? voltageRange;
    var voltageReversals = 0;
    if (settled && voltageWindow.length >= 6) {
      final vs = voltageWindow.map((p) => p.value).toList();
      voltageRange = vs.reduce(math.max) - vs.reduce(math.min);
      voltageReversals = _reversals(vs, 0.3);
    }
    step(
      _LiveRule.voltageFluctuation,
      voltageRange == null
          ? null
          : voltageRange >= t.voltageFluctuationV && voltageReversals >= 3,
      cleared: voltageRange == null ? null : voltageRange < 0.6,
      need: 1,
      note: 'استقر الجهد أثناء الدوران.',
    );

    // ---- الوقود ----
    final fuel = values[HealthSensorKeys.fuelLevel];
    final fuelNote = fuel == null ? '' : 'مستوى الوقود الآن ${_fmt(fuel, 0)}٪.';
    step(
        _LiveRule.fuelCritical, fuel == null ? null : fuel <= t.criticalFuelPct,
        cleared: fuel == null ? null : fuel > t.criticalFuelPct + 3,
        note: fuelNote);
    step(_LiveRule.fuelLow, fuel == null ? null : fuel <= t.lowFuelPct,
        cleared: fuel == null ? null : fuel > t.lowFuelPct + 3, note: fuelNote);
    final fuelWindow =
        _window(state, HealthSensorKeys.fuelLevel, at, fuel, _fuelWindow);
    double? fuelDrop;
    if (fuel != null && fuelWindow.length >= 4) {
      // مقارنة وسيط آخر 3 قراءات بأقدم قراءة في النافذة: هبوط مؤكد بعدة
      // قراءات، لا قراءة متأرجحة واحدة.
      final recent = fuelWindow
          .sublist(fuelWindow.length - 3)
          .map((p) => p.value)
          .toList()
        ..sort();
      fuelDrop = fuelWindow.first.value - recent[1];
    }
    step(
      _LiveRule.fuelDrop,
      fuelDrop == null ? null : fuelDrop >= t.fuelDropPct,
      cleared: fuelDrop == null ? null : fuelDrop < t.fuelDropPct / 3,
      need: 1,
      note: fuelNote,
    );

    // ---- حرارة الزيت ----
    final oil = values[HealthSensorKeys.oilTemperature];
    final oilNote =
        oil == null ? '' : 'عادت حرارة الزيت إلى ${_fmt(oil, 0)}°م.';
    step(_LiveRule.oilCritical, oil == null ? null : oil >= t.oilTempCriticalC,
        cleared: oil == null ? null : oil < t.oilTempCriticalC - 5,
        need: requiredCritical,
        note: oilNote);
    step(_LiveRule.oilHigh, oil == null ? null : oil >= t.oilTempHighC,
        cleared: oil == null ? null : oil < t.oilTempHighC - 5, note: oilNote);

    // ---- دورات المحرك ----
    step(_LiveRule.rpmOverRev, rpm == null ? null : rpm >= t.overRevRpm,
        cleared: rpm == null ? null : rpm < t.overRevRpm - 300,
        need: requiredCritical,
        note: 'عادت دورات المحرك إلى ${_fmt(rpm ?? 0, 0)} د/د.');
    final idle = rpm != null &&
        rpm > 300 &&
        speed != null &&
        speed == 0 &&
        coolant != null &&
        coolant >= 70;
    step(
      _LiveRule.idleHigh,
      !idle
          ? (rpm == null || speed == null ? null : false)
          : rpm >= t.highIdleRpm,
      cleared: !idle ? null : rpm < t.highIdleRpm - 300,
      need: required + 2,
      note: 'عادت دورات الخمول إلى ${_fmt(rpm ?? 0, 0)} د/د.',
    );
    final idleWindow = _window(
        state, 'idle_rpm', at, idle ? rpm : null, _trendWindow,
        clearOnNull: !idle);
    double? idleRange;
    if (idle && idleWindow.length >= 5) {
      final rs = idleWindow.map((p) => p.value);
      idleRange = rs.reduce(math.max) - rs.reduce(math.min);
    }
    step(
      _LiveRule.idleUnstable,
      idleRange == null ? null : idleRange >= t.idleInstabilityRpm,
      cleared: idleRange == null ? null : idleRange < 150,
      need: 1,
      note: 'استقرت دورات الخمول.',
    );

    // ---- ضغط الوقود (فقط إن أبلغت المركبة عنه) ----
    final fuelPressureKey =
        values.containsKey(HealthSensorKeys.fuelRailPressure)
            ? HealthSensorKeys.fuelRailPressure
            : values.containsKey(HealthSensorKeys.fuelPressure)
                ? HealthSensorKeys.fuelPressure
                : null;
    final fuelPressure =
        fuelPressureKey == null ? null : values[fuelPressureKey];
    step(
      _LiveRule.fuelPressureZero,
      fuelPressure == null ? null : engineRunning && fuelPressure <= 0,
      cleared: fuelPressure == null ? null : fuelPressure > 0,
      note: 'عاد ضغط الوقود يُبلَّغ بقيمة موجبة.',
    );

    // تذبذب ضغط الوقود في خمول ساخن مستقر (معامل اختلاف كبير) — حد محافظ.
    final warmIdle = condition == OperatingCondition.idle &&
        coolant != null &&
        coolant >= 70 &&
        speed != null &&
        speed == 0;
    final pressureWindow = _window(state, 'fuel_pressure', at,
        warmIdle ? fuelPressure : null, _trendWindow,
        clearOnNull: !warmIdle);
    double? pressureCv;
    if (warmIdle && pressureWindow.length >= 8) {
      final ps = pressureWindow.map((p) => p.value).toList();
      final mean = ps.reduce((a, b) => a + b) / ps.length;
      if (mean > 0) {
        final variance =
            ps.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
                ps.length;
        pressureCv = math.sqrt(variance) / mean;
      }
    }
    step(
      _LiveRule.fuelPressureUnstable,
      pressureCv == null ? null : pressureCv >= 0.25,
      cleared: pressureCv == null ? null : pressureCv < 0.1,
      need: 1,
      note: 'استقر ضغط الوقود في الخمول.',
    );

    // ---- حرارة التشغيل لا تُبلَغ (منظّم حرارة عالق مفتوحاً غالباً) ----
    final ambient = values[HealthSensorKeys.ambientAir];
    final runningFor = engineRunning && state.runningSince != null
        ? at.difference(state.runningSince!)
        : Duration.zero;
    step(
      _LiveRule.thermostat,
      coolant == null || !engineRunning
          ? null
          : runningFor >= warmUpExpected &&
              coolant < 70 &&
              (ambient == null || ambient > -15),
      cleared: coolant == null ? null : coolant >= 75,
      note: coolantNote,
    );

    // ---- تعديلات الوقود: فقط والمحرك ساخن وفي خمول/سير مستقر ----
    final trimsEvaluable = engineRunning &&
        coolant != null &&
        coolant >= 70 &&
        (condition == OperatingCondition.idle ||
            condition == OperatingCondition.cruise);
    final ltfts = <double>[
      if (values[HealthSensorKeys.ltft] != null) values[HealthSensorKeys.ltft]!,
      if (values[HealthSensorKeys.ltft2] != null)
        values[HealthSensorKeys.ltft2]!,
    ];
    final sums = <double>[
      if (values[HealthSensorKeys.ltft] != null)
        values[HealthSensorKeys.ltft]! + (values[HealthSensorKeys.stft] ?? 0),
      if (values[HealthSensorKeys.ltft2] != null)
        values[HealthSensorKeys.ltft2]! + (values[HealthSensorKeys.stft2] ?? 0),
    ];
    final maxLtft = ltfts.isEmpty ? null : ltfts.reduce(math.max);
    final minLtft = ltfts.isEmpty ? null : ltfts.reduce(math.min);
    final maxSum = sums.isEmpty ? null : sums.reduce(math.max);
    final minSum = sums.isEmpty ? null : sums.reduce(math.min);
    bool? when(bool evaluable, double? v, bool Function(double) test) =>
        !evaluable || v == null ? null : test(v);
    final trimNote = 'عادت تعديلات الوقود إلى نطاق معتدل.';
    step(_LiveRule.trimLeanSevere, when(trimsEvaluable, maxSum, (v) => v >= 25),
        cleared: when(trimsEvaluable, maxSum, (v) => v < 15),
        need: required + 2,
        note: trimNote);
    step(_LiveRule.trimLean, when(trimsEvaluable, maxLtft, (v) => v >= 15),
        cleared: when(trimsEvaluable, maxLtft, (v) => v < 10),
        need: required + 2,
        note: trimNote);
    step(
        _LiveRule.trimRichSevere, when(trimsEvaluable, minSum, (v) => v <= -25),
        cleared: when(trimsEvaluable, minSum, (v) => v > -15),
        need: required + 2,
        note: trimNote);
    step(_LiveRule.trimRich, when(trimsEvaluable, minLtft, (v) => v <= -15),
        cleared: when(trimsEvaluable, minLtft, (v) => v > -10),
        need: required + 2,
        note: trimNote);

    // ---- علاقة غير متسقة: المحرك يدور وتدفق الهواء يُبلَّغ صفراً تقريباً ----
    final maf = values[HealthSensorKeys.maf];
    step(
      _LiveRule.mafNoFlow,
      maf == null || rpm == null ? null : rpm >= t.runningRpmMin && maf <= 0.5,
      cleared: maf == null ? null : maf > 1.5,
      note: 'عاد تدفق الهواء يُبلَّغ بقيم متسقة مع دوران المحرك.',
    );

    // ---- قيم عالقة: ثبات تام مع تغيّر الدوران ----
    extras.addAll(_evaluateFrozen(state, vehicleId, at, values, rpm,
        engineRunning, recovered, condition));

    // ---- انحراف عن خط الأساس المحلي لنفس ظرف التشغيل ----
    extras.addAll(_evaluateBaseline(
        state, vehicleId, at, baseline, required, t._recovery, recovered));

    // ---- جودة البيانات: قراءات خارج النطاق الفيزيائي ----
    for (final entry in state.outOfRange.entries) {
      if (entry.value >= required && state.dataQualityActive.add(entry.key)) {
        extras.add(_dataQuality(vehicleId, at, entry.key, sample[entry.key]));
      }
    }
    for (final key in state.dataQualityActive.toList()) {
      if ((state.outOfRange[key] ?? 0) == 0 && values.containsKey(key)) {
        state.dataQualityActive.remove(key);
        recovered.add(RecoveredCondition(
          dedupeKey: 'sensor:implausible:$key',
          conditionKey: 'data_quality:$key',
          note: 'عاد الحساس يرسل قراءات ضمن نطاقه.',
        ));
      }
    }

    // الأشد فقط داخل كل حالة.
    final strongest = <String, _LiveRule>{};
    for (final rule in emitted) {
      final current = strongest[rule.conditionKey];
      if (current == null || rule.severity.rank > current.severity.rank) {
        strongest[rule.conditionKey] = rule;
      }
    }
    String sensorOf(_LiveRule rule) =>
        rule.sensorKey ??
        (_LiveRule.voltageRules.contains(rule)
            ? (voltageKey ?? HealthSensorKeys.battery)
            : (fuelPressureKey ?? HealthSensorKeys.fuelPressure));
    final source = thresholdSourceFor?.call(vehicleId) ?? 'generic';
    final out = <VehicleNotification>[
      for (final rule in emitted)
        if (identical(strongest[rule.conditionKey], rule))
          _withAnomaly(
            _build(rule, vehicleId, at, values, t,
                voltageKey: voltageKey,
                voltage: voltage,
                coolantRise: coolantRise,
                voltageRange: voltageRange,
                fuelDrop: fuelDrop,
                idleRange: idleRange,
                fuelPressureKey: fuelPressureKey,
                trimValue: rule.type == SensorAnomalyType.aboveRange
                    ? (rule == _LiveRule.trimLeanSevere ? maxSum : maxLtft)
                    : (rule == _LiveRule.trimRichSevere ? minSum : minLtft),
                pressureCv: pressureCv,
                runningFor: runningFor),
            rule: rule,
            sensorKey: sensorOf(rule),
            values: values,
            state: state,
            thresholds: t,
            condition: condition,
            rangeSource: source,
          ),
      ...extras,
    ];
    final potential = <PotentialAnomaly>[
      for (final rule in potentialRules)
        if (!state.active.any((r) => r.conditionKey == rule.conditionKey))
          PotentialAnomaly(rule.conditionKey, sensorOf(rule), rule.type),
    ];
    return LiveAlertEvaluation(
      candidates: out,
      recovered: recovered,
      potential: potential,
      activeConditions: <String>{
        for (final rule in state.active) rule.conditionKey,
        for (final key in state.baselineActive) 'baseline:$key',
        for (final key in state.dataQualityActive) 'data_quality:$key',
        for (final key in state.frozenActive) 'frozen:$key',
      },
      operatingCondition: condition,
    );
  }

  /// النطاق المتوقع لقاعدة (حد "الطبيعي" الذي تجاوزته القراءة) حين يُعرف.
  static (double?, double?) _expectedRangeFor(
      _LiveRule rule, AlertThresholds t, Map<String, double> values) {
    switch (rule) {
      case _LiveRule.coolantWarn:
      case _LiveRule.coolantHigh:
      case _LiveRule.coolantCritical:
        return (null, t.coolantWarnC);
      case _LiveRule.thermostat:
        return (70, null);
      case _LiveRule.batteryLowResting:
      case _LiveRule.batteryCriticalResting:
        return (t.lowBatteryRestingV, null);
      case _LiveRule.chargingLowRunning:
      case _LiveRule.voltageHigh:
        return (t.chargingLowRunningV, t.highVoltageV);
      case _LiveRule.fuelLow:
      case _LiveRule.fuelCritical:
        return (t.lowFuelPct, null);
      case _LiveRule.oilHigh:
      case _LiveRule.oilCritical:
        return (null, t.oilTempHighC);
      case _LiveRule.rpmOverRev:
        return (null, t.overRevRpm);
      case _LiveRule.idleHigh:
        return (null, t.highIdleRpm);
      case _LiveRule.trimLean:
      case _LiveRule.trimRich:
        return (-10, 10);
      case _LiveRule.trimLeanSevere:
      case _LiveRule.trimRichSevere:
        return (-15, 15);
      case _LiveRule.mafNoFlow:
        return (1.5, null);
      case _LiveRule.fuelPressureZero:
        return (0.01, null);
      case _LiveRule.coolantRising:
      case _LiveRule.coolantSensorFault:
      case _LiveRule.voltageFluctuation:
      case _LiveRule.fuelDrop:
      case _LiveRule.idleUnstable:
      case _LiveRule.fuelPressureUnstable:
        return (null, null);
    }
  }

  static double? _deviationFrom(double? value, double? min, double? max) {
    if (value == null) return null;
    if (max != null && value > max) return value - max;
    if (min != null && value < min) return min - value;
    return null;
  }

  VehicleNotification _withAnomaly(
    VehicleNotification n, {
    required _LiveRule rule,
    required String sensorKey,
    required Map<String, double> values,
    required _LiveState state,
    required AlertThresholds thresholds,
    required OperatingCondition condition,
    required String rangeSource,
  }) {
    final (min, max) = _expectedRangeFor(rule, thresholds, values);
    final current = n.sensorValue?.toDouble() ?? values[sensorKey];
    return n.copyWith(
      anomaly: SensorAnomalyDetails(
        sensorKey: sensorKey,
        type: rule.type,
        pid: PidCatalog.byKey(sensorKey)?.pid,
        expectedMin: min,
        expectedMax: max,
        previousValue: state.previousAccepted[sensorKey],
        deviation: _deviationFrom(current, min, max),
        operatingCondition: condition.label,
        rangeSource: min == null && max == null
            ? null
            : (rule == _LiveRule.trimLean ||
                    rule == _LiveRule.trimRich ||
                    rule == _LiveRule.trimLeanSevere ||
                    rule == _LiveRule.trimRichSevere ||
                    rule == _LiveRule.mafNoFlow ||
                    rule == _LiveRule.thermostat ||
                    rule == _LiveRule.fuelPressureZero)
                ? 'generic'
                : rangeSource,
      ),
      relatedConditionKeys: dtcConditionKeysFor(rule.conditionKey),
    );
  }

  /// قيم ثابتة تماماً لمدة [frozenAfter] بينما يتغيّر الدوران بوضوح (≥ 600
  /// د/د) — "قيمة عالقة محتملة". لا يُحكم بعطل الحساس: قد يكون الإبلاغ نفسه.
  List<VehicleNotification> _evaluateFrozen(
    _LiveState state,
    String vehicleId,
    DateTime at,
    Map<String, double> values,
    double? rpm,
    bool engineRunning,
    List<RecoveredCondition> recovered,
    OperatingCondition condition,
  ) {
    final out = <VehicleNotification>[];
    for (final key in kFrozenWatchKeys) {
      final value = values[key];
      if (value == null) continue;
      final track = state.frozen[key];
      if (!engineRunning || rpm == null) {
        state.frozen.remove(key);
        continue;
      }
      if (track == null || track.value != value) {
        state.frozen[key] = (since: at, value: value, rpmMin: rpm, rpmMax: rpm);
        if (state.frozenActive.remove(key)) {
          recovered.add(RecoveredCondition(
            dedupeKey: 'sensor:frozen:$key',
            conditionKey: 'frozen:$key',
            note: 'عادت قيمة ${HealthSensorKeys.label(key)} تتغيّر.',
          ));
        }
        continue;
      }
      final updated = (
        since: track.since,
        value: track.value,
        rpmMin: math.min(track.rpmMin, rpm),
        rpmMax: math.max(track.rpmMax, rpm),
      );
      state.frozen[key] = updated;
      if (at.difference(updated.since) >= frozenAfter &&
          updated.rpmMax - updated.rpmMin >= 600 &&
          state.frozenActive.add(key)) {
        out.add(_frozenCandidate(vehicleId, at, key, updated.value,
            at.difference(updated.since), condition));
      }
    }
    return out;
  }

  VehicleNotification _frozenCandidate(String vehicleId, DateTime at,
      String key, double value, Duration span, OperatingCondition condition) {
    final label = HealthSensorKeys.label(key);
    final unit = HealthSensorKeys.unit(key);
    return VehicleNotification(
      id: _newId('frozen-$key', vehicleId, at),
      vehicleId: vehicleId,
      type: VehicleNotificationType.abnormalReading,
      severity: NotificationSeverity.low,
      title: 'قيمة ثابتة بشكل مريب: $label',
      body: 'بقيت قراءة $label عند ${_fmt(value, 2)} $unit تماماً لمدة '
          '${span.inSeconds} ثانية بينما تغيّر دوران المحرك بأكثر من 600 '
          'د/د. هذه القراءة تتغيّر عادةً مع الحمل، فثباتها قد يعني أن القيمة '
          'لا تُحدَّث (الحساس أو الإبلاغ عنه أو الاتصال) — ليس بالضرورة عطلاً '
          'في الحساس نفسه.',
      createdAt: at,
      dedupeKey: 'sensor:frozen:$key',
      origin: NotificationOrigin.local,
      conditionKey: 'frozen:$key',
      sensorValue: value,
      sensorUnit: unit,
      recommendation: 'راقب القراءة؛ إن استمر الثبات فاطلب فحص الحساس '
          'وتوصيلاته.',
      link: NotificationLink(kind: NotificationLinkKind.sensor, ref: key),
      anomaly: SensorAnomalyDetails(
        sensorKey: key,
        type: SensorAnomalyType.frozen,
        pid: PidCatalog.byKey(key)?.pid,
        operatingCondition: condition.label,
      ),
      relatedConditionKeys: dtcConditionKeysFor('frozen:$key'),
    );
  }

  /// القيم الصالحة فقط: خارج النطاق الفيزيائي أو قفزة غير معقولة خلال
  /// ثوانٍ = قراءة مفقودة لهذه اللقطة.
  Map<String, double> _validated(
      _LiveState state, LiveSample sample, DateTime at) {
    final out = <String, double>{};
    for (final entry in sample.values.entries) {
      final value = entry.value.toDouble();
      if (!value.isFinite) continue;
      final range = plausibleRanges[entry.key];
      if (range != null && (value < range.$1 || value > range.$2)) {
        state.outOfRange[entry.key] = (state.outOfRange[entry.key] ?? 0) + 1;
        continue;
      }
      state.outOfRange.remove(entry.key);
      final step = _maxStep[entry.key];
      final previous = state.lastAccepted[entry.key];
      if (previous != null) state.previousAccepted[entry.key] = previous.value;
      state.lastAccepted[entry.key] = _Point(at, value);
      if (step != null &&
          previous != null &&
          at.difference(previous.at).abs() <= const Duration(seconds: 15) &&
          (value - previous.value).abs() > step) {
        // قفزة غير مؤكدة: لا تُحتسب هذه القراءة، وتصبح مرجع المقارنة التالية
        // (تحوّل حقيقي في المستوى يتأكد في اللقطة التالية).
        continue;
      }
      out[entry.key] = value;
    }
    return out;
  }

  /// نافذة زمنية لقيم حساس (تُضاف [value] إن وُجدت).
  List<_Point> _window(
      _LiveState state, String key, DateTime at, double? value, Duration span,
      {bool clearOnNull = false}) {
    final list = state.windows.putIfAbsent(key, () => <_Point>[]);
    if (value == null) {
      if (clearOnNull) list.clear();
      return list;
    }
    list.add(_Point(at, value));
    list.removeWhere((p) => at.difference(p.at) > span);
    return list;
  }

  /// عدد مرات انعكاس الاتجاه (صعود↔هبوط) بتغيّرات أكبر من [minDelta].
  static int _reversals(List<double> values, double minDelta) {
    var reversals = 0;
    int? direction;
    var anchor = values.first;
    for (final value in values.skip(1)) {
      final delta = value - anchor;
      if (delta.abs() < minDelta) continue;
      final next = delta > 0 ? 1 : -1;
      if (direction != null && next != direction) reversals++;
      direction = next;
      anchor = value;
    }
    return reversals;
  }

  static bool _nonDecreasing(List<_Point> window, int last) {
    if (window.length < last) return false;
    final tail = window.sublist(window.length - last);
    for (var i = 1; i < tail.length; i++) {
      if (tail[i].value < tail[i - 1].value) return false;
    }
    return true;
  }

  List<VehicleNotification> _evaluateBaseline(
    _LiveState state,
    String vehicleId,
    DateTime at,
    List<PreliminaryComparisonItem> items,
    int required,
    int recovery,
    List<RecoveredCondition> recovered,
  ) {
    final out = <VehicleNotification>[];
    final seen = <String>{};
    for (final item in items) {
      final z = item.zScore;
      final key = item.sensorKey;
      // مرجع كافٍ فقط: عينات كثيرة على أكثر من يوم.
      if (z == null || item.sampleCount < 30 || item.distinctDays < 2) {
        continue;
      }
      seen.add(key);
      if (z.abs() >= 4) {
        state.baselineExit.remove(key);
        final next = (state.baselineCounters[key] ?? 0) + 1;
        state.baselineCounters[key] = next;
        if (next >= required + 2 && state.baselineActive.add(key)) {
          out.add(_baselineCandidate(vehicleId, at, item));
        }
        continue;
      }
      state.baselineCounters.remove(key);
      if (state.baselineActive.contains(key) && z.abs() < 2) {
        final exits = (state.baselineExit[key] ?? 0) + 1;
        state.baselineExit[key] = exits;
        if (exits >= recovery) {
          state.baselineActive.remove(key);
          state.baselineExit.remove(key);
          recovered.add(RecoveredCondition(
            dedupeKey: 'baseline:local:$key',
            conditionKey: 'baseline:$key',
            note: 'عادت القراءة قريبة من خط الأساس الخاص بالمركبة.',
          ));
        }
      } else {
        state.baselineExit.remove(key);
      }
    }
    for (final key in state.baselineCounters.keys.toList()) {
      if (!seen.contains(key)) state.baselineCounters.remove(key);
    }
    return out;
  }

  VehicleNotification _baselineCandidate(
      String vehicleId, DateTime at, PreliminaryComparisonItem item) {
    final label = HealthSensorKeys.label(item.sensorKey);
    final unit = HealthSensorKeys.unit(item.sensorKey);
    final z = item.zScore!;
    final direction = z >= 0 ? 'أعلى' : 'أقل';
    return VehicleNotification(
      id: _newId('baseline-local-${item.sensorKey}', vehicleId, at),
      vehicleId: vehicleId,
      type: VehicleNotificationType.baselineDeviation,
      severity: NotificationSeverity.medium,
      title: 'انحراف عن خط الأساس: $label',
      body: 'قراءة $label (${_fmt(item.currentValue, 1)} $unit) $direction '
          'بوضوح من المعتاد لهذه المركبة في ظرف التشغيل نفسه '
          '(${_fmt(z.abs(), 1)} انحراف معياري عن متوسط '
          '${_fmt(item.referenceMean, 1)} $unit من ${item.sampleCount} قراءة '
          'على ${item.distinctDays} أيام). مقارنة محلية أولية — التحليل '
          'المؤكد على الخادم.',
      createdAt: at,
      dedupeKey: 'baseline:local:${item.sensorKey}',
      origin: NotificationOrigin.local,
      conditionKey: 'baseline:${item.sensorKey}',
      sensorValue: item.currentValue,
      sensorUnit: unit,
      recommendation: 'راقب القراءة؛ إن استمر الانحراف فاطلب فحص النظام '
          'المرتبط بهذا الحساس.',
      link: NotificationLink(
          kind: NotificationLinkKind.baseline, ref: item.sensorKey),
      anomaly: SensorAnomalyDetails(
        sensorKey: item.sensorKey,
        type: SensorAnomalyType.baselineDeviation,
        pid: PidCatalog.byKey(item.sensorKey)?.pid,
        baselineValue: item.referenceMean,
        expectedMin: item.referenceStdDev == null
            ? null
            : item.referenceMean - 2 * item.referenceStdDev!,
        expectedMax: item.referenceStdDev == null
            ? null
            : item.referenceMean + 2 * item.referenceStdDev!,
        deviation: z.abs(),
        operatingCondition: item.condition.label,
        rangeSource: 'baseline',
      ),
    );
  }

  VehicleNotification _dataQuality(
      String vehicleId, DateTime at, String key, num? raw) {
    final label = HealthSensorKeys.label(key);
    return VehicleNotification(
      id: _newId('implausible-$key', vehicleId, at),
      vehicleId: vehicleId,
      type: VehicleNotificationType.abnormalReading,
      severity: NotificationSeverity.low,
      title: 'قراءات غير معقولة: $label',
      body: 'يرسل حساس $label قيماً خارج نطاقه الفيزيائي'
          '${raw == null ? '' : ' (آخرها ${_fmt(raw, 1)})'} لعدة قراءات '
          'متتالية. لا تُستخدم هذه القيم في التنبيهات؛ قد يشير ذلك إلى عطل '
          'في الحساس أو توصيلاته أو إلى قراءة غير مدعومة جيداً.',
      createdAt: at,
      dedupeKey: 'sensor:implausible:$key',
      origin: NotificationOrigin.local,
      conditionKey: 'data_quality:$key',
      recommendation: 'إن استمر ذلك فاطلب فحص الحساس وتوصيلاته.',
      link: NotificationLink(kind: NotificationLinkKind.sensor, ref: key),
      anomaly: SensorAnomalyDetails(
        sensorKey: key,
        type: SensorAnomalyType.invalid,
        pid: PidCatalog.byKey(key)?.pid,
        expectedMin: plausibleRanges[key]?.$1,
        expectedMax: plausibleRanges[key]?.$2,
        rangeSource: 'generic',
      ),
    );
  }

  VehicleNotification _build(
    _LiveRule rule,
    String vehicleId,
    DateTime at,
    Map<String, double> values,
    AlertThresholds t, {
    required String? voltageKey,
    required double? voltage,
    required double? coolantRise,
    required double? voltageRange,
    required double? fuelDrop,
    required double? idleRange,
    required String? fuelPressureKey,
    double? trimValue,
    double? pressureCv,
    Duration runningFor = Duration.zero,
  }) {
    final required = t._required;
    final rpm = values[HealthSensorKeys.rpm];
    final source = voltageKey == null ? '' : voltageSourceNote(voltageKey);
    final voltageLink = voltageKey == null
        ? null
        : NotificationLink(kind: NotificationLinkKind.sensor, ref: voltageKey);

    VehicleNotification make({
      required String idPrefix,
      required VehicleNotificationType type,
      required String title,
      required String body,
      required String system,
      String? recommendation,
      num? value,
      String? unit,
      NotificationLink? link,
    }) {
      return VehicleNotification(
        id: _newId(idPrefix, vehicleId, at),
        vehicleId: vehicleId,
        type: type,
        severity: rule.severity,
        title: title,
        body: body,
        createdAt: at,
        dedupeKey: rule.dedupeKey,
        origin: NotificationOrigin.local,
        link: link,
        conditionKey: rule.conditionKey,
        system: system,
        recommendation: recommendation,
        sensorValue: value,
        sensorUnit: unit,
      );
    }

    const coolantLink = NotificationLink(
        kind: NotificationLinkKind.sensor, ref: HealthSensorKeys.coolant);
    const coolingSystem = 'نظام تبريد المحرك';
    const electrical = 'نظام الشحن والكهرباء';
    switch (rule) {
      case _LiveRule.coolantHigh:
        final coolant = values[HealthSensorKeys.coolant]!;
        return make(
          idPrefix: 'live-coolant',
          type: VehicleNotificationType.highCoolantTemp,
          title: VehicleNotificationType.highCoolantTemp.label,
          body: 'سجّل حساس حرارة سائل التبريد ${_fmt(coolant, 0)}°م في '
              '$required قراءات متتالية، عند أو فوق حد الأمان العام '
              '${_fmt(t.coolantHighC, 0)}°م. '
              '${AlertThresholds.genericNotice} '
              'إن استمر الارتفاع فأوقف المركبة في مكان آمن ودع المحرك يبرد '
              'قبل الفحص.',
          system: coolingSystem,
          recommendation: 'خفّف الحمل وراقب المؤشر؛ إن اقتربت الحرارة من '
              '${_fmt(t.coolantCriticalC, 0)}°م فأوقف المركبة بأمان.',
          value: coolant,
          unit: '°C',
          link: coolantLink,
        );
      case _LiveRule.coolantWarn:
        final coolant = values[HealthSensorKeys.coolant]!;
        return make(
          idPrefix: 'live-coolant-warn',
          type: VehicleNotificationType.highCoolantTemp,
          title: 'حرارة المحرك فوق المعتاد',
          body: 'سجّل حساس حرارة سائل التبريد ${_fmt(coolant, 0)}°م في '
              '$required قراءات متتالية، فوق النطاق المعتاد لمعظم المحركات '
              '(حتى نحو ${_fmt(t.coolantWarnC, 0)}°م). '
              '${AlertThresholds.genericNotice}',
          system: coolingSystem,
          recommendation: 'راقب الحرارة وتجنب الحمل الثقيل؛ افحص مستوى سائل '
              'التبريد عند التوقف والمحرك بارد.',
          value: coolant,
          unit: '°C',
          link: coolantLink,
        );
      case _LiveRule.coolantCritical:
        final coolant = values[HealthSensorKeys.coolant]!;
        return make(
          idPrefix: 'live-coolant-critical',
          type: VehicleNotificationType.highCoolantTemp,
          title: 'حرارة المحرك حرجة',
          body: 'بلغت حرارة سائل التبريد ${_fmt(coolant, 0)}°م في '
              '${t._requiredCritical} قراءات متتالية، عند أو فوق الحد الحرج '
              '${_fmt(t.coolantCriticalC, 0)}°م. خطر ارتفاع حرارة المحرك. '
              '${AlertThresholds.genericNotice}',
          system: coolingSystem,
          recommendation: 'أوقف المركبة في مكان آمن وأطفئ المحرك. لا تفتح '
              'غطاء المبرّد والمحرك ساخن.',
          value: coolant,
          unit: '°C',
          link: coolantLink,
        );
      case _LiveRule.coolantRising:
        final coolant = values[HealthSensorKeys.coolant]!;
        return make(
          idPrefix: 'live-coolant-rising',
          type: VehicleNotificationType.highCoolantTemp,
          title: 'ارتفاع سريع في حرارة المحرك',
          body: 'ارتفعت حرارة سائل التبريد ${_fmt(coolantRise ?? 0, 0)}°م '
              'خلال أقل من دقيقة لتبلغ ${_fmt(coolant, 0)}°م، والمحرك '
              'ساخن أصلاً (حيث يُفترض أن يثبّت منظّم الحرارة القيمة). '
              'ارتفاع بهذه السرعة غير معتاد.',
          system: coolingSystem,
          recommendation: 'راقب المؤشر وخفّف الحمل؛ إن استمر الارتفاع فأوقف '
              'المركبة بأمان وافحص التبريد.',
          value: coolant,
          unit: '°C',
          link: coolantLink,
        );
      case _LiveRule.coolantSensorFault:
        return make(
          idPrefix: 'live-coolant-sensor',
          type: VehicleNotificationType.abnormalReading,
          title: 'قراءة غير طبيعية: حساس حرارة التبريد',
          body: 'يُبلغ حساس حرارة سائل التبريد عن −40°م (الحد الأدنى لنطاقه) '
              'والمحرك يدور، في $required قراءات متتالية. غالباً ما يعني ذلك '
              'دائرة مفتوحة في الحساس أو توصيلاته، فمؤشر الحرارة غير موثوق.',
          system: coolingSystem,
          recommendation: 'لا تعتمد على مؤشر الحرارة؛ اطلب فحص الحساس.',
          value: values[HealthSensorKeys.coolant],
          unit: '°C',
          link: coolantLink,
        );
      case _LiveRule.batteryLowResting:
        final engineNote = rpm == null
            ? 'ودورات المحرك غير متاحة في هذه القراءات'
            : 'والمحرك متوقف (0 د/د)';
        return make(
          idPrefix: 'live-battery-low',
          type: VehicleNotificationType.lowBatteryVoltage,
          title: VehicleNotificationType.lowBatteryVoltage.label,
          body: 'بلغ الجهد ${_fmt(voltage!, 1)} فولت في $required قراءات '
              'متتالية $engineNote، وهو أقل من حد الأمان العام '
              '${_fmt(t.lowBatteryRestingV, 1)} فولت. $source '
              '${AlertThresholds.genericNotice}',
          system: electrical,
          recommendation: 'لا يُحكم على البطارية من قراءة واحدة؛ اشحنها أو '
              'افحصها بجهاز فحص البطاريات إن تكرر ذلك.',
          value: voltage,
          unit: 'V',
          link: voltageLink,
        );
      case _LiveRule.batteryCriticalResting:
        final engineNote = rpm == null
            ? 'ودورات المحرك غير متاحة في هذه القراءات'
            : 'والمحرك متوقف (0 د/د)';
        return make(
          idPrefix: 'live-battery-critical',
          type: VehicleNotificationType.lowBatteryVoltage,
          title: 'جهد البطارية منخفض جداً',
          body: 'بلغ الجهد ${_fmt(voltage!, 1)} فولت في $required قراءات '
              'متتالية $engineNote، أقل من '
              '${_fmt(t.criticalBatteryRestingV, 1)} فولت. قد يتعذر تشغيل '
              'المحرك. $source ${AlertThresholds.genericNotice}',
          system: electrical,
          recommendation: 'تجنب تشغيل الأحمال الكهربائية والمحرك متوقف، '
              'واشحن البطارية أو افحصها قريباً.',
          value: voltage,
          unit: 'V',
          link: voltageLink,
        );
      case _LiveRule.chargingLowRunning:
        return make(
          idPrefix: 'live-charging-low',
          type: VehicleNotificationType.chargingSystemSuspected,
          title: VehicleNotificationType.chargingSystemSuspected.label,
          body: 'أثناء دوران المحرك (${_fmt(rpm!, 0)} د/د) بقي الجهد '
              '${_fmt(voltage!, 1)} فولت في $required قراءات متتالية، أقل من '
              '${_fmt(t.chargingLowRunningV, 1)} فولت المتوقع عادةً '
              'مع عمل المولد. قد يشير ذلك إلى ضعف في نظام الشحن (المولد أو '
              'المنظم أو التوصيلات) ويلزم فحص للتأكيد. $source '
              '${AlertThresholds.genericNotice}',
          system: electrical,
          recommendation: 'اطلب فحص المولد والسير والتوصيلات؛ قد تفرغ '
              'البطارية أثناء القيادة.',
          value: voltage,
          unit: 'V',
          link: voltageLink,
        );
      case _LiveRule.voltageHigh:
        return make(
          idPrefix: 'live-voltage-high',
          type: VehicleNotificationType.highBatteryVoltage,
          title: VehicleNotificationType.highBatteryVoltage.label,
          body: 'أثناء دوران المحرك (${_fmt(rpm!, 0)} د/د) بلغ الجهد '
              '${_fmt(voltage!, 1)} فولت في $required قراءات متتالية، أعلى من '
              'حد الأمان العام ${_fmt(t.highVoltageV, 1)} فولت. قد '
              'يشير ذلك إلى خلل في منظم الشحن ويلزم فحص للتأكيد. $source '
              '${AlertThresholds.genericNotice}',
          system: electrical,
          recommendation: 'اطلب فحص منظّم الشحن؛ الشحن الزائد قد يتلف '
              'البطارية والإلكترونيات.',
          value: voltage,
          unit: 'V',
          link: voltageLink,
        );
      case _LiveRule.voltageFluctuation:
        return make(
          idPrefix: 'live-voltage-fluctuation',
          type: VehicleNotificationType.chargingSystemSuspected,
          title: 'تذبذب في جهد الشحن',
          body: 'أثناء دوران المحرك تذبذب الجهد بمدى '
              '${_fmt(voltageRange ?? 0, 1)} فولت خلال أقل من دقيقة (آخر '
              'قراءة ${_fmt(voltage ?? 0, 1)} فولت). تذبذب كهذا قد يشير إلى '
              'توصيل غير ثابت أو منظم شحن ضعيف — يلزم فحص للتأكيد. $source',
          system: electrical,
          recommendation: 'افحص أطراف البطارية والتوصيلات الأرضية والمولد.',
          value: voltage,
          unit: 'V',
          link: voltageLink,
        );
      case _LiveRule.fuelLow:
      case _LiveRule.fuelCritical:
        final fuel = values[HealthSensorKeys.fuelLevel]!;
        final critical = rule == _LiveRule.fuelCritical;
        return make(
          idPrefix: critical ? 'live-fuel-critical' : 'live-fuel-low',
          type: VehicleNotificationType.lowFuel,
          title: critical ? 'الوقود على وشك النفاد' : 'مستوى الوقود منخفض',
          body: 'مستوى الوقود ${_fmt(fuel, 0)}٪ في $required قراءات متتالية، '
              'عند أو تحت الحد ${critical ? 'الحرج' : 'المنخفض'} الذي ضبطته '
              '(${_fmt(critical ? t.criticalFuelPct : t.lowFuelPct, 0)}٪).',
          system: 'نظام الوقود',
          recommendation: critical
              ? 'تزوّد بالوقود في أقرب فرصة؛ نفاد الوقود قد يتلف مضخة الوقود.'
              : 'خطط للتزود بالوقود قريباً.',
          value: fuel,
          unit: '%',
          link: const NotificationLink(
              kind: NotificationLinkKind.sensor,
              ref: HealthSensorKeys.fuelLevel),
        );
      case _LiveRule.fuelDrop:
        final fuel = values[HealthSensorKeys.fuelLevel]!;
        return make(
          idPrefix: 'live-fuel-drop',
          type: VehicleNotificationType.abnormalReading,
          title: 'هبوط غير طبيعي في مستوى الوقود',
          body: 'انخفض مستوى الوقود ${_fmt(fuelDrop ?? 0, 0)} نقطة مئوية '
              'خلال أقل من 5 دقائق (الآن ${_fmt(fuel, 0)}٪)، وتأكد الهبوط '
              'بعدة قراءات متتالية. هذا أسرع بكثير من الاستهلاك المعتاد؛ قد '
              'يكون تسريباً أو خللاً في حساس المستوى.',
          system: 'نظام الوقود',
          recommendation: 'إن شممت رائحة وقود أو رأيت تسريباً فأوقف المحرك '
              'وابتعد عن المركبة؛ وإلا فاطلب فحص حساس المستوى.',
          value: fuel,
          unit: '%',
          link: const NotificationLink(
              kind: NotificationLinkKind.sensor,
              ref: HealthSensorKeys.fuelLevel),
        );
      case _LiveRule.oilHigh:
      case _LiveRule.oilCritical:
        final oil = values[HealthSensorKeys.oilTemperature]!;
        final critical = rule == _LiveRule.oilCritical;
        return make(
          idPrefix: critical ? 'live-oil-critical' : 'live-oil-high',
          type: VehicleNotificationType.highOilTemp,
          title: critical ? 'حرارة زيت المحرك حرجة' : 'حرارة زيت المحرك مرتفعة',
          body: 'سجّل حساس حرارة الزيت ${_fmt(oil, 0)}°م في '
              '${critical ? t._requiredCritical : required} قراءات متتالية، '
              'عند أو فوق ${_fmt(critical ? t.oilTempCriticalC : t.oilTempHighC, 0)}°م. '
              '${AlertThresholds.genericNotice}',
          system: 'نظام تزييت المحرك',
          recommendation: critical
              ? 'أوقف المركبة في مكان آمن ودع المحرك يبرد، ثم افحص مستوى الزيت.'
              : 'خفّف الحمل والسرعة وافحص مستوى الزيت عند التوقف.',
          value: oil,
          unit: '°C',
          link: const NotificationLink(
              kind: NotificationLinkKind.sensor,
              ref: HealthSensorKeys.oilTemperature),
        );
      case _LiveRule.rpmOverRev:
        return make(
          idPrefix: 'live-rpm-over',
          type: VehicleNotificationType.abnormalReading,
          title: 'دورات المحرك مرتفعة جداً',
          body: 'بلغت دورات المحرك ${_fmt(rpm!, 0)} د/د في '
              '${t._requiredCritical} قراءات متتالية، عند أو فوق '
              '${_fmt(t.overRevRpm, 0)} د/د. التشغيل المطوّل قرب الحد الأقصى '
              'يجهد المحرك.',
          system: 'المحرك',
          recommendation: 'خفّف الضغط على دواسة الوقود أو انقل إلى ترس أعلى.',
          value: rpm,
          unit: 'rpm',
          link: const NotificationLink(
              kind: NotificationLinkKind.sensor, ref: HealthSensorKeys.rpm),
        );
      case _LiveRule.idleHigh:
        return make(
          idPrefix: 'live-idle-high',
          type: VehicleNotificationType.abnormalReading,
          title: 'دورات خمول مرتفعة',
          body: 'المحرك ساخن والمركبة متوقفة، ودورات الخمول ${_fmt(rpm!, 0)} '
              'د/د في ${required + 2} قراءات متتالية — أعلى من المعتاد '
              '(نحو ${_fmt(t.highIdleRpm, 0)} د/د). قد يشير ذلك إلى تسريب هواء '
              'أو خلل في التحكم بالخمول.',
          system: 'المحرك',
          recommendation: 'اطلب فحص تسريبات الهواء وصمام الخانق.',
          value: rpm,
          unit: 'rpm',
          link: const NotificationLink(
              kind: NotificationLinkKind.sensor, ref: HealthSensorKeys.rpm),
        );
      case _LiveRule.idleUnstable:
        return make(
          idPrefix: 'live-idle-unstable',
          type: VehicleNotificationType.abnormalReading,
          title: 'خمول غير مستقر',
          body: 'تذبذبت دورات الخمول بمدى ${_fmt(idleRange ?? 0, 0)} د/د خلال '
              'أقل من دقيقة والمركبة متوقفة والمحرك ساخن. الخمول غير المستقر '
              'قد يرتبط بالاشتعال أو تسريب الهواء أو الحساسات.',
          system: 'الإشعال واحتراق المحرك',
          recommendation: 'إن صاحبه اهتزاز أو ضوء المحرك فاطلب فحصاً.',
          value: rpm,
          unit: 'rpm',
          link: const NotificationLink(
              kind: NotificationLinkKind.sensor, ref: HealthSensorKeys.rpm),
        );
      case _LiveRule.fuelPressureZero:
        final key = fuelPressureKey ?? HealthSensorKeys.fuelPressure;
        return make(
          idPrefix: 'live-fuel-pressure',
          type: VehicleNotificationType.abnormalReading,
          title: 'ضغط الوقود يُبلَّغ صفراً',
          body: 'أثناء دوران المحرك (${_fmt(rpm!, 0)} د/د) أبلغت المركبة عن '
              'ضغط وقود 0 كيلوباسكال في $required قراءات متتالية. المحرك لا '
              'يعمل فعلياً بلا ضغط وقود، فغالباً هو خلل في الحساس أو في '
              'إبلاغه — أو انخفاض حقيقي يلزم فحصه.',
          system: 'نظام الوقود',
          recommendation: 'اطلب فحص حساس ضغط الوقود ومضخة الوقود.',
          value: values[key],
          unit: 'kPa',
          link: NotificationLink(kind: NotificationLinkKind.sensor, ref: key),
        );
      case _LiveRule.fuelPressureUnstable:
        final key = fuelPressureKey ?? HealthSensorKeys.fuelPressure;
        return make(
          idPrefix: 'live-fuel-pressure-unstable',
          type: VehicleNotificationType.abnormalReading,
          title: 'تذبذب في ضغط الوقود',
          body: 'في خمول مستقر والمحرك ساخن تذبذب ضغط الوقود المُبلَّغ بمعامل '
              'اختلاف ${_fmt((pressureCv ?? 0) * 100, 0)}٪ خلال أقل من دقيقة. '
              'الضغط في هذه الحالة يكون مستقراً عادةً؛ قد يرتبط التذبذب بمضخة '
              'الوقود أو المنظّم أو الحساس — ويلزم فحص للتأكيد.',
          system: 'نظام الوقود',
          recommendation: 'إن صاحبه تقطّع أو ضعف في الأداء فاطلب فحص نظام '
              'الوقود.',
          value: values[key],
          unit: 'kPa',
          link: NotificationLink(kind: NotificationLinkKind.sensor, ref: key),
        );
      case _LiveRule.thermostat:
        final coolant = values[HealthSensorKeys.coolant]!;
        return make(
          idPrefix: 'live-thermostat',
          type: VehicleNotificationType.abnormalReading,
          title: 'المحرك لا يبلغ حرارة التشغيل',
          body: 'بعد ${runningFor.inMinutes} دقيقة من الدوران ما زالت حرارة '
              'سائل التبريد ${_fmt(coolant, 0)}°م (أقل من 70°م). غالباً ما '
              'يرتبط ذلك بمنظّم حرارة عالق مفتوحاً، وقد يزيد الاستهلاك ويضعف '
              'التدفئة. الطقس البارد جداً والقيادة الخفيفة القصيرة قد يبطئان '
              'الإحماء أيضاً.',
          system: 'نظام تبريد المحرك',
          recommendation: 'افحص منظّم الحرارة (الثرموستات) في الصيانة '
              'القادمة.',
          value: coolant,
          unit: '°C',
          link: const NotificationLink(
              kind: NotificationLinkKind.sensor, ref: HealthSensorKeys.coolant),
        );
      case _LiveRule.trimLean:
      case _LiveRule.trimLeanSevere:
      case _LiveRule.trimRich:
      case _LiveRule.trimRichSevere:
        final lean =
            rule == _LiveRule.trimLean || rule == _LiveRule.trimLeanSevere;
        final severe = rule == _LiveRule.trimLeanSevere ||
            rule == _LiveRule.trimRichSevere;
        final value = trimValue ?? 0;
        return make(
          idPrefix: lean ? 'live-trim-lean' : 'live-trim-rich',
          type: VehicleNotificationType.abnormalReading,
          title: lean
              ? 'تعديل الوقود يشير إلى خليط فقير'
              : 'تعديل الوقود يشير إلى خليط غني',
          body:
              '${severe ? 'مجموع تعديل الوقود (قصير + طويل المدى)' : 'تعديل الوقود طويل المدى'} '
              '${value >= 0 ? '+' : ''}${_fmt(value, 1)}٪ لعدة قراءات متتالية '
              'والمحرك ساخن في ظرف مستقر. ${lean ? 'وحدة التحكم تضيف وقوداً '
                  'باستمرار لتعويض هواء زائد أو وقود ناقص' : 'وحدة التحكم '
                  'تُنقص الوقود باستمرار لتعويض وقود زائد أو هواء ناقص'}. '
              'النطاق المعتدل عادةً ضمن ±10٪ (حد عام).',
          system: 'نظام الوقود والهواء',
          recommendation: lean
              ? 'افحص تسريبات الهواء وحساس تدفق الهواء وضغط الوقود.'
              : 'افحص البخاخات وحساس الأكسجين وضغط الوقود الزائد.',
          value: value,
          unit: '%',
          link: const NotificationLink(
              kind: NotificationLinkKind.sensor, ref: HealthSensorKeys.ltft),
        );
      case _LiveRule.mafNoFlow:
        final maf = values[HealthSensorKeys.maf]!;
        return make(
          idPrefix: 'live-maf-relation',
          type: VehicleNotificationType.abnormalReading,
          title: 'تدفق الهواء لا يتسق مع دوران المحرك',
          body: 'المحرك يدور (${_fmt(rpm ?? 0, 0)} د/د) بينما يُبلَّغ تدفق '
              'الهواء ${_fmt(maf, 2)} غ/ث في $required قراءات متتالية — '
              'المحرك الدائر يسحب هواءً دائماً. قد يكون الخلل في حساس MAF أو '
              'توصيلاته أو في الإبلاغ عن القراءة.',
          system: 'نظام الوقود والهواء',
          recommendation: 'اطلب فحص حساس تدفق الهواء (MAF) وتوصيلاته.',
          value: maf,
          unit: 'g/s',
          link: const NotificationLink(
              kind: NotificationLinkKind.sensor, ref: HealthSensorKeys.maf),
        );
    }
  }

  /// جملة توضح مصدر قيمة الجهد — المصدران ليسا متطابقين.
  static String voltageSourceNote(String key) {
    if (key == HealthSensorKeys.controlVoltage) {
      return 'مصدر الجهد: جهد وحدة التحكم كما تُبلغ عنه ECU '
          '(control_voltage_v) — ليس قياساً مباشراً لأطراف البطارية وقد '
          'يختلف عنه.';
    }
    return 'مصدر الجهد: قياس جهاز OBD (المحوّل) على منفذ التشخيص '
        '(battery_v).';
  }
}

// ============================================================
// التغيّر التدريجي عن خط الأساس (تدهور بطيء قبل ظهور كود عطل)
// ============================================================

/// نتيجة فحص الانحراف التدريجي.
class BaselineDriftResult {
  const BaselineDriftResult(this.candidates, this.driftingGroups);

  final List<VehicleNotification> candidates;

  /// مجموعات (حساس + ظرف تشغيل + طقس) تنحرف الآن — ما عداها يُعدّ متعافياً.
  final Set<String> driftingGroups;
}

/// يقارن متوسط نافذة الجمع الحالية لخط الأساس بآخر مرجع **مُرسل ومجمّد**
/// (لا يُحدَّث تلقائياً) — فالتدهور البطيء لا "يُطبَّع" داخل المرجع.
///
/// شروط الحد الأدنى من البيانات: [minSamples] في الطرفين وعلى يومين
/// مختلفين على الأقل في المرجع؛ انحراف المتوسط ≥ [shiftSd] انحرافاً معيارياً
/// من انحراف المرجع. لا حكم خطورة مرتفع: إشارة مبكرة فقط.
BaselineDriftResult detectBaselineDrift({
  required String vehicleId,
  required List<SensorConditionStats> current,
  required List<SensorConditionStats> reference,
  required DateTime at,
  int minSamples = 100,
  double shiftSd = 2.5,
}) {
  final byGroup = <String, SensorConditionStats>{
    for (final stats in reference) stats.groupKey: stats,
  };
  final out = <VehicleNotification>[];
  final drifting = <String>{};
  for (final now in current) {
    final ref = byGroup[now.groupKey];
    final sd = ref?.stdDev;
    if (ref == null ||
        sd == null ||
        sd <= 0 ||
        ref.count < minSamples ||
        now.count < minSamples ||
        ref.dayKeys.length < 2) {
      continue;
    }
    final shift = (now.mean - ref.mean) / sd;
    if (shift.abs() < shiftSd) continue;
    drifting.add(now.groupKey);
    final label = HealthSensorKeys.label(now.sensorKey);
    final unit = HealthSensorKeys.unit(now.sensorKey);
    final direction = shift > 0 ? 'ارتفع' : 'انخفض';
    out.add(VehicleNotification(
      id: _newId('drift-${now.groupKey}', vehicleId, at),
      vehicleId: vehicleId,
      type: VehicleNotificationType.baselineDeviation,
      severity: NotificationSeverity.low,
      title: 'تغيّر تدريجي: $label',
      body: '$direction متوسط $label في ظرف "${now.condition.label}" إلى '
          '${_fmt(now.mean, 1)} $unit مقابل ${_fmt(ref.mean, 1)} $unit في '
          'المرجع المحفوظ لهذه المركبة (${_fmt(shift.abs(), 1)} انحراف معياري، '
          '${now.count} قراءة حالية مقابل ${ref.count} مرجعية). تغيّر كهذا قد '
          'يكون مؤشراً مبكراً قبل ظهور كود عطل، أو أثر صيانة أو ظروف مختلفة.',
      createdAt: at,
      dedupeKey: 'baseline:drift:${now.groupKey}',
      origin: NotificationOrigin.local,
      conditionKey: 'drift:${now.groupKey}',
      sensorValue: now.mean,
      sensorUnit: unit,
      recommendation: 'تابع القراءة في الأيام القادمة، واذكر هذا التغيّر عند '
          'الفحص الدوري.',
      link: NotificationLink(
          kind: NotificationLinkKind.baseline, ref: now.sensorKey),
      anomaly: SensorAnomalyDetails(
        sensorKey: now.sensorKey,
        type: SensorAnomalyType.gradualChange,
        pid: PidCatalog.byKey(now.sensorKey)?.pid,
        baselineValue: ref.mean,
        expectedMin: ref.mean - 2 * sd,
        expectedMax: ref.mean + 2 * sd,
        deviation: shift.abs(),
        operatingCondition: now.condition.label,
        rangeSource: 'baseline',
      ),
    ));
  }
  return BaselineDriftResult(out, drifting);
}

// ============================================================
// قواعد الأحداث (فحص أعطال، صيانة، اتصال، تحليل خادم)
// ============================================================

class LocalAlertRules {
  LocalAlertRules({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  DateTime _now() => _clock().toUtc();

  static String _normalizeCode(String code) => code.trim().toUpperCase();

  /// مرشّحات بعد اكتمال فحص أعطال.
  ///
  /// - الكود الوارد في [criticalCodes] يُنتج تنبيه `criticalFault` (خطورة
  ///   حرجة) فقط — دون تنبيه جديد/متكرر منفصل لنفس الكود — ويُذكر في نصه
  ///   إن كان جديداً أو متكرراً.
  /// - [descriptions] اختيارية (كود → وصف) من تحليل الأعطال الموجود.
  ///
  /// [assessments] (اختيارية) تقييمات محلية من [DtcAlertClassifier]: تضيف
  /// النظام المتأثر والتوصية وتضبط الخطورة دون انتظار الخادم.
  /// [odometerKm] قراءة العداد المعروفة وقت الرصد (إن وُجدت).
  List<VehicleNotification> evaluateDtcScan({
    required String vehicleId,
    required String sessionId,
    Iterable<String> newCodes = const <String>[],
    Iterable<String> recurringCodes = const <String>[],
    Iterable<String> criticalCodes = const <String>[],
    Map<String, String> descriptions = const <String, String>{},
    Map<String, LocalDtcAssessment> assessments =
        const <String, LocalDtcAssessment>{},
    double? odometerKm,
  }) {
    final now = _now();
    final news =
        newCodes.map(_normalizeCode).where((c) => c.isNotEmpty).toSet();
    final recurring = recurringCodes
        .map(_normalizeCode)
        .where((c) => c.isNotEmpty && !news.contains(c))
        .toSet();
    final critical =
        criticalCodes.map(_normalizeCode).where((c) => c.isNotEmpty).toSet();
    final normalizedDescriptions = <String, String>{
      for (final entry in descriptions.entries)
        _normalizeCode(entry.key): entry.value.trim(),
    };

    final normalizedAssessments = <String, LocalDtcAssessment>{
      for (final entry in assessments.entries)
        _normalizeCode(entry.key): entry.value,
    };

    String describe(String code) {
      final text = normalizedDescriptions[code] ??
          normalizedAssessments[code]?.description;
      return text == null || text.isEmpty ? '' : ' ($text)';
    }

    VehicleNotification build({
      required VehicleNotificationType type,
      required NotificationSeverity severity,
      required String code,
      required String kind,
      required String body,
    }) {
      final assessment = normalizedAssessments[code];
      return VehicleNotification(
        id: 'fault-$kind:$vehicleId:$sessionId:$code',
        vehicleId: vehicleId,
        type: type,
        severity: severity,
        title: '${type.label}: $code',
        body: body,
        createdAt: now,
        dedupeKey: 'fault:$kind:$code',
        origin: NotificationOrigin.local,
        link: NotificationLink(kind: NotificationLinkKind.fault, ref: code),
        conditionKey: 'dtc:$code',
        dtcCode: code,
        system: assessment?.systemLabel,
        recommendation: assessment?.recommendation,
        odometerKm: odometerKm,
        relatedConditionKeys:
            (kDtcSensorConditions[code] ?? const <String>{}).toList(),
      );
    }

    NotificationSeverity severityFor(String code, NotificationSeverity base,
        {NotificationSeverity? floor}) {
      final assessed = normalizedAssessments[code]?.severity;
      if (assessed == null) return base;
      if (floor != null && assessed.rank < floor.rank) return floor;
      return assessed;
    }

    final out = <VehicleNotification>[];
    for (final code in critical) {
      final history = news.contains(code)
          ? 'ظهر لأول مرة في هذا الفحص'
          : recurring.contains(code)
              ? 'عاد للظهور بعد تسجيله سابقاً'
              : 'ما زال مسجلاً في هذا الفحص';
      out.add(build(
        type: VehicleNotificationType.criticalFault,
        severity: NotificationSeverity.critical,
        code: code,
        kind: 'critical',
        body: 'صُنّف الكود $code${describe(code)} عطلاً حرجاً و$history. '
            'راجع تفاصيله في أقرب وقت.',
      ));
    }
    for (final code in news) {
      if (critical.contains(code)) continue;
      out.add(build(
        type: VehicleNotificationType.newFault,
        severity: severityFor(code, NotificationSeverity.medium),
        code: code,
        kind: 'new',
        body: 'ظهر الكود $code${describe(code)} لأول مرة في فحص هذه '
            'المركبة.',
      ));
    }
    for (final code in recurring) {
      if (critical.contains(code)) continue;
      out.add(build(
        type: VehicleNotificationType.recurringFault,
        severity: severityFor(code, NotificationSeverity.high,
            floor: NotificationSeverity.medium),
        code: code,
        kind: 'recurring',
        body: 'عاد الكود $code${describe(code)} للظهور بعد أن سُجّل سابقاً '
            'في فحوصات هذه المركبة — قد تكون المشكلة لم تُحل بعد.',
      ));
    }
    return out;
  }

  /// كود باقٍ تغيّرت حالته إلى أقوى (معلّق → مؤكد/مخزّن → دائم) في
  /// الفحص التلقائي. يعيد `null` إن لم يكن الانتقال تصاعداً.
  VehicleNotification? faultStatusChanged({
    required String vehicleId,
    required String sessionId,
    required String code,
    required DtcState from,
    required DtcState to,
    LocalDtcAssessment? assessment,
    double? odometerKm,
  }) {
    final normalized = _normalizeCode(code);
    if (normalized.isEmpty || dtcStateRank(to) <= dtcStateRank(from)) {
      return null;
    }
    final now = _now();
    final description = assessment?.description;
    final severity = assessment == null
        ? VehicleNotificationType.faultStatusChanged.defaultSeverity
        : (assessment.severity.rank < NotificationSeverity.medium.rank
            ? NotificationSeverity.medium
            : assessment.severity);
    return VehicleNotification(
      id: 'fault-status:$vehicleId:$sessionId:$normalized',
      vehicleId: vehicleId,
      type: VehicleNotificationType.faultStatusChanged,
      severity: severity,
      title: 'تأكد العطل: $normalized',
      body: 'انتقل الكود $normalized'
          '${description == null ? '' : ' ($description)'} من حالة '
          '"${from.label}" إلى "${to.label}" في الفحص التلقائي — أي أن وحدة '
          'التحكم ثبّتت العطل بعد تكراره.',
      createdAt: now,
      dedupeKey: 'fault:status:$normalized:${to.name}',
      origin: NotificationOrigin.local,
      link: NotificationLink(kind: NotificationLinkKind.fault, ref: normalized),
      conditionKey: 'dtc:$normalized',
      dtcCode: normalized,
      system: assessment?.systemLabel,
      recommendation: assessment?.recommendation,
      odometerKm: odometerKm,
      relatedConditionKeys:
          (kDtcSensorConditions[normalized] ?? const <String>{}).toList(),
    );
  }

  /// مرشّحات صيانة من حالات البنود المحسوبة.
  ///
  /// المصدر المرجعي للحالة هو مخطط الصيانة: مرّر ناتج `dueSoonSummary()`
  /// من `maintenance_planner.dart` (نفس شكل [MaintenanceAlertItem]، ومفلتر
  /// مسبقاً بنوافذ المخطط). لا تُعاد هنا اشتقاق حالة "متأخر":
  /// - `overdue == true` → `maintenanceOverdue`.
  /// - متبقٍ ≤ 0 (كم أو أيام) دون علامة تأخر → "حان الموعد"
  ///   (`maintenanceUpcoming`، خطورة متوسطة، مفتاح `:due_now`).
  /// - غير ذلك → "يقترب الموعد" (`maintenanceUpcoming`، خطورة منخفضة).
  ///
  /// [upcomingKm]/[upcomingDays] اختياريان لتصفية إضافية فقط إن مُرِّرت
  /// بنود غير مفلترة؛ بند غير متأخر لا يحقق أياً منهما يُتجاهل حينها.
  List<VehicleNotification> evaluateMaintenance({
    required String vehicleId,
    required List<MaintenanceAlertItem> items,
    double? upcomingKm,
    int? upcomingDays,
    bool estimatedMileage = false,
  }) {
    final now = _now();
    final out = <VehicleNotification>[];
    for (final item in items) {
      final km = item.remainingKm;
      // المسافة المتبقية محسوبة من عداد تقديري (رحلات مسجّلة) لا من قراءة
      // مؤكدة: يُذكر ذلك في النص، ومفتاح منع التكرار لا يتغير.
      final basis = estimatedMileage && km != null
          ? ' المسافة محسوبة من عداد تقديري.'
          : '';
      final days = item.remainingDays;
      final link = NotificationLink(
        kind: NotificationLinkKind.maintenance,
        ref: item.itemId,
      );
      if (item.overdue) {
        final details = <String>[
          if (km != null && km < 0) 'تجاوز بمقدار ${_fmt(-km, 0)} كم',
          if (days != null && days < 0) 'منذ ${-days} يوماً',
        ];
        out.add(VehicleNotification(
          id: _newId('maint-overdue-${item.itemId}', vehicleId, now),
          vehicleId: vehicleId,
          type: VehicleNotificationType.maintenanceOverdue,
          severity: NotificationSeverity.medium,
          title: 'صيانة متأخرة: ${item.title}',
          body: 'تجاوز موعد "${item.title}"'
              '${details.isEmpty ? '' : ' (${details.join('، ')})'}. '
              'يُنصح بإجرائها وتسجيلها في سجل الصيانة.$basis',
          createdAt: now,
          dedupeKey: 'maint:${item.itemId}:overdue',
          origin: NotificationOrigin.local,
          link: link,
        ));
        continue;
      }
      if (upcomingKm != null || upcomingDays != null) {
        final kmSoon = km != null && upcomingKm != null && km <= upcomingKm;
        final daysSoon =
            days != null && upcomingDays != null && days <= upcomingDays;
        if (!kmSoon && !daysSoon) continue;
      }
      final dueNow = (km != null && km <= 0) || (days != null && days <= 0);
      final details = <String>[
        if (km != null)
          km > 0
              ? 'متبقٍ ${_fmt(km, 0)} كم'
              : km == 0
                  ? 'بلغ المسافة المحددة'
                  : 'تجاوز ${_fmt(-km, 0)} كم',
        if (days != null)
          days > 0
              ? 'متبقٍ $days يوماً'
              : days == 0
                  ? 'موعده اليوم'
                  : 'منذ ${-days} يوماً',
      ];
      final detailText = details.isEmpty ? '' : ' (${details.join('، ')})';
      out.add(VehicleNotification(
        id: _newId(
          'maint-${dueNow ? 'due' : 'upcoming'}-${item.itemId}',
          vehicleId,
          now,
        ),
        vehicleId: vehicleId,
        type: VehicleNotificationType.maintenanceUpcoming,
        severity:
            dueNow ? NotificationSeverity.medium : NotificationSeverity.low,
        title: dueNow
            ? 'حان موعد الصيانة: ${item.title}'
            : 'صيانة قادمة: ${item.title}',
        body: dueNow
            ? 'حان موعد "${item.title}"$detailText.$basis'
            : 'يقترب موعد "${item.title}"$detailText.$basis',
        createdAt: now,
        dedupeKey: 'maint:${item.itemId}:${dueNow ? 'due_now' : 'upcoming'}',
        origin: NotificationOrigin.local,
        link: link,
      ));
    }
    return out;
  }

  /// انقطاع المحوّل. يعيد `null` للفصل المقصود من المستخدم
  /// ([unexpected] = false) — لا يُنبَّه عليه أبداً.
  VehicleNotification? deviceDisconnected(
    String? vehicleId,
    String deviceName, {
    required bool unexpected,
  }) {
    if (!unexpected) return null;
    final now = _now();
    final name = deviceName.trim().isEmpty ? 'جهاز OBD' : deviceName.trim();
    return VehicleNotification(
      id: _newId('device-disconnected', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.deviceDisconnected,
      severity: NotificationSeverity.low,
      title: 'انقطع الاتصال بجهاز OBD',
      body: 'انقطع الاتصال بالجهاز "$name" بشكل غير متوقع. سيعيد التطبيق '
          'الاتصال تلقائياً؛ تأكد من تثبيت المحوّل في منفذ التشخيص وتفعيل '
          'البلوتوث.',
      createdAt: now,
      dedupeKey: 'device:disconnected',
      origin: NotificationOrigin.local,
      link: NotificationLink(kind: NotificationLinkKind.device, ref: name),
    );
  }

  /// المحوّل متصل لكن ECU توقفت عن الاستجابة. [detail] يصف ما حدث فعلاً
  /// (مثل "NO DATA لثلاث محاولات").
  VehicleNotification vehicleCommunicationLost(
      String vehicleId, String detail) {
    final now = _now();
    final extra = detail.trim();
    return VehicleNotification(
      id: _newId('comm-lost', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.vehicleCommunicationLost,
      severity: NotificationSeverity.medium,
      title: VehicleNotificationType.vehicleCommunicationLost.label,
      body: 'المحوّل متصل لكن المركبة لم تعد تستجيب لطلبات OBD.'
          '${extra.isEmpty ? '' : ' $extra'} تأكد من أن مفتاح التشغيل في '
          'وضع التشغيل.',
      createdAt: now,
      dedupeKey: 'comm:lost',
      origin: NotificationOrigin.local,
      link: NotificationLink(kind: NotificationLinkKind.device, ref: vehicleId),
    );
  }

  /// قراءة غير طبيعية رصدها مكوّن آخر من بيانات فعلية (مثلاً كشف الشذوذ
  /// في محرك الصحة). [detail] يصف الدليل الفعلي.
  VehicleNotification abnormalReading(
    String vehicleId,
    String sensorKey,
    String label,
    String detail, {
    NotificationSeverity severity = NotificationSeverity.medium,
  }) {
    final now = _now();
    return VehicleNotification(
      id: _newId('abnormal-$sensorKey', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.abnormalReading,
      severity: severity,
      title: 'قراءة غير طبيعية: $label',
      body: detail.trim(),
      createdAt: now,
      dedupeKey: 'sensor:abnormal:$sensorKey',
      origin: NotificationOrigin.local,
      link: NotificationLink(kind: NotificationLinkKind.sensor, ref: sensorKey),
    );
  }

  /// انخفاض درجة الصحة — نوع يتطلب تحليل الخادم (origin = backend).
  /// مرّر فقط درجات ناتجة عن تحليل الخادم. يعيد `null` إن كان الانخفاض أقل
  /// من [minDrop] نقطة. الخطورة "مرتفع" عند انخفاض ≥ ضعف [minDrop].
  VehicleNotification? healthScoreDropped(
    String vehicleId,
    double previous,
    double current, {
    double minDrop = 10,
  }) {
    final drop = previous - current;
    if (!drop.isFinite || drop < minDrop) return null;
    final now = _now();
    return VehicleNotification(
      id: _newId('score-drop', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.healthScoreDropped,
      severity: drop >= minDrop * 2
          ? NotificationSeverity.high
          : NotificationSeverity.medium,
      title: 'انخفاض درجة صحة المركبة',
      body: 'انخفضت درجة صحة المركبة من ${_fmt(previous, 0)} إلى '
          '${_fmt(current, 0)} (−${_fmt(drop, 0)} نقطة) وفق تحليل الخادم.',
      createdAt: now,
      dedupeKey: 'score:dropped',
      origin: VehicleNotificationType.healthScoreDropped.detection,
      link: NotificationLink(
        kind: NotificationLinkKind.healthScore,
        ref: vehicleId,
      ),
    );
  }

  /// انحراف عن خط الأساس الخاص بالمركبة — يتطلب تحليل الخادم.
  /// [deviationPct] موجب أو سالب كما حسبه الخادم.
  VehicleNotification baselineDeviation(
    String vehicleId,
    String sensorKey,
    String label,
    double deviationPct,
    NotificationSeverity severity,
  ) {
    final now = _now();
    final direction = deviationPct >= 0 ? 'أعلى' : 'أقل';
    return VehicleNotification(
      id: _newId('baseline-$sensorKey', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.baselineDeviation,
      severity: severity,
      title: 'انحراف عن خط الأساس: $label',
      body: 'قراءات $label $direction من خط الأساس الخاص بهذه المركبة بنسبة '
          '${_fmt(deviationPct.abs(), 1)}% وفق تحليل الخادم.',
      createdAt: now,
      dedupeKey: 'baseline:$sensorKey',
      origin: NotificationOrigin.backend,
      link: NotificationLink(
        kind: NotificationLinkKind.baseline,
        ref: sensorKey,
      ),
    );
  }
}
