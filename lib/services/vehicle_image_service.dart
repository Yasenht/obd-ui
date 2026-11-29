import 'dart:convert';

import 'package:http/http.dart' as http;

/// Looks up a thumbnail and its Commons description page for attribution.
class VehicleImageService {
  VehicleImageService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final Map<String, VehicleImage> _cache = {};

  Future<VehicleImage?> find({
    required String make,
    required String model,
    required int year,
  }) async {
    final normalizedMake = make.trim();
    final normalizedModel = model.trim();
    if (normalizedMake.isEmpty || normalizedModel.isEmpty || year <= 0) {
      return null;
    }
    // Avoid letting user-provided quotes alter the search expression.
    String term(String value) => value.replaceAll('"', ' ').trim();
    final key = '${term(normalizedMake)}|${term(normalizedModel)}|$year';
    if (_cache.containsKey(key)) return _cache[key];
    final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrnamespace': '6',
      'gsrlimit': '1',
      'prop': 'imageinfo',
      'iiprop': 'url|extmetadata',
      'iiurlwidth': '300',
      'format': 'json',
      'origin': '*',
      'gsrsearch': '${term(normalizedMake)} ${term(normalizedModel)} $year '
          'front -intitle:rear -intitle:interior filetype:bitmap',
    });
    try {
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['query'] is! Map) return null;
      final pages = (decoded['query'] as Map)['pages'];
      if (pages is! Map) return null;
      for (final page in pages.values) {
        if (page is! Map || page['imageinfo'] is! List) continue;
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
        final result = VehicleImage(thumbnail!, description!, author, license,
            licenseUrl!, '${page['title'] ?? ''}');
        _cache[key] = result;
        return result;
      }
    } catch (_) {
      // Missing, malformed, and unavailable results use the caller's placeholder.
    }
    return null;
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

class VehicleImage {
  const VehicleImage(this.thumbnail, this.descriptionPage, this.author,
      this.license, this.licenseUrl, this.title);
  final Uri thumbnail;
  final Uri descriptionPage;
  final String author;
  final String license;
  final Uri licenseUrl;
  final String title;
}
