import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/vehicle_catalog_data.dart';
import 'vehicle_catalog.dart';

/// Looks up a thumbnail and its Commons description page for attribution.
///
/// - The result must name the same manufacturer **and** model in its file
///   title; otherwise no image is returned and the caller shows its fallback,
///   so an unrelated car is never presented as this vehicle.
/// - [VehicleImage.exactMatch] is true only when the title also names the
///   model year (±1) or the generation code; anything else is labelled as an
///   illustrative image of the model by the UI.
/// - Lookups are cached in memory and in SharedPreferences (30 days; misses
///   3 days) so the same model is not searched again on every launch.
class VehicleImageService {
  VehicleImageService({
    http.Client? client,
    Future<SharedPreferences> Function()? preferences,
    VehicleCatalog? catalog,
    DateTime Function()? clock,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _preferences = preferences ?? SharedPreferences.getInstance,
        _catalog = catalog ?? VehicleCatalog.shared,
        _clock = clock ?? DateTime.now;

  final http.Client _client;
  final bool _ownsClient;
  final Future<SharedPreferences> Function() _preferences;
  final VehicleCatalog _catalog;
  final DateTime Function() _clock;
  final Map<String, VehicleImage?> _cache = {};

  static const String _cachePrefix = 'vehicle_image_lookup_v1:';
  static const String _cacheIndex = 'vehicle_image_lookup_v1.index';
  static const Duration cacheTtl = Duration(days: 30);
  static const Duration missTtl = Duration(days: 3);
  static const int maxCachedLookups = 60;

  Future<VehicleImage?> find({
    required String make,
    required String model,
    required int year,
    String? generation,
  }) async {
    final normalizedMake = make.trim();
    final normalizedModel = model.trim();
    if (normalizedMake.isEmpty || normalizedModel.isEmpty || year <= 0) {
      return null;
    }
    // Avoid letting user-provided quotes alter the search expression.
    String term(String value) => value.replaceAll('"', ' ').trim();
    final generationTerm = generation == null ? '' : term(generation);
    final key = '${term(normalizedMake)}|${term(normalizedModel)}|$year'
        '${generationTerm.isEmpty ? '' : '|$generationTerm'}';
    if (_cache.containsKey(key)) return _cache[key];

    final prefs = await _prefsOrNull();
    final stored = _readStored(prefs, key);
    if (stored != null) {
      _cache[key] = stored.$1;
      return stored.$1;
    }

    final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrnamespace': '6',
      'gsrlimit': '5',
      'prop': 'imageinfo',
      'iiprop': 'url|extmetadata',
      'iiurlwidth': '300',
      'format': 'json',
      'origin': '*',
      'gsrsearch': '${term(normalizedMake)} ${term(normalizedModel)} $year '
          '${generationTerm.isEmpty ? '' : '$generationTerm '}'
          'front -intitle:rear -intitle:interior filetype:bitmap',
    });
    try {
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['query'] is! Map) {
        await _remember(prefs, key, null);
        return null;
      }
      final pages = (decoded['query'] as Map)['pages'];
      if (pages is! Map) {
        await _remember(prefs, key, null);
        return null;
      }
      // Search rank order ("index") first.
      final ordered = pages.values.whereType<Map>().toList()
        ..sort((a, b) =>
            ((a['index'] as num?) ?? 0).compareTo((b['index'] as num?) ?? 0));
      VehicleImage? best;
      for (final page in ordered) {
        if (page['imageinfo'] is! List) continue;
        final info = page['imageinfo'] as List;
        if (info.isEmpty || info.first is! Map) continue;
        final data = info.first as Map;
        final thumbnail = Uri.tryParse('${data['thumburl'] ?? ''}');
        final description = Uri.tryParse('${data['descriptionurl'] ?? ''}');
        final metadata = data['extmetadata'];
        String metadataValue(String key) {
          if (metadata is! Map || metadata[key] is! Map) return '';
          return '${metadata[key]['value'] ?? ''}'
              .replaceAll(RegExp(r'<[^>]*>'), '')
              .trim();
        }

        final author = metadataValue('Artist');
        final license = metadataValue('LicenseShortName');
        final licenseUrl = Uri.tryParse(metadataValue('LicenseUrl'));
        if (thumbnail?.scheme != 'https' ||
            description?.scheme != 'https' ||
            author.isEmpty ||
            license.isEmpty ||
            licenseUrl?.scheme != 'https') {
          continue;
        }
        final title = '${page['title'] ?? ''}';
        if (!titleNamesVehicle(title, normalizedMake, normalizedModel)) {
          continue;
        }
        final exact = titleNamesYear(title, year) ||
            (generationTerm.isNotEmpty &&
                _tokens(title).contains(generationTerm.toLowerCase()));
        final result = VehicleImage(
            thumbnail!, description!, author, license, licenseUrl!, title,
            exactMatch: exact);
        if (exact) {
          best = result;
          break;
        }
        best ??= result;
      }
      _cache[key] = best;
      await _remember(prefs, key, best);
      return best;
    } catch (_) {
      // Missing, malformed, and unavailable results use the caller's placeholder.
    }
    return null;
  }

  static List<String> _tokens(String text) => text
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList();

  /// Does the file title name this manufacturer (or an alias) and model?
  /// Short model names (ES, X5, A4, 300) must appear as a whole token so
  /// "es" inside another word does not count.
  bool titleNamesVehicle(String title, String make, String model) {
    final titleKey = catalogSearchKey(title);
    final tokens = _tokens(title);
    final manufacturer = _catalog.resolveManufacturer(make);
    final makeTerms = <String>{
      make,
      if (manufacturer != null) ...[manufacturer.name, ...manufacturer.aliases],
    }.map(catalogSearchKey).where((k) => k.length >= 2 && _latin(k));
    if (!makeTerms.any(titleKey.contains)) return false;

    final catalogModel = _catalog.resolveModel(manufacturer, model);
    final modelTerms = <String>{
      model,
      if (catalogModel != null) ...[catalogModel.name, ...catalogModel.aliases],
    };
    for (final term in modelTerms) {
      final key = catalogSearchKey(term);
      if (key.isEmpty || !_latin(key)) continue;
      if (key.length <= 3) {
        final parts = _tokens(term);
        if (parts.length == 1 && tokens.contains(parts.first)) return true;
        // "3 Series" style: consecutive tokens.
        final joined = tokens.join(' ');
        if (parts.length > 1 && joined.contains(parts.join(' '))) return true;
      } else if (titleKey.contains(key)) {
        return true;
      }
    }
    return false;
  }

  static bool _latin(String key) => RegExp(r'^[a-z0-9]+$').hasMatch(key);

  /// Title names a year within ±1 of [year] (model vs production year).
  static bool titleNamesYear(String title, int year) {
    for (final match
        in RegExp(r'(?<!\d)(19|20)\d{2}(?!\d)').allMatches(title)) {
      final value = int.parse(match.group(0)!);
      if ((value - year).abs() <= 1) return true;
    }
    return false;
  }

  Future<SharedPreferences?> _prefsOrNull() async {
    try {
      return await _preferences();
    } catch (_) {
      return null;
    }
  }

  (VehicleImage?,)? _readStored(SharedPreferences? prefs, String key) {
    final raw = prefs?.getString('$_cachePrefix$key');
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['at'] is! int) return null;
      final at = DateTime.fromMillisecondsSinceEpoch(decoded['at'] as int,
          isUtc: true);
      final image = VehicleImage.fromJson(decoded['image']);
      final age = _clock().toUtc().difference(at);
      if (age.isNegative || age > (image == null ? missTtl : cacheTtl)) {
        return null;
      }
      return (image,);
    } catch (_) {
      return null;
    }
  }

  Future<void> _remember(
      SharedPreferences? prefs, String key, VehicleImage? image) async {
    _cache[key] = image;
    if (prefs == null) return;
    try {
      final storageKey = '$_cachePrefix$key';
      await prefs.setString(
          storageKey,
          jsonEncode(<String, Object?>{
            'at': _clock().toUtc().millisecondsSinceEpoch,
            'image': image?.toJson(),
          }));
      final index = <String>[
        ...?prefs.getStringList(_cacheIndex)?.where((k) => k != storageKey),
        storageKey,
      ];
      while (index.length > maxCachedLookups) {
        await prefs.remove(index.removeAt(0));
      }
      await prefs.setStringList(_cacheIndex, index);
    } catch (_) {
      // The in-memory result is still used for this session.
    }
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

class VehicleImage {
  const VehicleImage(this.thumbnail, this.descriptionPage, this.author,
      this.license, this.licenseUrl, this.title,
      {this.exactMatch = false});
  final Uri thumbnail;
  final Uri descriptionPage;
  final String author;
  final String license;
  final Uri licenseUrl;
  final String title;

  /// The title names the model year or generation, not only the model.
  final bool exactMatch;

  Map<String, Object> toJson() => <String, Object>{
        'thumbnail': '$thumbnail',
        'descriptionPage': '$descriptionPage',
        'author': author,
        'license': license,
        'licenseUrl': '$licenseUrl',
        'title': title,
        'exactMatch': exactMatch,
      };

  static VehicleImage? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final thumbnail = Uri.tryParse('${raw['thumbnail'] ?? ''}');
    final description = Uri.tryParse('${raw['descriptionPage'] ?? ''}');
    final licenseUrl = Uri.tryParse('${raw['licenseUrl'] ?? ''}');
    final author = raw['author'];
    final license = raw['license'];
    if (thumbnail?.scheme != 'https' ||
        description?.scheme != 'https' ||
        licenseUrl?.scheme != 'https' ||
        author is! String ||
        license is! String) {
      return null;
    }
    return VehicleImage(thumbnail!, description!, author, license, licenseUrl!,
        '${raw['title'] ?? ''}',
        exactMatch: raw['exactMatch'] == true);
  }
}
