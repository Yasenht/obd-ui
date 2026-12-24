import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/vehicle_catalog_data.dart';

/// خطأ في الاستعلام عن موديلات إضافية عبر الإنترنت.
class VehicleCatalogOnlineException implements Exception {
  const VehicleCatalogOnlineException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// كتالوج معلومات المركبة — الخدمة المركزية لبيانات الشركات المصنّعة
/// والموديلات والأجيال والمحركات.
///
/// المصادر (انظر VEHICLE_CATALOG_IMPLEMENTATION.md):
/// 1. الكتالوج المضمّن بلا إنترنت `assets/vehicle_catalog/catalog.json`
///    (يولَّد من `tool/vehicle_catalog/source/*.vdsl`).
/// 2. القائمة القديمة [makes]/[modelsByMake] — تبقى كما هي وتُدمج في
///    الكتالوج حتى لا تُفقد أي ماركة أو موديل كان متاحاً سابقاً.
/// 3. NHTSA vPIC عند الطلب فقط ([onlineModels]) مع تخزين مؤقت.
///
/// ويحمل القاعدة الحالية لقرار الدعم: سيارات ما قبل 1996 تستخدم أنظمة
/// تشخيص أقدم (OBD-I) لا يقرؤها الجهاز، فتُمنع عنها الأوامر والفحوصات؛
/// ومن 1996 فأحدث يُسمح بالمحاولة (OBD-II إلزامي في أمريكا منذ 1996، وفي
/// أوروبا للبنزين منذ 2001 وللديزل منذ 2004). وجود المركبة في الكتالوج
/// لا يعني أن أنظمتها التشخيصية مدعومة: ذلك يُكتشف من السيارة عند الاتصال.
class VehicleCatalog extends ChangeNotifier {
  VehicleCatalog({
    Future<String> Function()? assetLoader,
    Future<SharedPreferences> Function()? preferences,
    http.Client? client,
    DateTime Function()? clock,
  })  : _assetLoader = assetLoader ?? _loadAsset,
        _preferences = preferences ?? SharedPreferences.getInstance,
        _client = client,
        _clock = clock ?? DateTime.now;

  /// كتالوج جاهز مسبقاً (للاختبارات).
  VehicleCatalog.withData(
    VehicleCatalogData data, {
    Future<SharedPreferences> Function()? preferences,
    http.Client? client,
    DateTime Function()? clock,
  })  : _assetLoader = (() async => ''),
        _preferences = preferences ?? SharedPreferences.getInstance,
        _client = client,
        _clock = clock ?? DateTime.now,
        _data = _mergeLegacy(data);

  /// نسخة مشتركة للتطبيق (ذاكرة واحدة لكل الشاشات).
  static final VehicleCatalog shared = VehicleCatalog();

  static const String assetPath = 'assets/vehicle_catalog/catalog.json';

  // ===========================================================================
  // الواجهة القديمة (ثابتة) — محفوظة للتوافق مع البيانات والاستدعاءات السابقة.
  // ===========================================================================

  /// أصغر سنة يُسمح فيها بالفحص: 1996، أول سنة صار فيها OBD-II إلزامياً
  /// (أمريكا). ما قبلها OBD-I. بين 1996 و2005 قد لا تدعم بعض سيارات
  /// الأسواق الأخرى OBD-II كاملاً؛ الجهاز يكتشف ذلك عند الاتصال ويخبر
  /// المستخدم، فلا تُمنع المحاولة مسبقاً.
  static const int minSupportedYear = 1996;

  /// هل سنة الصنع مدعومة للفحص عبر OBD-II؟
  static bool isYearSupported(int year) => year >= minSupportedYear;

  /// الماركات الشائعة (القائمة الأصلية — نواة تُدمج في الكتالوج الكامل).
  static const List<String> makes = <String>[
    'Toyota',
    'Nissan',
    'Hyundai',
    'Kia',
    'Honda',
    'Ford',
    'Chevrolet',
    'GMC',
    'Jeep',
    'Dodge',
    'Ram',
    'Chrysler',
    'Cadillac',
    'Buick',
    'Lincoln',
    'Mazda',
    'Mitsubishi',
    'Mercedes-Benz',
    'BMW',
    'Lexus',
    'Infiniti',
    'Volkswagen',
    'Audi',
  ];

  /// موديلات كل ماركة (مفتاح الخريطة = الماركة من [makes]).
  static const Map<String, List<String>> modelsByMake = <String, List<String>>{
    'Toyota': <String>[
      'Corolla',
      'Camry',
      'Yaris',
      'Avalon',
      'Hilux',
      'Land Cruiser',
      'Prado',
      'RAV4',
      'Highlander',
      'FJ Cruiser',
      'C-HR',
      'Prius',
      'Supra',
    ],
    'Nissan': <String>[
      'Sunny',
      'Altima',
      'Maxima',
      'Sentra',
      'Micra',
      'Patrol',
      'Pathfinder',
      'X-Trail',
      'Murano',
      'Navara',
      '370Z',
      'Leaf',
    ],
    'Hyundai': <String>[
      'Accent',
      'Elantra',
      'Sonata',
      'Tucson',
      'Santa Fe',
      'Creta',
      'i10',
      'i20',
      'i30',
      'Veloster',
      'ix35',
    ],
    'Kia': <String>[
      'Picanto',
      'Rio',
      'Cerato',
      'Optima',
      'Cadenza',
      'Sportage',
      'Sorento',
      'Seltos',
      'Telluride',
      'Carnival',
    ],
    'Honda': <String>[
      'City',
      'Civic',
      'Accord',
      'Fit',
      'CR-V',
      'HR-V',
      'Pilot',
      'Odyssey',
    ],
    'Ford': <String>[
      'F-150',
      'Ranger',
      'Explorer',
      'Escape',
      'Edge',
      'Expedition',
      'Focus',
      'Fusion',
      'Mustang',
      'Transit',
    ],
    'Chevrolet': <String>[
      'Tahoe',
      'Suburban',
      'Silverado',
      'Camaro',
      'Corvette',
      'Malibu',
      'Cruze',
      'Equinox',
      'Traverse',
    ],
    'GMC': <String>[
      'Yukon',
      'Sierra',
      'Acadia',
      'Terrain',
    ],
    'Jeep': <String>[
      'Wrangler',
      'Grand Cherokee',
      'Cherokee',
      'Compass',
      'Renegade',
    ],
    'Dodge': <String>[
      'Charger',
      'Challenger',
      'Durango',
      'Hornet',
      'Journey',
      'Grand Caravan',
      'Dart',
      'Avenger',
      'Nitro',
    ],
    'Ram': <String>[
      '1500',
      '2500',
      '3500',
      'ProMaster',
      'ProMaster City',
    ],
    'Chrysler': <String>[
      '300',
      '200',
      'Pacifica',
      'Voyager',
      'Town & Country',
    ],
    'Cadillac': <String>[
      'Escalade',
      'XT4',
      'XT5',
      'XT6',
      'CT4',
      'CT5',
      'CTS',
      'SRX',
    ],
    'Buick': <String>[
      'Enclave',
      'Encore',
      'Encore GX',
      'Envision',
      'Regal',
      'LaCrosse',
    ],
    'Lincoln': <String>[
      'Navigator',
      'Aviator',
      'Nautilus',
      'Corsair',
      'Continental',
      'MKZ',
      'MKX',
    ],
    'Mazda': <String>[
      'Mazda 2',
      'Mazda 3',
      'Mazda 6',
      'CX-3',
      'CX-5',
      'CX-9',
      'MX-5',
      'BT-50',
    ],
    'Mitsubishi': <String>[
      'Lancer',
      'Mirage',
      'Pajero',
      'Montero',
      'Outlander',
      'ASX',
      'Eclipse Cross',
      'L200',
    ],
    'Mercedes-Benz': <String>[
      'A-Class',
      'C-Class',
      'E-Class',
      'S-Class',
      'CLA',
      'GLC',
      'GLE',
      'G-Class',
      'Sprinter',
    ],
    'BMW': <String>[
      'Series 1',
      'Series 3',
      'Series 5',
      'Series 7',
      'X1',
      'X3',
      'X5',
      'X6',
      'X7',
      'M3',
      'M5',
    ],
    'Lexus': <String>[
      'ES',
      'GS',
      'IS',
      'LS',
      'NX',
      'RX',
      'GX',
      'LX',
      'UX',
    ],
    'Infiniti': <String>[
      'Q50',
      'Q60',
      'QX50',
      'QX56',
      'QX60',
      'QX80',
      'G37',
      'FX35',
    ],
    'Volkswagen': <String>[
      'Polo',
      'Golf',
      'Jetta',
      'Passat',
      'Beetle',
      'CC',
      'Tiguan',
      'Touareg',
      'Teramont',
    ],
    'Audi': <String>[
      'A3',
      'A4',
      'A6',
      'A8',
      'Q3',
      'Q5',
      'Q7',
      'TT',
    ],
  };

  /// موديلات الماركة المحددة (القائمة الأصلية).
  static List<String> modelsFor(String make) =>
      modelsByMake[make] ?? const <String>[];

  /// قائمة سنوات الصنع تنازلياً من السنة الحالية إلى أقدم سنة.
  static List<int> years({int? upTo, int from = 1960}) {
    final last = upTo ?? DateTime.now().year;
    return <int>[for (var y = last; y >= from; y--) y];
  }

  // ===========================================================================
  // الكتالوج الموسّع
  // ===========================================================================

  final Future<String> Function() _assetLoader;
  final Future<SharedPreferences> Function() _preferences;
  final http.Client? _client;
  final DateTime Function() _clock;

  VehicleCatalogData? _data;
  Future<VehicleCatalogData>? _loading;
  Object? _loadError;

  /// الكتالوج الكامل بعد التحميل (null قبل اكتماله).
  VehicleCatalogData? get loaded => _data;
  bool get isLoaded => _data != null;

  /// سبب فشل تحميل الملف المضمّن (عندها يعمل الكتالوج بالقائمة الأصلية).
  Object? get loadError => _loadError;

  /// الكتالوج الكامل إن حُمّل، وإلا الكتالوج المبني من القائمة الأصلية —
  /// حتى لا تنتظر الواجهة أبداً ولا تتعطل عند فشل التحميل.
  VehicleCatalogData get dataOrSeed => _data ?? seed;

  static final VehicleCatalogData seed = _mergeLegacy(
      VehicleCatalogData(version: 'seed', manufacturers: const []));

  static Future<String> _loadAsset() => rootBundle.loadString(assetPath);

  /// تحميل الكتالوج المضمّن مرة واحدة (الطلبات المتزامنة تشترك في نفس
  /// العملية). لا يرمي: عند الفشل يُعاد الكتالوج الأصلي.
  Future<VehicleCatalogData> load() {
    final data = _data;
    if (data != null) return Future<VehicleCatalogData>.value(data);
    return _loading ??= _load();
  }

  Future<VehicleCatalogData> _load() async {
    try {
      final text = await _assetLoader();
      // ملف كبير: التحليل في Isolate منفصل حتى لا تتقطع الواجهة.
      final parsed =
          text.length > 256 * 1024 ? await compute(_parse, text) : _parse(text);
      _data = _mergeLegacy(parsed);
      _loadError = null;
    } catch (error) {
      debugPrint('VehicleCatalog: تعذر تحميل الكتالوج المضمّن: $error');
      _loadError = error;
      _data = seed;
    } finally {
      _loading = null;
    }
    notifyListeners();
    return _data!;
  }

  static VehicleCatalogData _parse(String text) {
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('catalog.json يجب أن يكون كائناً JSON.');
    }
    return VehicleCatalogData.fromJson(Map<String, dynamic>.from(decoded));
  }

  /// دمج القائمة الأصلية: أي ماركة/موديل منها غير موجود في الملف يُضاف
  /// (بسنوات عامة) فلا يختفي خيار كان المستخدم يراه سابقاً.
  static VehicleCatalogData _mergeLegacy(VehicleCatalogData data) {
    final manufacturers = <CatalogManufacturer>[...data.manufacturers];
    var changed = false;
    for (final make in makes) {
      final legacyModels = modelsFor(make);
      final existing = data.resolveManufacturer(make);
      if (existing == null) {
        final id = _slug(make);
        manufacturers.add(CatalogManufacturer(
          id: id,
          name: make,
          nameAr: make,
          country: '',
          regions: const <String>['global'],
          models: <CatalogModel>[
            for (final model in legacyModels)
              CatalogModel(
                id: '$id/${_slug(model)}',
                name: model,
                years: const CatalogYears(1960, null),
              ),
          ],
        ));
        changed = true;
        continue;
      }
      final missing = <CatalogModel>[
        for (final model in legacyModels)
          if (data.resolveModel(existing, model) == null)
            CatalogModel(
              id: '${existing.id}/${_slug(model)}',
              name: model,
              years: const CatalogYears(1960, null),
            ),
      ];
      if (missing.isEmpty) continue;
      final index = manufacturers.indexOf(existing);
      manufacturers[index] = CatalogManufacturer(
        id: existing.id,
        name: existing.name,
        nameAr: existing.nameAr,
        country: existing.country,
        logo: existing.logo,
        regions: existing.regions,
        aliases: existing.aliases,
        years: existing.years,
        parent: existing.parent,
        rank: existing.rank,
        models: <CatalogModel>[...existing.models, ...missing],
      );
      changed = true;
    }
    if (!changed) return data;
    return VehicleCatalogData(
      version: data.version,
      logoDataset: data.logoDataset,
      manufacturers: manufacturers,
      wmi: data.wmi,
    );
  }

  static String _slug(String value) => value
      .toLowerCase()
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  // ---- الاستعلام -----------------------------------------------------------

  /// كل الشركات أبجدياً.
  List<CatalogManufacturer> manufacturers() {
    final list = [...dataOrSeed.manufacturers]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  /// الشركات الشائعة في ليبيا/شمال أفريقيا مرتبة حسب الشيوع.
  List<CatalogManufacturer> popular({int limit = 12}) {
    final ranked = dataOrSeed.manufacturers
        .where((m) => m.rank != null)
        .toList()
      ..sort((a, b) => a.rank!.compareTo(b.rank!));
    return ranked.take(limit).toList(growable: false);
  }

  CatalogManufacturer? resolveManufacturer(String? name) =>
      dataOrSeed.resolveManufacturer(name);

  CatalogManufacturer? manufacturerById(String? id) =>
      dataOrSeed.manufacturerById(id);

  CatalogModel? resolveModel(CatalogManufacturer? make, String? name) =>
      dataOrSeed.resolveModel(make, name);

  /// موديلات الشركة أبجدياً؛ مع [year] تُقدَّم الموديلات المنتجة في تلك
  /// السنة (الباقي يبقى متاحاً، فالكتالوج تقريبي ولا يمنع اختياراً).
  List<CatalogModel> modelsOf(CatalogManufacturer make) {
    return [...make.models]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// سنوات الصنع المتاحة للموديل تنازلياً (حتى السنة القادمة: سنة الموديل
  /// تسبق التقويم). بلا موديل معروف: كل السنوات منذ 1960.
  List<int> yearsFor(CatalogModel? model, {bool all = false}) {
    final now = _clock().year;
    final last = now + 1;
    if (model == null || all) {
      return <int>[for (var y = last; y >= 1950; y--) y];
    }
    final from = model.years.from < 1950 ? 1950 : model.years.from;
    final to = model.years.to == null
        ? last
        : (model.years.to! > last ? last : model.years.to!);
    if (to < from) return <int>[for (var y = last; y >= 1950; y--) y];
    return <int>[for (var y = to; y >= from; y--) y];
  }

  /// المحركات المتاحة للجيل (أو للموديل عند غياب محركات الجيل).
  List<CatalogEngine> enginesFor(CatalogModel? model,
      {CatalogGeneration? generation}) {
    if (model == null) return const <CatalogEngine>[];
    if (generation != null && generation.engines.isNotEmpty) {
      return generation.engines;
    }
    return model.engines;
  }

  /// نوع هيكل الموديل من الكتالوج (الجيل المطابق أولاً، ثم الموديل)، null إن
  /// لم يُعرف. أول نوع مذكور هو الأساسي للموديل.
  VehicleBodyType? bodyTypeFor({
    String? make,
    String? model,
    int? year,
    String? generationId,
  }) {
    final match = resolveModel(resolveManufacturer(make), model);
    if (match == null) return null;
    final generations = match.generationsFor(year);
    final generation =
        generations.where((item) => item.id == generationId).firstOrNull ??
            generations.firstOrNull;
    return generation?.bodies.firstOrNull ?? match.bodies.firstOrNull;
  }

  /// معرّف شعار الشركة في car-logos-dataset (أو شعار الشركة الأم)، null إن
  /// لم تُعرف الشركة في الكتالوج.
  String? logoSlugFor(String? make) {
    final manufacturer = resolveManufacturer(make);
    if (manufacturer == null) return null;
    return manufacturer.logo ??
        dataOrSeed.manufacturerById(manufacturer.parent)?.logo;
  }

  /// مطابقة بحث متسامحة: كل كلمة من الاستعلام موجودة في أحد [terms].
  static bool matchesQuery(String query, Iterable<String> terms) {
    final words = query
        .trim()
        .split(RegExp(r'\s+'))
        .map(catalogSearchKey)
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return true;
    final keys = terms.map(catalogSearchKey).toList();
    final joined = keys.join(' ');
    return words.every((word) => joined.contains(word));
  }

  // ---- الشركات الأكثر اختياراً ---------------------------------------------

  static const String _recentKey = 'vehicle_catalog_recent_v1';

  /// معرّفات الشركات الأكثر اختياراً على هذا الجهاز (الأكثر تكراراً ثم
  /// الأحدث).
  Future<List<String>> frequentManufacturerIds({int limit = 6}) async {
    final entries = await _readRecent();
    final sorted = entries.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.$1.compareTo(a.value.$1);
        return byCount != 0 ? byCount : b.value.$2.compareTo(a.value.$2);
      });
    return sorted.take(limit).map((entry) => entry.key).toList();
  }

  /// تسجيل اختيار شركة (يُستدعى عند حفظ مركبة).
  Future<void> recordManufacturerSelection(String manufacturerId) async {
    try {
      final prefs = await _preferences();
      final entries = await _readRecent(prefs);
      final previous = entries[manufacturerId];
      entries[manufacturerId] = (
        (previous?.$1 ?? 0) + 1,
        _clock().toUtc().millisecondsSinceEpoch,
      );
      // حد أعلى صغير: أقدم الإدخالات تُحذف.
      final keep = entries.entries.toList()
        ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
      final trimmed = <String, Object>{
        for (final entry in keep.take(30))
          entry.key: <int>[entry.value.$1, entry.value.$2],
      };
      await prefs.setString(_recentKey, jsonEncode(trimmed));
    } catch (error) {
      debugPrint('VehicleCatalog: تعذر حفظ الاختيار: $error');
    }
  }

  Future<Map<String, (int, int)>> _readRecent([SharedPreferences? p]) async {
    try {
      final prefs = p ?? await _preferences();
      final raw = prefs.getString(_recentKey);
      if (raw == null) return <String, (int, int)>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, (int, int)>{};
      final result = <String, (int, int)>{};
      decoded.forEach((key, value) {
        if (key is String && value is List && value.length == 2) {
          final count = value[0];
          final at = value[1];
          if (count is int && at is int) result[key] = (count, at);
        }
      });
      return result;
    } catch (_) {
      return <String, (int, int)>{};
    }
  }

  // ---- موديلات إضافية من NHTSA (عند الطلب) ---------------------------------

  static const String _onlinePrefix = 'vehicle_catalog_nhtsa_models_v1:';
  static const String _onlineIndex = 'vehicle_catalog_nhtsa_models_v1.index';
  static const Duration onlineTtl = Duration(days: 30);
  static const int maxOnlineEntries = 40;
  static const Duration onlineTimeout = Duration(seconds: 12);

  /// موديلات سوق أمريكا الشمالية من NHTSA vPIC لشركة (وسنة إن عُرفت) — مفيدة للسيارات
  /// الواردة من المزادات الأمريكية. تُستدعى فقط بطلب صريح من المستخدم،
  /// وتُخزَّن 30 يوماً. ترمي [VehicleCatalogOnlineException] عند الفشل.
  Future<List<String>> onlineModels(String make, {int? year}) async {
    final manufacturer = resolveManufacturer(make);
    // NHTSA تسجّل العلامات الفرعية باسم الشركة الأم (Range Rover ← Land Rover).
    final parent = manufacturerById(manufacturer?.parent);
    final name = (parent ?? manufacturer)?.name ?? make.trim();
    if (name.isEmpty) return const <String>[];
    final cacheKey = '$_onlinePrefix${catalogSearchKey(name)}|${year ?? 'all'}';
    SharedPreferences? prefs;
    try {
      prefs = await _preferences();
      final raw = prefs.getString(cacheKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map &&
            decoded['at'] is int &&
            decoded['models'] is List) {
          final at = DateTime.fromMillisecondsSinceEpoch(decoded['at'] as int,
              isUtc: true);
          if (_clock().toUtc().difference(at) < onlineTtl) {
            return (decoded['models'] as List).map((m) => '$m').toList();
          }
        }
      }
    } catch (_) {
      prefs = null;
    }

    final client = _client ?? http.Client();
    try {
      final responses = await Future.wait(<Future<http.Response>>[
        for (final type in const <String>['car', 'truck', 'mpv'])
          client
              // مقاطع مسار: الترميز مرة واحدة فقط ("Land Rover" ← Land%20Rover).
              .get(Uri(
                scheme: 'https',
                host: 'vpic.nhtsa.dot.gov',
                pathSegments: <String>[
                  'api',
                  'vehicles',
                  'GetModelsForMakeYear',
                  'make',
                  name,
                  if (year != null) ...<String>['modelyear', '$year'],
                  'vehicletype',
                  type,
                ],
                queryParameters: const <String, String>{'format': 'json'},
              ))
              .timeout(onlineTimeout),
      ]);
      final names = <String>{};
      for (final response in responses) {
        if (response.statusCode != 200) {
          throw VehicleCatalogOnlineException(
              'رفضت خدمة NHTSA الطلب (HTTP ${response.statusCode}).');
        }
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        final results = decoded is Map ? decoded['Results'] : null;
        if (results is! List) continue;
        for (final item in results) {
          if (item is! Map) continue;
          final model = '${item['Model_Name'] ?? ''}'.trim();
          if (model.isNotEmpty && model.length <= 60) names.add(model);
        }
      }
      final models = names.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      if (prefs != null) {
        try {
          await prefs.setString(
              cacheKey,
              jsonEncode(<String, Object>{
                'at': _clock().toUtc().millisecondsSinceEpoch,
                'models': models,
              }));
          final index = <String>[
            ...?prefs.getStringList(_onlineIndex)?.where((k) => k != cacheKey),
            cacheKey,
          ];
          while (index.length > maxOnlineEntries) {
            await prefs.remove(index.removeAt(0));
          }
          await prefs.setStringList(_onlineIndex, index);
        } catch (_) {}
      }
      return models;
    } on VehicleCatalogOnlineException {
      rethrow;
    } on TimeoutException {
      throw const VehicleCatalogOnlineException(
          'انتهت مهلة الاتصال بخدمة NHTSA. تحقق من الإنترنت.');
    } catch (_) {
      throw const VehicleCatalogOnlineException(
          'تعذر الوصول إلى خدمة NHTSA. تحقق من الإنترنت وأعد المحاولة.');
    } finally {
      if (_client == null) client.close();
    }
  }
}
