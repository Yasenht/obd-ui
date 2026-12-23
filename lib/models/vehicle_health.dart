/// نماذج سجل صحة المركبة الرقمي.
///
/// هذه الطبقة مستقلة عن الواجهة وعن خدمة التحليل في الباك إند:
/// - [VehicleHealthProfile]: هوية المركبة وسجلها الدائم.
/// - [DiagnosticScanSession]: جلسة فحص واحدة تحفظ الردود الخام والنتائج.
/// - [DtcRecord]: حالة كل كود عبر الزمن (أول/آخر مشاهدة وعدد المرات).
/// - [SensorReading]: قراءة حساس واحدة بتوقيتها ومصدرها.
/// - [MaintenanceRecord]: صيانة أو إصلاح مع التحقق قبل/بعد.
/// - [VehicleHealthAssessment]: مخرجات محرك التحليل المحلي.
///
/// كل حقل زمني يُحفظ بصيغة ISO-8601. المعلومات القادمة من ECU
/// تُميَّز عن ملاحظات التطبيق عبر [ObservationOrigin].
library;

double? _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int? _asInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

DateTime? _asDate(dynamic value) {
  if (value is DateTime) return value.toUtc();
  if (value is String) return DateTime.tryParse(value)?.toUtc();
  return null;
}

DateTime _dateOrEpoch(dynamic value) =>
    _asDate(value) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

String _string(dynamic value, [String fallback = '']) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? fallback : text;
}

String? _stringOrNull(dynamic value) =>
    _string(value).isEmpty ? null : _string(value);

List<String> _stringList(dynamic value) {
  if (value is! List) return const <String>[];
  return value
      .map((item) => item?.toString().trim() ?? '')
      .where((item) => item.isNotEmpty)
      .toList(growable: false);
}

T _enumValue<T extends Enum>(
  List<T> values,
  dynamic raw,
  T fallback,
) {
  final name = raw?.toString();
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}

/// أنظمة المركبة التي تُقيَّم في لوحة الصحة.
enum HealthSystem {
  engine,
  transmission,
  brakes,
  electrical,
  battery,
  sensors,
  emissions,
  cooling,
  body,
}

extension HealthSystemX on HealthSystem {
  String get label {
    switch (this) {
      case HealthSystem.engine:
        return 'المحرك';
      case HealthSystem.transmission:
        return 'ناقل الحركة';
      case HealthSystem.brakes:
        return 'نظام الفرامل';
      case HealthSystem.electrical:
        return 'النظام الكهربائي';
      case HealthSystem.battery:
        return 'البطارية';
      case HealthSystem.sensors:
        return 'الحساسات';
      case HealthSystem.emissions:
        return 'الانبعاثات';
      case HealthSystem.cooling:
        return 'التبريد';
      case HealthSystem.body:
        return 'هيكل السيارة';
    }
  }
}

/// حالة صحة نظام أو تقييم عام.
enum HealthStatus { good, attention, warning, critical, insufficientData }

extension HealthStatusX on HealthStatus {
  String get label {
    switch (this) {
      case HealthStatus.good:
        return 'جيد';
      case HealthStatus.attention:
        return 'يستحق المتابعة';
      case HealthStatus.warning:
        return 'تحذير';
      case HealthStatus.critical:
        return 'حرج';
      case HealthStatus.insufficientData:
        return 'بيانات غير كافية';
    }
  }
}

/// شدة الملاحظة/الإنذار.
enum FindingSeverity { info, low, medium, high, critical }

extension FindingSeverityX on FindingSeverity {
  String get label {
    switch (this) {
      case FindingSeverity.info:
        return 'معلومات';
      case FindingSeverity.low:
        return 'منخفض';
      case FindingSeverity.medium:
        return 'متوسط';
      case FindingSeverity.high:
        return 'مرتفع';
      case FindingSeverity.critical:
        return 'حرج';
    }
  }
}

/// نوع الاستنتاج: قاعدة، شذوذ إحصائي، اتجاه زمني، ارتباط أعطال، أو معلومة.
enum FindingKind { rule, anomaly, trend, correlation, prediction, information }

extension FindingKindX on FindingKind {
  String get label {
    switch (this) {
      case FindingKind.rule:
        return 'قاعدة تشخيصية';
      case FindingKind.anomaly:
        return 'شذوذ إحصائي';
      case FindingKind.trend:
        return 'اتجاه زمني';
      case FindingKind.correlation:
        return 'ارتباط أعطال';
      case FindingKind.prediction:
        return 'تنبؤ مبكر';
      case FindingKind.information:
        return 'معلومة';
    }
  }
}

/// حالة الكود كما أبلغ عنها ECU في آخر مشاهدة.
///
/// الوضع 03 لا يميّز Pending/Confirmed/Permanent؛ عندها تكون القيمة
/// [stored] مع توضيح ذلك في الجلسة.
enum DtcState {
  stored,
  pending,
  confirmed,
  permanent,
  intermittent,
  historical,
  unknown
}

extension DtcStateX on DtcState {
  /// أكدت وحدة التحكم العطل. المعلّق والتاريخي ونحوهما لم يتأكدا.
  bool get isConfirmed => switch (this) {
        DtcState.stored || DtcState.confirmed || DtcState.permanent => true,
        _ => false,
      };

  String get label {
    switch (this) {
      case DtcState.stored:
        return 'مخزّن في ECU';
      case DtcState.pending:
        return 'معلّق';
      case DtcState.confirmed:
        return 'مؤكد';
      case DtcState.permanent:
        return 'دائم';
      case DtcState.intermittent:
        return 'متقطع';
      case DtcState.historical:
        return 'تاريخي';
      case DtcState.unknown:
        return 'غير محدد';
    }
  }
}

/// مصدر المعلومة. يمنع الخلط بين ما قاله ECU وما استنتجه التطبيق.
enum ObservationOrigin { ecu, adapter, application, user, backend, derived }

extension ObservationOriginX on ObservationOrigin {
  String get label {
    switch (this) {
      case ObservationOrigin.ecu:
        return 'ECU (رد مباشر)';
      case ObservationOrigin.adapter:
        return 'جسر OBD (BATT/معلومة وسيط)';
      case ObservationOrigin.application:
        return 'ملاحظة التطبيق';
      case ObservationOrigin.user:
        return 'إدخال المستخدم';
      case ObservationOrigin.backend:
        return 'الباك إند';
      case ObservationOrigin.derived:
        return 'استنتاج محلي';
    }
  }
}

/// جودة المعلومة.
enum DataQuality { good, partial, unavailable, unknown }

extension DataQualityX on DataQuality {
  String get label {
    switch (this) {
      case DataQuality.good:
        return 'جيدة';
      case DataQuality.partial:
        return 'جزئية';
      case DataQuality.unavailable:
        return 'غير متاحة';
      case DataQuality.unknown:
        return 'غير معروفة';
    }
  }
}

/// نوع جلسة الفحص.
enum ScanMode {
  firstConnection,
  dtcScan,
  freezeFrame,
  liveSnapshot,
  manual,
  comprehensive,
}

extension ScanModeX on ScanMode {
  String get label {
    switch (this) {
      case ScanMode.firstConnection:
        return 'فحص الاتصال الأول';
      case ScanMode.dtcScan:
        return 'فحص الأكواد (Mode 03)';
      case ScanMode.freezeFrame:
        return 'إطار التجميد (Mode 02)';
      case ScanMode.liveSnapshot:
        return 'لقطة بيانات حية';
      case ScanMode.manual:
        return 'فحص يدوي';
      case ScanMode.comprehensive:
        return 'فحص شامل (كل الأوضاع المتاحة)';
    }
  }
}

/// نتيجة جلسة الفحص.
enum ScanStatus { completed, partial, failed }

extension ScanStatusX on ScanStatus {
  String get label {
    switch (this) {
      case ScanStatus.completed:
        return 'مكتمل';
      case ScanStatus.partial:
        return 'مكتمل جزئياً';
      case ScanStatus.failed:
        return 'فشل';
    }
  }
}

/// نوع عمل الصيانة.
enum MaintenanceType { repair, maintenance, inspection, partReplacement }

extension MaintenanceTypeX on MaintenanceType {
  String get label {
    switch (this) {
      case MaintenanceType.repair:
        return 'إصلاح';
      case MaintenanceType.maintenance:
        return 'صيانة دورية';
      case MaintenanceType.inspection:
        return 'فحص/معاينة';
      case MaintenanceType.partReplacement:
        return 'استبدال قطعة';
    }
  }
}

/// نتيجة التحقق من الإصلاح بمقارنة ما قبل وما بعد.
enum RepairOutcome { improved, unchanged, worse, insufficientData }

extension RepairOutcomeX on RepairOutcome {
  String get label {
    switch (this) {
      case RepairOutcome.improved:
        return 'تحسّن موثّق';
      case RepairOutcome.unchanged:
        return 'بلا تغيير';
      case RepairOutcome.worse:
        return 'تدهور';
      case RepairOutcome.insufficientData:
        return 'بيانات غير كافية';
    }
  }
}

/// مفاتيح الحساسات الموحّدة المستخدمة في التحليل والرسوم.
class HealthSensorKeys {
  HealthSensorKeys._();

  static const String rpm = 'rpm';
  static const String speed = 'speed_kph';
  static const String coolant = 'coolant_c';
  static const String battery = 'battery_v';
  static const String stft = 'stft_pct';
  static const String ltft = 'ltft_pct';
  static const String throttle = 'throttle_pct';
  static const String intakeAir = 'intake_air_c';
  static const String maf = 'maf_gps';
  static const String fuelLevel = 'fuel_level_pct';
  static const String engineLoad = 'engine_load_pct';
  static const String controlVoltage = 'control_voltage_v';
  static const String oilTemperature = 'oil_temp_c';

  // مفاتيح إضافية لكتالوج PID الموسّع (انظر obd_pid_catalog.dart).
  static const String fuelRate = 'fuel_rate_lph';
  static const String map = 'map_kpa';
  static const String ambientAir = 'ambient_air_c';
  static const String runtime = 'runtime_s';
  static const String timingAdvance = 'timing_advance_deg';
  static const String barometric = 'baro_kpa';
  static const String fuelPressure = 'fuel_pressure_kpa';
  static const String fuelRailPressure = 'fuel_rail_pressure_kpa';
  static const String accelPedal = 'accel_pedal_pct';
  static const String absoluteLoad = 'absolute_load_pct';
  static const String catalystTempB1S1 = 'catalyst_b1s1_c';
  static const String lambda = 'lambda';
  static const String commandedEgr = 'commanded_egr_pct';
  static const String torquePercent = 'engine_torque_pct';
  static const String hybridBattery = 'hybrid_battery_pct';
  static const String odometer = 'odometer_km';
  static const String distanceSinceClear = 'distance_since_clear_km';
  static const String o2B1S1 = 'o2_b1s1_v';
  static const String stft2 = 'stft_b2_pct';
  static const String ltft2 = 'ltft_b2_pct';

  /// مفاتيح الحساسات المستقرة التي يصلح عليها كشف الشذوذ الإحصائي.
  static const List<String> anomalyEligible = <String>[
    coolant,
    battery,
    stft,
    ltft,
    oilTemperature,
    intakeAir,
  ];

  static String label(String key) {
    switch (key) {
      case rpm:
        return 'دورات المحرك';
      case speed:
        return 'سرعة المركبة';
      case coolant:
        return 'حرارة سائل التبريد';
      case battery:
        return 'جهد البطارية';
      case stft:
        return 'تعديل وقود قصير المدى';
      case ltft:
        return 'تعديل وقود طويل المدى';
      case throttle:
        return 'موضع الخانق';
      case intakeAir:
        return 'حرارة هواء السحب';
      case maf:
        return 'تدفق الهواء (MAF)';
      case fuelLevel:
        return 'مستوى الوقود';
      case engineLoad:
        return 'حمل المحرك';
      case controlVoltage:
        return 'جهد وحدة التحكم';
      case oilTemperature:
        return 'حرارة زيت المحرك';
      case fuelRate:
        return 'معدل استهلاك الوقود';
      case map:
        return 'ضغط مشعب السحب (MAP)';
      case ambientAir:
        return 'حرارة الهواء الخارجي';
      case runtime:
        return 'زمن تشغيل المحرك';
      case timingAdvance:
        return 'تقديم الإشعال';
      case barometric:
        return 'الضغط الجوي';
      case fuelPressure:
        return 'ضغط الوقود';
      case fuelRailPressure:
        return 'ضغط مجرى الوقود';
      case accelPedal:
        return 'موضع دواسة الوقود';
      case absoluteLoad:
        return 'الحمل المطلق';
      case catalystTempB1S1:
        return 'حرارة المحفّز (B1S1)';
      case lambda:
        return 'نسبة الهواء/الوقود المكافئة (λ)';
      case commandedEgr:
        return 'أمر EGR';
      case torquePercent:
        return 'عزم المحرك الفعلي';
      case hybridBattery:
        return 'شحن بطارية الهجين';
      case odometer:
        return 'عداد المسافة (ECU)';
      case distanceSinceClear:
        return 'المسافة منذ مسح الأكواد';
      case o2B1S1:
        return 'جهد حساس الأكسجين (B1S1)';
      case stft2:
        return 'تعديل وقود قصير المدى (Bank 2)';
      case ltft2:
        return 'تعديل وقود طويل المدى (Bank 2)';
      default:
        return key;
    }
  }

  static String unit(String key) {
    switch (key) {
      case rpm:
        return 'RPM';
      case speed:
        return 'km/h';
      case coolant:
      case intakeAir:
      case oilTemperature:
      case ambientAir:
      case catalystTempB1S1:
        return '°C';
      case battery:
      case controlVoltage:
      case o2B1S1:
        return 'V';
      case stft:
      case ltft:
      case stft2:
      case ltft2:
      case throttle:
      case fuelLevel:
      case engineLoad:
      case accelPedal:
      case absoluteLoad:
      case commandedEgr:
      case torquePercent:
      case hybridBattery:
        return '%';
      case maf:
        return 'g/s';
      case fuelRate:
        return 'L/h';
      case map:
      case barometric:
      case fuelPressure:
      case fuelRailPressure:
        return 'kPa';
      case runtime:
        return 's';
      case timingAdvance:
        return '°';
      case odometer:
      case distanceSinceClear:
        return 'km';
      default:
        return '';
    }
  }
}

/// هوية المركبة وسجلها الدائم.
class VehicleHealthProfile {
  const VehicleHealthProfile({
    required this.id,
    required this.displayName,
    required this.createdAt,
    required this.updatedAt,
    this.vin,
    this.make,
    this.model,
    this.year,
    this.firstScanAt,
    this.lastScanAt,
    this.notes = '',
  });

  /// مفتاح محلي مستقر: `vehicle:<id>` أو `vin:<VIN>` أو `profile:...`.
  final String id;
  final String displayName;
  final String? vin;
  final String? make;
  final String? model;
  final int? year;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? firstScanAt;
  final DateTime? lastScanAt;
  final String notes;

  String get vehicleLabel {
    final parts = <String>[
      if (year != null) '$year',
      if (make != null && make!.trim().isNotEmpty) make!.trim(),
      if (model != null && model!.trim().isNotEmpty) model!.trim(),
    ];
    return parts.isEmpty ? displayName : parts.join(' ');
  }

  VehicleHealthProfile copyWith({
    String? id,
    String? displayName,
    String? vin,
    String? make,
    String? model,
    int? year,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? firstScanAt,
    DateTime? lastScanAt,
    String? notes,
  }) {
    return VehicleHealthProfile(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      vin: vin ?? this.vin,
      make: make ?? this.make,
      model: model ?? this.model,
      year: year ?? this.year,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      firstScanAt: firstScanAt ?? this.firstScanAt,
      lastScanAt: lastScanAt ?? this.lastScanAt,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'displayName': displayName,
        'vin': vin,
        'make': make,
        'model': model,
        'year': year,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'firstScanAt': firstScanAt?.toIso8601String(),
        'lastScanAt': lastScanAt?.toIso8601String(),
        'notes': notes,
      };

  factory VehicleHealthProfile.fromJson(Map<String, dynamic> json) {
    return VehicleHealthProfile(
      id: _string(json['id']),
      displayName: _string(json['displayName'], 'مركبة'),
      vin: _stringOrNull(json['vin']),
      make: _stringOrNull(json['make']),
      model: _stringOrNull(json['model']),
      year: _asInt(json['year']),
      createdAt: _dateOrEpoch(json['createdAt']),
      updatedAt: _dateOrEpoch(json['updatedAt']),
      firstScanAt: _asDate(json['firstScanAt']),
      lastScanAt: _asDate(json['lastScanAt']),
      notes: _string(json['notes']),
    );
  }
}

/// رد تشخيصي خام مع مصدره ووقته وجودته.
class DiagnosticRawRecord {
  const DiagnosticRawRecord({
    required this.id,
    required this.command,
    required this.rawResponse,
    required this.recordedAt,
    this.decodedSummary = '',
    this.ecu = '',
    this.protocol = '',
    this.source = ObservationOrigin.ecu,
    this.quality = DataQuality.good,
    this.error,
  });

  final String id;
  final String command;
  final String rawResponse;
  final String decodedSummary;
  final String ecu;
  final String protocol;
  final DateTime recordedAt;
  final ObservationOrigin source;
  final DataQuality quality;
  final String? error;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'command': command,
        'rawResponse': rawResponse,
        'decodedSummary': decodedSummary,
        'ecu': ecu,
        'protocol': protocol,
        'recordedAt': recordedAt.toIso8601String(),
        'source': source.name,
        'quality': quality.name,
        'error': error,
      };

  factory DiagnosticRawRecord.fromJson(Map<String, dynamic> json) {
    return DiagnosticRawRecord(
      id: _string(json['id']),
      command: _string(json['command']),
      rawResponse: _string(json['rawResponse']),
      decodedSummary: _string(json['decodedSummary']),
      ecu: _string(json['ecu']),
      protocol: _string(json['protocol']),
      recordedAt: _dateOrEpoch(json['recordedAt']),
      source: _enumValue(
          ObservationOrigin.values, json['source'], ObservationOrigin.ecu),
      quality:
          _enumValue(DataQuality.values, json['quality'], DataQuality.unknown),
      error: _stringOrNull(json['error']),
    );
  }
}

/// وحدة تحكم (ECU) كما اكتُشفت/استُجوبت في الجلسة.
class EcuModuleInfo {
  const EcuModuleInfo({
    required this.id,
    required this.name,
    this.address = '',
    this.protocol = '',
    this.reachable = false,
    this.softwareVersion,
    this.notes = '',
  });

  final String id;
  final String name;
  final String address;
  final String protocol;
  final bool reachable;
  final String? softwareVersion;
  final String notes;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'address': address,
        'protocol': protocol,
        'reachable': reachable,
        'softwareVersion': softwareVersion,
        'notes': notes,
      };

  factory EcuModuleInfo.fromJson(Map<String, dynamic> json) {
    return EcuModuleInfo(
      id: _string(json['id']),
      name: _string(json['name']),
      address: _string(json['address']),
      protocol: _string(json['protocol']),
      reachable: json['reachable'] == true,
      softwareVersion: _stringOrNull(json['softwareVersion']),
      notes: _string(json['notes']),
    );
  }
}

/// ميزة تعذّر جمعها، مع سبب واضح — لا تُخترع قيم بديلة.
class UnavailableFeature {
  const UnavailableFeature({
    required this.feature,
    required this.reason,
    this.source = ObservationOrigin.application,
  });

  final String feature;
  final String reason;
  final ObservationOrigin source;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'feature': feature,
        'reason': reason,
        'source': source.name,
      };

  factory UnavailableFeature.fromJson(Map<String, dynamic> json) {
    return UnavailableFeature(
      feature: _string(json['feature']),
      reason: _string(json['reason']),
      source: _enumValue(ObservationOrigin.values, json['source'],
          ObservationOrigin.application),
    );
  }
}

/// جلسة فحص تشخيصي واحدة. كل جلسة قراءة فقط في هذه النسخة.
class DiagnosticScanSession {
  const DiagnosticScanSession({
    required this.id,
    required this.vehicleId,
    required this.mode,
    required this.startedAt,
    required this.status,
    required this.readOnly,
    this.completedAt,
    this.protocol = '',
    this.adapterName = '',
    this.vin,
    this.modules = const <EcuModuleInfo>[],
    this.rawRecords = const <DiagnosticRawRecord>[],
    this.dtcCodes = const <String>[],
    this.freezeFrameCodes = const <String>[],
    this.milOn,
    this.dtcCount,
    this.readinessIncomplete = const <String>[],
    this.unavailable = const <UnavailableFeature>[],
    this.dtcAnalysis,
    this.dataCoverage = 0,
    this.notes = '',
    this.pendingCodes = const <String>[],
    this.permanentCodes = const <String>[],
    this.firmwareVersion,
    this.odometerKm,
    this.odometerSource,
    this.userNotes = '',
    this.details,
  });

  final String id;
  final String vehicleId;
  final ScanMode mode;
  final DateTime startedAt;
  final DateTime? completedAt;
  final ScanStatus status;
  final bool readOnly;
  final String protocol;
  final String adapterName;
  final String? vin;
  final List<EcuModuleInfo> modules;
  final List<DiagnosticRawRecord> rawRecords;
  final List<String> dtcCodes;
  final List<String> freezeFrameCodes;
  final bool? milOn;
  final int? dtcCount;
  final List<String> readinessIncomplete;
  final List<UnavailableFeature> unavailable;

  /// لقطة استجابة تحليل DTC من الخادم، مرتبطة بهذه الجلسة تحديداً.
  /// تبقى كـ JSON لتفادي ربط نموذج سجل الصحة بطبقة HTTP/العرض.
  final Map<String, dynamic>? dtcAnalysis;
  final double dataCoverage;
  final String notes;

  /// أكواد Mode 07 (معلّقة) و0A (دائمة) — [dtcCodes] تبقى أكواد Mode 03.
  final List<String> pendingCodes;
  final List<String> permanentCodes;

  /// الفيرموير المستخدم أثناء الفحص (مثل "telelogger 5.1.0 / BLE v2").
  final String? firmwareVersion;

  /// العدّاد وقت الفحص ومصدره (ecu/manual/estimated) — null إن لم يُعرف.
  final double? odometerKm;
  final String? odometerSource;

  /// ملاحظات المستخدم على الجلسة.
  final String userNotes;

  /// تفاصيل الفحص الشامل (ComprehensiveScanResult.toJson): وحدات التحكم،
  /// الأكواد لكل ECU، إطارات التجميد، حالة الأنظمة، Mode 06، الخطوات.
  final Map<String, dynamic>? details;

  bool get succeeded => status != ScanStatus.failed;

  DiagnosticScanSession copyWith({
    String? id,
    String? vehicleId,
    ScanMode? mode,
    DateTime? startedAt,
    DateTime? completedAt,
    ScanStatus? status,
    bool? readOnly,
    String? protocol,
    String? adapterName,
    String? vin,
    List<EcuModuleInfo>? modules,
    List<DiagnosticRawRecord>? rawRecords,
    List<String>? dtcCodes,
    List<String>? freezeFrameCodes,
    bool? milOn,
    int? dtcCount,
    List<String>? readinessIncomplete,
    List<UnavailableFeature>? unavailable,
    Map<String, dynamic>? dtcAnalysis,
    double? dataCoverage,
    String? notes,
    List<String>? pendingCodes,
    List<String>? permanentCodes,
    String? firmwareVersion,
    double? odometerKm,
    String? odometerSource,
    String? userNotes,
    Map<String, dynamic>? details,
  }) {
    return DiagnosticScanSession(
      id: id ?? this.id,
      vehicleId: vehicleId ?? this.vehicleId,
      mode: mode ?? this.mode,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      status: status ?? this.status,
      readOnly: readOnly ?? this.readOnly,
      protocol: protocol ?? this.protocol,
      adapterName: adapterName ?? this.adapterName,
      vin: vin ?? this.vin,
      modules: modules ?? this.modules,
      rawRecords: rawRecords ?? this.rawRecords,
      dtcCodes: dtcCodes ?? this.dtcCodes,
      freezeFrameCodes: freezeFrameCodes ?? this.freezeFrameCodes,
      milOn: milOn ?? this.milOn,
      dtcCount: dtcCount ?? this.dtcCount,
      readinessIncomplete: readinessIncomplete ?? this.readinessIncomplete,
      unavailable: unavailable ?? this.unavailable,
      dtcAnalysis: dtcAnalysis ?? this.dtcAnalysis,
      dataCoverage: dataCoverage ?? this.dataCoverage,
      notes: notes ?? this.notes,
      pendingCodes: pendingCodes ?? this.pendingCodes,
      permanentCodes: permanentCodes ?? this.permanentCodes,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      odometerKm: odometerKm ?? this.odometerKm,
      odometerSource: odometerSource ?? this.odometerSource,
      userNotes: userNotes ?? this.userNotes,
      details: details ?? this.details,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'vehicleId': vehicleId,
        'mode': mode.name,
        'startedAt': startedAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'status': status.name,
        'readOnly': readOnly,
        'protocol': protocol,
        'adapterName': adapterName,
        'vin': vin,
        'modules': modules.map((item) => item.toJson()).toList(),
        'rawRecords': rawRecords.map((item) => item.toJson()).toList(),
        'dtcCodes': dtcCodes,
        'freezeFrameCodes': freezeFrameCodes,
        'milOn': milOn,
        'dtcCount': dtcCount,
        'readinessIncomplete': readinessIncomplete,
        'unavailable': unavailable.map((item) => item.toJson()).toList(),
        'dtcAnalysis': dtcAnalysis,
        'dataCoverage': dataCoverage,
        'notes': notes,
        'pendingCodes': pendingCodes,
        'permanentCodes': permanentCodes,
        if (firmwareVersion != null) 'firmwareVersion': firmwareVersion,
        if (odometerKm != null) 'odometerKm': odometerKm,
        if (odometerSource != null) 'odometerSource': odometerSource,
        if (userNotes.isNotEmpty) 'userNotes': userNotes,
        if (details != null) 'details': details,
      };

  factory DiagnosticScanSession.fromJson(Map<String, dynamic> json) {
    return DiagnosticScanSession(
      id: _string(json['id']),
      vehicleId: _string(json['vehicleId']),
      mode: _enumValue(ScanMode.values, json['mode'], ScanMode.manual),
      startedAt: _dateOrEpoch(json['startedAt']),
      completedAt: _asDate(json['completedAt']),
      status: _enumValue(ScanStatus.values, json['status'], ScanStatus.failed),
      readOnly: json['readOnly'] == true,
      protocol: _string(json['protocol']),
      adapterName: _string(json['adapterName']),
      vin: _stringOrNull(json['vin']),
      modules: (json['modules'] is List)
          ? (json['modules'] as List)
              .whereType<Map>()
              .map((item) =>
                  EcuModuleInfo.fromJson(Map<String, dynamic>.from(item)))
              .toList(growable: false)
          : const <EcuModuleInfo>[],
      rawRecords: (json['rawRecords'] is List)
          ? (json['rawRecords'] as List)
              .whereType<Map>()
              .map((item) =>
                  DiagnosticRawRecord.fromJson(Map<String, dynamic>.from(item)))
              .toList(growable: false)
          : const <DiagnosticRawRecord>[],
      dtcCodes: _stringList(json['dtcCodes']),
      freezeFrameCodes: _stringList(json['freezeFrameCodes']),
      milOn: json['milOn'] is bool ? json['milOn'] as bool : null,
      dtcCount: _asInt(json['dtcCount']),
      readinessIncomplete: _stringList(json['readinessIncomplete']),
      unavailable: (json['unavailable'] is List)
          ? (json['unavailable'] as List)
              .whereType<Map>()
              .map((item) =>
                  UnavailableFeature.fromJson(Map<String, dynamic>.from(item)))
              .toList(growable: false)
          : const <UnavailableFeature>[],
      dtcAnalysis: json['dtcAnalysis'] is Map
          ? Map<String, dynamic>.from(json['dtcAnalysis'] as Map)
          : null,
      dataCoverage:
          (_asDouble(json['dataCoverage']) ?? 0).clamp(0, 1).toDouble(),
      notes: _string(json['notes']),
      pendingCodes: _stringList(json['pendingCodes']),
      permanentCodes: _stringList(json['permanentCodes']),
      firmwareVersion: _stringOrNull(json['firmwareVersion']),
      odometerKm: _asDouble(json['odometerKm']),
      odometerSource: _stringOrNull(json['odometerSource']),
      userNotes: _string(json['userNotes']),
      details: json['details'] is Map
          ? Map<String, dynamic>.from(json['details'] as Map)
          : null,
    );
  }
}

/// سجل كود عطل عبر الزمن.
class DtcRecord {
  const DtcRecord({
    required this.code,
    required this.status,
    required this.firstSeenAt,
    required this.lastSeenAt,
    required this.occurrenceCount,
    required this.scanCount,
    required this.activeInLatestScan,
    required this.source,
    this.lastNotReportedAt,
    this.ecu = '',
    this.protocol = '',
    this.raw = '',
    this.freezeFrame = false,
    this.description = '',
    this.firstSeenOdometerKm,
    this.lastSeenOdometerKm,
    this.reappearanceCount = 0,
    this.manuallyClearedAt,
    this.returnedAfterClear = false,
    this.statesSeen = const <String>[],
  });

  final String code;
  final DtcState status;

  /// أول مشاهدة سجّلها التطبيق — ليست بالضرورة تاريخ العطل الحقيقي
  /// في ECU، لأن الذاكرة التاريخية الكاملة غير متاحة عبر Mode 03.
  final DateTime firstSeenAt;
  final DateTime lastSeenAt;
  final DateTime? lastNotReportedAt;
  final int occurrenceCount;
  final int scanCount;

  /// هل ظهر الكود في آخر فحص ناجح؟ (ملاحظة التطبيق)
  final bool activeInLatestScan;
  final ObservationOrigin source;
  final String ecu;
  final String protocol;
  final String raw;
  final bool freezeFrame;
  final String description;

  /// العدّاد عند أول/آخر مشاهدة سجّلها التطبيق (إن كان معروفاً).
  final double? firstSeenOdometerKm;
  final double? lastSeenOdometerKm;

  /// كم مرة عاد الكود بعد أن اختفى من فحص سابق (متكرر).
  final int reappearanceCount;

  /// آخر مسح يدوي للأكواد نفّذه المستخدم عبر التطبيق.
  final DateTime? manuallyClearedAt;

  /// ظهر الكود مجدداً بعد آخر مسح يدوي.
  final bool returnedAfterClear;

  /// الحالات التي أبلغ بها ECU لهذا الكود عبر الزمن (stored/pending/...).
  final List<String> statesSeen;

  bool get isHistorical => !activeInLatestScan && lastNotReportedAt != null;
  bool get isRecurring => reappearanceCount > 0;

  DtcRecord copyWith({
    String? code,
    DtcState? status,
    DateTime? firstSeenAt,
    DateTime? lastSeenAt,
    DateTime? lastNotReportedAt,
    int? occurrenceCount,
    int? scanCount,
    bool? activeInLatestScan,
    ObservationOrigin? source,
    String? ecu,
    String? protocol,
    String? raw,
    bool? freezeFrame,
    String? description,
    double? firstSeenOdometerKm,
    double? lastSeenOdometerKm,
    int? reappearanceCount,
    DateTime? manuallyClearedAt,
    bool? returnedAfterClear,
    List<String>? statesSeen,
  }) {
    return DtcRecord(
      code: code ?? this.code,
      status: status ?? this.status,
      firstSeenAt: firstSeenAt ?? this.firstSeenAt,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      lastNotReportedAt: lastNotReportedAt ?? this.lastNotReportedAt,
      occurrenceCount: occurrenceCount ?? this.occurrenceCount,
      scanCount: scanCount ?? this.scanCount,
      activeInLatestScan: activeInLatestScan ?? this.activeInLatestScan,
      source: source ?? this.source,
      ecu: ecu ?? this.ecu,
      protocol: protocol ?? this.protocol,
      raw: raw ?? this.raw,
      freezeFrame: freezeFrame ?? this.freezeFrame,
      description: description ?? this.description,
      firstSeenOdometerKm: firstSeenOdometerKm ?? this.firstSeenOdometerKm,
      lastSeenOdometerKm: lastSeenOdometerKm ?? this.lastSeenOdometerKm,
      reappearanceCount: reappearanceCount ?? this.reappearanceCount,
      manuallyClearedAt: manuallyClearedAt ?? this.manuallyClearedAt,
      returnedAfterClear: returnedAfterClear ?? this.returnedAfterClear,
      statesSeen: statesSeen ?? this.statesSeen,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'status': status.name,
        'firstSeenAt': firstSeenAt.toIso8601String(),
        'lastSeenAt': lastSeenAt.toIso8601String(),
        'lastNotReportedAt': lastNotReportedAt?.toIso8601String(),
        'occurrenceCount': occurrenceCount,
        'scanCount': scanCount,
        'activeInLatestScan': activeInLatestScan,
        'source': source.name,
        'ecu': ecu,
        'protocol': protocol,
        'raw': raw,
        'freezeFrame': freezeFrame,
        'description': description,
        if (firstSeenOdometerKm != null)
          'firstSeenOdometerKm': firstSeenOdometerKm,
        if (lastSeenOdometerKm != null)
          'lastSeenOdometerKm': lastSeenOdometerKm,
        'reappearanceCount': reappearanceCount,
        if (manuallyClearedAt != null)
          'manuallyClearedAt': manuallyClearedAt!.toIso8601String(),
        'returnedAfterClear': returnedAfterClear,
        'statesSeen': statesSeen,
      };

  factory DtcRecord.fromJson(Map<String, dynamic> json) {
    return DtcRecord(
      code: _string(json['code']).toUpperCase(),
      status: _enumValue(DtcState.values, json['status'], DtcState.unknown),
      firstSeenAt: _dateOrEpoch(json['firstSeenAt']),
      lastSeenAt: _dateOrEpoch(json['lastSeenAt']),
      lastNotReportedAt: _asDate(json['lastNotReportedAt']),
      occurrenceCount: _asInt(json['occurrenceCount']) ?? 0,
      scanCount: _asInt(json['scanCount']) ?? 0,
      activeInLatestScan: json['activeInLatestScan'] == true,
      source: _enumValue(
          ObservationOrigin.values, json['source'], ObservationOrigin.ecu),
      ecu: _string(json['ecu']),
      protocol: _string(json['protocol']),
      raw: _string(json['raw']),
      freezeFrame: json['freezeFrame'] == true,
      description: _string(json['description']),
      firstSeenOdometerKm: _asDouble(json['firstSeenOdometerKm']),
      lastSeenOdometerKm: _asDouble(json['lastSeenOdometerKm']),
      reappearanceCount: _asInt(json['reappearanceCount']) ?? 0,
      manuallyClearedAt: _asDate(json['manuallyClearedAt']),
      returnedAfterClear: json['returnedAfterClear'] == true,
      statesSeen: _stringList(json['statesSeen']),
    );
  }
}

/// قراءة حساس واحدة في سلسلة زمنية.
class SensorReading {
  const SensorReading({
    required this.id,
    required this.vehicleId,
    required this.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.recordedAt,
    required this.source,
    this.pid,
    this.quality = DataQuality.good,
    this.scanId,
    this.raw = '',
  });

  final String id;
  final String vehicleId;

  /// مفتاح موحّد من [HealthSensorKeys].
  final String key;
  final String label;
  final num value;
  final String unit;
  final DateTime recordedAt;
  final ObservationOrigin source;
  final int? pid;
  final DataQuality quality;
  final String? scanId;
  final String raw;

  SensorReading copyWith({
    String? id,
    String? vehicleId,
    String? key,
    String? label,
    num? value,
    String? unit,
    DateTime? recordedAt,
    ObservationOrigin? source,
    int? pid,
    DataQuality? quality,
    String? scanId,
    String? raw,
  }) {
    return SensorReading(
      id: id ?? this.id,
      vehicleId: vehicleId ?? this.vehicleId,
      key: key ?? this.key,
      label: label ?? this.label,
      value: value ?? this.value,
      unit: unit ?? this.unit,
      recordedAt: recordedAt ?? this.recordedAt,
      source: source ?? this.source,
      pid: pid ?? this.pid,
      quality: quality ?? this.quality,
      scanId: scanId ?? this.scanId,
      raw: raw ?? this.raw,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'vehicleId': vehicleId,
        'key': key,
        'label': label,
        'value': value,
        'unit': unit,
        'recordedAt': recordedAt.toIso8601String(),
        'source': source.name,
        'pid': pid,
        'quality': quality.name,
        'scanId': scanId,
        'raw': raw,
      };

  factory SensorReading.fromJson(Map<String, dynamic> json) {
    final value = _asDouble(json['value']);
    final recordedAt = _asDate(json['recordedAt']);
    final id = _string(json['id']);
    final vehicleId = _string(json['vehicleId']);
    final key = _string(json['key']);
    if (value == null ||
        recordedAt == null ||
        id.isEmpty ||
        vehicleId.isEmpty ||
        key.isEmpty) {
      // قيمة صفرية أو تاريخ Epoch مصطنعان أخطر من تجاهل سجل تالف: قد
      // يظهران كقراءة ECU حقيقية أو يشوّهان الاتجاهات والتقييمات.
      throw const FormatException(
          'قراءة الحساس تفتقد قيمة أو هوية أو وقتاً موثوقاً.');
    }
    return SensorReading(
      id: id,
      vehicleId: vehicleId,
      key: key,
      label: _string(json['label'], key),
      value: value,
      unit: _string(json['unit']),
      recordedAt: recordedAt,
      source: _enumValue(
          ObservationOrigin.values, json['source'], ObservationOrigin.ecu),
      pid: _asInt(json['pid']),
      quality:
          _enumValue(DataQuality.values, json['quality'], DataQuality.unknown),
      scanId: _stringOrNull(json['scanId']),
      raw: _string(json['raw']),
    );
  }
}

/// نتيجة التحقق من إصلاح بمقارنة قبل/بعد.
class RepairVerification {
  const RepairVerification({
    required this.verifiedAt,
    required this.outcome,
    required this.scanId,
    this.scoreBefore,
    this.scoreAfter,
    this.confidenceAfter,
    this.resolvedCodes = const <String>[],
    this.persistingCodes = const <String>[],
    this.newCodes = const <String>[],
    this.notes = '',
  });

  final DateTime verifiedAt;
  final RepairOutcome outcome;
  final String scanId;
  final double? scoreBefore;
  final double? scoreAfter;
  final double? confidenceAfter;
  final List<String> resolvedCodes;
  final List<String> persistingCodes;
  final List<String> newCodes;
  final String notes;

  /// اختفت أكواد دون أن تؤكد المركبة زوالها. تُستنتج من [outcome] ولا تُضاف
  /// إليه: الخادم يقبل قيمه الأربع فقط ويرفض السجل بغيرها. السجلات الأقدم
  /// لا تجمع «بيانات غير كافية» مع درجتين معروفتين، فلا تتغير.
  bool get awaitingConfirmation =>
      outcome == RepairOutcome.insufficientData &&
      resolvedCodes.isNotEmpty &&
      scoreBefore != null &&
      scoreAfter != null;

  String get label => awaitingConfirmation ? 'لم يتأكد بعد' : outcome.label;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'verifiedAt': verifiedAt.toIso8601String(),
        'outcome': outcome.name,
        'scanId': scanId,
        'scoreBefore': scoreBefore,
        'scoreAfter': scoreAfter,
        'confidenceAfter': confidenceAfter,
        'resolvedCodes': resolvedCodes,
        'persistingCodes': persistingCodes,
        'newCodes': newCodes,
        'notes': notes,
      };

  factory RepairVerification.fromJson(Map<String, dynamic> json) {
    return RepairVerification(
      verifiedAt: _dateOrEpoch(json['verifiedAt']),
      outcome: _enumValue(RepairOutcome.values, json['outcome'],
          RepairOutcome.insufficientData),
      scanId: _string(json['scanId']),
      scoreBefore: _asDouble(json['scoreBefore']),
      scoreAfter: _asDouble(json['scoreAfter']),
      confidenceAfter: _asDouble(json['confidenceAfter']),
      resolvedCodes: _stringList(json['resolvedCodes']),
      persistingCodes: _stringList(json['persistingCodes']),
      newCodes: _stringList(json['newCodes']),
      notes: _string(json['notes']),
    );
  }
}

/// سجل صيانة/إصلاح مع لقطة قبل التحقق.
class MaintenanceRecord {
  const MaintenanceRecord({
    required this.id,
    required this.vehicleId,
    required this.type,
    required this.title,
    required this.performedAt,
    required this.createdAt,
    this.description = '',
    this.odometerKm,
    this.partsReplaced = const <String>[],
    this.workshop = '',
    this.notes = '',
    this.scoreBefore,
    this.confidenceBefore,
    this.dtcCodesBefore = const <String>[],
    this.scanIdBefore,
    this.verification,
  });

  final String id;
  final String vehicleId;
  final MaintenanceType type;
  final String title;
  final String description;
  final DateTime performedAt;
  final DateTime createdAt;
  final double? odometerKm;
  final List<String> partsReplaced;
  final String workshop;
  final String notes;
  final double? scoreBefore;
  final double? confidenceBefore;
  final List<String> dtcCodesBefore;
  final String? scanIdBefore;
  final RepairVerification? verification;

  bool get verified => verification != null;

  MaintenanceRecord copyWith({
    String? id,
    String? vehicleId,
    MaintenanceType? type,
    String? title,
    String? description,
    DateTime? performedAt,
    DateTime? createdAt,
    double? odometerKm,
    List<String>? partsReplaced,
    String? workshop,
    String? notes,
    double? scoreBefore,
    double? confidenceBefore,
    List<String>? dtcCodesBefore,
    String? scanIdBefore,
    RepairVerification? verification,
  }) {
    return MaintenanceRecord(
      id: id ?? this.id,
      vehicleId: vehicleId ?? this.vehicleId,
      type: type ?? this.type,
      title: title ?? this.title,
      description: description ?? this.description,
      performedAt: performedAt ?? this.performedAt,
      createdAt: createdAt ?? this.createdAt,
      odometerKm: odometerKm ?? this.odometerKm,
      partsReplaced: partsReplaced ?? this.partsReplaced,
      workshop: workshop ?? this.workshop,
      notes: notes ?? this.notes,
      scoreBefore: scoreBefore ?? this.scoreBefore,
      confidenceBefore: confidenceBefore ?? this.confidenceBefore,
      dtcCodesBefore: dtcCodesBefore ?? this.dtcCodesBefore,
      scanIdBefore: scanIdBefore ?? this.scanIdBefore,
      verification: verification ?? this.verification,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'vehicleId': vehicleId,
        'type': type.name,
        'title': title,
        'description': description,
        'performedAt': performedAt.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'odometerKm': odometerKm,
        'partsReplaced': partsReplaced,
        'workshop': workshop,
        'notes': notes,
        'scoreBefore': scoreBefore,
        'confidenceBefore': confidenceBefore,
        'dtcCodesBefore': dtcCodesBefore,
        'scanIdBefore': scanIdBefore,
        'verification': verification?.toJson(),
      };

  factory MaintenanceRecord.fromJson(Map<String, dynamic> json) {
    final verification = json['verification'];
    return MaintenanceRecord(
      id: _string(json['id']),
      vehicleId: _string(json['vehicleId']),
      type: _enumValue(
          MaintenanceType.values, json['type'], MaintenanceType.maintenance),
      title: _string(json['title']),
      description: _string(json['description']),
      performedAt: _dateOrEpoch(json['performedAt']),
      createdAt: _dateOrEpoch(json['createdAt']),
      odometerKm: _asDouble(json['odometerKm']),
      partsReplaced: _stringList(json['partsReplaced']),
      workshop: _string(json['workshop']),
      notes: _string(json['notes']),
      scoreBefore: _asDouble(json['scoreBefore']),
      confidenceBefore: _asDouble(json['confidenceBefore']),
      dtcCodesBefore: _stringList(json['dtcCodesBefore']),
      scanIdBefore: _stringOrNull(json['scanIdBefore']),
      verification: verification is Map
          ? RepairVerification.fromJson(Map<String, dynamic>.from(verification))
          : null,
    );
  }
}

/// ملاحظة أو إنذار مبكر مع الأدلة ومستوى الثقة.
class HealthFinding {
  const HealthFinding({
    required this.id,
    required this.system,
    required this.kind,
    required this.severity,
    required this.title,
    required this.explanation,
    required this.confidence,
    this.evidence = const <String>[],
    this.recommendedTests = const <String>[],
    this.relatedCodes = const <String>[],
    this.ruleId = '',
  });

  final String id;
  final HealthSystem system;
  final FindingKind kind;
  final FindingSeverity severity;
  final String title;
  final String explanation;

  /// 0..1 — مدى دعم البيانات المتاحة للاستنتاج.
  final double confidence;
  final List<String> evidence;
  final List<String> recommendedTests;
  final List<String> relatedCodes;
  final String ruleId;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'system': system.name,
        'kind': kind.name,
        'severity': severity.name,
        'title': title,
        'explanation': explanation,
        'confidence': confidence,
        'evidence': evidence,
        'recommendedTests': recommendedTests,
        'relatedCodes': relatedCodes,
        'ruleId': ruleId,
      };

  factory HealthFinding.fromJson(Map<String, dynamic> json) {
    return HealthFinding(
      id: _string(json['id']),
      system:
          _enumValue(HealthSystem.values, json['system'], HealthSystem.engine),
      kind:
          _enumValue(FindingKind.values, json['kind'], FindingKind.information),
      severity: _enumValue(
          FindingSeverity.values, json['severity'], FindingSeverity.info),
      title: _string(json['title']),
      explanation: _string(json['explanation']),
      confidence: (_asDouble(json['confidence']) ?? 0).clamp(0, 1).toDouble(),
      evidence: _stringList(json['evidence']),
      recommendedTests: _stringList(json['recommendedTests']),
      relatedCodes: _stringList(json['relatedCodes']),
      ruleId: _string(json['ruleId']),
    );
  }
}

/// صحة نظام فرعي واحد.
class SystemHealth {
  const SystemHealth({
    required this.system,
    required this.status,
    required this.confidence,
    required this.coverage,
    required this.sampleCount,
    required this.methodology,
    this.score,
    this.findings = const <HealthFinding>[],
    this.limitations = const <String>[],
  });

  final HealthSystem system;

  /// null يعني أن البيانات غير كافية لإصدار درجة — لا تُخترع درجة.
  final double? score;
  final HealthStatus status;
  final double confidence;

  /// نسبة البيانات المتاحة من مجموعة الإشارات المتوقعة لهذا النظام.
  final double coverage;
  final int sampleCount;
  final String methodology;
  final List<HealthFinding> findings;
  final List<String> limitations;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'system': system.name,
        'score': score,
        'status': status.name,
        'confidence': confidence,
        'coverage': coverage,
        'sampleCount': sampleCount,
        'methodology': methodology,
        'findings': findings.map((item) => item.toJson()).toList(),
        'limitations': limitations,
      };

  factory SystemHealth.fromJson(Map<String, dynamic> json) {
    return SystemHealth(
      system:
          _enumValue(HealthSystem.values, json['system'], HealthSystem.engine),
      score: _asDouble(json['score']),
      status: _enumValue(
          HealthStatus.values, json['status'], HealthStatus.insufficientData),
      confidence: (_asDouble(json['confidence']) ?? 0).clamp(0, 1).toDouble(),
      coverage: (_asDouble(json['coverage']) ?? 0).clamp(0, 1).toDouble(),
      sampleCount: _asInt(json['sampleCount']) ?? 0,
      methodology: _string(json['methodology']),
      findings: (json['findings'] is List)
          ? (json['findings'] as List)
              .whereType<Map>()
              .map((item) =>
                  HealthFinding.fromJson(Map<String, dynamic>.from(item)))
              .toList(growable: false)
          : const <HealthFinding>[],
      limitations: _stringList(json['limitations']),
    );
  }
}

/// خلاصة سلسلة زمنية لحساس واحد — تُستخدم للعرض والتفسير.
class SensorTrendSummary {
  const SensorTrendSummary({
    required this.key,
    required this.label,
    required this.unit,
    required this.sampleCount,
    required this.latest,
    required this.min,
    required this.max,
    required this.mean,
    required this.firstAt,
    required this.lastAt,
  });

  final String key;
  final String label;
  final String unit;
  final int sampleCount;
  final double latest;
  final double min;
  final double max;
  final double mean;
  final DateTime firstAt;
  final DateTime lastAt;
}

/// التقييم الصحي الشامل الناتج عن محرك التحليل المحلي.
class VehicleHealthAssessment {
  const VehicleHealthAssessment({
    required this.vehicleId,
    required this.generatedAt,
    required this.overallStatus,
    required this.overallConfidence,
    required this.dataCoverage,
    required this.systems,
    required this.limitations,
    required this.methodology,
    this.overallScore,
    this.scanCount = 0,
    this.dtcCount = 0,
    this.readingCount = 0,
    this.trends = const <SensorTrendSummary>[],
  });

  final String vehicleId;
  final DateTime generatedAt;

  /// null عند غياب بيانات كافية — لا تُعرض درجة وهمية.
  final double? overallScore;
  final HealthStatus overallStatus;

  /// 0..1
  final double overallConfidence;

  /// 0..1 — نسبة الإشارات المتاحة من الإشارات المتوقعة.
  final double dataCoverage;
  final List<SystemHealth> systems;
  final List<String> limitations;
  final String methodology;

  /// Machine Learning غير مستخدم حتى تتوفر بيانات تدريب موثوقة.
  final bool machineLearningUsed = false;
  final int scanCount;
  final int dtcCount;
  final int readingCount;
  final List<SensorTrendSummary> trends;

  List<HealthFinding> get findings =>
      systems.expand((system) => system.findings).toList(growable: false)
        ..sort((a, b) => b.severity.index.compareTo(a.severity.index));

  List<HealthFinding> get activeWarnings => findings
      .where(
          (finding) => finding.severity.index >= FindingSeverity.medium.index)
      .toList(growable: false);

  SystemHealth? systemFor(HealthSystem system) {
    for (final item in systems) {
      if (item.system == system) return item;
    }
    return null;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'vehicleId': vehicleId,
        'generatedAt': generatedAt.toIso8601String(),
        'overallScore': overallScore,
        'overallStatus': overallStatus.name,
        'overallConfidence': overallConfidence,
        'dataCoverage': dataCoverage,
        'systems': systems.map((item) => item.toJson()).toList(),
        'limitations': limitations,
        'methodology': methodology,
        'scanCount': scanCount,
        'dtcCount': dtcCount,
        'readingCount': readingCount,
        'trends': trends
            .map((item) => <String, dynamic>{
                  'key': item.key,
                  'label': item.label,
                  'unit': item.unit,
                  'sampleCount': item.sampleCount,
                  'latest': item.latest,
                  'min': item.min,
                  'max': item.max,
                  'mean': item.mean,
                  'firstAt': item.firstAt.toIso8601String(),
                  'lastAt': item.lastAt.toIso8601String(),
                })
            .toList(),
      };

  factory VehicleHealthAssessment.fromJson(Map<String, dynamic> json) {
    return VehicleHealthAssessment(
      vehicleId: _string(json['vehicleId']),
      generatedAt: _dateOrEpoch(json['generatedAt']),
      overallScore: _asDouble(json['overallScore']),
      overallStatus: _enumValue(HealthStatus.values, json['overallStatus'],
          HealthStatus.insufficientData),
      overallConfidence:
          (_asDouble(json['overallConfidence']) ?? 0).clamp(0, 1).toDouble(),
      dataCoverage:
          (_asDouble(json['dataCoverage']) ?? 0).clamp(0, 1).toDouble(),
      systems: (json['systems'] is List)
          ? (json['systems'] as List)
              .whereType<Map>()
              .map((item) =>
                  SystemHealth.fromJson(Map<String, dynamic>.from(item)))
              .toList(growable: false)
          : const <SystemHealth>[],
      limitations: _stringList(json['limitations']),
      methodology: _string(json['methodology']),
      scanCount: _asInt(json['scanCount']) ?? 0,
      dtcCount: _asInt(json['dtcCount']) ?? 0,
      readingCount: _asInt(json['readingCount']) ?? 0,
      trends: const <SensorTrendSummary>[],
    );
  }
}
