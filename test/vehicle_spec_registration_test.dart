import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/pending_submission_queue.dart';
import 'package:drive_scope/data/vehicle_spec_store.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_specs.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:drive_scope/services/vehicle_management_api.dart';
import 'package:drive_scope/vehicle_details_repository.dart';
import 'package:drive_scope/widgets/vehicle_spec_form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/vehicle_catalog_fixture.dart';

/// واجهة إدارة مركبات وهمية بلا دعم مزامنة المواصفات (مثل الخادم الحالي).
class _FakeVehicleApi implements VehicleManagementApi {
  Vehicle? registerResult;
  final registered = <Map<String, Object?>>[];

  @override
  Future<Vehicle> registerVehicle({
    required String vin,
    required String vehicleName,
    String? make,
    String? model,
    int? year,
  }) async {
    registered.add({
      'vin': vin,
      'name': vehicleName,
      'make': make,
      'model': model,
      'year': year
    });
    return registerResult!;
  }

  @override
  Future<PagedResult<Vehicle>> searchVehicles(VehicleSearchQuery query) async =>
      const PagedResult<Vehicle>(results: <Vehicle>[]);

  @override
  Future<VehicleWithLatestTelemetry> getVehicle(String vehicleId) =>
      throw UnimplementedError();

  @override
  Future<PagedResult<VehicleTelemetry>> getTelemetry(String vehicleId,
          {VehicleTelemetryQuery query = const VehicleTelemetryQuery()}) =>
      throw UnimplementedError();

  @override
  Future<VehicleTelemetry> storeTelemetry(String vehicleId,
          {required double speed,
          required double batteryVoltage,
          DateTime? recordedAt}) =>
      throw UnimplementedError();
}

/// نفس الواجهة مع دعم `PUT /api/vehicles/:id/specs/`.
class _SpecsApi extends _FakeVehicleApi implements VehicleSpecsRemote {
  final pushed = <String, Map<String, dynamic>>{};
  Object? error;

  @override
  Future<void> updateVehicleSpecs(
      String vehicleId, Map<String, dynamic> specs) async {
    if (error != null) throw error!;
    pushed[vehicleId] = specs;
  }
}

Vehicle _vehicle({String id = 'veh1'}) => Vehicle(
      id: id,
      vin: '1HGCM82633A004352',
      vehicleName: 'Accord',
      make: 'Honda',
      model: 'Accord',
      year: 2003,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

VinDecodeResult _vin({
  List<String> ids = const <String>[],
  String? make,
  String? model,
  int? year,
  bool reliable = true,
  double? litres,
  String? code,
  VehicleFuelType? fuel,
  VehicleTransmissionType? trans,
}) =>
    VinDecodeResult(
      vin: '1HGCM82633A004352',
      decodedAt: DateTime.utc(2026),
      manufacturerIds: ids,
      make: make,
      model: model,
      modelYear: year,
      modelYearReliable: reliable,
      displacementL: litres,
      engineCode: code,
      fuelType: fuel,
      transmission: trans,
      sources: const {VinDecodeSource.offline, VinDecodeSource.nhtsa},
    );

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  VehicleSpecDraft draft() =>
      VehicleSpecDraft(catalog: VehicleCatalog.withData(fixtureCatalog()));

  group('VehicleSpecDraft — selection workflow', () {
    test('make → model → year auto-fills the only generation and engine', () {
      final d = draft();
      final toyota = d.catalog.manufacturerById('toyota')!;
      d.selectManufacturer(toyota);
      final lc = toyota.models.firstWhere((m) => m.name == 'Land Cruiser');
      d.selectModel(lc);
      expect(d.body, VehicleBodyType.suv); // single body type
      d.selectYear(2015);
      expect(d.engine?.code, '1GR-FE'); // only one engine known
      expect(d.fuel, VehicleFuelType.petrol);
      expect(d.transmission, VehicleTransmissionType.automatic);
      expect(d.drive, VehicleDriveType.fourWd);
    });

    test('several engines: nothing is assumed until the user chooses', () {
      final d = draft();
      final toyota = d.catalog.manufacturerById('toyota')!;
      d
        ..selectManufacturer(toyota)
        ..selectModel(toyota.models.firstWhere((m) => m.name == 'Corolla'))
        ..selectYear(2021);
      expect(d.generation?.name, 'E210');
      expect(d.availableEngines, hasLength(2));
      expect(d.engine, isNull);
      expect(d.fuel, isNull);
      d.selectEngine(d.availableEngines.last);
      expect(d.fuel, VehicleFuelType.hybrid);
      expect(d.transmission, VehicleTransmissionType.cvt);
    });

    test('a year with two generations asks; changing the make resets', () {
      final d = draft();
      final toyota = d.catalog.manufacturerById('toyota')!;
      d
        ..selectManufacturer(toyota)
        ..selectModel(toyota.models.firstWhere((m) => m.name == 'Corolla'))
        ..selectYear(2019);
      expect(d.availableGenerations, hasLength(2));
      expect(d.generation, isNull);
      d.selectManufacturer(d.catalog.manufacturerById('bmw')!);
      expect(d.model, isNull);
      expect(d.year, isNull);
      expect(d.generation, isNull);
    });

    test('manual names are normalised and matched to the catalog first', () {
      final d = draft();
      expect(d.setCustomManufacturer('  vw  '), isTrue);
      expect(d.manufacturer?.id, 'volkswagen');
      expect(d.customMake, isNull);

      expect(d.setCustomManufacturer('Kenbo   Motors'), isFalse);
      expect(d.manufacturer, isNull);
      expect(d.customMake, 'Kenbo Motors');
      expect(d.setCustomModel('S2  Van'), isFalse);
      expect(d.customModel, 'S2 Van');
      d.selectYear(2022);
      expect(d.hasIdentity, isTrue);
      final specs = d.toSpecs();
      expect(specs.customManufacturer, isTrue);
      expect(specs.customModel, isTrue);
      expect(specs.source, VehicleSpecSource.manual);

      expect(cleanVehicleName('   '), isNull);
      expect(cleanVehicleName('---'), isNull);
      expect(cleanVehicleName('a' * 80)!.length, 40);
    });

    test('manual engine entry and "not sure"', () {
      final d = draft()
        ..setCustomManufacturer('Kenbo')
        ..setCustomModel('S2')
        ..selectYear(2020);
      d.setCustomEngine(displacementL: 1.49, code: 'dk15');
      expect(d.customDisplacement, 1.5);
      expect(d.toSpecs().engineLabel(), '1.5L · dk15');
      d.setEngineUnknown();
      expect(d.engineUnknown, isTrue);
      expect(d.toSpecs().displacementL, isNull);
    });
  });

  group('VehicleSpecDraft — VIN', () {
    test('fills empty fields only, never the user choice', () {
      final d = draft()
        ..selectManufacturer(fixtureCatalog().manufacturerById('bmw')!);
      final applied =
          d.applyVin(_vin(ids: const ['honda'], model: 'Accord', year: 2003));
      expect(d.makeName, 'BMW'); // kept
      expect(applied, isNot(contains(VehicleSpecField.make)));
      // model "Accord" is not a BMW model → kept as typed, flagged manual.
      expect(d.customModel, 'Accord');
    });

    test('explicit apply overwrites and matches the catalog engine', () {
      final d = draft()
        ..selectManufacturer(fixtureCatalog().manufacturerById('bmw')!);
      d.applyVin(
          _vin(
              ids: const ['honda'],
              model: 'Accord',
              year: 2003,
              litres: 3.0,
              code: 'J30A4',
              fuel: VehicleFuelType.petrol),
          overwrite: true);
      expect(d.manufacturer?.id, 'honda');
      expect(d.model?.name, 'Accord');
      expect(d.year, 2003);
      expect(d.generation?.name, '7th gen');
      expect(d.engine?.code, 'J30A4');
      expect(
          d.fromVin,
          containsAll(<VehicleSpecField>{
            VehicleSpecField.make,
            VehicleSpecField.engine
          }));
      final specs = d.toSpecs();
      expect(specs.source, VehicleSpecSource.vin);
      expect(specs.vinDecodeSources, containsAll(['offline', 'nhtsa']));
      expect(specs.engineId, 'honda/accord/7th/3_0-petrol-j30a4');
    });

    test('an unreliable (non North-American) year is not auto-filled', () {
      final d = draft()
        ..applyVin(
            _vin(ids: const ['volkswagen'], year: 2003, reliable: false));
      expect(d.manufacturer?.id, 'volkswagen');
      expect(d.year, isNull);
      d.applyVin(_vin(ids: const ['volkswagen'], year: 2003, reliable: false),
          overwrite: true);
      expect(d.year, 2003);
    });

    test('ambiguous WMI leaves the brand to the user', () {
      final d = draft()
        ..applyVin(_vin(ids: const ['chrysler', 'dodge', 'jeep']));
      expect(d.makeName, isNull);
    });

    test('a sub-brand model switches to the sub-brand (Range Rover)', () {
      final d = draft()
        ..applyVin(_vin(
            ids: const ['land-rover'], model: 'Range Rover Sport', year: 2016));
      expect(d.manufacturer?.id, 'range-rover');
      expect(d.model?.name, 'Range Rover Sport');
    });

    test('user edits remove the "from VIN" marker', () {
      final d = draft()
        ..applyVin(_vin(
            ids: const ['honda'], year: 2003, fuel: VehicleFuelType.petrol));
      expect(d.fromVin, contains(VehicleSpecField.fuel));
      d.selectFuel(VehicleFuelType.lpg);
      expect(d.fromVin, isNot(contains(VehicleSpecField.fuel)));
    });
  });

  group('AppController — specs persistence and sync', () {
    test('registration stores specs locally and queues a backend sync',
        () async {
      final api = _FakeVehicleApi()..registerResult = _vehicle();
      final store = VehicleSpecStore();
      final controller = AppController(
        vehicleDetailsRepository: VehicleDetailsRepository(api: api),
        vehicleSpecStore: store,
      );
      final saved = await controller.saveVehicleDetails(
        name: 'Accord',
        vin: '1HGCM82633A004352',
        vinSource: 'manual',
        make: 'Honda',
        model: 'Accord',
        year: 2003,
        specs: const VehicleSpecs(
            engineCode: 'J30A4', fuelType: VehicleFuelType.petrol),
      );
      expect(saved?.specs?.engineCode, 'J30A4');
      expect(saved?.specs?.updatedAt, isNotNull);
      // the existing POST contract is unchanged
      expect(api.registered.single.keys,
          containsAll(['vin', 'name', 'make', 'model', 'year']));
      expect(store.specsFor('veh1')?.engineCode, 'J30A4');

      await _settle();
      final item = controller.outbox.items
          .firstWhere((i) => i.kind == PendingSubmissionKind.vehicleSpecs);
      expect(item.id, 'vehicle-specs:veh1');
      expect(item.vehicleId, 'vehicle:veh1');
      expect(item.payload['engineCode'], 'J30A4');
      // the current server has no specs endpoint → deferred, never dropped
      expect(controller.outbox.failed, isEmpty);
      expect(item.lastErrorKind, 'endpointUnavailable');

      final prefs = await SharedPreferences.getInstance();
      final stored = jsonDecode(prefs.getString(VehicleSpecStore.storageKey)!)
          as Map<String, dynamic>;
      expect(stored.keys, ['veh1']);
      controller.dispose();
    });

    test('the outbox delivers specs once the endpoint exists', () async {
      final api = _SpecsApi()..registerResult = _vehicle();
      final controller = AppController(
          vehicleDetailsRepository: VehicleDetailsRepository(api: api));
      await controller.saveVehicleDetails(
        name: 'Accord',
        vin: '1HGCM82633A004352',
        vinSource: 'manual',
        specs: const VehicleSpecs(fuelType: VehicleFuelType.hybrid),
      );
      await _settle();
      expect(api.pushed['veh1']?['fuelType'], 'hybrid');
      expect(
          controller.outbox.items
              .where((i) => i.kind == PendingSubmissionKind.vehicleSpecs),
          isEmpty);
      controller.dispose();
    });

    test('a rejected payload is kept visible in the failed list', () async {
      final api = _SpecsApi()
        ..registerResult = _vehicle()
        ..error = const VehicleApiException('bad', statusCode: 422);
      final controller = AppController(
          vehicleDetailsRepository: VehicleDetailsRepository(api: api));
      await controller.saveVehicleDetails(
        name: 'Accord',
        vin: '1HGCM82633A004352',
        vinSource: 'manual',
        specs: const VehicleSpecs(trim: 'EX'),
      );
      await _settle();
      expect(controller.outbox.failed.single.kind,
          PendingSubmissionKind.vehicleSpecs);
      controller.dispose();
    });

    test('selecting a vehicle attaches its stored specs; edits persist',
        () async {
      SharedPreferences.setMockInitialValues({
        VehicleSpecStore.storageKey: jsonEncode({
          'veh1': {'fuelType': 'diesel', 'source': 'manual'},
        }),
      });
      final store = VehicleSpecStore();
      await store.load();
      final controller = AppController(
        vehicleDetailsRepository:
            VehicleDetailsRepository(api: _FakeVehicleApi()),
        vehicleSpecStore: store,
      );
      controller.selectVehicle(_vehicle());
      expect(
          controller.vehicleDetails?.specs?.fuelType, VehicleFuelType.diesel);

      final ok = await controller.updateVehicleSpecs(const VehicleSpecs(
          fuelType: VehicleFuelType.diesel,
          transmission: VehicleTransmissionType.manual));
      expect(ok, isTrue);
      expect(controller.vehicleDetails?.specs?.transmission,
          VehicleTransmissionType.manual);
      expect(controller.vehicleDetails?.make, 'Honda'); // identity untouched

      final restarted = VehicleSpecStore();
      await restarted.load();
      expect(restarted.specsFor('vehicle:veh1')?.transmission,
          VehicleTransmissionType.manual);
      controller.dispose();
    });

    test('vehicles registered before this release keep working', () async {
      final controller = AppController(
          vehicleDetailsRepository:
              VehicleDetailsRepository(api: _FakeVehicleApi()));
      controller.selectVehicle(_vehicle(id: 'legacy'));
      expect(controller.vehicleDetails?.specs, isNull);
      expect(controller.hasRegisteredVehicle, isTrue);
      expect(await controller.updateVehicleSpecs(const VehicleSpecs()), isTrue);
      controller.dispose();
    });
  });

  group('HttpVehicleManagementApi.updateVehicleSpecs', () {
    test('PUT /api/vehicles/:id/specs/ with the specs object', () async {
      late http.Request sent;
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.test/api',
        client: MockClient((request) async {
          sent = request;
          return http.Response(
              jsonEncode({
                'status': true,
                'data': {'vehicle': 'abc', 'specs': {}}
              }),
              200);
        }),
      );
      await api.updateVehicleSpecs('abc', {'fuelType': 'ev'});
      expect(sent.method, 'PUT');
      expect(
          sent.url.toString(), 'https://example.test/api/vehicles/abc/specs/');
      expect(jsonDecode(sent.body), {
        'specs': {'fuelType': 'ev'}
      });
    });

    test('404 surfaces as VehicleApiException(404)', () async {
      final api = HttpVehicleManagementApi(
        baseUrl: 'https://example.test/api',
        client: MockClient((_) async =>
            http.Response('{"status":false,"message":"Not found"}', 404)),
      );
      await expectLater(
          api.updateVehicleSpecs('abc', {}),
          throwsA(isA<VehicleApiException>()
              .having((e) => e.statusCode, 'statusCode', 404)));
    });
  });

  test('VehicleSpecStore tolerates corrupt storage', () async {
    SharedPreferences.setMockInitialValues({
      VehicleSpecStore.storageKey: jsonEncode({
        'ok': {'fuelType': 'petrol'},
        'bad': 'not a map',
      }),
    });
    final store = VehicleSpecStore();
    await store.load();
    expect(store.specsFor('ok')?.fuelType, VehicleFuelType.petrol);
    expect(store.specsFor('bad'), isNull);
  });

  test('catalog fixture sanity', () {
    expect(fixtureCatalog().manufacturers, isNotEmpty);
    expect(CatalogYears.fromJson([2010, null])!.format(), 'منذ 2010');
    expect(CatalogYears.fromJson([2010, null])!.format(english: true),
        'since 2010');
    expect(CatalogYears.fromJson([2010, 2015])!.format(), '2010–2015');
  });
}
