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
                  // Since the catalog expansion the title must name the make
                  // and model, otherwise the result is rejected as unrelated.
                  'title': 'File:2020 Toyota Corolla LE front.jpg',
                  'index': 1,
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
    expect(image?.exactMatch, isTrue); // the title names 2020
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

  test('rejects results whose title names another make or model', () async {
    final service = VehicleImageService(
      client: MockClient((_) async => http.Response(
          jsonEncode({
            'query': {
              'pages': {
                '1': _page('File:Honda Civic 2015 front.jpg', index: 1),
                '2': _page('File:Toyota Camry 2015.jpg', index: 2),
              }
            }
          }),
          200)),
      preferences: () async => throw StateError('no storage in this test'),
    );
    expect(await service.find(make: 'Toyota', model: 'Corolla', year: 2015),
        isNull);
    service.dispose();
  });

  test('a model-only title is returned as illustrative, a dated one as exact',
      () async {
    final service = VehicleImageService(
      client: MockClient((_) async => http.Response(
          jsonEncode({
            'query': {
              'pages': {
                '1': _page('File:Toyota Corolla sedan (Thailand).jpg', index: 1),
                '2': _page('File:2014 Toyota Corolla (ZRE172R).jpg', index: 2),
              }
            }
          }),
          200)),
      preferences: () async => throw StateError('no storage in this test'),
    );
    final image =
        await service.find(make: 'Toyota', model: 'Corolla', year: 2015);
    // The dated candidate (2014 is within ±1 of 2015) wins over rank 1.
    expect(image?.thumbnail.toString(), 'https://example.org/2.jpg');
    expect(image?.exactMatch, isTrue);

    final onlyModel = VehicleImageService(
      client: MockClient((_) async => http.Response(
          jsonEncode({
            'query': {
              'pages': {
                '1': _page('File:Toyota Corolla sedan (Thailand).jpg'),
              }
            }
          }),
          200)),
      preferences: () async => throw StateError('no storage in this test'),
    );
    final illustrative =
        await onlyModel.find(make: 'Toyota', model: 'Corolla', year: 2015);
    expect(illustrative, isNotNull);
    expect(illustrative!.exactMatch, isFalse);
    service.dispose();
    onlyModel.dispose();
  });

  test('short model names must match a whole token (ES is not "Mercedes")',
      () {
    final service = VehicleImageService(
        client: MockClient((_) async => http.Response('{}', 200)));
    expect(service.titleNamesVehicle('File:Lexus ES 350 2019.jpg', 'Lexus', 'ES'),
        isTrue);
    expect(
        service.titleNamesVehicle(
            'File:Lexus LS series 2019.jpg', 'Lexus', 'ES'),
        isFalse);
    expect(
        service.titleNamesVehicle(
            'File:BMW 3 Series (F30) 2015.jpg', 'BMW', '3 Series'),
        isTrue);
    expect(VehicleImageService.titleNamesYear('File:2014 Toyota.jpg', 2015),
        isTrue);
    expect(VehicleImageService.titleNamesYear('File:2010 Toyota.jpg', 2015),
        isFalse);
    service.dispose();
  });
}

Map<String, Object> _page(String title, {int index = 1}) => {
      'title': title,
      'index': index,
      'imageinfo': [
        {
          'thumburl': 'https://example.org/$index.jpg',
          'descriptionurl': 'https://commons.wikimedia.org/wiki/$index',
          'extmetadata': {
            'Artist': {'value': 'Photographer'},
            'LicenseShortName': {'value': 'CC BY-SA 4.0'},
            'LicenseUrl': {
              'value': 'https://creativecommons.org/licenses/by-sa/4.0/'
            }
          }
        }
      ]
    };
