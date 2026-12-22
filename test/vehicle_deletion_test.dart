// حذف مركبة نهائياً (TASK-009): الخادم أولاً، ثم كل ما يخصها على الهاتف وحدها.
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/baseline_store.dart';
import 'package:drive_scope/data/maintenance_plan_store.dart';
import 'package:drive_scope/data/odometer_ledger_store.dart';
import 'package:drive_scope/data/pending_submission_queue.dart';
import 'package:drive_scope/data/trip_route_storage.dart';
import 'package:drive_scope/data/trip_store.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_specs.dart';
import 'package:drive_scope/services/vehicle_management_api.dart';
import 'package:drive_scope/vehicle_details_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_account_server.dart';

class _Ble extends BleObdService {
  @override
  Stream<ObdConnectionStatus> get status => const Stream.empty();
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
}

// المعرّف الثاني يبدأ بالأول: يكشف أي مطابقة جزئية للمفاتيح.
const _id = 'veh_12';
const _other = 'veh_123';

Vehicle _vehicle(String id, String name) => Vehicle(
      id: id,
      vin: '1HGCM82633A004352',
      vehicleName: name,
      createdAt: DateTime.utc(2026, 11, 1),
      updatedAt: DateTime.utc(2026, 11, 1),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final requests = <http.Request>[];
  late http.Response Function(http.Request request) answer;
  late AppController app;

  HttpVehicleManagementApi api() => HttpVehicleManagementApi(
        baseUrl: testBase,
        client: MockClient((request) async {
          requests.add(request);
          return answer(request);
        }),
      );

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests.clear();
    answer = (_) => http.Response('', 204);
  });

  group('المسار', () {
    test('حذف ناجح بلا محتوى، والمعرّف مرمّز', () async {
      await VehicleDetailsRepository(api: api()).delete('vehicle:a/b');
      expect(requests.single.method, 'DELETE');
      expect('${requests.single.url}', '$testBase/vehicles/a%2Fb/');
    });

    test('مركبات الحساب بلا كلمة بحث', () async {
      answer = (_) => FakeAccountServer.ok({
            'totalCount': 1,
            'results': [_vehicle(_id, 'سيارتي').toJson()],
          });
      final page = await VehicleDetailsRepository(api: api()).owned(offset: 50);
      expect(page.results.single.vehicleName, 'سيارتي');
      expect(
          requests.single.url.queryParameters, containsPair('owned', 'true'));
      expect(requests.single.url.queryParameters, containsPair('offset', '50'));
    });
  });

  group('التطبيق', () {
    late MemoryTripRouteStorage routes;
    late MemoryImageFileStore images;

    Future<void> open() async {
      routes = MemoryTripRouteStorage();
      images = MemoryImageFileStore();
      app = AppController(
        bleService: _Ble(),
        vehicleDetailsRepository: VehicleDetailsRepository(api: api()),
        tripRouteStorage: routes,
        vehicleImageFiles: images,
        apiClient: MockClient((_) async => http.Response('{}', 503)),
      );
      addTearDown(app.dispose);
      app.selectVehicle(_vehicle(_id, 'الأولى'));
      await settle();
    }

    /// بيانات للمركبتين في كل مخزن.
    Future<void> fill() async {
      final prefs = await SharedPreferences.getInstance();
      final trips = TripStore();
      for (final id in [_id, _other]) {
        final key = 'vehicle:$id';
        await trips.saveTrip(TripSummary(
          id: 'trip-$id',
          vehicleId: key,
          startedAt: DateTime.utc(2026, 12, 1),
          endedAt: DateTime.utc(2026, 12, 1, 1),
          durationSeconds: 3600,
        ));
        for (final name in [
          TripStore.tripsBackupKey(key),
          BaselineStore.collectorKey(key),
          BaselineStore.remoteKey(key),
          MaintenancePlanStore.itemsKey(key),
          MaintenancePlanStore.odometerKey(key),
          '${OdometerLedgerStore.keyPrefix}.$key',
          'live_recordings_v1.$key',
          'multi_analysis_v1.$key',
          'sensor_anomalies_v1.$key',
          'vehicle_health_first_scan_v1.$key',
          'vehicle_monitoring_v1.dtc_snapshot.$key',
        ]) {
          await prefs.setString(name, '[]');
        }
        routes.files['$key/trip-$id'] = 'x';
        await app.vehicleSpecStore.save(id, const VehicleSpecs(trim: 'LX'));
        await app.setVehiclePaint(id, const Color(0xFF112233));
        await app.monitoringSettings.rememberVehicle(key, id);
        await app.outbox.enqueue(PendingSubmission(
          id: 'pending-$id',
          kind: PendingSubmissionKind.trip,
          vehicleId: key,
          payload: const {},
          createdAt: DateTime.utc(2026, 12, 1),
        ));
      }
      await prefs.setString(
          'device_vehicle_map_v1',
          jsonEncode({
            'device-1': {'id': _id},
            'device-2': {'id': _other},
          }));
      await prefs.setString(
          'vehicle_protocol_map_v1', jsonEncode({_id: 6, _other: 7}));
    }

    /// مفاتيح وقيم الهاتف التي تذكر المركبة.
    Future<List<String>> traces(String id) async {
      final prefs = await SharedPreferences.getInstance();
      final encoded =
          base64Url.encode(utf8.encode('vehicle:$id')).replaceAll('=', '');
      final exact = RegExp('(${RegExp.escape(id)}|$encoded)'
          r'($|[^A-Za-z0-9_-])');
      return [
        for (final key in prefs.getKeys())
          if (exact.hasMatch(key) || exact.hasMatch('${prefs.get(key)}')) key,
      ];
    }

    test('تُمحى من الهاتف كلها، ولا تُمس مركبة أخرى', () async {
      await open();
      await fill();
      final kept = (await traces(_other)).toSet();
      expect(await traces(_id), isNotEmpty);

      expect(await app.deleteVehicle(_id), VehicleDeletion.deleted);
      await settle();

      expect(await traces(_id), isEmpty);
      expect(app.vehicleDetails, isNull);
      expect(app.healthVehicleId, isNot('vehicle:$_id'));
      expect(app.outbox.items.map((i) => i.vehicleId), ['vehicle:$_other']);
      expect(routes.files.keys, ['vehicle:$_other/trip-$_other']);

      expect((await traces(_other)).toSet(), kept);
      expect(app.vehicleSpecStore.specsFor(_other)?.trim, 'LX');
      expect(app.vehiclePaint(_other), const Color(0xFF112233));
      expect((await TripStore().loadTrips('vehicle:$_other')).trips.length, 1);
    });

    test('إعادة تحميل سجل الصحة لا تعيد إنشاء المركبة المحذوفة', () async {
      await open();
      await app.loadHealthData();
      expect(app.healthVehicleId, 'vehicle:$_id');
      await app.deleteVehicle(_id);
      await app.loadHealthData();
      await settle();
      expect(await traces(_id), isEmpty);
    });

    test('حذف مركبة غير مفتوحة لا يغلق المفتوحة', () async {
      await open();
      await fill();
      expect(await app.deleteVehicle(_other), VehicleDeletion.deleted);
      expect(app.vehicleDetails?.id, _id);
      expect(app.healthVehicleId, 'vehicle:$_id');
      expect(await traces(_other), isEmpty);
    });

    test('«غير موجودة» بعد انقطاع تعني أن الحذف اكتمل', () async {
      await open();
      answer = (_) => FakeAccountServer.fail(404, 'VEHICLE_NOT_FOUND');
      expect(await app.deleteVehicle(_id), VehicleDeletion.deleted);
      expect(app.vehicleDetails, isNull);
    });

    final refusals = <String, (http.Response Function(), VehicleDeletion)>{
      'في أسطول': (
        () => FakeAccountServer.fail(409, 'VEHICLE_IN_FLEET'),
        VehicleDeletion.inFleet
      ),
      'لحساب آخر': (
        () => FakeAccountServer.fail(403, 'FORBIDDEN'),
        VehicleDeletion.notOwner
      ),
      'خادم أقدم بلا هذا المسار': (
        () => http.Response(
            jsonEncode({
              'status': false,
              'messages': [
                {'message': 'Not Found'}
              ]
            }),
            404),
        VehicleDeletion.unavailable
      ),
      'خطأ في الخادم': (
        () => FakeAccountServer.fail(500, 'INTERNAL_ERROR'),
        VehicleDeletion.failed
      ),
      'انقطاع': (
        () => throw http.ClientException('offline'),
        VehicleDeletion.failed
      ),
    };
    for (final MapEntry(key: name, value: (reply, outcome))
        in refusals.entries) {
      test('$name: لا يُمس شيء على الهاتف', () async {
        await open();
        await fill();
        final before = (await traces(_id)).toSet();
        answer = (_) => reply();
        expect(await app.deleteVehicle(_id), outcome);
        await settle();
        expect((await traces(_id)).toSet(), before);
        expect(app.vehicleDetails?.id, _id);
      });
    }
  });
}
