/// كتالوج PIDs الوضع 01 (SAE J1979) — المصدر الوحيد لاسم كل PID ووحدته
/// وصيغة فكّه ومجاله الفيزيائي وأولوية استطلاعه في التطبيق.
///
/// يُستخدم في:
/// - [ObdParser.parsePid]/[ObdParser.pidMetadata] (الفك والعرض).
/// - لوحة البيانات الحية (اختيار PIDs المدعومة فعلاً وتكرار استطلاعها).
/// - إطار التجميد (Mode 02) لأنه يستخدم نفس ترميز Mode 01.
library;

import 'models/vehicle_health.dart';

enum PidCategory {
  driving,
  temperature,
  electrical,
  fuel,
  air,
  emissions,
  distance,
  status,
  hybrid,
}

extension PidCategoryX on PidCategory {
  String get label {
    switch (this) {
      case PidCategory.driving:
        return 'القيادة';
      case PidCategory.temperature:
        return 'درجات الحرارة';
      case PidCategory.electrical:
        return 'النظام الكهربائي';
      case PidCategory.fuel:
        return 'الوقود والمحرك';
      case PidCategory.air:
        return 'الهواء والضغط';
      case PidCategory.emissions:
        return 'الانبعاثات';
      case PidCategory.distance:
        return 'المسافات والأزمنة';
      case PidCategory.status:
        return 'الحالة';
      case PidCategory.hybrid:
        return 'الهجين/الكهربائي';
    }
  }
}

/// أولوية الاستطلاع: [fast] كل دورة، [medium] كل ~3 دورات، [slow] كل ~10،
/// [once] مرة واحدة لكل جلسة.
enum PidTier { fast, medium, slow, once }

class PidDefinition {
  const PidDefinition({
    required this.pid,
    required this.label,
    required this.unit,
    required this.category,
    required this.bytes,
    required this.decode,
    this.key,
    this.min,
    this.max,
    this.tier = PidTier.slow,
    this.decimals = 1,
  });

  final int pid;

  /// مفتاح [HealthSensorKeys] الموحّد إن وُجد (للسلاسل الزمنية وخط الأساس).
  final String? key;
  final String label;
  final String unit;
  final PidCategory category;

  /// عدد بايتات البيانات المطلوبة بعد "41 PID".
  final int bytes;
  final num Function(List<int> d) decode;

  /// المجال الفيزيائي الممكن (للتحقق من صحة الرد، وليس "المجال الطبيعي").
  final double? min;
  final double? max;
  final PidTier tier;
  final int decimals;

  String get hex => pid.toRadixString(16).padLeft(2, '0').toUpperCase();

  /// المفتاح المستخدم في الخرائط: مفتاح الصحة إن وجد، وإلا pid_XX.
  String get seriesKey => key ?? 'pid_$hex';

  /// فك البيانات مع التحقق من الطول والمجال؛ null = رد غير صالح.
  num? tryDecode(List<int> data) {
    if (data.length < bytes) return null;
    final value = decode(data);
    if (value is double && (value.isNaN || value.isInfinite)) return null;
    if (min != null && value < min!) return null;
    if (max != null && value > max!) return null;
    return value;
  }
}

int _u16(List<int> d) => (d[0] << 8) | d[1];
double _pct(List<int> d) => d[0] * 100 / 255;
int _temp(List<int> d) => d[0] - 40;
double _trim(List<int> d) => (d[0] - 128) * 100 / 128;

class PidCatalog {
  PidCatalog._();

  static PidDefinition? of(int pid) => _byPid[pid];

  static Iterable<PidDefinition> get all => _definitions;

  static final Map<int, PidDefinition> _byPid = <int, PidDefinition>{
    for (final definition in _definitions) definition.pid: definition,
  };

  /// أسماء الوسوم الموجودة في الكتالوج ومفاتيحها.
  static PidDefinition? byKey(String key) {
    for (final definition in _definitions) {
      if (definition.seriesKey == key) return definition;
    }
    return null;
  }

  static final List<PidDefinition> _definitions = <PidDefinition>[
    PidDefinition(
      pid: 0x04,
      key: HealthSensorKeys.engineLoad,
      label: 'حمل المحرك المحسوب',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      tier: PidTier.fast,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x05,
      key: HealthSensorKeys.coolant,
      label: 'حرارة سائل التبريد',
      unit: '°C',
      category: PidCategory.temperature,
      bytes: 1,
      decode: _temp,
      min: -40,
      max: 215,
      tier: PidTier.medium,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x06,
      key: HealthSensorKeys.stft,
      label: 'تعديل وقود قصير المدى (STFT)',
      unit: '%',
      category: PidCategory.fuel,
      bytes: 1,
      decode: _trim,
      min: -100,
      max: 100,
      tier: PidTier.medium,
    ),
    PidDefinition(
      pid: 0x07,
      key: HealthSensorKeys.ltft,
      label: 'تعديل وقود طويل المدى (LTFT)',
      unit: '%',
      category: PidCategory.fuel,
      bytes: 1,
      decode: _trim,
      min: -100,
      max: 100,
      tier: PidTier.medium,
    ),
    PidDefinition(
      pid: 0x08,
      key: HealthSensorKeys.stft2,
      label: 'تعديل وقود قصير المدى (Bank 2)',
      unit: '%',
      category: PidCategory.fuel,
      bytes: 1,
      decode: _trim,
      min: -100,
      max: 100,
      tier: PidTier.medium,
    ),
    PidDefinition(
      pid: 0x09,
      key: HealthSensorKeys.ltft2,
      label: 'تعديل وقود طويل المدى (Bank 2)',
      unit: '%',
      category: PidCategory.fuel,
      bytes: 1,
      decode: _trim,
      min: -100,
      max: 100,
      tier: PidTier.medium,
    ),
    PidDefinition(
      pid: 0x0A,
      key: HealthSensorKeys.fuelPressure,
      label: 'ضغط الوقود',
      unit: 'kPa',
      category: PidCategory.fuel,
      bytes: 1,
      decode: (d) => d[0] * 3,
      min: 0,
      max: 765,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x0B,
      key: HealthSensorKeys.map,
      label: 'ضغط السحب المطلق',
      unit: 'kPa',
      category: PidCategory.air,
      bytes: 1,
      decode: (d) => d[0],
      min: 0,
      max: 255,
      tier: PidTier.medium,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x0C,
      key: HealthSensorKeys.rpm,
      label: 'دوران المحرك',
      unit: 'RPM',
      category: PidCategory.driving,
      bytes: 2,
      decode: (d) => _u16(d) / 4,
      min: 0,
      max: 16383.75,
      tier: PidTier.fast,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x0D,
      key: HealthSensorKeys.speed,
      label: 'سرعة المركبة',
      unit: 'km/h',
      category: PidCategory.driving,
      bytes: 1,
      decode: (d) => d[0],
      min: 0,
      max: 255,
      tier: PidTier.fast,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x0E,
      key: HealthSensorKeys.timingAdvance,
      label: 'زمن الإشعال المتقدم',
      unit: '°',
      category: PidCategory.fuel,
      bytes: 1,
      decode: (d) => d[0] / 2 - 64,
      min: -64,
      max: 63.5,
      tier: PidTier.medium,
    ),
    PidDefinition(
      pid: 0x0F,
      key: HealthSensorKeys.intakeAir,
      label: 'حرارة هواء السحب',
      unit: '°C',
      category: PidCategory.temperature,
      bytes: 1,
      decode: _temp,
      min: -40,
      max: 215,
      tier: PidTier.medium,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x10,
      key: HealthSensorKeys.maf,
      label: 'معدل تدفق الهواء (MAF)',
      unit: 'g/s',
      category: PidCategory.air,
      bytes: 2,
      decode: (d) => _u16(d) / 100,
      min: 0,
      max: 655.35,
      tier: PidTier.medium,
      decimals: 2,
    ),
    PidDefinition(
      pid: 0x11,
      key: HealthSensorKeys.throttle,
      label: 'موضع الخانق',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      tier: PidTier.fast,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x14,
      key: HealthSensorKeys.o2B1S1,
      label: 'جهد حساس الأكسجين (B1S1)',
      unit: 'V',
      category: PidCategory.emissions,
      bytes: 2,
      decode: (d) => d[0] / 200,
      min: 0,
      max: 1.275,
      decimals: 3,
    ),
    PidDefinition(
      pid: 0x15,
      label: 'جهد حساس الأكسجين (B1S2)',
      unit: 'V',
      category: PidCategory.emissions,
      bytes: 2,
      decode: (d) => d[0] / 200,
      min: 0,
      max: 1.275,
      decimals: 3,
    ),
    PidDefinition(
      pid: 0x1F,
      key: HealthSensorKeys.runtime,
      label: 'مدة تشغيل المحرك',
      unit: 'ث',
      category: PidCategory.distance,
      bytes: 2,
      decode: _u16,
      min: 0,
      max: 65535,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x21,
      label: 'المسافة بعمل مصباح العطل',
      unit: 'km',
      category: PidCategory.distance,
      bytes: 2,
      decode: _u16,
      min: 0,
      max: 65535,
      tier: PidTier.once,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x22,
      label: 'ضغط مجرى الوقود (نسبةً للمشعب)',
      unit: 'kPa',
      category: PidCategory.fuel,
      bytes: 2,
      decode: (d) => _u16(d) * 0.079,
      min: 0,
      max: 5178,
    ),
    PidDefinition(
      pid: 0x23,
      key: HealthSensorKeys.fuelRailPressure,
      label: 'ضغط مجرى الوقود',
      unit: 'kPa',
      category: PidCategory.fuel,
      bytes: 2,
      decode: (d) => _u16(d) * 10,
      min: 0,
      max: 655350,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x2C,
      key: HealthSensorKeys.commandedEgr,
      label: 'أمر إعادة تدوير العادم (EGR)',
      unit: '%',
      category: PidCategory.emissions,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x2D,
      label: 'خطأ EGR',
      unit: '%',
      category: PidCategory.emissions,
      bytes: 1,
      decode: _trim,
      min: -100,
      max: 100,
    ),
    PidDefinition(
      pid: 0x2E,
      label: 'أمر تنظيف التبخير (EVAP purge)',
      unit: '%',
      category: PidCategory.emissions,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x2F,
      key: HealthSensorKeys.fuelLevel,
      label: 'مستوى الوقود',
      unit: '%',
      category: PidCategory.fuel,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x30,
      label: 'دورات الإحماء منذ مسح الأكواد',
      unit: 'مرة',
      category: PidCategory.distance,
      bytes: 1,
      decode: (d) => d[0],
      min: 0,
      max: 255,
      tier: PidTier.once,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x31,
      key: HealthSensorKeys.distanceSinceClear,
      label: 'المسافة منذ مسح الأكواد',
      unit: 'km',
      category: PidCategory.distance,
      bytes: 2,
      decode: _u16,
      min: 0,
      max: 65535,
      tier: PidTier.once,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x32,
      label: 'ضغط بخار نظام التبخير',
      unit: 'Pa',
      category: PidCategory.emissions,
      bytes: 2,
      decode: (d) => _u16(d).toSigned(16) / 4,
      min: -8192,
      max: 8192,
    ),
    PidDefinition(
      pid: 0x33,
      key: HealthSensorKeys.barometric,
      label: 'الضغط الجوي (البارومتر)',
      unit: 'kPa',
      category: PidCategory.air,
      bytes: 1,
      decode: (d) => d[0],
      min: 0,
      max: 255,
      decimals: 0,
    ),
    for (final entry in const <(int, String)>[
      (0x3C, 'B1S1'),
      (0x3D, 'B2S1'),
      (0x3E, 'B1S2'),
      (0x3F, 'B2S2'),
    ])
      PidDefinition(
        pid: entry.$1,
        key: entry.$1 == 0x3C ? HealthSensorKeys.catalystTempB1S1 : null,
        label: 'حرارة المحفّز (${entry.$2})',
        unit: '°C',
        category: PidCategory.emissions,
        bytes: 2,
        decode: (d) => _u16(d) / 10 - 40,
        min: -40,
        max: 6513.5,
        decimals: 0,
      ),
    PidDefinition(
      pid: 0x42,
      key: HealthSensorKeys.controlVoltage,
      label: 'جهد وحدة التحكم',
      unit: 'V',
      category: PidCategory.electrical,
      bytes: 2,
      decode: (d) => _u16(d) / 1000,
      min: 0,
      max: 65.535,
      tier: PidTier.medium,
      decimals: 2,
    ),
    PidDefinition(
      pid: 0x43,
      key: HealthSensorKeys.absoluteLoad,
      label: 'الحمل المطلق',
      unit: '%',
      category: PidCategory.driving,
      bytes: 2,
      decode: (d) => _u16(d) * 100 / 255,
      min: 0,
      max: 25700,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x44,
      key: HealthSensorKeys.lambda,
      label: 'نسبة الهواء/الوقود المكافئة المطلوبة (λ)',
      unit: 'λ',
      category: PidCategory.fuel,
      bytes: 2,
      decode: (d) => _u16(d) * 2 / 65536,
      min: 0,
      max: 2,
      tier: PidTier.medium,
      decimals: 3,
    ),
    PidDefinition(
      pid: 0x45,
      label: 'موضع الخانق النسبي',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x46,
      key: HealthSensorKeys.ambientAir,
      label: 'حرارة الهواء الخارجي',
      unit: '°C',
      category: PidCategory.temperature,
      bytes: 1,
      decode: _temp,
      min: -40,
      max: 215,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x47,
      label: 'موضع الخانق المطلق B',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x49,
      key: HealthSensorKeys.accelPedal,
      label: 'موضع دواسة الوقود (D)',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      tier: PidTier.medium,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x4A,
      label: 'موضع دواسة الوقود (E)',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x4C,
      label: 'أمر مشغّل الخانق',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x4D,
      label: 'زمن التشغيل بمصباح العطل',
      unit: 'دقيقة',
      category: PidCategory.distance,
      bytes: 2,
      decode: _u16,
      min: 0,
      max: 65535,
      tier: PidTier.once,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x4E,
      label: 'الزمن منذ مسح الأكواد',
      unit: 'دقيقة',
      category: PidCategory.distance,
      bytes: 2,
      decode: _u16,
      min: 0,
      max: 65535,
      tier: PidTier.once,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x52,
      label: 'نسبة الإيثانول في الوقود',
      unit: '%',
      category: PidCategory.fuel,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      tier: PidTier.once,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x59,
      label: 'ضغط مجرى الوقود المطلق',
      unit: 'kPa',
      category: PidCategory.fuel,
      bytes: 2,
      decode: (d) => _u16(d) * 10,
      min: 0,
      max: 655350,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x5A,
      label: 'دعسة الوقود النسبية',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x5B,
      key: HealthSensorKeys.hybridBattery,
      label: 'شحن بطارية الهجين المتبقي',
      unit: '%',
      category: PidCategory.hybrid,
      bytes: 1,
      decode: _pct,
      min: 0,
      max: 100,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x5C,
      key: HealthSensorKeys.oilTemperature,
      label: 'حرارة زيت المحرك',
      unit: '°C',
      category: PidCategory.temperature,
      bytes: 1,
      decode: _temp,
      min: -40,
      max: 210,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x5D,
      label: 'توقيت حقن الوقود',
      unit: '°',
      category: PidCategory.fuel,
      bytes: 2,
      decode: (d) => _u16(d) / 128 - 210,
      min: -210,
      max: 301.992,
    ),
    PidDefinition(
      pid: 0x5E,
      key: HealthSensorKeys.fuelRate,
      label: 'معدل استهلاك الوقود',
      unit: 'L/h',
      category: PidCategory.fuel,
      bytes: 2,
      decode: (d) => _u16(d) / 20,
      min: 0,
      max: 3276.75,
      tier: PidTier.medium,
      decimals: 2,
    ),
    PidDefinition(
      pid: 0x61,
      label: 'عزم السائق المطلوب',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: (d) => d[0] - 125,
      min: -125,
      max: 130,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x62,
      key: HealthSensorKeys.torquePercent,
      label: 'عزم المحرك الفعلي',
      unit: '%',
      category: PidCategory.driving,
      bytes: 1,
      decode: (d) => d[0] - 125,
      min: -125,
      max: 130,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0x63,
      label: 'العزم المرجعي للمحرك',
      unit: 'Nm',
      category: PidCategory.driving,
      bytes: 2,
      decode: _u16,
      min: 0,
      max: 65535,
      tier: PidTier.once,
      decimals: 0,
    ),
    PidDefinition(
      pid: 0xA6,
      key: HealthSensorKeys.odometer,
      label: 'عداد المسافة (ECU)',
      unit: 'km',
      category: PidCategory.distance,
      bytes: 4,
      decode: (d) =>
          ((d[0] << 24) | (d[1] << 16) | (d[2] << 8) | d[3]) / 10,
      min: 0,
      max: 429496729.5,
      tier: PidTier.once,
    ),
  ];
}
