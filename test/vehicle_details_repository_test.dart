import 'package:flutter_test/flutter_test.dart';

import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/services/vehicle_management_api.dart';
import 'package:drive_scope/vehicle_details_repository.dart';
import 'package:drive_scope/controllers/app_controller.dart';

class _FakeVehicleApi implements VehicleManagementApi {
  String? registeredVin;
  String? registeredName;
  String? searchedQuery;
  String? searchedVin;
  Vehicle? registerResult;
  PagedResult<Vehicle>? searchResult;
  Object? error;

  @override
  Future<Vehicle> registerVehicle({
    required String vin,
    required String vehicleName,
    String? make,
    String? model,
    int? year,
  }) async {
    registeredVin = vin;
    registeredName = vehicleName;
    if (error != null) throw error!;
    return registerResult!;
  }

  @override
  Future<PagedResult<Vehicle>> searchVehicles(
    VehicleSearchQuery query,
  ) async {
    searchedQuery = query.search;
    searchedVin = query.vin;
    if (error != null) throw error!;
    return searchResult ??
        const PagedResult<Vehicle>(results: <Vehicle>[], totalCount: 0);
  }

  @override
  Future<VehicleWithLatestTelemetry> getVehicle(String vehicleId) {
    throw UnimplementedError();
  }

  @override
  Future<PagedResult<VehicleTelemetry>> getTelemetry(
    String vehicleId, {
    VehicleTelemetryQuery query = const VehicleTelemetryQuery(),
  }) {
    throw UnimplementedError();
  }

  @override
  Future<VehicleTelemetry> storeTelemetry(
    String vehicleId, {
    required double speed,
    required double batteryVoltage,
    DateTime? recordedAt,
  }) {
    throw UnimplementedError();
  }
}

Vehicle vehicle() => Vehicle(
      id: '6b02ee4d2e55d25879378b67',
      vin: '1HGCM82633A004352',
      vehicleName: 'Honda Accord',
      createdAt: DateTime.utc(2026, 11, 22, 13, 29, 49, 36),
      updatedAt: DateTime.utc(2026, 11, 22, 13, 29, 49, 36),
    );

void main() {
  test('registering without selection leaves the active vehicle unchanged',
      () async {
    final api = _FakeVehicleApi()..registerResult = vehicle();
    final controller = AppController(
        vehicleDetailsRepository: VehicleDetailsRepository(api: api));
    final result = await controller.saveVehicleDetails(
      name: 'Honda Accord',
      vin: '1HGCM82633A004352',
      vinSource: 'manual',
      selectAfterSave: false,
    );
    expect(result, isNotNull);
    expect(controller.vehicleDetails, isNull);
    controller.selectVehicle(vehicle());
    expect(controller.vehicleDetails?.id, result!.id);
    controller.dispose();
  });
  test('تسجيل المركبة يرسل VIN والاسم إلى الباك إند ويعيد سجل الخادم',
      () async {
    final api = _FakeVehicleApi()..registerResult = vehicle();
    final repository = VehicleDetailsRepository(api: api);

    final record = await repository.register(
      name: 'Honda Accord',
      vin: '1HGCM82633A004352',
      vinSource: 'device',
    );

    expect(api.registeredVin, '1HGCM82633A004352');
    expect(api.registeredName, 'Honda Accord');
    expect(record.id, '6b02ee4d2e55d25879378b67');
    expect(record.name, 'Honda Accord');
    expect(record.vin, '1HGCM82633A004352');
    expect(record.vinSource, 'device');
    expect(record.createdAt, DateTime.utc(2026, 11, 22, 13, 29, 49, 36));
  });

  test('البحث يمرر الاستعلام ويعيد صفحة النتائج', () async {
    final api = _FakeVehicleApi()
      ..searchResult = PagedResult<Vehicle>(
        results: [vehicle()],
        totalCount: 1,
      );
    final repository = VehicleDetailsRepository(api: api);

    final page = await repository.search('accord');

    expect(api.searchedQuery, 'accord');
    expect(api.searchedVin, isNull);
    expect(page.totalCount, 1);
    expect(page.results.single.vehicleName, 'Honda Accord');
  });

  test('رقم الهيكل الكامل يُرسَل في vin بعد تطبيعه', () async {
    final api = _FakeVehicleApi()
      ..searchResult = PagedResult<Vehicle>(
        results: [vehicle()],
        totalCount: 1,
      );
    final repository = VehicleDetailsRepository(api: api);

    await repository.search(' 1hgcm82633a004352 ');

    expect(api.searchedVin, '1HGCM82633A004352');
    expect(api.searchedQuery, isNull);
  });

  test('أخطاء الباك إند تصل إلى المستدعي دون تخزين محلي', () async {
    final api = _FakeVehicleApi()
      ..error = const VehicleApiException(
        'A vehicle with this VIN already exists.',
        statusCode: 409,
      );
    final repository = VehicleDetailsRepository(api: api);

    await expectLater(
      repository.register(
        name: 'Honda Accord',
        vin: '1HGCM82633A004352',
        vinSource: 'manual',
      ),
      throwsA(isA<VehicleApiException>()
          .having((error) => error.isConflict, 'isConflict', isTrue)),
    );
  });
}
