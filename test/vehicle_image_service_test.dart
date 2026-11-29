import 'dart:convert';

import 'package:drive_scope/services/vehicle_image_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('requests the specified Commons search and caches a valid thumbnail',
      () async {
    var calls = 0;
    final service = VehicleImageService(client: MockClient((request) async {
      calls++;
      expect(request.url.host, 'commons.wikimedia.org');
      expect(request.url.queryParameters['gsrsearch'],
          'Toyota Corolla 2020 front -intitle:rear -intitle:interior filetype:bitmap');
      return http.Response(
          jsonEncode({
            'query': {
              'pages': {
                '1': {
                  'imageinfo': [
                    {
                      'thumburl': 'https://example.org/thumb.jpg',
                      'descriptionurl':
                          'https://commons.wikimedia.org/wiki/File:Example.jpg',
                      'extmetadata': {
                        'Artist': {'value': 'Photographer'},
                        'LicenseShortName': {'value': 'CC BY 4.0'},
                        'LicenseUrl': {
                          'value':
                              'https://creativecommons.org/licenses/by/4.0/'
                        }
                      }
                    }
                  ]
                }
              }
            }
          }),
          200);
    }));
    final image =
        await service.find(make: 'Toyota', model: 'Corolla', year: 2020);
    expect(image?.thumbnail.toString(), 'https://example.org/thumb.jpg');
    expect(
        (await service.find(make: 'Toyota', model: 'Corolla', year: 2020))
            ?.descriptionPage,
        image?.descriptionPage);
    expect(calls, 1);
    service.dispose();
  });

  test('returns no image for empty results, malformed data, or HTTP errors',
      () async {
    for (final response in [
      http.Response('{}', 200),
      http.Response('bad', 200),
      http.Response('', 500)
    ]) {
      final service =
          VehicleImageService(client: MockClient((_) async => response));
      expect(await service.find(make: 'A', model: 'B', year: 2020), isNull);
      service.dispose();
    }
  });
}
