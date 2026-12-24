import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/vehicle_catalog_data.dart';
import '../models/vehicle_management.dart';
import '../models/vehicle_specs.dart';
import 'vehicle_catalog.dart';

/// فك ترميز رقم الهيكل VIN (ISO 3779).
///
/// 1. **بلا إنترنت** ([decodeOffline]): الشركة من رمز WMI (جدول الكتالوج
///    المضمّن)، بلد المصنع، خانة التحقق، وسنة الموديل من الموضع 10.
/// 2. **NHTSA vPIC** ([decode]): الموديل والفئة والمحرك والوقود وناقل الحركة
///    — دقيقة للسيارات المصنوعة لسوق أمريكا الشمالية، وضعيفة لغيرها (لا
///    تعرف مثلاً رموز Chery، ولا موديلات السيارات الأوروبية/الخليجية).
///
/// النتيجة اقتراحات يراجعها المستخدم؛ فشل فك الترميز لا يمنع التسجيل أبداً.
/// يُرسل رقم الهيكل وحده إلى NHTSA، والنتائج تُخزَّن محلياً لتجنّب التكرار.
class VinDecoder {
  VinDecoder({
    VehicleCatalog? catalog,
    http.Client? client,
    Future<SharedPreferences> Function()? preferences,
    DateTime Function()? clock,
    this.timeout = const Duration(seconds: 12),
  })  : _catalog = catalog ?? VehicleCatalog.shared,
        _client = client,
        _preferences = preferences ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  static final VinDecoder shared = VinDecoder();

  final VehicleCatalog _catalog;
  final http.Client? _client;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _clock;
  final Duration timeout;

  static const String _cachePrefix = 'vin_decode_nhtsa_v1:';
  static const String _cacheIndex = 'vin_decode_nhtsa_v1.index';
  static const Duration cacheTtl = Duration(days: 180);
  static const Duration missTtl = Duration(days: 7);
  static const int maxCachedVins = 30;

  final Map<String, Future<({VinDecodeResult? result, bool failed})>>
      _inFlight = <String, Future<({VinDecodeResult? result, bool failed})>>{};

  // ===========================================================================
  // قواعد ISO 3779 (ساكنة، قابلة للاختبار)
  // ===========================================================================

  static const Map<String, int> _transliteration = <String, int>{
    'A': 1, 'B': 2, 'C': 3, 'D': 4, 'E': 5, 'F': 6, 'G': 7, 'H': 8, //
    'J': 1, 'K': 2, 'L': 3, 'M': 4, 'N': 5, 'P': 7, 'R': 9, 'S': 2,
    'T': 3, 'U': 4, 'V': 5, 'W': 6, 'X': 7, 'Y': 8, 'Z': 9,
  };
  static const List<int> _weights = <int>[
    8, 7, 6, 5, 4, 3, 2, 10, 0, 9, 8, 7, 6, 5, 4, 3, 2, //
  ];

  /// خانة التحقق المتوقعة ('0'-'9' أو 'X')، أو null لرقم غير صالح.
  static String? expectedCheckDigit(String vin) {
    final value = VehicleVin.normalize(vin);
    if (!VehicleVin.isValid(value)) return null;
    var sum = 0;
    for (var i = 0; i < 17; i++) {
      final char = value[i];
      final digit = int.tryParse(char) ?? _transliteration[char];
      if (digit == null) return null;
      sum += digit * _weights[i];
    }
    final remainder = sum % 11;
    return remainder == 10 ? 'X' : '$remainder';
  }

  static bool isCheckDigitValid(String vin) {
    final expected = expectedCheckDigit(vin);
    return expected != null && VehicleVin.normalize(vin)[8] == expected;
  }

  /// المنطقة من المحرف الأول.
  static String? regionOf(String vin) {
    if (vin.isEmpty) return null;
    final c = vin[0].toUpperCase();
    if ('12345'.contains(c)) return 'na';
    if ('67'.contains(c)) return 'oceania';
    if ('89'.contains(c)) return 'sa';
    if ('ABCDEFGH'.contains(c)) return 'africa';
    if ('JKLMNPR'.contains(c)) return 'asia';
    if ('STUVWXYZ'.contains(c)) return 'eu';
    return null;
  }

  /// أمريكا الشمالية: خانة التحقق والسنة في الموضع 10 إلزاميتان.
  static bool isNorthAmerican(String vin) => regionOf(vin) == 'na';

  static const String _yearCodes = 'ABCDEFGHJKLMNPRSTVWXY123456789';

  /// كل السنوات التي قد يرمز لها الموضع 10 (دورة 30 سنة) ضمن
  /// [1980، السنة القادمة]، الأحدث أولاً.
  static List<int> modelYearCandidates(String vin, {int? currentYear}) {
    final value = VehicleVin.normalize(vin);
    if (value.length != 17) return const <int>[];
    final index = _yearCodes.indexOf(value[9]);
    if (index < 0) return const <int>[];
    final last = (currentYear ?? DateTime.now().year) + 1;
    final years = <int>[];
    for (var year = 1980 + index; year <= last; year += 30) {
      years.add(year);
    }
    return years.reversed.toList(growable: false);
  }

  /// سنة الموديل بقاعدة أمريكا الشمالية: الموضع 7 رقمي ← 1980–2009،
  /// حرفي ← 2010–2039. null إن لم تنطبق القاعدة.
  static int? northAmericanModelYear(String vin, {int? currentYear}) {
    final value = VehicleVin.normalize(vin);
    if (value.length != 17 || !isNorthAmerican(value)) return null;
    final index = _yearCodes.indexOf(value[9]);
    if (index < 0) return null;
    final letter = RegExp(r'[A-Z]').hasMatch(value[6]);
    final year = 1980 + index + (letter ? 30 : 0);
    final last = (currentYear ?? DateTime.now().year) + 1;
    return year <= last ? year : null;
  }

  /// بلد المصنع من أول محرفين (أشهر النطاقات فقط؛ null إن لم يُعرف).
  static String? plantCountryOf(String vin) {
    final value = VehicleVin.normalize(vin);
    if (value.length < 2) return null;
    final a = value[0];
    final b = value[1];
    bool inRange(String from, String to) {
      const order = 'ABCDEFGHJKLMNPRSTUVWXYZ1234567890';
      final i = order.indexOf(b);
      return i >= order.indexOf(from) && i <= order.indexOf(to);
    }

    switch (a) {
      case '1':
      case '4':
      case '5':
        return 'US';
      case '2':
        return 'CA';
      case '3':
        return inRange('A', 'W') ? 'MX' : null;
      case '6':
        return inRange('A', 'W') ? 'AU' : null;
      case '9':
        return (inRange('A', 'E') || inRange('3', '9')) ? 'BR' : null;
      case '8':
        return inRange('A', 'E') ? 'AR' : null;
      case 'A':
        return inRange('A', 'H') ? 'ZA' : null;
      case 'J':
        return 'JP';
      case 'K':
        return inRange('L', 'R') ? 'KR' : null;
      case 'L':
        return 'CN';
      case 'M':
        if (inRange('A', 'E')) return 'IN';
        if (inRange('F', 'K')) return 'ID';
        if (inRange('L', 'R')) return 'TH';
        return null;
      case 'N':
        if (inRange('A', 'E')) return 'IR';
        if (inRange('L', 'R')) return 'TR';
        return null;
      case 'P':
        return inRange('L', 'R') ? 'MY' : null;
      case 'S':
        return inRange('A', 'M') ? 'GB' : null;
      case 'T':
        if (inRange('J', 'P')) return 'CZ';
        if (inRange('R', 'V')) return 'HU';
        return null;
      case 'U':
        if (inRange('5', '7')) return 'SK';
        if (inRange('U', 'Z')) return 'RO';
        return null;
      case 'V':
        if (inRange('F', 'R')) return 'FR';
        if (inRange('S', 'W')) return 'ES';
        return null;
      case 'W':
        return 'DE';
      case 'X':
        if (inRange('L', 'R')) return 'NL';
        if (inRange('S', 'W') || inRange('3', '0')) return 'RU';
        return null;
      case 'Y':
        if (inRange('A', 'E')) return 'BE';
        if (inRange('S', 'W')) return 'SE';
        return null;
      case 'Z':
        return inRange('A', 'R') ? 'IT' : null;
    }
    return null;
  }

  // ===========================================================================
  // فك الترميز
  // ===========================================================================

  /// فك ترميز فوري بلا إنترنت. يعيد null لرقم غير صالح الصيغة.
  VinDecodeResult? decodeOffline(String vin, {VehicleCatalogData? data}) {
    final value = VehicleVin.normalize(vin);
    if (!VehicleVin.isValid(value)) return null;
    final catalog = data ?? _catalog.dataOrSeed;
    final now = _clock();
    final northAmerican = isNorthAmerican(value);
    final checkValid = isCheckDigitValid(value);
    final notes = <String>[];

    final wmi = catalog.wmiFor(value);
    final ids = <String>[
      for (final id in wmi?.makes ?? const <String>[])
        if (catalog.manufacturerById(id) != null) id,
    ];
    if (ids.length > 1) {
      notes
          .add('رمز الشركة (WMI) مشترك بين عدة علامات — اختر العلامة الصحيحة.');
    }
    if (ids.isEmpty) {
      notes.add('رمز الشركة (WMI) غير موجود في الجدول المحلي.');
    }

    final candidates = modelYearCandidates(value, currentYear: now.year);
    final naYear = northAmericanModelYear(value, currentYear: now.year);
    int? year = naYear;
    var reliable = naYear != null && checkValid;
    if (year == null && candidates.isNotEmpty) {
      // خارج أمريكا الشمالية قد لا يرمز الموضع 10 للسنة: اقتراح فقط.
      year = candidates.first;
      reliable = false;
      notes.add('سنة الموديل من الموضع 10 تقديرية خارج أمريكا الشمالية — '
          'تحقق منها.');
    }
    if (northAmerican && !checkValid) {
      notes.add('خانة التحقق (الموضع 9) لا تطابق — راجع الرقم.');
    }

    return VinDecodeResult(
      vin: value,
      decodedAt: now.toUtc(),
      checkDigitValid: northAmerican ? checkValid : (checkValid ? true : null),
      wmi: value.substring(0, 3),
      manufacturerIds: ids,
      make: ids.length == 1 ? catalog.manufacturerById(ids.first)?.name : null,
      modelYear: year,
      modelYearCandidates: candidates,
      modelYearReliable: reliable,
      plantCountry: wmi?.country ?? plantCountryOf(value),
      region: regionOf(value),
      sources: const <VinDecodeSource>{VinDecodeSource.offline},
      notes: notes,
    );
  }

  /// هل يُستعلم من NHTSA تلقائياً؟ فقط لأرقام أمريكا الشمالية، حيث تملك
  /// الخدمة بيانات الموديل والمحرك؛ لغيرها يبقى الطلب يدوياً.
  static bool prefersOnlineLookup(String vin) =>
      isNorthAmerican(VehicleVin.normalize(vin));

  /// فك ترميز كامل: محلي ثم NHTSA (إن [allowOnline]) مع التخزين المؤقت.
  /// لا يرمي: فشل الشبكة يعيد النتيجة المحلية مع ملاحظة.
  Future<VinDecodeResult?> decode(String vin, {bool allowOnline = true}) async {
    final value = VehicleVin.normalize(vin);
    if (!VehicleVin.isValid(value)) return null;
    final data = await _catalog.load();
    final offline = decodeOffline(value, data: data);
    if (offline == null || !allowOnline) return offline;

    final lookup = await (_inFlight[value] ??=
        // جسم كتلي: إعادة القيمة المحذوفة (المستقبل نفسه) تجعله ينتظر ذاته.
        _nhtsa(value).whenComplete(() {
      _inFlight.remove(value);
    }));
    final online = lookup.result;
    if (online == null) {
      return offline.copyWith(notes: <String>[
        ...offline.notes,
        if (lookup.failed)
          'تعذر الاتصال بخدمة NHTSA — النتيجة من البيانات المحلية فقط.'
        else
          'لا تملك خدمة NHTSA بيانات تفصيلية لهذا الرقم.',
      ]);
    }
    return merge(offline, online, data: data);
  }

  /// دمج النتيجة المحلية مع NHTSA: NHTSA أدق للموديل والمحرك؛ الشركة تُطبَّع
  /// إلى اسم الكتالوج (VOLKSWAGEN ← Volkswagen).
  VinDecodeResult merge(VinDecodeResult offline, VinDecodeResult online,
      {VehicleCatalogData? data}) {
    final catalog = data ?? _catalog.dataOrSeed;
    var ids = offline.manufacturerIds;
    String? make = offline.make;
    final resolved = catalog.resolveManufacturer(online.make);
    if (resolved != null) {
      // NHTSA تحسم الرموز المشتركة (FCA، GM...) إن طابقت أحد المرشحين.
      if (ids.isEmpty || ids.contains(resolved.id)) {
        ids = <String>[resolved.id];
        make = resolved.name;
      } else {
        // العلامة الفرعية (Range Rover) مسجّلة لدى NHTSA باسم الأم.
        final child = ids
            .map(catalog.manufacturerById)
            .whereType<CatalogManufacturer>()
            .where((m) => m.parent == resolved.id)
            .toList();
        if (child.length == 1) {
          ids = <String>[child.first.id];
          make = child.first.name;
        }
      }
    } else if (online.make != null && ids.isEmpty) {
      make = _titleCase(online.make!);
    }

    var year = offline.modelYear;
    var reliable = offline.modelYearReliable;
    if (online.modelYear != null &&
        (offline.modelYearCandidates.isEmpty ||
            offline.modelYearCandidates.contains(online.modelYear))) {
      year = online.modelYear;
      reliable = true;
    }
    final notes = offline.notes
        .where((note) =>
            !(reliable && note.startsWith('سنة الموديل')) &&
            !(ids.length == 1 && note.startsWith('رمز الشركة')))
        .toList();

    return offline.copyWith(
      manufacturerIds: ids,
      make: make,
      model: online.model,
      trim: online.trim,
      series: online.series,
      modelYear: year,
      modelYearReliable: reliable,
      plantCountry: online.plantCountry ?? offline.plantCountry,
      displacementL: online.displacementL,
      cylinders: online.cylinders,
      engineCode: online.engineCode,
      powerKw: online.powerKw,
      fuelType: online.fuelType,
      transmission: online.transmission,
      bodyType: online.bodyType,
      driveType: online.driveType,
      sources: <VinDecodeSource>{...offline.sources, ...online.sources},
      notes: notes,
    );
  }

  static String _titleCase(String value) => value
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');

  Future<({VinDecodeResult? result, bool failed})> _nhtsa(String vin) async {
    final prefs = await _prefsOrNull();
    final cached = _readCache(prefs, vin);
    if (cached != null) return (result: cached.$1, failed: false);

    final client = _client ?? http.Client();
    try {
      final response = await client
          .get(Uri.https(
            'vpic.nhtsa.dot.gov',
            '/api/vehicles/DecodeVinValues/$vin',
            const <String, String>{'format': 'json'},
          ))
          .timeout(timeout);
      if (response.statusCode != 200) {
        return (result: null, failed: true);
      }
      final result = parseNhtsa(vin, utf8.decode(response.bodyBytes),
          decodedAt: _clock().toUtc());
      await _writeCache(prefs, vin, result);
      return (result: result, failed: false);
    } catch (error) {
      // شبكة غير متاحة/مهلة: لا يُخزَّن شيء فتُعاد المحاولة لاحقاً.
      debugPrint('VinDecoder: NHTSA غير متاحة: $error');
      return (result: null, failed: true);
    } finally {
      if (_client == null) client.close();
    }
  }

  /// تحليل استجابة `DecodeVinValues`. null إن لم تحمل بيانات مفيدة أو
  /// رفضت الخدمة الرقم.
  static VinDecodeResult? parseNhtsa(String vin, String body,
      {required DateTime decodedAt}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map || decoded['Results'] is! List) return null;
    final results = decoded['Results'] as List;
    if (results.isEmpty || results.first is! Map) return null;
    final r = Map<String, dynamic>.from(results.first as Map);
    String? field(String key) {
      final value = '${r[key] ?? ''}'.trim();
      if (value.isEmpty ||
          value == 'Not Applicable' ||
          value.toLowerCase() == 'null') {
        return null;
      }
      return value;
    }

    final errors =
        (field('ErrorCode') ?? '').split(',').map((e) => e.trim()).toSet();
    // 6: رقم ناقص، 400: أحرف غير صالحة، 7: الشركة غير مسجلة.
    if (errors.contains('6') || errors.contains('400')) return null;

    final make = field('Make');
    if (make == null) return null;
    final displacement = double.tryParse(field('DisplacementL') ?? '');
    final year = int.tryParse(field('ModelYear') ?? '');
    final kw = double.tryParse(field('EngineKW') ?? '');
    return VinDecodeResult(
      vin: vin,
      decodedAt: decodedAt,
      make: make,
      model: field('Model'),
      trim: field('Trim'),
      series: field('Series'),
      modelYear: year,
      displacementL: displacement == null || displacement <= 0
          ? null
          : (displacement * 10).round() / 10,
      cylinders: int.tryParse(field('EngineCylinders') ?? ''),
      engineCode: field('EngineModel'),
      powerKw: kw?.round(),
      fuelType:
          _nhtsaFuel(field('FuelTypePrimary'), field('ElectrificationLevel')),
      transmission: _nhtsaTransmission(field('TransmissionStyle')),
      bodyType: _nhtsaBody(field('BodyClass')),
      driveType: _nhtsaDrive(field('DriveType')),
      plantCountry: _nhtsaCountry(field('PlantCountry')),
      sources: const <VinDecodeSource>{VinDecodeSource.nhtsa},
    );
  }

  static VehicleFuelType? _nhtsaFuel(String? primary, String? electrification) {
    final e = electrification?.toLowerCase() ?? '';
    if (e.startsWith('bev')) return VehicleFuelType.electric;
    if (e.startsWith('phev')) return VehicleFuelType.plugInHybrid;
    if (e.startsWith('fcev')) return VehicleFuelType.hydrogen;
    if (e.contains('mild')) return VehicleFuelType.mildHybrid;
    if (e.contains('hev')) return VehicleFuelType.hybrid;
    final p = primary?.toLowerCase() ?? '';
    if (p.isEmpty) return null;
    if (p.contains('electric')) return VehicleFuelType.electric;
    if (p.contains('diesel')) return VehicleFuelType.diesel;
    if (p.contains('flexible') || p.contains('ffv')) {
      return VehicleFuelType.flexFuel;
    }
    if (p.contains('cng') || p.contains('compressed natural')) {
      return VehicleFuelType.cng;
    }
    if (p.contains('lpg') || p.contains('propane')) return VehicleFuelType.lpg;
    if (p.contains('hydrogen')) return VehicleFuelType.hydrogen;
    if (p.contains('gasoline')) return VehicleFuelType.petrol;
    return null;
  }

  static VehicleTransmissionType? _nhtsaTransmission(String? value) {
    final v = value?.toLowerCase() ?? '';
    if (v.isEmpty) return null;
    if (v.contains('cvt') || v.contains('continuously')) {
      return VehicleTransmissionType.cvt;
    }
    if (v.contains('dct') ||
        v.contains('dual-clutch') ||
        v.contains('dual clutch')) {
      return VehicleTransmissionType.dualClutch;
    }
    if (v.contains('amt') || v.contains('automated manual')) {
      return VehicleTransmissionType.automatedManual;
    }
    if (v.contains('manual')) return VehicleTransmissionType.manual;
    if (v.contains('automatic')) return VehicleTransmissionType.automatic;
    return null;
  }

  static VehicleBodyType? _nhtsaBody(String? value) {
    final v = value?.toLowerCase() ?? '';
    if (v.isEmpty) return null;
    if (v.contains('sedan')) return VehicleBodyType.sedan;
    if (v.contains('crossover')) return VehicleBodyType.crossover;
    if (v.contains('sport utility')) return VehicleBodyType.suv;
    if (v.contains('pickup')) return VehicleBodyType.pickup;
    if (v.contains('minivan')) return VehicleBodyType.minivan;
    if (v.contains('van')) return VehicleBodyType.van;
    if (v.contains('convertible') || v.contains('cabriolet')) {
      return VehicleBodyType.convertible;
    }
    if (v.contains('coupe')) return VehicleBodyType.coupe;
    if (v.contains('wagon')) return VehicleBodyType.wagon;
    if (v.contains('hatchback')) return VehicleBodyType.hatchback;
    if (v.contains('roadster')) return VehicleBodyType.roadster;
    if (v.contains('bus')) return VehicleBodyType.bus;
    if (v.contains('truck')) return VehicleBodyType.truck;
    return null;
  }

  static VehicleDriveType? _nhtsaDrive(String? value) {
    final v = value?.toLowerCase() ?? '';
    if (v.isEmpty) return null;
    if (v.startsWith('fwd') || v.contains('front-wheel')) {
      return VehicleDriveType.fwd;
    }
    if (v.startsWith('rwd') || v.contains('rear-wheel')) {
      return VehicleDriveType.rwd;
    }
    if (v.startsWith('awd') || v.contains('all-wheel')) {
      return VehicleDriveType.awd;
    }
    if (v.startsWith('4wd') || v.contains('4x4') || v.contains('4-wheel')) {
      return VehicleDriveType.fourWd;
    }
    return null;
  }

  static const Map<String, String> _countries = <String, String>{
    'UNITED STATES': 'US',
    'CANADA': 'CA',
    'MEXICO': 'MX',
    'JAPAN': 'JP',
    'SOUTH KOREA': 'KR',
    'KOREA': 'KR',
    'GERMANY': 'DE',
    'CHINA': 'CN',
    'UNITED KINGDOM': 'GB',
    'FRANCE': 'FR',
    'ITALY': 'IT',
    'SPAIN': 'ES',
    'SWEDEN': 'SE',
    'BELGIUM': 'BE',
    'HUNGARY': 'HU',
    'SLOVAKIA': 'SK',
    'CZECH': 'CZ',
    'AUSTRIA': 'AT',
    'TURKEY': 'TR',
    'THAILAND': 'TH',
    'INDIA': 'IN',
    'BRAZIL': 'BR',
    'ARGENTINA': 'AR',
    'SOUTH AFRICA': 'ZA',
    'AUSTRALIA': 'AU',
    'FINLAND': 'FI',
    'NETHERLANDS': 'NL',
    'PORTUGAL': 'PT',
    'POLAND': 'PL',
  };

  static String? _nhtsaCountry(String? value) {
    if (value == null) return null;
    final upper = value.toUpperCase();
    for (final entry in _countries.entries) {
      if (upper.startsWith(entry.key)) return entry.value;
    }
    return null;
  }

  // ---- التخزين المؤقت ------------------------------------------------------

  Future<SharedPreferences?> _prefsOrNull() async {
    try {
      return await _preferences();
    } catch (_) {
      return null;
    }
  }

  /// رقم الهيكل لا يظهر في اسم المفتاح.
  static String _cacheKey(String vin) =>
      '$_cachePrefix${sha256.convert(utf8.encode(vin)).toString().substring(0, 24)}';

  /// (النتيجة أو null للفشل المخزّن) — أو null إن لا شيء صالح في الذاكرة.
  (VinDecodeResult?,)? _readCache(SharedPreferences? prefs, String vin) {
    final raw = prefs?.getString(_cacheKey(vin));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['at'] is! int) return null;
      final at = DateTime.fromMillisecondsSinceEpoch(decoded['at'] as int,
          isUtc: true);
      final result = VinDecodeResult.fromJson(decoded['result']);
      final age = _clock().toUtc().difference(at);
      if (age.isNegative || age > (result == null ? missTtl : cacheTtl)) {
        return null;
      }
      return (result,);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(
      SharedPreferences? prefs, String vin, VinDecodeResult? result) async {
    if (prefs == null) return;
    try {
      final key = _cacheKey(vin);
      await prefs.setString(
          key,
          jsonEncode(<String, Object?>{
            'at': _clock().toUtc().millisecondsSinceEpoch,
            'result': result?.toJson(),
          }));
      final index = <String>[
        ...?prefs.getStringList(_cacheIndex)?.where((k) => k != key),
        key,
      ];
      while (index.length > maxCachedVins) {
        await prefs.remove(index.removeAt(0));
      }
      await prefs.setStringList(_cacheIndex, index);
    } catch (_) {
      // فشل الكتابة لا يغيّر النتيجة المعروضة.
    }
  }
}
