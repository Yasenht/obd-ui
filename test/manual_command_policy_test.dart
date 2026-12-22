import 'dart:async';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/models/fleet.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/services/access_policy.dart';
import 'package:drive_scope/services/manual_command_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// DS-05: المنفذ اليدوي كان يرسل أي أمر إلى الجهاز بلا فحص صلاحية.
class _FakeDevice extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];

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
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final normalized = command.replaceAll('\r', '').trim();
    sent.add(normalized);
    return switch (normalized) {
      'BATT' => '12.5',
      '010C' => '41 0C 1A F8',
      _ => 'OK',
    };
  }

  @override
  Future<void> dispose() => states.close();
}

class _App extends AppController {
  _App(_FakeDevice device, this.policy)
      : super(
          bleService: device,
          healthRepository: LocalHealthRecordRepository(),
        );

  final AccessPolicy policy;

  @override
  AccessPolicy accessTo(String? vehicleId) => policy;
}

AccessPolicy _member(FleetRole role, [Set<FleetPermission>? permissions]) =>
    AccessPolicy.member(FleetMembership(
      fleetId: 'f1',
      fleetName: 'Fleet',
      role: role,
      permissions: permissions ?? FleetPermission.defaults(role),
    ));

Future<_App> _connected(_FakeDevice device, AccessPolicy policy) async {
  final app = _App(device, policy)..startServices();
  final now = DateTime.utc(2026, 12, 1);
  app.selectVehicle(Vehicle(
      id: 'veh_1',
      vin: '1G1JC5444R7252367',
      vehicleName: 'Test car',
      createdAt: now,
      updatedAt: now));
  device.states.add(ObdConnectionStatus.connected);
  await Future<void>.delayed(const Duration(milliseconds: 20));
  return app;
}

const _blocked = [
  'DTCCLR', 'dtcclr', 'DTC CLR', 'RESET', 'OFF', 'ON', 'WPWD?', 'SSID?', //
  'WPWD=x', 'SSID=x', 'APN?', 'APN=x', 'PROTO=10', 'PROTOCLR', 'PHINT=6',
  'OBDRESET', 'DETECT', 'MON=0', 'MONSCAN=1', 'ATE1', '04', 'UDS 7E0 1902FF',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('أوامر القراءة مربوطة بصلاحياتها، والمجهول ممنوع', () {
    FleetPermission? of(String c) => ManualCommandPolicy.permissionFor(c);
    expect(of('010C'), FleetPermission.viewLiveData);
    expect(of('BATT'), FleetPermission.viewLiveData);
    expect(of('03'), FleetPermission.readDtc);
    expect(of('LAT'), FleetPermission.viewRoutes);
    expect(of('VER?'), FleetPermission.runDiagnostics);
    expect(of('010C1'), isNull);
    expect(of('SOMETHING'), isNull);
  });

  for (final (name, policy) in [
    ('سائق أسطول', _member(FleetRole.driver)),
    ('سائق مُنح صلاحية المسح', _member(FleetRole.driver,
        FleetPermission.ceiling(FleetRole.driver))),
    ('مالك المركبة', const AccessPolicy.unrestricted()),
  ]) {
    test('$name: أوامر المسح والضبط لا تصل إلى الجهاز', () async {
      final device = _FakeDevice();
      final app = await _connected(device, policy);
      for (final command in _blocked) {
        device.sent.clear();
        expect(await app.sendManualCommand(command), isNull, reason: command);
        expect(app.error, contains('المنفذ اليدوي'), reason: command);
        final normalized =
            command.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9_?=>]'), '');
        expect(device.sent, isNot(contains(normalized)), reason: command);
      }
      app.dispose();
    });
  }

  test('السائق يقرأ الحساسات، ولا يقرأ الموقع بلا صلاحية المسارات', () async {
    final device = _FakeDevice();
    final app = await _connected(device, _member(FleetRole.driver));
    expect(await app.sendManualCommand('BATT'), '12.5');
    expect(await app.sendManualCommand('010c'), isNotNull);

    device.sent.clear();
    expect(await app.sendManualCommand('LAT'), isNull);
    expect(app.error, AppController.permissionDenied);
    expect(device.sent, isNot(contains('LAT')));
    app.dispose();
  });

  test('المشاهد لا يرسل أي أمر من المنفذ', () async {
    final device = _FakeDevice();
    final app = await _connected(device, _member(FleetRole.viewer));
    for (final command in ['BATT', '010C', '03', '02', 'LAT', 'VER?']) {
      device.sent.clear();
      expect(await app.sendManualCommand(command), isNull, reason: command);
      expect(app.error, AppController.permissionDenied, reason: command);
      expect(device.sent, isNot(contains(command)), reason: command);
    }
    app.dispose();
  });

  test('مالك المركبة ما زال يقرأ كل ما كان يقرؤه', () async {
    final device = _FakeDevice();
    final app = await _connected(device, const AccessPolicy.unrestricted());
    for (final command in ['BATT', 'LAT', 'VER?', 'UPTIME', 'VIN']) {
      expect(await app.sendManualCommand(command), isNotNull, reason: command);
    }
    app.dispose();
  });
}
