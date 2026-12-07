/// مواصفات المركبة المسجّلة (الجيل، الفئة، المحرك، الوقود، ناقل الحركة...)
/// ونتيجة فك ترميز رقم الهيكل VIN.
///
/// المواصفات وصفية فقط: لا تعني أن أنظمة التشخيص مدعومة. الدعم الفعلي
/// يُكتشف من السيارة عبر جهاز Freematics عند الاتصال.
library;

import 'vehicle_catalog_data.dart';

String? _text(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

int? _int(Object? raw) =>
    raw is num ? raw.toInt() : (raw is String ? int.tryParse(raw) : null);

double? _double(Object? raw) =>
    raw is num ? raw.toDouble() : (raw is String ? double.tryParse(raw) : null);

DateTime? _date(Object? raw) =>
    raw is String ? DateTime.tryParse(raw)?.toUtc() : null;

/// من أين جاءت المواصفات.
enum VehicleSpecSource {
  /// اختيار من الكتالوج المحلي.
  catalog,

  /// مُستنتجة من فك ترميز VIN (ثم راجعها المستخدم).
  vin,

  /// إدخال يدوي (الشركة/الموديل غير موجودين في الكتالوج أو تصحيح يدوي).
  manual,

  /// مزيج مما سبق.
  mixed;

  static VehicleSpecSource fromName(Object? raw) =>
      values.firstWhere((value) => value.name == raw, orElse: () => mixed);
}

/// مواصفات مركبة واحدة. كل الحقول اختيارية: المستخدم قد لا يعرف المحرك أو
/// الجيل، ولا يُفترض شيء نيابة عنه.
class VehicleSpecs {
  const VehicleSpecs({
    this.manufacturerId,
    this.modelId,
    this.generationId,
    this.generation,
    this.trim,
    this.engineId,
    this.engineCode,
    this.displacementL,
    this.cylinders,
    this.powerKw,
    this.fuelType,
    this.transmission,
    this.bodyType,
    this.driveType,
    this.productionMarket,
    this.customManufacturer = false,
    this.customModel = false,
    this.source = VehicleSpecSource.catalog,
    this.vinDecodeSources = const <String>[],
    this.catalogVersion,
    this.updatedAt,
  });

  /// معرّفات الكتالوج (null عند الإدخال اليدوي).
  final String? manufacturerId;
  final String? modelId;
  final String? generationId;

  /// اسم الجيل المعروض (من الكتالوج أو مكتوب يدوياً).
  final String? generation;
  final String? trim;
  final String? engineId;
  final String? engineCode;
  final double? displacementL;
  final int? cylinders;
  final int? powerKw;
  final VehicleFuelType? fuelType;
  final VehicleTransmissionType? transmission;
  final VehicleBodyType? bodyType;
  final VehicleDriveType? driveType;

  /// سوق الإنتاج/المواصفات (gcc، na، eu، kr...) إن عُرف.
  final String? productionMarket;

  /// الشركة/الموديل أُدخلا يدوياً لغيابهما عن الكتالوج.
  final bool customManufacturer;
  final bool customModel;
  final VehicleSpecSource source;

  /// مصادر فك ترميز VIN التي ساهمت (`offline`، `nhtsa`).
  final List<String> vinDecodeSources;
  final String? catalogVersion;
  final DateTime? updatedAt;

  bool get isEmpty =>
      generation == null &&
      trim == null &&
      engineCode == null &&
      displacementL == null &&
      fuelType == null &&
      transmission == null &&
      bodyType == null &&
      driveType == null &&
      productionMarket == null;

  VehicleSpecs copyWith({
    String? manufacturerId,
    String? modelId,
    String? generationId,
    String? generation,
    String? trim,
    String? engineId,
    String? engineCode,
    double? displacementL,
    int? cylinders,
    int? powerKw,
    VehicleFuelType? fuelType,
    VehicleTransmissionType? transmission,
    VehicleBodyType? bodyType,
    VehicleDriveType? driveType,
    String? productionMarket,
    bool? customManufacturer,
    bool? customModel,
    VehicleSpecSource? source,
    List<String>? vinDecodeSources,
    String? catalogVersion,
    DateTime? updatedAt,
  }) {
    return VehicleSpecs(
      manufacturerId: manufacturerId ?? this.manufacturerId,
      modelId: modelId ?? this.modelId,
      generationId: generationId ?? this.generationId,
      generation: generation ?? this.generation,
      trim: trim ?? this.trim,
      engineId: engineId ?? this.engineId,
      engineCode: engineCode ?? this.engineCode,
      displacementL: displacementL ?? this.displacementL,
      cylinders: cylinders ?? this.cylinders,
      powerKw: powerKw ?? this.powerKw,
      fuelType: fuelType ?? this.fuelType,
      transmission: transmission ?? this.transmission,
      bodyType: bodyType ?? this.bodyType,
      driveType: driveType ?? this.driveType,
      productionMarket: productionMarket ?? this.productionMarket,
      customManufacturer: customManufacturer ?? this.customManufacturer,
      customModel: customModel ?? this.customModel,
      source: source ?? this.source,
      vinDecodeSources: vinDecodeSources ?? this.vinDecodeSources,
      catalogVersion: catalogVersion ?? this.catalogVersion,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (manufacturerId != null) 'manufacturerId': manufacturerId,
        if (modelId != null) 'modelId': modelId,
        if (generationId != null) 'generationId': generationId,
        if (generation != null) 'generation': generation,
        if (trim != null) 'trim': trim,
        if (engineId != null) 'engineId': engineId,
        if (engineCode != null) 'engineCode': engineCode,
        if (displacementL != null) 'displacementL': displacementL,
        if (cylinders != null) 'cylinders': cylinders,
        if (powerKw != null) 'powerKw': powerKw,
        if (fuelType != null) 'fuelType': fuelType!.code,
        if (transmission != null) 'transmission': transmission!.code,
        if (bodyType != null) 'bodyType': bodyType!.code,
        if (driveType != null) 'driveType': driveType!.code,
        if (productionMarket != null) 'productionMarket': productionMarket,
        if (customManufacturer) 'customManufacturer': true,
        if (customModel) 'customModel': true,
        'source': source.name,
        if (vinDecodeSources.isNotEmpty) 'vinDecodeSources': vinDecodeSources,
        if (catalogVersion != null) 'catalogVersion': catalogVersion,
        if (updatedAt != null)
          'updatedAt': updatedAt!.toUtc().toIso8601String(),
      };

  /// قراءة متسامحة: مفتاح ناقص أو رمز غير معروف يُتجاهل.
  static VehicleSpecs? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final displacement = _double(raw['displacementL']);
    return VehicleSpecs(
      manufacturerId: _text(raw['manufacturerId']),
      modelId: _text(raw['modelId']),
      generationId: _text(raw['generationId']),
      generation: _text(raw['generation']),
      trim: _text(raw['trim']),
      engineId: _text(raw['engineId']),
      engineCode: _text(raw['engineCode']),
      displacementL:
          displacement != null && displacement > 0 && displacement < 20
              ? displacement
              : null,
      cylinders: _int(raw['cylinders']),
      powerKw: _int(raw['powerKw']),
      fuelType: VehicleFuelType.fromCode(raw['fuelType']),
      transmission: VehicleTransmissionType.fromCode(raw['transmission']),
      bodyType: VehicleBodyType.fromCode(raw['bodyType']),
      driveType: VehicleDriveType.fromCode(raw['driveType']),
      productionMarket: _text(raw['productionMarket']),
      customManufacturer: raw['customManufacturer'] == true,
      customModel: raw['customModel'] == true,
      source: VehicleSpecSource.fromName(raw['source']),
      vinDecodeSources: raw['vinDecodeSources'] is List
          ? (raw['vinDecodeSources'] as List)
              .map((item) => '$item')
              .toList(growable: false)
          : const <String>[],
      catalogVersion: _text(raw['catalogVersion']),
      updatedAt: _date(raw['updatedAt']),
    );
  }

  /// وصف المحرك: "1.6L · 1ZR-FE" أو null.
  String? engineLabel({bool english = false}) {
    final parts = <String>[
      if (displacementL != null) '${displacementL!.toStringAsFixed(1)}L',
      // لاتيني في اللغتين: لا تتبعثر الأجزاء داخل نص عربي (bidi).
      if (cylinders != null) '$cylinders cyl',
      if (engineCode != null) engineCode!,
      if (powerKw != null) '${powerKw}kW',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// سطر موجز للبطاقات والتقارير: "E170 · XLi · 1.6L · بنزين · أوتوماتيك".
  String summary({bool english = false}) {
    final engine = engineLabel(english: english);
    return <String>[
      if (generation != null) generation!,
      if (trim != null) trim!,
      if (engine != null) engine,
      if (fuelType != null) fuelType!.label(english: english),
      if (transmission != null) transmission!.label(english: english),
      if (driveType != null) driveType!.code,
    ].join(' · ');
  }

  /// صفوف (عنوان، قيمة) للعرض والتقارير — الغائب لا يُكتب.
  List<(String, String)> rows({bool english = false}) {
    final engine = engineLabel(english: english);
    return <(String, String)>[
      if (generation != null) (english ? 'Generation' : 'الجيل', generation!),
      if (trim != null) (english ? 'Trim' : 'الفئة', trim!),
      if (engine != null) (english ? 'Engine' : 'المحرك', engine),
      if (fuelType != null)
        (english ? 'Fuel' : 'الوقود', fuelType!.label(english: english)),
      if (transmission != null)
        (
          english ? 'Transmission' : 'ناقل الحركة',
          transmission!.label(english: english)
        ),
      if (bodyType != null)
        (english ? 'Body' : 'الهيكل', bodyType!.label(english: english)),
      if (driveType != null)
        (english ? 'Drive' : 'الدفع', driveType!.label(english: english)),
      if (productionMarket != null)
        (
          english ? 'Market' : 'سوق المواصفات',
          VehicleMarket.label(productionMarket!, english: english)
        ),
    ];
  }
}

/// مصدر فك ترميز VIN.
enum VinDecodeSource {
  /// جدول WMI وقواعد ISO 3779 المضمّنة في التطبيق (بلا إنترنت).
  offline,

  /// خدمة NHTSA vPIC العامة (أدق للسيارات المصنوعة لسوق أمريكا الشمالية).
  nhtsa;

  static VinDecodeSource? fromName(Object? raw) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

/// نتيجة فك ترميز VIN. كل حقل اقتراح قابل للتصحيح، ولا يمنع غياب أي
/// حقل تسجيل المركبة.
class VinDecodeResult {
  const VinDecodeResult({
    required this.vin,
    required this.decodedAt,
    this.checkDigitValid,
    this.wmi,
    this.manufacturerIds = const <String>[],
    this.make,
    this.model,
    this.trim,
    this.series,
    this.modelYear,
    this.modelYearCandidates = const <int>[],
    this.modelYearReliable = false,
    this.plantCountry,
    this.region,
    this.displacementL,
    this.cylinders,
    this.engineCode,
    this.powerKw,
    this.fuelType,
    this.transmission,
    this.bodyType,
    this.driveType,
    this.sources = const <VinDecodeSource>{},
    this.notes = const <String>[],
  });

  final String vin;
  final DateTime decodedAt;

  /// خانة التحقق (الموضع 9) — إلزامية في أمريكا الشمالية فقط؛ null إن
  /// لم يمكن الحكم.
  final bool? checkDigitValid;
  final String? wmi;

  /// معرّفات الشركات المحتملة في الكتالوج (أكثر من واحدة لرموز المجموعات).
  final List<String> manufacturerIds;

  /// اسم الشركة كما يُعرض (من الكتالوج أو NHTSA).
  final String? make;
  final String? model;
  final String? trim;
  final String? series;

  /// سنة الموديل المقترحة.
  final int? modelYear;

  /// كل السنوات الممكنة للرمز (دورة 30 سنة).
  final List<int> modelYearCandidates;

  /// true عندما تحدد القواعد السنة بلا لبس (سيارات أمريكا الشمالية أو
  /// تأكيد NHTSA). خارجها قد لا يرمز الموضع 10 للسنة أصلاً.
  final bool modelYearReliable;

  /// بلد المصنع (ISO alpha-2) — ليس بالضرورة بلد العلامة.
  final String? plantCountry;

  /// المنطقة من المحرف الأول: na، eu، asia، africa، oceania، sa.
  final String? region;
  final double? displacementL;
  final int? cylinders;
  final String? engineCode;
  final int? powerKw;
  final VehicleFuelType? fuelType;
  final VehicleTransmissionType? transmission;
  final VehicleBodyType? bodyType;
  final VehicleDriveType? driveType;
  final Set<VinDecodeSource> sources;

  /// ملاحظات للمستخدم (مثل: "رمز مشترك بين عدة علامات").
  final List<String> notes;

  bool get hasManufacturer => manufacturerIds.isNotEmpty || make != null;

  /// هل يحمل ما يستحق العرض؟
  bool get hasAnything =>
      hasManufacturer ||
      model != null ||
      modelYear != null ||
      fuelType != null ||
      displacementL != null;

  bool get ambiguousManufacturer => manufacturerIds.length > 1;

  VinDecodeResult copyWith({
    List<String>? manufacturerIds,
    String? make,
    String? model,
    String? trim,
    String? series,
    int? modelYear,
    List<int>? modelYearCandidates,
    bool? modelYearReliable,
    String? plantCountry,
    double? displacementL,
    int? cylinders,
    String? engineCode,
    int? powerKw,
    VehicleFuelType? fuelType,
    VehicleTransmissionType? transmission,
    VehicleBodyType? bodyType,
    VehicleDriveType? driveType,
    Set<VinDecodeSource>? sources,
    List<String>? notes,
    DateTime? decodedAt,
  }) {
    return VinDecodeResult(
      vin: vin,
      decodedAt: decodedAt ?? this.decodedAt,
      checkDigitValid: checkDigitValid,
      wmi: wmi,
      manufacturerIds: manufacturerIds ?? this.manufacturerIds,
      make: make ?? this.make,
      model: model ?? this.model,
      trim: trim ?? this.trim,
      series: series ?? this.series,
      modelYear: modelYear ?? this.modelYear,
      modelYearCandidates: modelYearCandidates ?? this.modelYearCandidates,
      modelYearReliable: modelYearReliable ?? this.modelYearReliable,
      plantCountry: plantCountry ?? this.plantCountry,
      region: region,
      displacementL: displacementL ?? this.displacementL,
      cylinders: cylinders ?? this.cylinders,
      engineCode: engineCode ?? this.engineCode,
      powerKw: powerKw ?? this.powerKw,
      fuelType: fuelType ?? this.fuelType,
      transmission: transmission ?? this.transmission,
      bodyType: bodyType ?? this.bodyType,
      driveType: driveType ?? this.driveType,
      sources: sources ?? this.sources,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'vin': vin,
        'decodedAt': decodedAt.toUtc().toIso8601String(),
        if (checkDigitValid != null) 'checkDigitValid': checkDigitValid,
        if (wmi != null) 'wmi': wmi,
        if (manufacturerIds.isNotEmpty) 'manufacturerIds': manufacturerIds,
        if (make != null) 'make': make,
        if (model != null) 'model': model,
        if (trim != null) 'trim': trim,
        if (series != null) 'series': series,
        if (modelYear != null) 'modelYear': modelYear,
        if (modelYearCandidates.isNotEmpty)
          'modelYearCandidates': modelYearCandidates,
        'modelYearReliable': modelYearReliable,
        if (plantCountry != null) 'plantCountry': plantCountry,
        if (region != null) 'region': region,
        if (displacementL != null) 'displacementL': displacementL,
        if (cylinders != null) 'cylinders': cylinders,
        if (engineCode != null) 'engineCode': engineCode,
        if (powerKw != null) 'powerKw': powerKw,
        if (fuelType != null) 'fuelType': fuelType!.code,
        if (transmission != null) 'transmission': transmission!.code,
        if (bodyType != null) 'bodyType': bodyType!.code,
        if (driveType != null) 'driveType': driveType!.code,
        'sources': [for (final source in sources) source.name],
        if (notes.isNotEmpty) 'notes': notes,
      };

  static VinDecodeResult? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final vin = _text(raw['vin']);
    final decodedAt = _date(raw['decodedAt']);
    if (vin == null || decodedAt == null) return null;
    List<String> strings(Object? value) => value is List
        ? value.map((item) => '$item').toList(growable: false)
        : const <String>[];
    return VinDecodeResult(
      vin: vin,
      decodedAt: decodedAt,
      checkDigitValid: raw['checkDigitValid'] is bool
          ? raw['checkDigitValid'] as bool
          : null,
      wmi: _text(raw['wmi']),
      manufacturerIds: strings(raw['manufacturerIds']),
      make: _text(raw['make']),
      model: _text(raw['model']),
      trim: _text(raw['trim']),
      series: _text(raw['series']),
      modelYear: _int(raw['modelYear']),
      modelYearCandidates: raw['modelYearCandidates'] is List
          ? (raw['modelYearCandidates'] as List)
              .map(_int)
              .whereType<int>()
              .toList(growable: false)
          : const <int>[],
      modelYearReliable: raw['modelYearReliable'] == true,
      plantCountry: _text(raw['plantCountry']),
      region: _text(raw['region']),
      displacementL: _double(raw['displacementL']),
      cylinders: _int(raw['cylinders']),
      engineCode: _text(raw['engineCode']),
      powerKw: _int(raw['powerKw']),
      fuelType: VehicleFuelType.fromCode(raw['fuelType']),
      transmission: VehicleTransmissionType.fromCode(raw['transmission']),
      bodyType: VehicleBodyType.fromCode(raw['bodyType']),
      driveType: VehicleDriveType.fromCode(raw['driveType']),
      sources: strings(raw['sources'])
          .map(VinDecodeSource.fromName)
          .whereType<VinDecodeSource>()
          .toSet(),
      notes: strings(raw['notes']),
    );
  }
}
