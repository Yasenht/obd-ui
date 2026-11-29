import 'dart:convert';

import 'package:drive_scope/data/health_record_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  http.Response jsonResponse(Object data, int status) {
    return http.Response.bytes(
      utf8.encode(jsonEncode(data)),
      status,
      headers: const <String, String>{
        'content-type': 'application/json; charset=utf-8',
      },
    );
  }

  VehicleHealthProfile profile() {
    final now = DateTime.utc(2026, 11, 20, 10);
    return VehicleHealthProfile(
      id: 'vin:TESTVIN1234567890',
      displayName: 'مركبة اختبار',
      createdAt: now,
      updatedAt: now,
    );
  }

  DiagnosticScanSession scan() {
    final now = DateTime.utc(2026, 11, 20, 10);
    return DiagnosticScanSession(
      id: 'scan-1',
      vehicleId: 'vin:TESTVIN1234567890',
      mode: ScanMode.dtcScan,
      startedAt: now,
      completedAt: now,
      status: ScanStatus.completed,
      readOnly: true,
      dtcCodes: const ['P0300'],
      dataCoverage: 0.5,
    );
  }

  RemoteHealthRecordRepository repo(
    MockClient client, {
    String? token,
  }) {
    return RemoteHealthRecordRepository(
      client: client,
      config: HealthApiConfig(
        baseUrl: 'https://api.example.test/api/',
        bearerToken: token,
        timeout: const Duration(seconds: 5),
      ),
    );
  }

  test('يقرأ ملف المركبة من غلاف data ويرسل رمز المصادقة', () async {
    http.Request? captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response.bytes(
        utf8.encode(jsonEncode(<String, dynamic>{
          'status': 'success',
          'data': profile().toJson(),
          'messages': <String>[],
        })),
        200,
        headers: const <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final repository = repo(client, token: 'secret-token');
    final loaded = await repository.getProfile('vin:TESTVIN1234567890');

    expect(loaded, isNotNull);
    expect(loaded!.displayName, 'مركبة اختبار');
    expect(captured!.method, 'GET');
    expect(
      captured!.url.toString(),
      'https://api.example.test/api/health/vehicles/vin%3ATESTVIN1234567890/profile',
    );
    expect(captured!.headers['Authorization'], 'Bearer secret-token');
  });

  test('server save requires matching confirmed scan data', () async {
    final item = scan();
    final repository = repo(MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), contains('vin%3ATESTVIN1234567890/scans'));
      final body = jsonDecode(request.body) as Map;
      expect(body['vehicleSnapshot'], {'vin': 'VIN'});
      expect(body['id'], item.id);
      return jsonResponse({'status': true, 'data': item.toJson()}, 201);
    }));
    final data = await repository.saveScanConfirmed(item,
        vehicleSnapshot: {'vin': 'VIN'}, sensorReadings: []);
    expect(data['id'], item.id);
  });

  test('server save rejects a successful HTTP status with failure envelope',
      () async {
    final repository = repo(MockClient((_) async => jsonResponse({
          'status': false,
          'messages': [
            {'message': 'not saved'}
          ]
        }, 200)));
    await expectLater(
        repository
            .saveScanConfirmed(scan(), vehicleSnapshot: {}, sensorReadings: []),
        throwsA(isA<HealthRepositoryException>()
            .having((e) => e.message, 'message', contains('not saved'))));
  });

  test('strict health retrieval rejects malformed list data', () async {
    final repository = repo(MockClient((_) async => jsonResponse({
          'status': true,
          'data': {'unexpected': []}
        }, 200)));
    await expectLater(repository.getDtcRecords('vehicle:1', strict: true),
        throwsA(isA<HealthRepositoryException>()));
  });

  test('analysis update sends exact version and propagates conflict', () async {
    final repository = repo(MockClient((request) async {
      expect(request.method, 'PATCH');
      expect(request.headers['If-Match'], 'version');
      expect(request.url.toString(), contains('scans/scan-1/analysis'));
      return jsonResponse({
        'status': false,
        'messages': [
          {'message': 'version conflict'}
        ]
      }, 412);
    }));
    await expectLater(
        repository.updateScanAnalysis(
            'vehicle:1', 'scan-1', 'version', {'success': true}),
        throwsA(isA<HealthRepositoryException>()
            .having((e) => e.statusCode, 'status', 412)));
  });

  test('404 لملف غير موجود يعيد null بدل استثناء', () async {
    final repository = repo(
      MockClient((request) async =>
          jsonResponse(<String, String>{'detail': 'not found'}, 404)),
    );
    expect(await repository.getProfile('vin:MISSING'), isNull);
  });

  test('يحفظ جلسة الفحص في المسار الصحيح بالجسم المتوقع', () async {
    http.Request? captured;
    final repository = repo(
      MockClient((request) async {
        captured = request;
        return jsonResponse(
          <String, dynamic>{'status': 'success', 'data': <String, dynamic>{}},
          201,
        );
      }),
    );

    await repository.saveScan(scan());

    expect(captured!.method, 'POST');
    expect(
      captured!.url.path,
      '/api/health/vehicles/vin%3ATESTVIN1234567890/scans',
    );
    final body = jsonDecode(captured!.body) as Map<String, dynamic>;
    expect(body['id'], 'scan-1');
    expect(body['readOnly'], isTrue);
    expect(body['dtcCodes'], <String>['P0300']);
  });

  test('يرسل ملاحظة أكواد ويعيد السجل المحدث', () async {
    http.Request? captured;
    final now = DateTime.utc(2026, 11, 20, 10);
    final repository = repo(
      MockClient((request) async {
        captured = request;
        return jsonResponse(
          <String, dynamic>{
            'status': 'success',
            'data': <Map<String, dynamic>>[
              DtcRecord(
                code: 'P0300',
                status: DtcState.stored,
                firstSeenAt: now,
                lastSeenAt: now,
                occurrenceCount: 1,
                scanCount: 1,
                activeInLatestScan: true,
                source: ObservationOrigin.ecu,
              ).toJson(),
            ],
          },
          200,
        );
      }),
    );

    final records = await repository.recordDtcObservation(
      vehicleId: 'vin:TESTVIN1234567890',
      scanId: 'scan-1',
      codes: const ['P0300'],
      observedAt: now,
      source: ObservationOrigin.ecu,
    );

    expect(records.single.code, 'P0300');
    expect(captured!.url.path, endsWith('/dtcs/observations'));
    final body = jsonDecode(captured!.body) as Map<String, dynamic>;
    expect(body['codes'], <String>['P0300']);
    expect(body['observedAt'], '2026-11-20T10:00:00.000Z');
  });

  test('قراءات الحساسات تُرسل مجمّعة لكل مركبة', () async {
    final paths = <String>[];
    final bodies = <Map<String, dynamic>>[];
    final repository = repo(
      MockClient((request) async {
        paths.add(request.url.path);
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return jsonResponse(
            <String, dynamic>{'status': 'success', 'data': <dynamic>[]}, 200);
      }),
    );
    final now = DateTime.utc(2026, 11, 20, 10);

    await repository.addReadings(<SensorReading>[
      SensorReading(
        id: 'r1',
        vehicleId: 'vin:A',
        key: HealthSensorKeys.coolant,
        label: 'حرارة',
        value: 90,
        unit: '°C',
        recordedAt: now,
        source: ObservationOrigin.ecu,
      ),
      SensorReading(
        id: 'r2',
        vehicleId: 'vin:A',
        key: HealthSensorKeys.battery,
        label: 'بطارية',
        value: 12.4,
        unit: 'V',
        recordedAt: now,
        source: ObservationOrigin.adapter,
      ),
    ]);

    expect(paths.length, 1);
    expect(paths.single, endsWith('/health/vehicles/vin%3AA/sensors'));
    final readings = (bodies.single['readings'] as List).cast<Map>();
    expect(readings.length, 2);
  });

  test('رسائل خطأ الباك إند تُحوّل إلى استثناء واضح مع رمز الحالة', () async {
    final repository = repo(
      MockClient(
        (request) async => jsonResponse(
          <String, dynamic>{
            'status': 'error',
            'messages': <String>['رمز المصادقة غير صالح'],
          },
          401,
        ),
      ),
    );

    await expectLater(
      repository.listProfiles(),
      throwsA(
        isA<HealthRepositoryException>()
            .having((error) => error.message, 'message', contains('غير صالح'))
            .having((error) => error.statusCode, 'statusCode', 401),
      ),
    );
  });

  test('حذف بيانات المركبة يستخدم DELETE ويتقبّل 404', () async {
    final methods = <String>[];
    final repository = repo(
      MockClient((request) async {
        methods.add(request.method);
        return jsonResponse(
            <String, dynamic>{}, request.method == 'DELETE' ? 404 : 200);
      }),
    );

    await repository.deleteVehicleData('vin:OLD');
    expect(methods.single, 'DELETE');
  });
}
