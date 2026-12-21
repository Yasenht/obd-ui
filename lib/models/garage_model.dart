/// نماذج بيانات المرآب الافتراضي.
///
/// الفصل المقصود:
/// - [GarageModelInfo]: نموذج ثلاثي الأبعاد في المكتبة، ومن يغطيه.
/// - [GarageMatch]: نتيجة مطابقة مركبة مع نموذج، بفروقها المعروفة.
/// - [GarageLook]: مظهر افتراضي اختاره المستخدم. ليس من مواصفات السيارة.
/// - [GarageVehicleSettings]: ما يُحفظ لكل مركبة على هذا الهاتف.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../theme/app_theme_settings.dart' show ThemeColorMath;
import 'vehicle_catalog_data.dart';

String? _text(Object? raw) {
  final value = raw is String ? raw.trim() : null;
  return value == null || value.isEmpty ? null : value;
}

int? _int(Object? raw) => raw is num && raw.isFinite ? raw.toInt() : null;

List<String> _texts(Object? raw) => raw is List
    ? [
        for (final item in raw)
          if (_text(item) case final value?) value,
      ]
    : const [];

/// ما الذي يمثله النموذج: موديل محدد، أو نوع هيكل عام فقط.
@immutable
class GarageModelCoverage {
  const GarageModelCoverage({
    required this.generic,
    this.bodyType,
    this.make,
    this.model,
    this.generationId,
    this.yearFrom,
    this.yearTo,
    this.trims = const [],
    this.markets = const [],
  });

  final bool generic;
  final VehicleBodyType? bodyType;
  final String? make;
  final String? model;
  final String? generationId;
  final int? yearFrom;
  final int? yearTo;
  final List<String> trims;
  final List<String> markets;

  static GarageModelCoverage? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final body = VehicleBodyType.fromCode(raw['bodyType']);
    if (raw['kind'] == 'bodyType') {
      return body == null
          ? null
          : GarageModelCoverage(generic: true, bodyType: body);
    }
    final make = _text(raw['make']), model = _text(raw['model']);
    if (make == null || model == null) return null;
    return GarageModelCoverage(
      generic: false,
      bodyType: body,
      make: make,
      model: model,
      generationId: _text(raw['generationId']),
      yearFrom: _int(raw['yearFrom']),
      yearTo: _int(raw['yearTo']),
      trims: _texts(raw['trims']),
      markets: _texts(raw['markets']),
    );
  }
}

/// حالة مراجعة النموذج لدى الإدارة.
enum GarageVerification { approved, review, rejected }

DateTime? _date(Object? raw) =>
    raw is String ? DateTime.tryParse(raw)?.toUtc() : null;

/// ما يقوله خادمنا عن نموذج جاء من مزوّد خارجي (CarImagesAPI مثلاً).
///
/// الخادم وحده يكلّم المزوّد ويحمل مفاتيحه؛ هنا ما يلزم لعرض النموذج بصدق
/// ولاحترام ترخيصه. انظر CARIMAGES_API_BACKEND_REQUIREMENTS.md.
@immutable
class GarageModelProvider {
  const GarageModelProvider({
    required this.id,
    this.generation,
    this.watermarked = false,
    this.placeholder = false,
    this.fromPhoto = false,
    this.urlExpiresAt,
    this.cacheUntil,
    this.preview,
    this.previews = const {},
  });

  /// معرّف المزوّد، مثل `carimagesapi`.
  final String id;

  /// اسم الجيل كما سمّاه المزوّد، مثل «MK4/A4/1J». للعرض فقط.
  final String? generation;

  /// علامة المزوّد مدمجة في النموذج (الخطة المجانية). لا تُخفى ولا تُزال.
  final bool watermarked;

  /// نموذج بديل عام أعاده المزوّد لأنه لا يملك السيارة. لا يُعرض أبداً
  /// على أنه سيارة المستخدم.
  final bool placeholder;

  /// الشكل مولَّد من صورة واحدة: لا أجزاء منفصلة، والتفاصيل قد تختلف.
  final bool fromPhoto;

  /// انتهاء صلاحية رابط التنزيل الموقَّع. بعده يُطلب رابط جديد.
  final DateTime? urlExpiresAt;

  /// حتى متى يحق للتطبيق الاحتفاظ بنسخة على الهاتف. null = لا يُحفظ.
  final DateTime? cacheUntil;

  /// صورة ثنائية الأبعاد للسيارة نفسها من المزوّد، لمعاينة أو بديل.
  final Uri? preview;

  /// الصورة نفسها بألوان المزوّد ([GarageProviderPaint.names]). ألوان الصور
  /// فقط: لون المجسّم لا يتغير بها.
  final Map<String, Uri> previews;

  static final RegExp _safeId = RegExp(r'^[a-z0-9_\-]{1,40}$');

  static GarageModelProvider? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = _text(raw['id']);
    if (id == null || !_safeId.hasMatch(id)) return null;
    bool flag(String key) => raw[key] == true;
    Uri? https(Object? value) {
      final url = Uri.tryParse(_text(value) ?? '');
      return url != null && url.isScheme('https') && url.host.isNotEmpty
          ? url
          : null;
    }

    final colours = raw['previewUrls'];
    return GarageModelProvider(
      id: id,
      generation: _text(raw['generation']),
      watermarked: flag('watermarked'),
      placeholder: flag('placeholder'),
      fromPhoto: flag('generatedFromImage'),
      urlExpiresAt: _date(raw['urlExpiresAt']),
      cacheUntil: _date(raw['cacheUntil']),
      preview: https(raw['previewUrl']),
      previews: colours is Map
          ? {
              for (final MapEntry(:key, :value) in colours.entries)
                if (GarageProviderPaint.names.contains(key))
                  if (https(value) case final url?) '$key': url,
            }
          : const {},
    );
  }

  /// الرابط الموقَّع انتهى أو سينتهي خلال [margin].
  bool urlExpired(DateTime now,
          {Duration margin = const Duration(seconds: 10)}) =>
      urlExpiresAt != null && !now.add(margin).isBefore(urlExpiresAt!);

  /// يحق حفظ نسخة على الهاتف الآن.
  bool cacheAllowed(DateTime now) =>
      cacheUntil != null && now.isBefore(cacheUntil!);
}

/// سبب رفض سجل من فهرس الخادم ([GarageModelInfo.problemOf]).
enum GarageRecordProblem {
  notObject('not an object'),
  format('format must be "glb"'),
  id('id missing or not [A-Za-z0-9_-]{1,80}'),
  version('version missing or not [A-Za-z0-9_.-]{1,32}'),
  coverage('coverage missing: needs kind + make + model, or kind '
      '"bodyType" + bodyType'),
  size('sizeBytes missing'),
  sha256('sha256 missing or not 64 hex characters'),
  license('license.name missing'),
  source('source missing'),
  url('url missing or not https://'),
  provider('provider invalid: needs id [a-z0-9_-]');

  const GarageRecordProblem(this.reason);

  /// السبب بالإنجليزية كما يُكتب في سجل التشغيل ولفريق الخادم.
  final String reason;
}

@immutable
class GarageModelInfo {
  const GarageModelInfo({
    required this.id,
    required this.version,
    required this.coverage,
    required this.sizeBytes,
    required this.sha256,
    required this.verification,
    required this.published,
    required this.source,
    required this.licenseName,
    this.attribution,
    this.asset,
    this.url,
    this.materialMapping = const {},
    this.provider,
    this.lengthMetres,
    this.record,
  });

  final String id;
  final String version;
  final GarageModelCoverage coverage;
  final int sizeBytes;
  final String sha256;
  final GarageVerification verification;
  final bool published;
  final String source;
  final String licenseName;

  /// نص الإسناد الواجب عرضه بحكم الترخيص (مثل CC-BY)، أو null.
  final String? attribution;

  /// مسار مضمّن داخل التطبيق، أو [url] للتنزيل. واحد منهما فقط.
  final String? asset;
  final Uri? url;

  /// خانة التطبيق ← أسماء المواد في الملف، حين تختلف عن الأسماء القياسية.
  final Map<String, List<String>> materialMapping;

  /// مزوّد خارجي، أو null لنماذج DriveScope نفسها.
  final GarageModelProvider? provider;

  /// الطول الحقيقي بالمتر إن عرفه الخادم. ملفات المزوّد بلا وحدة حقيقية
  /// (طولها نحو 1)، فيُكبَّر النموذج إلى هذا الطول.
  final double? lengthMetres;

  /// السجل كما وصل من الخادم، لحفظه مع النسخة المخزّنة. null للمضمّن.
  final Map<String, Object?>? record;

  bool get bundled => asset != null;

  /// نموذج مزوّد مولَّد بلا أجزاء: العجلات لا تدور فيه.
  bool get rigid => provider?.fromPhoto ?? false;
  String get cacheKey => '$id@$version';

  static final RegExp _safeId = RegExp(r'^[A-Za-z0-9_\-]{1,80}$');
  static final RegExp _safeVersion = RegExp(r'^[A-Za-z0-9_.\-]{1,32}$');
  static final RegExp _sha = RegExp(r'^[0-9a-f]{64}$');

  /// لماذا يرفض [fromJson] سجلاً من الخادم، بالترتيب نفسه، أو null إن قُبل.
  /// للتشخيص فقط (لوحة المطابقة في نسخة التطوير، وسجل التشغيل).
  static String? problem(Object? raw) => problemOf(raw)?.reason;

  /// أول سبب يجعل [fromJson] يرفض سجل الخادم، بترتيب فحصه نفسه.
  static GarageRecordProblem? problemOf(Object? raw) {
    if (raw is! Map) return GarageRecordProblem.notObject;
    if (raw['format'] != 'glb') return GarageRecordProblem.format;
    final id = _text(raw['id']);
    if (id == null || !_safeId.hasMatch(id)) return GarageRecordProblem.id;
    final version = _text(raw['version']);
    if (version == null || !_safeVersion.hasMatch(version)) {
      return GarageRecordProblem.version;
    }
    if (GarageModelCoverage.fromJson(raw['coverage']) == null) {
      return GarageRecordProblem.coverage;
    }
    final size = _int(raw['sizeBytes']);
    if (size == null || size <= 0) return GarageRecordProblem.size;
    final sha = _text(raw['sha256'])?.toLowerCase();
    if (sha == null || !_sha.hasMatch(sha)) return GarageRecordProblem.sha256;
    final license = raw['license'];
    if (license is! Map || _text(license['name']) == null) {
      return GarageRecordProblem.license;
    }
    if (_text(raw['source']) == null) return GarageRecordProblem.source;
    final url = Uri.tryParse(_text(raw['url']) ?? '');
    if (url == null || !url.isScheme('https') || url.host.isEmpty) {
      return GarageRecordProblem.url;
    }
    if (raw['provider'] != null &&
        GarageModelProvider.fromJson(raw['provider']) == null) {
      return GarageRecordProblem.provider;
    }
    return null;
  }

  /// null لأي سجل ناقص أو غير آمن: لا يُعرض نموذج مجهول المصدر أو الترخيص.
  ///
  /// [trusted]: الفهرس المضمّن فقط يحق له الإشارة إلى ملف داخل التطبيق.
  static GarageModelInfo? fromJson(Object? raw, {bool trusted = false}) {
    if (raw is! Map || raw['format'] != 'glb') return null;
    final id = _text(raw['id']), version = _text(raw['version']);
    final coverage = GarageModelCoverage.fromJson(raw['coverage']);
    final size = _int(raw['sizeBytes']);
    final sha = _text(raw['sha256'])?.toLowerCase();
    final license = raw['license'];
    final licenseName = license is Map ? _text(license['name']) : null;
    final source = _text(raw['source']);
    if (id == null ||
        !_safeId.hasMatch(id) ||
        version == null ||
        !_safeVersion.hasMatch(version) ||
        coverage == null ||
        size == null ||
        size <= 0 ||
        sha == null ||
        !_sha.hasMatch(sha) ||
        licenseName == null ||
        source == null) {
      return null;
    }
    final asset = trusted ? _text(raw['asset']) : null;
    final url = Uri.tryParse(_text(raw['url']) ?? '');
    final remote = url != null && url.isScheme('https') && url.host.isNotEmpty;
    if (asset == null && !remote) return null;
    final mapping = raw['materialMapping'];
    final provider = GarageModelProvider.fromJson(raw['provider']);
    // نموذج مزوّد بلا وصف صالح للمزوّد لا يُقبل: لا نعرف ترخيصه ولا علامته.
    if (raw['provider'] != null && provider == null) return null;
    final length = raw['lengthMetres'];
    return GarageModelInfo(
      id: id,
      version: version,
      coverage: coverage,
      sizeBytes: size,
      sha256: sha,
      verification: switch (raw['verification']) {
        'approved' => GarageVerification.approved,
        'rejected' => GarageVerification.rejected,
        _ => GarageVerification.review,
      },
      published: raw['publication'] == 'published',
      source: source,
      licenseName: licenseName,
      attribution: license is Map ? _text(license['attribution']) : null,
      asset: asset,
      url: asset == null ? url : null,
      materialMapping: mapping is Map
          ? {
              for (final MapEntry(:key, :value) in mapping.entries)
                '$key': _texts(value),
            }
          : const {},
      provider: provider,
      lengthMetres: length is num && length >= 2 && length <= 20
          ? length.toDouble()
          : null,
      record: trusted ? null : Map<String, Object?>.from(raw),
    );
  }
}

/// ما نعرفه عن المركبة لأجل المطابقة. لا يحمل VIN ولا اسم المستخدم.
@immutable
class GarageVehicleQuery {
  const GarageVehicleQuery({
    this.make,
    this.model,
    this.year,
    this.generationId,
    this.trim,
    this.bodyType,
    this.market,
  });

  final String? make;
  final String? model;
  final int? year;
  final String? generationId;
  final String? trim;
  final VehicleBodyType? bodyType;
  final String? market;

  @override
  bool operator ==(Object other) =>
      other is GarageVehicleQuery &&
      other.make == make &&
      other.model == model &&
      other.year == year &&
      other.generationId == generationId &&
      other.trim == trim &&
      other.bodyType == bodyType &&
      other.market == market;

  @override
  int get hashCode =>
      Object.hash(make, model, year, generationId, trim, bodyType, market);
}

enum GarageMatchKind {
  /// كل المواصفات المتحقق منها متطابقة.
  exact,

  /// الجيل والهيكل نفسهما، مع فرق بسيط أو معلومة غير مؤكدة.
  generation,

  /// مشابه فقط؛ يحتاج موافقة المستخدم.
  approximate,

  /// يوجد نموذج ينتظر المراجعة، ولا يُعرض.
  underReview,

  unavailable,
}

/// فرق معروف بين النموذج وسيارة المستخدم. يُعرض دائماً.
enum GarageDifference {
  genericShape,
  bodyTypeUnknown,
  bodyTypeDiffers,
  trimUnknown,
  trimDiffers,
  yearUnknown,
  yearOutside,
  generationUnknown,
  generationDiffers,
  marketDiffers,

  /// الشكل أعاد المزوّد بناءه من صورة: قريب من السيارة، لا نسخة مصنع.
  generatedFromPhoto,
}

@immutable
class GarageMatch {
  const GarageMatch(this.kind,
      {this.model, this.differences = const [], this.catalogIssue});

  static const GarageMatch unavailable =
      GarageMatch(GarageMatchKind.unavailable);

  final GarageMatchKind kind;
  final GarageModelInfo? model;
  final List<GarageDifference> differences;

  /// فهرس الخادم لم يُجب، فالنتيجة من النماذج المضمّنة والمخزّنة فقط.
  final GarageCatalogIssue? catalogIssue;

  bool get needsApproval => kind == GarageMatchKind.approximate;

  GarageMatch withIssue(GarageCatalogIssue? issue) => GarageMatch(kind,
      model: model, differences: differences, catalogIssue: issue);
}

/// ألوان صور CarImagesAPI، وأقربها إلى لون السيارة المسجّل.
abstract final class GarageProviderPaint {
  static const List<String> names = [
    'silver',
    'black',
    'grey',
    'blue',
    'red',
    'white',
  ];

  /// أقرب لون للصور، أو null إن لم يقرب أيٌّ منها (أخضر، أصفر، بني…):
  /// يبقى اللون الأصلي للصورة، ولا يُدّعى تطابق.
  static String? nearest(Color color) {
    final hsl = HSLColor.fromColor(color);
    if (hsl.saturation < .18 || hsl.lightness < .12 || hsl.lightness > .92) {
      if (hsl.lightness >= .82) return 'white';
      if (hsl.lightness >= .58) return 'silver';
      if (hsl.lightness >= .28) return 'grey';
      return 'black';
    }
    final hue = hsl.hue;
    if (hue < 18 || hue >= 335) return 'red';
    if (hue >= 195 && hue < 255) return 'blue';
    return null;
  }
}

/// لماذا لم يُجب فهرس النماذج على الخادم. يُعرض للمستخدم بصدق.
enum GarageCatalogIssue {
  offline,
  rateLimited,
  unauthorized,
  unavailable,
}

enum GaragePaintFinish { gloss, metallic, pearl, satin, matte }

enum GarageRimFinish { gloss, brushed, chrome, matte }

enum GarageSeatMaterial { leather, fabric, suede }

T _named<T extends Enum>(List<T> values, Object? raw, T fallback) =>
    values.where((value) => value.name == raw).firstOrNull ?? fallback;

/// مظهر افتراضي. القيم null تعني «كما هي السيارة الأصلية».
@immutable
class GarageLook {
  const GarageLook({
    this.paint,
    this.paintFinish = GaragePaintFinish.gloss,
    this.rim,
    this.rimFinish = GarageRimFinish.gloss,
    this.rimDesign = 1,
    this.wheelInches,
    this.glassOpacity = defaultGlassOpacity,
    this.interior,
    this.seat,
    this.seatMaterial = GarageSeatMaterial.leather,
  });

  static const GarageLook original = GarageLook();
  static const double defaultGlassOpacity = .55;
  static const double minGlassOpacity = .25;
  static const double maxGlassOpacity = .96;
  static const int minWheelInches = 16;
  static const int maxWheelInches = 20;
  static const int defaultWheelInches = 18;
  static const Color defaultRim = Color(0xFFB9BCC0);
  static const Color defaultInterior = Color(0xFF1B1C1F);
  static const Color defaultSeat = Color(0xFF2A2623);

  final Color? paint;
  final GaragePaintFinish paintFinish;
  final Color? rim;
  final GarageRimFinish rimFinish;
  final int rimDesign;
  final int? wheelInches;
  final double glassOpacity;
  final Color? interior;
  final Color? seat;
  final GarageSeatMaterial seatMaterial;

  GarageLook copyWith({
    Color? paint,
    GaragePaintFinish? paintFinish,
    Color? rim,
    GarageRimFinish? rimFinish,
    int? rimDesign,
    int? wheelInches,
    double? glassOpacity,
    Color? interior,
    Color? seat,
    GarageSeatMaterial? seatMaterial,
  }) =>
      GarageLook(
        paint: paint ?? this.paint,
        paintFinish: paintFinish ?? this.paintFinish,
        rim: rim ?? this.rim,
        rimFinish: rimFinish ?? this.rimFinish,
        rimDesign: rimDesign ?? this.rimDesign,
        wheelInches: wheelInches ?? this.wheelInches,
        glassOpacity: glassOpacity ?? this.glassOpacity,
        interior: interior ?? this.interior,
        seat: seat ?? this.seat,
        seatMaterial: seatMaterial ?? this.seatMaterial,
      );

  Map<String, dynamic> toJson() => {
        if (paint != null) 'paint': ThemeColorMath.toHex(paint!),
        'paintFinish': paintFinish.name,
        if (rim != null) 'rim': ThemeColorMath.toHex(rim!),
        'rimFinish': rimFinish.name,
        'rimDesign': rimDesign,
        if (wheelInches != null) 'wheelInches': wheelInches,
        'glassOpacity': glassOpacity,
        if (interior != null) 'interior': ThemeColorMath.toHex(interior!),
        if (seat != null) 'seat': ThemeColorMath.toHex(seat!),
        'seatMaterial': seatMaterial.name,
      };

  /// قراءة متسامحة: كل حقل تالف يعود إلى الأصلي وحده.
  static GarageLook? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final glass = raw['glassOpacity'];
    return GarageLook(
      paint: ThemeColorMath.tryParseHex(raw['paint']),
      paintFinish: _named(GaragePaintFinish.values, raw['paintFinish'],
          GaragePaintFinish.gloss),
      rim: ThemeColorMath.tryParseHex(raw['rim']),
      rimFinish: _named(
          GarageRimFinish.values, raw['rimFinish'], GarageRimFinish.gloss),
      rimDesign: (_int(raw['rimDesign']) ?? 1).clamp(1, 9),
      wheelInches: wheelInchesFrom(raw['wheelInches']),
      glassOpacity: glass is num && glass.isFinite
          ? glass.toDouble().clamp(minGlassOpacity, maxGlassOpacity)
          : defaultGlassOpacity,
      interior: ThemeColorMath.tryParseHex(raw['interior']),
      seat: ThemeColorMath.tryParseHex(raw['seat']),
      seatMaterial: _named(GarageSeatMaterial.values, raw['seatMaterial'],
          GarageSeatMaterial.leather),
    );
  }

  static int? wheelInchesFrom(Object? raw) =>
      _int(raw)?.clamp(minWheelInches, maxWheelInches);

  @override
  bool operator ==(Object other) =>
      other is GarageLook &&
      other.paint == paint &&
      other.paintFinish == paintFinish &&
      other.rim == rim &&
      other.rimFinish == rimFinish &&
      other.rimDesign == rimDesign &&
      other.wheelInches == wheelInches &&
      other.glassOpacity == glassOpacity &&
      other.interior == interior &&
      other.seat == seat &&
      other.seatMaterial == seatMaterial;

  @override
  int get hashCode => Object.hash(paint, paintFinish, rim, rimFinish, rimDesign,
      wheelInches, glassOpacity, interior, seat, seatMaterial);
}

/// ما يُحفظ محلياً لمركبة واحدة.
@immutable
class GarageVehicleSettings {
  const GarageVehicleSettings({
    this.look = GarageLook.original,
    this.environmentId,
    this.actualInterior,
    this.actualWheelInches,
    this.accepted = const {},
    this.declined = const {},
  });

  static const GarageVehicleSettings empty = GarageVehicleSettings();

  final GarageLook look;
  final String? environmentId;

  /// مواصفات حقيقية أدخلها المستخدم بنفسه (لا تُرسل إلى الخادم؛ لا حقل لها).
  final Color? actualInterior;
  final int? actualWheelInches;

  /// النماذج التقريبية التي قبلها المستخدم أو رفضها لهذه المركبة.
  final Set<String> accepted;
  final Set<String> declined;

  GarageVehicleSettings copyWith({
    GarageLook? look,
    String? environmentId,
    Color? actualInterior,
    int? actualWheelInches,
    Set<String>? accepted,
    Set<String>? declined,
  }) =>
      GarageVehicleSettings(
        look: look ?? this.look,
        environmentId: environmentId ?? this.environmentId,
        actualInterior: actualInterior ?? this.actualInterior,
        actualWheelInches: actualWheelInches ?? this.actualWheelInches,
        accepted: accepted ?? this.accepted,
        declined: declined ?? this.declined,
      );

  Map<String, dynamic> toJson() => {
        'look': look.toJson(),
        if (environmentId != null) 'environment': environmentId,
        if (actualInterior != null)
          'actualInterior': ThemeColorMath.toHex(actualInterior!),
        if (actualWheelInches != null) 'actualWheelInches': actualWheelInches,
        if (accepted.isNotEmpty) 'accepted': accepted.toList(),
        if (declined.isNotEmpty) 'declined': declined.toList(),
      };

  static GarageVehicleSettings? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return GarageVehicleSettings(
      look: GarageLook.fromJson(raw['look']) ?? GarageLook.original,
      environmentId: _text(raw['environment']),
      actualInterior: ThemeColorMath.tryParseHex(raw['actualInterior']),
      actualWheelInches: GarageLook.wheelInchesFrom(raw['actualWheelInches']),
      accepted: _texts(raw['accepted']).toSet(),
      declined: _texts(raw['declined']).toSet(),
    );
  }
}

/// ما يدعمه النموذج المحمَّل فعلاً، كما اكتشفه المحرّك من الملف نفسه.
/// كل زر في الشاشة مشروط بحقل هنا.
@immutable
class GarageCapabilities {
  const GarageCapabilities({
    this.parts = const {},
    this.paint = false,
    this.glass = false,
    this.rimColor = false,
    this.rimDesigns = 0,
    this.wheelSize = false,
    this.seat = false,
    this.interiorColor = false,
    this.interiorView = false,
    this.headlights = false,
    this.taillights = false,
    this.turnSignals = false,
    this.wheelSpin = false,
    this.steering = false,
    this.hotspots = const {},
  });

  static const GarageCapabilities none = GarageCapabilities();

  final Set<GaragePart> parts;
  final bool paint;
  final bool glass;
  final bool rimColor;
  final int rimDesigns;
  final bool wheelSize;
  final bool seat;
  final bool interiorColor;
  final bool interiorView;
  final bool headlights;
  final bool taillights;
  final bool turnSignals;
  final bool wheelSpin;
  final bool steering;
  final Set<String> hotspots;

  bool get hasInteractions =>
      parts.isNotEmpty ||
      headlights ||
      taillights ||
      turnSignals ||
      wheelSpin ||
      steering;

  factory GarageCapabilities.fromJson(Object? raw) {
    if (raw is! Map) return none;
    final parts = _texts(raw['parts']).toSet();
    return GarageCapabilities(
      parts: {
        for (final part in GaragePart.values)
          if (parts.contains(part.node)) part,
      },
      paint: raw['paint'] == true,
      glass: raw['glass'] == true,
      rimColor: raw['rimColor'] == true,
      rimDesigns: (_int(raw['rimDesigns']) ?? 0).clamp(0, 9),
      wheelSize: raw['wheelSize'] == true,
      seat: raw['seat'] == true,
      interiorColor: raw['interiorColor'] == true,
      interiorView: raw['interiorView'] == true,
      headlights: raw['headlights'] == true,
      taillights: raw['taillights'] == true,
      turnSignals: raw['turnSignals'] == true,
      wheelSpin: raw['wheelSpin'] == true,
      steering: raw['steering'] == true,
      hotspots: _texts(raw['hotspots']).toSet(),
    );
  }
}

/// الأجزاء التي تُفتح وتُغلق، بأسماء عقدها القياسية في الملف.
enum GaragePart {
  doorFrontLeft('door_front_left'),
  doorFrontRight('door_front_right'),
  doorRearLeft('door_rear_left'),
  doorRearRight('door_rear_right'),
  hood('hood'),
  trunk('trunk'),
  tailgate('tailgate'),
  sunroof('sunroof');

  const GaragePart(this.node);
  final String node;
}

enum GarageView {
  frontThreeQuarter('front_three_quarter'),
  front('front'),
  right('right'),
  left('left'),
  rear('rear'),
  rearThreeQuarter('rear_three_quarter'),
  top('top'),
  interior('interior');

  const GarageView(this.command);
  final String command;
}

/// كاميرات القيادة. الوسم هو اسم الزاوية في المحرّك.
/// كاميرات القيادة. الاسم المحفوظ هو `name`، فلا يُعاد تسمية قيمة قائمة.
enum GarageDriveCamera {
  rearThreeQuarter('rear_three_quarter'),
  frontThreeQuarter('front_three_quarter'),
  side('left'),
  chase('chase'),
  wheel('wheel'),
  rightSide('right'),
  front('front'),
  rear('rear'),
  low('low'),
  top('top');

  const GarageDriveCamera(this.command);
  final String command;
}

/// أي نموذج يظهر أثناء القيادة حين لا تدور عجلات نموذج السيارة.
enum GarageDrivingModel {
  /// نموذج السيارة المطابق نفسه، والعجلات ثابتة.
  matched,

  /// نموذج نوع الهيكل المضمّن: عجلات تدور وأضواء وأبواب.
  animated,
}

/// إعدادات الحركة الحية، لكل المركبات على هذا الهاتف.
@immutable
class GarageMotionSettings {
  const GarageMotionSettings({
    this.sync = true,
    this.animated = true,
    this.environmentId = defaultEnvironment,
    this.camera = GarageDriveCamera.rearThreeQuarter,
    this.cinematic = false,
    this.effects = true,
    this.drivingModel = GarageDrivingModel.matched,
  });

  static const String defaultEnvironment = 'drive_coast';

  /// متابعة بيانات السيارة الحية.
  final bool sync;

  /// متحرك: السيارة والطريق يتحركان. ثابت: الأرقام فقط.
  final bool animated;
  final String environmentId;
  final GarageDriveCamera camera;
  final bool cinematic;

  /// ميل الهيكل واهتزاز المحرك وضبابية العجلات: زينة لا قياس.
  final bool effects;
  final GarageDrivingModel drivingModel;

  GarageMotionSettings copyWith({
    bool? sync,
    bool? animated,
    String? environmentId,
    GarageDriveCamera? camera,
    bool? cinematic,
    bool? effects,
    GarageDrivingModel? drivingModel,
  }) =>
      GarageMotionSettings(
        sync: sync ?? this.sync,
        animated: animated ?? this.animated,
        environmentId: environmentId ?? this.environmentId,
        camera: camera ?? this.camera,
        cinematic: cinematic ?? this.cinematic,
        effects: effects ?? this.effects,
        drivingModel: drivingModel ?? this.drivingModel,
      );

  Map<String, dynamic> toJson() => {
        'sync': sync,
        'animated': animated,
        'environment': environmentId,
        'camera': camera.name,
        'cinematic': cinematic,
        'effects': effects,
        'drivingModel': drivingModel.name,
      };

  factory GarageMotionSettings.fromJson(Object? raw) {
    if (raw is! Map) return const GarageMotionSettings();
    bool flag(String key, bool fallback) =>
        raw[key] is bool ? raw[key] as bool : fallback;
    return GarageMotionSettings(
      sync: flag('sync', true),
      animated: flag('animated', true),
      environmentId: _text(raw['environment']) ?? defaultEnvironment,
      camera: _named(GarageDriveCamera.values, raw['camera'],
          GarageDriveCamera.rearThreeQuarter),
      cinematic: flag('cinematic', false),
      effects: flag('effects', true),
      drivingModel: _named(GarageDrivingModel.values, raw['drivingModel'],
          GarageDrivingModel.matched),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is GarageMotionSettings &&
      other.sync == sync &&
      other.animated == animated &&
      other.environmentId == environmentId &&
      other.camera == camera &&
      other.cinematic == cinematic &&
      other.effects == effects &&
      other.drivingModel == drivingModel;

  @override
  int get hashCode => Object.hash(
      sync, animated, environmentId, camera, cinematic, effects, drivingModel);
}
