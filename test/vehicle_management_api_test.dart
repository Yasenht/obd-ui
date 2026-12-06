import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/services/vehicle_management_api.dart';

Map<String, dynamic> vehicleJson() => {
      '_id': '6b02ee4d2e55d25879378b67',
      'vin': '1HGCM82633A004352',
      'vehicle_name': 'Honda Accord',
      'createdAt': '2026-11-22T13:29:49.036Z',
      'updatedAt': '2026-11-22T13:29:49.036Z',
    };

Map<String, dynamic> telemetryJson() => {
      '_id': '6b02ee4d2e55d25879378b69',
      'speed': 42.5,
      'batteryVoltage': 12.6,
      'recordedAt': '2026-11-22T13:29:49.113Z',
      'vehicle': '6b02ee4d2e55d25879378b67',
      'createdAt': '2026-11-22T13:29:49.114Z',
      'updatedAt': '2026-11-22T13:29:49.114Z',
    };

http.Response successResponse(dynamic data, {int statusCode = 200}) {
  return http.Response(
    jsonEncode({
      'status': true,
      'data': data,
      'metrics': {'handledInMs': 1, 'respondInMs': 2},
    }),
    statusCode,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  group('نماذج إدارة المركبات', () {
    test('يفك المركبة والتليمترية بالحقول المطابقة للخادم', () {
      final vehicle = Vehicle.fromJson(vehicleJson());
      expect(vehicle.id, '6b02ee4d2e55d25879378b67');
      expect(vehicle.vin, '1HGCM82633A004352');
      expect(vehicle.vehicleName, 'Honda Accord');
      expect(vehicle.createdAt.toUtc().toIso8601String(),
          '2026-11-22T13:29:49.036Z');

      final telemetry = VehicleTelemetry.fromJson(telemetryJson());
      expect(telemetry.id, '6b02ee4d2e55d25879378b69');
      expect(telemetry.vehicleId, '6b02ee4d2e55d25879378b67');
      expect(telemetry.speed, 42.5);
      expect(telemetry.batteryVoltage, 12.6);
      expect(telemetry.recordedAt.toUtc().toIso8601String(),
          '2026-11-22T13:29:49.113Z');
    });

    test('يفك المركبة مع أحدث تليمترية في الصيغتين المسطحة والمتداخلة', () {
      final flat = VehicleWithLatestTelemetry.fromJson({
        ...vehicleJson(),
        'latestTelemetry': telemetryJson(),
      });
      expect(flat.vehicle.vehicleName, 'Honda Accord');
      expect(flat.latestTelemetry?.speed, 42.5);

      final nested = VehicleWithLatestTelemetry.fromJson({
        'vehicle': vehicleJson(),
        'telemetry': telemetryJson(),
      });
      expect(nested.vehicle.id, '6b02ee4d2e55d25879378b67');
      expect(nested.latestTelemetry?.batteryVoltage, 12.6);
    });

    test('يفك صفحة النتائج ويترك totalCount فارغاً عند عدم طلبه', () {
      final page = PagedResult<Vehicle>.fromJson(
        {
          'results': [vehicleJson()],
        },
        Vehicle.fromJson,
      );

      expect(page.results, hasLength(1));
      expect(page.totalCount, isNull);
    });

    test('يطبّع VIN ويتحقق من قواعد الخادم', () {
      expect(VehicleVin.normalize(' 1hgcm82633a004352 '), '1HGCM82633A004352');
      expect(VehicleVin.isValid('1hgcm82633a004352'), isTrue);
      expect(VehicleVin.isValid('1HGCM82633A00435I'), isFalse);
      expect(VehicleVin.isValid('1HGCM82633A00435'), isFalse);
    });

    test('يبني معاملات البحث مع تطبيع VIN وإضافة الافتراضيات', () {
      final parameters = const VehicleSearchQuery(
        search: ' accord ',
        vin: ' 1hgcm82633a004352 ',
        vehicleName: ' Honda ',
        offset: 10,
        limit: 50,
        includeTotalCount: false,
      ).toQueryParameters();

      expect(parameters['search'], 'accord');
      expect(parameters['vin'], '1HGCM82633A004352');
      expect(parameters['vehicle_name'], 'Honda');
      expect(parameters['offset'], '10');
      expect(parameters['limit'], '50');
      expect(parameters['includeTotalCount'], 'false');
    });

    test('يرفض حدود الصفحات غير الصالحة', () {
      expect(
        () => const VehicleSearchQuery(limit: 101).toQueryParameters(),
        throwsArgumentError,
      );
      expect(
        () => const VehicleSearchQuery(offset: -1).toQueryParameters(),
        throwsArgumentError,
      );
      expect(
        () => const VehicleTelemetryQuery(limit: 0).toQueryParameters(),
        throwsArgumentError,
      );
    });
  });

  group('HttpVehicleManagementApi', () {
    test('sends and reads make, model and year', () async {
      late http.Request captured;
      final api = HttpVehicleManagementApi(
        client: MockClient((request) async {
          captured = request;
          return successResponse({
            ...vehicleJson(),
            'make': 'Honda',
            'model': 'Accord',
            'year': 2020
          });
        }),
      );
      final vehicle = await api.registerVehicle(
        vin: '1HGCM82633A004352',
        vehicleName: 'My car',
        make: 'Honda',
        model: 'Accord',
        year: 2020,
      );
      expect(jsonDecode(captured.body), {
        'vin': '1HGCM82633A004352',
        'vehicle_name': 'My car',
        'make': 'Honda',
        'model': 'Accord',
        'year': 2020
      });
      expect([vehicle.make, vehicle.model, vehicle.year],
          ['Honda', 'Accord', 2020]);
    });
    test('يسجّل مركبة بعد تطبيع VIN والاسم وإرسال الحقول المطلوبة', () async {
      late http.Request captured;
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async {
          captured = request;
          return successResponse(vehicleJson(), statusCode: 201);
        }),
      );

      final vehicle = await api.registerVehicle(
        vin: ' 1hgcm82633a004352 ',
        vehicleName: '  Honda Accord  ',
      );

      expect(captured.method, 'POST');
      expect(captured.url.toString(), 'https://example.com/api/vehicles/');
      expect(jsonDecode(captured.body), {
        'vin': '1HGCM82633A004352',
        'vehicle_name': 'Honda Accord',
      });
      expect(vehicle.id, '6b02ee4d2e55d25879378b67');
    });

    test('يرفض VIN غير صالح قبل إرسال أي طلب', () async {
      var calls = 0;
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async {
          calls++;
          return successResponse(vehicleJson(), statusCode: 201);
        }),
      );

      await expectLater(
        api.registerVehicle(
          vin: '1HGCM82633A00435I',
          vehicleName: 'Honda Accord',
        ),
        throwsA(isA<VehicleApiException>()
            .having((error) => error.statusCode, 'statusCode', 400)),
      );
      expect(calls, 0);
    });

    test('يعيد رسالة VIN المكرر ويصنّف الخطأ كتعارض', () async {
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'status': false,
              'messages': [
                {'message': 'A vehicle with this VIN already exists.'}
              ],
            }),
            409,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      await expectLater(
        api.registerVehicle(
          vin: '1HGCM82633A004352',
          vehicleName: 'Honda Accord',
        ),
        throwsA(
          isA<VehicleApiException>()
              .having((error) => error.isConflict, 'isConflict', isTrue)
              .having(
                (error) => error.message,
                'message',
                'A vehicle with this VIN already exists.',
              ),
        ),
      );
    });

    test('يبحث عن المركبات ويبني معاملات الاستعلام', () async {
      late http.Request captured;
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async {
          captured = request;
          return successResponse({
            'totalCount': 1,
            'results': [vehicleJson()],
          });
        }),
      );

      final page = await api.searchVehicles(
        const VehicleSearchQuery(search: 'accord', limit: 10),
      );

      expect(captured.method, 'GET');
      expect(captured.url.path, '/api/vehicles/search/');
      expect(captured.url.queryParameters['search'], 'accord');
      expect(captured.url.queryParameters['offset'], '0');
      expect(captured.url.queryParameters['limit'], '10');
      expect(captured.url.queryParameters['includeTotalCount'], 'true');
      expect(page.totalCount, 1);
      expect(page.results.single.vin, '1HGCM82633A004352');
    });

    test('يرفض البحث بدون أي معامل بحث قبل إرسال الطلب', () async {
      var calls = 0;
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async {
          calls++;
          return successResponse({'totalCount': 0, 'results': []});
        }),
      );

      await expectLater(
        api.searchVehicles(const VehicleSearchQuery()),
        throwsA(isA<VehicleApiException>()
            .having((error) => error.statusCode, 'statusCode', 400)),
      );
      expect(calls, 0);
    });

    test('يخزّن قراءة تليمترية ويرسل recordedAt عند توفره', () async {
      late http.Request captured;
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async {
          captured = request;
          return successResponse(telemetryJson(), statusCode: 201);
        }),
      );

      final telemetry = await api.storeTelemetry(
        '6b02ee4d2e55d25879378b67',
        speed: 42.5,
        batteryVoltage: 12.6,
        recordedAt: DateTime.utc(2026, 11, 22, 13, 29, 49, 113),
      );

      expect(captured.method, 'POST');
      expect(
        captured.url.path,
        '/api/vehicles/6b02ee4d2e55d25879378b67/telemetry/',
      );
      expect(jsonDecode(captured.body), {
        'speed': 42.5,
        'batteryVoltage': 12.6,
        'recordedAt': '2026-11-22T13:29:49.113Z',
      });
      expect(telemetry.speed, 42.5);
    });

    test('يجلب التليمترية مع offset وlimit وsort', () async {
      late http.Request captured;
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async {
          captured = request;
          return successResponse({
            'totalCount': 1,
            'results': [telemetryJson()],
          });
        }),
      );

      final page = await api.getTelemetry(
        '6b02ee4d2e55d25879378b67',
        query: const VehicleTelemetryQuery(
          offset: 20,
          limit: 5,
          sort: '-recordedAt',
          includeTotalCount: false,
        ),
      );

      expect(captured.url.queryParameters['offset'], '20');
      expect(captured.url.queryParameters['limit'], '5');
      expect(captured.url.queryParameters['sort'], '-recordedAt');
      expect(captured.url.queryParameters['includeTotalCount'], 'false');
      expect(page.results.single.batteryVoltage, 12.6);
    });

    test('يجلب المركبة مع أحدث تليمترية', () async {
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async {
          return successResponse({
            ...vehicleJson(),
            'latestTelemetry': telemetryJson(),
          });
        }),
      );

      final result = await api.getVehicle('6b02ee4d2e55d25879378b67');

      expect(result.vehicle.vin, '1HGCM82633A004352');
      expect(result.latestTelemetry?.recordedAt.toUtc().toIso8601String(),
          '2026-11-22T13:29:49.113Z');
    });

    test('يرفض معرّف مركبة فارغاً قبل إرسال الطلب', () async {
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async => successResponse(vehicleJson())),
      );

      await expectLater(
        api.getVehicle('  '),
        throwsA(isA<VehicleApiException>()
            .having((error) => error.statusCode, 'statusCode', 400)),
      );
    });

    test('يحوّل استجابة غير صالحة إلى VehicleApiException', () async {
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.com/api',
        client: MockClient((request) async {
          return http.Response('not-json', 200);
        }),
      );

      await expectLater(
        api.searchVehicles(const VehicleSearchQuery(search: 'accord')),
        throwsA(isA<VehicleApiException>()),
      );
    });
  });
}
