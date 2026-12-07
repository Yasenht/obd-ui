import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// شعارات الشركات المصنّعة من مجموعة `car-logos-dataset` المفتوحة (رخصة
/// MIT، أكثر من 400 علامة) عبر CDN jsDelivr — بلا مفتاح API.
///
/// - الرابط مثبّت على إصدار محدد من المجموعة ([datasetVersion])، فمحتواه
///   لا يتغير ويُخزَّن دون انتهاء صلاحية.
/// - تخزين على مستويين: ذاكرة الجلسة (مشتركة بين كل الويدجتات) ثم
///   SharedPreferences بحد أقصى [maxStoredLogos] شعاراً (الأقدم يُحذف أولاً).
/// - «غير موجود» (404) يُخزَّن [missTtl] حتى لا يتكرر الطلب؛ أعطال الشبكة
///   المؤقتة لا تُخزَّن فيُعاد المحاولة لاحقاً.
/// - أي فشل يعيد null فيعرض المستدعي أيقونة بديلة — لا شعار مختلق.
///
/// الشعارات علامات تجارية لأصحابها وتُعرض للتعريف بالشركة المصنّعة فقط.
class VehicleLogoService {
  VehicleLogoService({
    http.Client? client,
    Future<SharedPreferences> Function()? preferences,
    DateTime Function()? clock,
  })  : _client = client ?? http.Client(),
        _preferences = preferences ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  /// نسخة مشتركة للتطبيق: ذاكرة واحدة لكل بطاقات المركبة.
  static final VehicleLogoService shared = VehicleLogoService();

  static const String datasetVersion = 'v2.8.0';
  static const Duration missTtl = Duration(days: 7);
  /// يكفي لقائمة الشركات الشائعة في منتقي الكتالوج دون تضخيم التخزين.
  static const int maxStoredLogos = 48;
  static const int maxLogoBytes = 256 * 1024;
  static const Duration requestTimeout = Duration(seconds: 10);

  static const String _logoPrefix = 'vehicle_logo_v1:';
  static const String _missPrefix = 'vehicle_logo_miss_v1:';
  static const String _indexKey = 'vehicle_logo_index_v1';

  /// أسماء شائعة لا تطابق معرّف المجموعة مباشرة.
  static const Map<String, String> _aliases = <String, String>{
    'mercedes': 'mercedes-benz',
    'benz': 'mercedes-benz',
    'vw': 'volkswagen',
    'chevy': 'chevrolet',
    'landrover': 'land-rover',
    'range-rover': 'land-rover',
    'alfa': 'alfa-romeo',
    'lynk-co': 'lynk-and-co',
    'ds-automobiles': 'ds',
  };

  static const Map<String, String> _latinFolds = <String, String>{
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ä': 'a',
    'ã': 'a',
    'å': 'a',
    'ç': 'c',
    'č': 'c',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'ö': 'o',
    'õ': 'o',
    'ø': 'o',
    'š': 's',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ž': 'z',
  };

  static const List<int> _pngSignature = <int>[
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
  ];

  final http.Client _client;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _clock;

  /// slug ← البايتات (أو null = لا شعار معروف لهذه الماركة).
  final Map<String, Uint8List?> _memory = <String, Uint8List?>{};
  final Map<String, Future<Uint8List?>> _inFlight =
      <String, Future<Uint8List?>>{};

  /// معرّف الماركة في المجموعة ("Mercedes-Benz" ← "mercedes-benz")،
  /// أو null إن لم يبقَ منها شيء صالح (اسم فارغ أو بغير الحروف اللاتينية).
  static String? slugFor(String? make) {
    if (make == null) return null;
    final buffer = StringBuffer();
    for (final rune in make.trim().toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_latinFolds[char] ?? char);
    }
    final slug = buffer
        .toString()
        .replaceAll('&', ' and ')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.isEmpty) return null;
    return _aliases[slug] ?? slug;
  }

  /// رابط الصورة المصغّرة (PNG شفاف) للماركة.
  static Uri logoUri(String slug) => Uri.https(
        'cdn.jsdelivr.net',
        '/gh/filippofilip95/car-logos-dataset@$datasetVersion/logos/thumb/'
            '$slug.png',
      );

  /// ما في ذاكرة الجلسة فوراً (بلا انتظار) — يمنع وميض الأيقونة البديلة
  /// عند إعادة بناء البطاقة. يعيد null إن لم يُحمَّل الشعار بعد.
  Uint8List? cached(String? make) => cachedSlug(slugFor(make));

  /// مثل [cached] لكن بمعرّف المجموعة مباشرة (من الكتالوج).
  Uint8List? cachedSlug(String? slug) => slug == null ? null : _memory[slug];

  /// بايتات شعار الماركة، أو null عند عدم توفره (يعرض المستدعي البديل).
  Future<Uint8List?> logoFor(String? make) => logoForSlug(slugFor(make));

  /// بايتات الشعار بمعرّف المجموعة المتحقَّق منه في الكتالوج (مثل
  /// `gac-group` لـ GAC أو `land-rover` لـ Range Rover).
  Future<Uint8List?> logoForSlug(String? slug) {
    if (slug == null || !RegExp(r'^[a-z0-9-]+$').hasMatch(slug)) {
      return Future<Uint8List?>.value();
    }
    if (_memory.containsKey(slug)) {
      return Future<Uint8List?>.value(_memory[slug]);
    }
    return _inFlight[slug] ??= _resolve(slug).whenComplete(() {
      _inFlight.remove(slug);
    });
  }

  Future<Uint8List?> _resolve(String slug) async {
    final prefs = await _prefsOrNull();
    final stored = _readStored(prefs, slug);
    if (stored != null || _isRecentMiss(prefs, slug)) {
      _memory[slug] = stored;
      return stored;
    }

    final http.Response response;
    try {
      response = await _client.get(logoUri(slug)).timeout(requestTimeout);
    } catch (_) {
      // شبكة غير متاحة/مهلة: لا نخزّن شيئاً كي تُعاد المحاولة لاحقاً.
      return null;
    }

    if (response.statusCode == 404) {
      _memory[slug] = null;
      await _remember(prefs, () async {
        await prefs!.setInt(
            '$_missPrefix$slug', _clock().toUtc().millisecondsSinceEpoch);
      });
      return null;
    }
    final bytes = response.bodyBytes;
    if (response.statusCode != 200 || !_isPng(bytes)) return null;

    _memory[slug] = bytes;
    await _remember(prefs, () => _store(prefs!, slug, bytes));
    return bytes;
  }

  Future<SharedPreferences?> _prefsOrNull() async {
    try {
      return await _preferences();
    } catch (_) {
      // التخزين الدائم غير متاح (اختبارات/منصة): ذاكرة الجلسة تكفي.
      return null;
    }
  }

  Future<void> _remember(
      SharedPreferences? prefs, Future<void> Function() write) async {
    if (prefs == null) return;
    try {
      await write();
    } catch (_) {
      // فشل الكتابة لا يغيّر الشعار المعروض في هذه الجلسة.
    }
  }

  Uint8List? _readStored(SharedPreferences? prefs, String slug) {
    final encoded = prefs?.getString('$_logoPrefix$slug');
    if (encoded == null) return null;
    try {
      final bytes = base64Decode(encoded);
      return _isPng(bytes) ? bytes : null;
    } on FormatException {
      return null;
    }
  }

  bool _isRecentMiss(SharedPreferences? prefs, String slug) {
    final at = prefs?.getInt('$_missPrefix$slug');
    if (at == null) return false;
    final age = _clock()
        .toUtc()
        .difference(DateTime.fromMillisecondsSinceEpoch(at, isUtc: true));
    return !age.isNegative && age < missTtl;
  }

  Future<void> _store(
      SharedPreferences prefs, String slug, Uint8List bytes) async {
    final index = <String>[
      ...?prefs.getStringList(_indexKey)?.where((item) => item != slug),
      slug,
    ];
    while (index.length > maxStoredLogos) {
      await prefs.remove('$_logoPrefix${index.removeAt(0)}');
    }
    await prefs.setString('$_logoPrefix$slug', base64Encode(bytes));
    await prefs.remove('$_missPrefix$slug');
    await prefs.setStringList(_indexKey, index);
  }

  static bool _isPng(Uint8List bytes) {
    if (bytes.length <= _pngSignature.length || bytes.length > maxLogoBytes) {
      return false;
    }
    for (var i = 0; i < _pngSignature.length; i++) {
      if (bytes[i] != _pngSignature[i]) return false;
    }
    return true;
  }
}
