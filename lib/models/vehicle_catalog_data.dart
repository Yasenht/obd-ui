/// نماذج كتالوج المركبات الموسّع (الشركات المصنّعة ← الموديلات ← الأجيال ←
/// المحركات) كما يولّدها `tool/vehicle_catalog/build_catalog.dart` في
/// `assets/vehicle_catalog/catalog.json`.
///
/// القراءة متسامحة: حقل ناقص أو رمز غير معروف يُتجاهل ولا يُسقط الكتالوج،
/// حتى يبقى إصدار أحدث من الملف قابلاً للقراءة في نسخة أقدم من التطبيق.
library;

// ---------------------------------------------------------------------------
// مفتاح البحث الموحّد
// ---------------------------------------------------------------------------

const Map<String, String> _folds = <String, String>{
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ç': 'c', //
  'č': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ě': 'e', 'í': 'i',
  'ì': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', 'ó': 'o', 'ò': 'o', 'ô': 'o',
  'ö': 'o', 'õ': 'o', 'ø': 'o', 'ř': 'r', 'š': 's', 'ú': 'u', 'ù': 'u',
  'û': 'u', 'ü': 'u', 'ý': 'y', 'ž': 'z', 'أ': 'ا', 'إ': 'ا', 'آ': 'ا',
  'ة': 'ه', 'ى': 'ي', 'ؤ': 'و', 'ئ': 'ي',
  // أرقام عربية-هندية ← لاتينية ("٣٠٠" = "300").
  '٠': '0', '١': '1', '٢': '2', '٣': '3', '٤': '4', '٥': '5', '٦': '6',
  '٧': '7', '٨': '8', '٩': '9',
};

final RegExp _arabicMarks = RegExp(r'[ً-ْـ]');
final RegExp _nonKey = RegExp(r'[^a-z0-9ء-ي]+');

/// مفتاح مقارنة غير حساس لحالة الأحرف والتشكيل والرموز والمسافات:
/// "Mercedes-Benz" = "mercedes benz" = "MERCEDES BENZ"، و"Škoda" = "skoda"،
/// و"مرسيدس" بهمزة أو بدونها. يطابق دالة `key` في أداة البناء.
String catalogSearchKey(String value) {
  final buffer = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_folds[char] ?? char);
  }
  return buffer
      .toString()
      .replaceAll('&', 'and')
      .replaceAll(_arabicMarks, '')
      .replaceAll(_nonKey, '');
}

// ---------------------------------------------------------------------------
// الرموز
// ---------------------------------------------------------------------------

/// نوع الوقود/منظومة الدفع.
enum VehicleFuelType {
  petrol('petrol', 'بنزين', 'Petrol'),
  diesel('diesel', 'ديزل', 'Diesel'),
  hybrid('hybrid', 'هجين', 'Hybrid'),
  mildHybrid('mhev', 'هجين خفيف', 'Mild hybrid'),
  plugInHybrid('phev', 'هجين قابل للشحن', 'Plug-in hybrid'),
  rangeExtender('erev', 'كهربائي بمولّد مساعد', 'Range-extender EV'),
  electric('ev', 'كهربائي', 'Electric'),
  lpg('lpg', 'غاز LPG', 'LPG'),
  cng('cng', 'غاز طبيعي CNG', 'CNG'),
  hydrogen('fcev', 'هيدروجين (خلية وقود)', 'Hydrogen fuel cell'),
  flexFuel('flex', 'وقود مرن (إيثانول)', 'Flex-fuel');

  const VehicleFuelType(this.code, this.labelAr, this.labelEn);
  final String code;
  final String labelAr;
  final String labelEn;

  String label({bool english = false}) => english ? labelEn : labelAr;

  /// منظومة كهربائية بالكامل: بيانات OBD-II القياسية للانبعاثات غير
  /// إلزامية لها، فقد تكون قراءات المحرك الحية محدودة أو غائبة.
  bool get isBatteryElectric =>
      this == VehicleFuelType.electric || this == VehicleFuelType.hydrogen;

  /// يحمل محركاً حرارياً يعمل بالوقود (أي ما عدا الكهربائي/الهيدروجين).
  bool get hasCombustionEngine => !isBatteryElectric;

  static VehicleFuelType? fromCode(Object? code) {
    if (code is! String) return null;
    final value = code.trim().toLowerCase();
    for (final type in values) {
      if (type.code == value || type.name.toLowerCase() == value) return type;
    }
    return null;
  }
}

/// نوع ناقل الحركة.
enum VehicleTransmissionType {
  manual('MT', 'يدوي', 'Manual'),
  automatic('AT', 'أوتوماتيك', 'Automatic'),
  cvt('CVT', 'أوتوماتيك CVT', 'CVT'),
  dualClutch('DCT', 'ثنائي القابض DCT', 'Dual-clutch (DCT)'),
  automatedManual('AMT', 'يدوي مؤتمت AMT', 'Automated manual (AMT)'),
  singleSpeed('SINGLE', 'سرعة واحدة (كهربائي)', 'Single-speed (EV)');

  const VehicleTransmissionType(this.code, this.labelAr, this.labelEn);
  final String code;
  final String labelAr;
  final String labelEn;

  String label({bool english = false}) => english ? labelEn : labelAr;

  static VehicleTransmissionType? fromCode(Object? code) {
    if (code is! String) return null;
    final value = code.trim().toUpperCase();
    for (final type in values) {
      if (type.code == value || type.name.toUpperCase() == value) return type;
    }
    return null;
  }
}

/// شكل الهيكل.
enum VehicleBodyType {
  sedan('sedan', 'سيدان', 'Sedan'),
  hatchback('hatchback', 'هاتشباك', 'Hatchback'),
  liftback('liftback', 'ليفتباك', 'Liftback'),
  wagon('wagon', 'ستيشن واغن', 'Wagon'),
  coupe('coupe', 'كوبيه', 'Coupe'),
  convertible('convertible', 'مكشوفة', 'Convertible'),
  roadster('roadster', 'رودستر', 'Roadster'),
  suv('suv', 'دفع رباعي SUV', 'SUV'),
  crossover('crossover', 'كروس أوفر', 'Crossover'),
  pickup('pickup', 'بيك أب', 'Pickup'),
  van('van', 'فان', 'Van'),
  minivan('minivan', 'ميني فان', 'Minivan'),
  truck('truck', 'شاحنة', 'Truck'),
  bus('bus', 'حافلة', 'Bus');

  const VehicleBodyType(this.code, this.labelAr, this.labelEn);
  final String code;
  final String labelAr;
  final String labelEn;

  String label({bool english = false}) => english ? labelEn : labelAr;

  static VehicleBodyType? fromCode(Object? code) {
    if (code is! String) return null;
    final value = code.trim().toLowerCase();
    for (final type in values) {
      if (type.code == value) return type;
    }
    return null;
  }
}

/// نظام الدفع.
enum VehicleDriveType {
  fwd('FWD', 'دفع أمامي', 'Front-wheel drive'),
  rwd('RWD', 'دفع خلفي', 'Rear-wheel drive'),
  awd('AWD', 'دفع كلي دائم AWD', 'All-wheel drive'),
  fourWd('4WD', 'دفع رباعي 4×4', '4x4');

  const VehicleDriveType(this.code, this.labelAr, this.labelEn);
  final String code;
  final String labelAr;
  final String labelEn;

  String label({bool english = false}) => english ? labelEn : labelAr;

  static VehicleDriveType? fromCode(Object? code) {
    if (code is! String) return null;
    final value = code.trim().toUpperCase();
    for (final type in values) {
      if (type.code == value) return type;
    }
    return null;
  }
}

/// أسماء المناطق/الأسواق المستخدمة في الكتالوج.
class VehicleMarket {
  VehicleMarket._();

  static const Map<String, (String, String)> _labels =
      <String, (String, String)>{
    'ly': ('ليبيا', 'Libya'),
    'mena': ('الشرق الأوسط وشمال أفريقيا', 'Middle East & North Africa'),
    'gcc': ('الخليج (مواصفات خليجية)', 'GCC'),
    'na': ('أمريكا الشمالية (وارد أمريكي)', 'North America'),
    'latam': ('أمريكا اللاتينية', 'Latin America'),
    'eu': ('أوروبا', 'Europe'),
    'uk': ('المملكة المتحدة', 'United Kingdom'),
    'ru': ('روسيا ورابطة الدول المستقلة', 'Russia & CIS'),
    'cn': ('الصين', 'China'),
    'jp': ('اليابان', 'Japan'),
    'kr': ('كوريا (وارد كوري)', 'Korea'),
    'in': ('الهند', 'India'),
    'asean': ('جنوب شرق آسيا', 'Southeast Asia'),
    'au': ('أستراليا', 'Australia'),
    'af': ('أفريقيا', 'Africa'),
    'global': ('عالمي', 'Global'),
  };

  static List<String> get codes => _labels.keys.toList(growable: false);

  static String label(String code, {bool english = false}) {
    final entry = _labels[code];
    if (entry == null) return code;
    return english ? entry.$2 : entry.$1;
  }
}

// ---------------------------------------------------------------------------
// قراءة متسامحة
// ---------------------------------------------------------------------------

List<String> _strings(Object? raw) => raw is List
    ? raw
        .map((item) => item?.toString().trim() ?? '')
        .where((item) => item.isNotEmpty)
        .toList(growable: false)
    : const <String>[];

int? _int(Object? raw) => raw is num ? raw.toInt() : null;

String? _text(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

List<T> _parsed<T>(Object? raw, T? Function(Map<String, dynamic>) parse) {
  if (raw is! List) return <T>[];
  final result = <T>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final value = parse(Map<String, dynamic>.from(item));
    if (value != null) result.add(value);
  }
  return result;
}

List<E> _codes<E>(Object? raw, E? Function(Object?) parse) {
  final result = <E>[];
  for (final item in _strings(raw)) {
    final value = parse(item);
    if (value != null && !result.contains(value)) result.add(value);
  }
  return List<E>.unmodifiable(result);
}

/// نطاق سنوات إنتاج (to = null: ما زال يُنتج).
class CatalogYears {
  const CatalogYears(this.from, this.to);

  final int from;
  final int? to;

  static CatalogYears? fromJson(Object? raw) {
    if (raw is! List || raw.isEmpty) return null;
    final from = _int(raw.first);
    if (from == null) return null;
    final to = raw.length > 1 ? _int(raw[1]) : from;
    return CatalogYears(from, to);
  }

  /// السنة ضمن النطاق مع سماح [slack] سنة على الطرفين (سنة الموديل قد
  /// تسبق سنة التقويم أو تتأخر عنها).
  bool contains(int year, {int slack = 0, int? currentYear}) {
    final end = to ?? (currentYear ?? DateTime.now().year) + 1;
    return year >= from - slack && year <= end + slack;
  }

  /// "2014–2019" / "2016"، والمفتوح: "منذ 1966" ("since 1966" بالإنجليزية)
  /// — أوضح من "1966–" داخل نص عربي من اليمين لليسار.
  String format({bool english = false}) {
    if (to == null) return english ? 'since $from' : 'منذ $from';
    return to == from ? '$from' : '$from–$to';
  }
}

// ---------------------------------------------------------------------------
// الكيانات
// ---------------------------------------------------------------------------

/// خيار محرك/منظومة دفع.
class CatalogEngine {
  const CatalogEngine({
    required this.id,
    required this.fuel,
    this.displacementL,
    this.code,
    this.cylinders,
    this.powerKw,
    this.powerHp,
    this.transmissions = const <VehicleTransmissionType>[],
    this.drives = const <VehicleDriveType>[],
    this.turbo = false,
    this.markets = const <String>[],
  });

  final String id;
  final VehicleFuelType fuel;
  final double? displacementL;
  final String? code;
  final int? cylinders;
  final int? powerKw;
  final int? powerHp;
  final List<VehicleTransmissionType> transmissions;
  final List<VehicleDriveType> drives;
  final bool turbo;
  final List<String> markets;

  static CatalogEngine? fromJson(Map<String, dynamic> json) {
    final id = _text(json['id']);
    final fuel = VehicleFuelType.fromCode(json['fuel']);
    if (id == null || fuel == null) return null;
    final litres = json['l'];
    return CatalogEngine(
      id: id,
      fuel: fuel,
      displacementL: litres is num ? litres.toDouble() : null,
      code: _text(json['code']),
      cylinders: _int(json['cyl']),
      powerKw: _int(json['kw']),
      powerHp: _int(json['hp']),
      transmissions: _codes(json['trans'], VehicleTransmissionType.fromCode),
      drives: _codes(json['drive'], VehicleDriveType.fromCode),
      turbo: json['turbo'] == true,
      markets: _strings(json['markets']),
    );
  }

  /// قوة المحرك بالحصان (من kW إن لم تُذكر بالحصان).
  int? get horsepower =>
      powerHp ?? (powerKw == null ? null : (powerKw! * 1.341).round());

  /// "1.6L · 4 cyl · 1ZR-FE" / "2.0L · 4 cyl · turbo" / "كهربائي · 150kW".
  ///
  /// الأجزاء التقنية لاتينية في اللغتين عمداً: كلمة عربية بين رموز لاتينية
  /// يبعثرها ترتيب الاتجاه الثنائي (bidi) داخل واجهة RTL.
  String label({bool english = false}) {
    final parts = <String>[];
    if (displacementL != null) {
      parts.add('${displacementL!.toStringAsFixed(1)}L');
    } else {
      parts.add(fuel.label(english: english));
    }
    if (cylinders != null && displacementL != null) {
      parts.add('$cylinders cyl');
    }
    if (turbo) parts.add('turbo');
    if (code != null) parts.add(code!);
    if (powerKw != null) {
      parts.add('${powerKw}kW');
    } else if (powerHp != null) {
      parts.add('$powerHp hp');
    }
    return parts.join(' · ');
  }
}

/// جيل من موديل.
class CatalogGeneration {
  const CatalogGeneration({
    required this.id,
    required this.name,
    required this.years,
    this.label,
    this.bodies = const <VehicleBodyType>[],
    this.markets = const <String>[],
    this.trims = const <String>[],
    this.engines = const <CatalogEngine>[],
  });

  final String id;
  final String name;
  final String? label;
  final CatalogYears years;
  final List<VehicleBodyType> bodies;
  final List<String> markets;
  final List<String> trims;
  final List<CatalogEngine> engines;

  static CatalogGeneration? fromJson(Map<String, dynamic> json) {
    final id = _text(json['id']);
    final name = _text(json['name']);
    final years = CatalogYears.fromJson(json['years']);
    if (id == null || name == null || years == null) return null;
    return CatalogGeneration(
      id: id,
      name: name,
      label: _text(json['label']),
      years: years,
      bodies: _codes(json['body'], VehicleBodyType.fromCode),
      markets: _strings(json['markets']),
      trims: _strings(json['trims']),
      engines:
          List.unmodifiable(_parsed(json['engines'], CatalogEngine.fromJson)),
    );
  }

  /// "E170 (2014–2019)".
  String get displayName => '$name (${years.format()})';
}

/// موديل لشركة مصنّعة.
class CatalogModel {
  const CatalogModel({
    required this.id,
    required this.name,
    required this.years,
    this.aliases = const <String>[],
    this.bodies = const <VehicleBodyType>[],
    this.markets = const <String>[],
    this.engines = const <CatalogEngine>[],
    this.generations = const <CatalogGeneration>[],
  });

  final String id;
  final String name;
  final List<String> aliases;
  final List<VehicleBodyType> bodies;
  final CatalogYears years;
  final List<String> markets;

  /// محركات عامة للموديل (حين لا تُذكر الأجيال).
  final List<CatalogEngine> engines;
  final List<CatalogGeneration> generations;

  static CatalogModel? fromJson(Map<String, dynamic> json) {
    final id = _text(json['id']);
    final name = _text(json['name']);
    final years = CatalogYears.fromJson(json['years']);
    if (id == null || name == null || years == null) return null;
    return CatalogModel(
      id: id,
      name: name,
      aliases: _strings(json['aliases']),
      bodies: _codes(json['body'], VehicleBodyType.fromCode),
      years: years,
      markets: _strings(json['markets']),
      engines:
          List.unmodifiable(_parsed(json['engines'], CatalogEngine.fromJson)),
      generations:
          List.unmodifiable(_parsed(json['gens'], CatalogGeneration.fromJson)),
    );
  }

  /// الأجيال التي تشمل [year] (قد تكون أكثر من جيل عند تداخل الأسواق).
  List<CatalogGeneration> generationsFor(int? year) {
    if (year == null) return generations;
    final exact = generations.where((g) => g.years.contains(year)).toList();
    if (exact.isNotEmpty) return exact;
    // سنة الموديل قد تختلف عن سنة الإنتاج بسنة.
    return generations.where((g) => g.years.contains(year, slack: 1)).toList();
  }

  bool get hasDetails =>
      engines.isNotEmpty ||
      generations.any((g) => g.engines.isNotEmpty || g.trims.isNotEmpty);
}

/// شركة مصنّعة (علامة تجارية).
class CatalogManufacturer {
  const CatalogManufacturer({
    required this.id,
    required this.name,
    required this.nameAr,
    required this.country,
    required this.models,
    this.logo,
    this.regions = const <String>[],
    this.aliases = const <String>[],
    this.years,
    this.parent,
    this.rank,
  });

  final String id;
  final String name;
  final String nameAr;

  /// بلد العلامة (ISO alpha-2).
  final String country;

  /// معرّف الشعار في مجموعة car-logos-dataset (null = لا شعار معروف).
  final String? logo;
  final List<String> regions;
  final List<String> aliases;
  final CatalogYears? years;
  final String? parent;

  /// ترتيب الشيوع في ليبيا/شمال أفريقيا (1 = الأكثر شيوعاً).
  final int? rank;
  final List<CatalogModel> models;

  static CatalogManufacturer? fromJson(Map<String, dynamic> json) {
    final id = _text(json['id']);
    final name = _text(json['name']);
    if (id == null || name == null) return null;
    return CatalogManufacturer(
      id: id,
      name: name,
      nameAr: _text(json['nameAr']) ?? name,
      country: _text(json['country']) ?? '',
      logo: _text(json['logo']),
      regions: _strings(json['regions']),
      aliases: _strings(json['aliases']),
      years: CatalogYears.fromJson(json['years']),
      parent: _text(json['parent']),
      rank: _int(json['rank']),
      models: List.unmodifiable(_parsed(json['models'], CatalogModel.fromJson)),
    );
  }

  bool get commonInLibya => regions.contains('ly') || rank != null;
}

/// رمز WMI (أول 3 محارف من VIN) ← الشركة أو الشركات المحتملة.
class CatalogWmi {
  const CatalogWmi({
    required this.code,
    required this.makes,
    this.country,
    this.note,
  });

  final String code;
  final List<String> makes;
  final String? country;
  final String? note;

  static CatalogWmi? fromJson(Map<String, dynamic> json) {
    final code = _text(json['code'])?.toUpperCase();
    final makes = _strings(
        json['makes'] ?? (json['make'] == null ? null : [json['make']]));
    if (code == null || makes.isEmpty) return null;
    return CatalogWmi(
      code: code,
      makes: makes,
      country: _text(json['country']),
      note: _text(json['note']),
    );
  }
}

/// الكتالوج كاملاً مع فهارس البحث.
class VehicleCatalogData {
  VehicleCatalogData({
    required this.version,
    required List<CatalogManufacturer> manufacturers,
    List<CatalogWmi> wmi = const <CatalogWmi>[],
    this.logoDataset,
  })  : manufacturers = List.unmodifiable(manufacturers),
        wmi = List.unmodifiable(wmi) {
    for (final make in this.manufacturers) {
      _byId[make.id] = make;
      for (final term in <String>[make.name, make.nameAr, ...make.aliases]) {
        final key = catalogSearchKey(term);
        if (key.isNotEmpty) _byKey.putIfAbsent(key, () => make);
      }
      final models = <String, CatalogModel>{};
      for (final model in make.models) {
        _modelById[model.id] = model;
        for (final term in <String>[model.name, ...model.aliases]) {
          final key = catalogSearchKey(term);
          if (key.isNotEmpty) models.putIfAbsent(key, () => model);
        }
      }
      _modelKeys[make.id] = models;
    }
    for (final entry in this.wmi) {
      _wmi[entry.code] = entry;
    }
  }

  final String version;
  final String? logoDataset;
  final List<CatalogManufacturer> manufacturers;
  final List<CatalogWmi> wmi;

  final Map<String, CatalogManufacturer> _byId =
      <String, CatalogManufacturer>{};
  final Map<String, CatalogManufacturer> _byKey =
      <String, CatalogManufacturer>{};
  final Map<String, CatalogModel> _modelById = <String, CatalogModel>{};
  final Map<String, Map<String, CatalogModel>> _modelKeys =
      <String, Map<String, CatalogModel>>{};
  final Map<String, CatalogWmi> _wmi = <String, CatalogWmi>{};

  static VehicleCatalogData fromJson(Map<String, dynamic> json) {
    return VehicleCatalogData(
      version: _text(json['version']) ?? 'unknown',
      logoDataset: _text(json['logoDataset']),
      manufacturers:
          _parsed(json['manufacturers'], CatalogManufacturer.fromJson),
      wmi: _parsed(json['wmi'], CatalogWmi.fromJson),
    );
  }

  int get modelCount =>
      manufacturers.fold(0, (sum, make) => sum + make.models.length);

  CatalogManufacturer? manufacturerById(String? id) =>
      id == null ? null : _byId[id];

  CatalogModel? modelById(String? id) => id == null ? null : _modelById[id];

  /// الشركة من اسمها أو أي اسم بديل (VW، مرسيدس، Chevy...).
  CatalogManufacturer? resolveManufacturer(String? name) {
    if (name == null) return null;
    final key = catalogSearchKey(name);
    return key.isEmpty ? null : _byKey[key];
  }

  /// الموديل من اسمه أو اسم بديل ضمن شركة محددة ("Series 3" ← "3 Series").
  CatalogModel? resolveModel(CatalogManufacturer? make, String? name) {
    if (make == null || name == null) return null;
    final key = catalogSearchKey(name);
    if (key.isEmpty) return null;
    final models = _modelKeys[make.id];
    final direct = models?[key];
    if (direct != null) return direct;
    // "Toyota Corolla" أو "Mazda 3" مكتوبة مع اسم الشركة.
    for (final prefix in <String>[make.name, ...make.aliases]) {
      final p = catalogSearchKey(prefix);
      if (p.isNotEmpty && key.startsWith(p) && key.length > p.length) {
        final rest = models?[key.substring(p.length)];
        if (rest != null) return rest;
      }
    }
    return null;
  }

  /// مدخل WMI مطابق لأول 3 محارف ثم لأول محرفين.
  CatalogWmi? wmiFor(String vin) {
    final value = vin.trim().toUpperCase();
    if (value.length < 2) return null;
    if (value.length >= 3) {
      final exact = _wmi[value.substring(0, 3)];
      if (exact != null) return exact;
    }
    return _wmi[value.substring(0, 2)];
  }
}
