// تحميل سجل الصحة عند الفتح وأثناء القيادة: مرة واحدة، وبلا فقد لما حُفظ أثناءه.
import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _vin = '1G1JC5444R7252367';
const _car = 'vehicle:veh_1';

class _FakeDevice extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<void> dispose() => states.close();
}

class _Repository extends LocalHealthRecordRepository {
  final loaded = <String>[];
  final migrated = <String>[];

  /// يوقف القراءة بعد أن قرأت القديم.
  Completer<void>? gate;

  @override
  Future<List<SensorReading>> getReadings(String vehicleId,
      {String? key, DateTime? since, int limit = 2000}) async {
    loaded.add(vehicleId);
    final readings =
        await super.getReadings(vehicleId, key: key, since: since, limit: limit);
    await gate?.future;
    return readings;
  }

  @override
  Future<void> migrate(String from, String to,
      {VehicleHealthProfile? targetProfile}) {
    migrated.add('$from>$to');
    return super.migrate(from, to, targetProfile: targetProfile);
  }
}

SensorReading _reading(String id, int second) => SensorReading(
      id: id,
      vehicleId: _car,
      key: HealthSensorKeys.coolant,
      label: 'x',
      value: 90,
      unit: 'C',
      recordedAt: DateTime.utc(2026, 12, 1, 0, 0, second),
      source: ObservationOrigin.ecu,
    );

DiagnosticScanSession _scan(String id) => DiagnosticScanSession(
      id: id,
      vehicleId: _car,
      mode: ScanMode.dtcScan,
      startedAt: DateTime.utc(2026, 12, 1),
      completedAt: DateTime.utc(2026, 12, 1, 0, 1),
      status: ScanStatus.completed,
      readOnly: true,
      dtcCodes: const ['P0300'],
      dataCoverage: 0.5,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Repository repository;
  late AppController app;

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(done(), isTrue);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'selected_vehicle_v1': jsonEncode(
          {'id': 'veh_1', 'name': 'x', 'vin': _vin, 'vinSource': 'manual'}),
    });
    repository = _Repository();
    await repository.addReadings([_reading('old', 1)]);
    app = AppController(
        bleService: _FakeDevice(), healthRepository: repository);
  });

  tearDown(() => app.dispose());

  test('عند الفتح: سجل المركبة المستعادة مباشرة، بلا سجل مؤقت ولا ترحيل',
      () async {
    app.loadHealthDataAfterRestore();
    app.startServices();
    await until(() => app.healthLoaded && !app.healthLoading);
    expect(app.healthReadings.map((r) => r.id), ['old']);
    expect(repository.loaded, [_car]);
    expect(repository.migrated, isEmpty);
    expect((await repository.listProfiles()).map((p) => p.id), [_car]);
  });

  test('بلا مركبة محفوظة يبقى التحميل يكتمل', () async {
    SharedPreferences.setMockInitialValues({});
    app.startServices();
    app.loadHealthDataAfterRestore();
    await until(() => app.healthLoaded && !app.healthLoading);
    expect(app.healthError, isNull);
  });

  test('ما حُفظ أثناء تحميل جارٍ يظهر بعده', () async {
    app.loadHealthDataAfterRestore();
    app.startServices();
    await until(() => app.healthLoaded && !app.healthLoading);

    final gate = repository.gate = Completer<void>();
    final first = app.loadHealthData();
    await until(() => repository.loaded.length == 2);
    // حُفظ فحص بعد أن قرأ التحميل الجاري القائمة القديمة.
    await repository.saveScan(_scan('new'));
    final second = app.loadHealthData(showLoading: false);
    repository.gate = null;
    gate.complete();
    await Future.wait([first, second]);
    expect(app.healthScans.map((s) => s.id), ['new']);
    expect(repository.loaded, hasLength(3), reason: 'إعادة واحدة فقط');
    expect(app.healthLoading, isFalse);
  });

  test('القوائم المعروضة لا تُنسخ ما لم تتغير القراءات', () async {
    app.loadHealthDataAfterRestore();
    app.startServices();
    await until(() => app.healthLoaded && !app.healthLoading);
    final view = app.healthReadings;
    final grouped = app.healthReadingsByKey;
    expect(app.healthReadings, same(view));
    expect(app.healthReadingsByKey, same(grouped));
    expect(grouped[HealthSensorKeys.coolant]!.single.id, 'old');

    await repository.addReadings([_reading('later', 2)]);
    await app.loadHealthData();
    expect(app.healthReadings.map((r) => r.id), ['old', 'later']);
    expect(app.healthReadingsByKey[HealthSensorKeys.coolant], hasLength(2));
  });
}
