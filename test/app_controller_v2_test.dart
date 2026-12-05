import 'dart:async';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// جهاز وهمي (محاكاة برمجية فقط) يرد بردود مكتوبة مسبقاً.
class _FakeDevice extends BleObdService {
  _FakeDevice(this.responses, {this.firmware});

  final Map<String, String> responses;
  final FirmwareInfo? firmware;
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  FirmwareInfo? get firmwareInfo => firmware;
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async =>
      DeviceRuntimeStatus(receivedAt: DateTime.utc(2026), obdReady: true);

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final normalized = command.replaceAll('\r', '').trim();
    sent.add(normalized);
    return responses[normalized] ?? 'NO DATA';
  }

  @override
  Future<void> dispose() => states.close();
}

const _vin = '1G1JC5444R7252367';

FirmwareInfo _v2() => FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!
    .withCapabilities('BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;'
        'OBDMODES=01,02,03,05,06,07,09,0A');

Future<AppController> _connectedController(_FakeDevice device) async {
  final controller = AppController(
    bleService: device,
    healthRepository: LocalHealthRecordRepository(),
  )..startServices();
  final now = DateTime.utc(2026, 11, 1);
  controller.selectVehicle(Vehicle(
      id: 'veh_1',
      vin: _vin,
      vehicleName: 'Test car',
      createdAt: now,
      updatedAt: now));
  device.states.add(ObdConnectionStatus.connected);
  await Future<void>.delayed(const Duration(milliseconds: 20));
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('الفحص الشامل يحفظ جلسة بأكواد معلّقة ونسب ECU وإطار تجميد حقيقي',
      () async {
    final device = _FakeDevice(const {
      'PROTO?': 'DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)',
      'OBDH 0100': '7E8 06 41 00 BE 3F A8 10',
      'OBDH 0101': '7E8 06 41 01 81 07 65 04',
      'OBDH 03': '7E8 04 43 01 03 01',
      'OBDH 07': '7E8 04 47 01 01 71',
      'OBDH 020200': '7E8 05 42 02 00 03 01',
      'OBDH 020000': '7E8 07 42 00 00 18 00 00 00',
      'OBDH 020500': '7E8 04 42 05 00 7B',
      'OBDH 020400': '7E8 04 42 04 00 66',
      'VIN': _vin,
      'BATT': '12.5',
    }, firmware: _v2());
    final controller = await _connectedController(device);

    final result = await controller.runComprehensiveScan();
    expect(result, isNotNull);
    expect(controller.dtcCodes, containsAll(<String>['P0301', 'P0171']));
    expect(
        controller.dtcEntries('P0171').single.state, DtcState.pending);
    expect(controller.freezeFrames.single.triggerDtc, 'P0301');
    expect(controller.freezeFrameCodes, ['P0301']);
    // لا يُعلن أي نظام خارج نطاق OBD-II العام سليماً.
    expect(
        result!.systems
            .firstWhere((s) => s.system == VehicleSystemId.abs)
            .state,
        SystemScanState.unsupported);

    await controller.loadHealthData();
    final session = controller.healthScans.first;
    expect(session.mode, ScanMode.comprehensive);
    expect(session.dtcCodes, ['P0301']);
    expect(session.pendingCodes, ['P0171']);
    expect(session.firmwareVersion, contains('5.1.0'));
    expect(session.details, isNotNull);
    final record =
        controller.healthDtcRecords.firstWhere((r) => r.code == 'P0301');
    expect(record.ecu, '7E8');
    expect(record.statesSeen, contains('stored'));
    expect(device.sent, isNot(contains('DTCCLR')));
    controller.dispose();
  });

  test('فيرموير v1: إطار التجميد غير مدعوم ولا يستبدل قائمة الأعطال',
      () async {
    final device = _FakeDevice(const {
      '03': '43 01 01 71',
      '02': '42 01 01 71',
      '0101': '129',
    }, firmware: const FirmwareInfo.legacy());
    final controller = await _connectedController(device);

    await controller.readDtc();
    expect(controller.dtcCodes, ['P0171']);
    final freeze = await controller.readDtcFreezeFrame();
    expect(freeze, isNull);
    expect(controller.error, contains('v1'));
    expect(controller.dtcCodes, ['P0171']);
    expect(controller.freezeFrameCodes, isEmpty);
    expect(device.sent, isNot(contains('02')));
    controller.dispose();
  });

  test('لا يُرسل مسح الأكواد أثناء حركة المركبة', () async {
    final device = _FakeDevice(const {
      '010C': '2100',
      '010D': '45',
      '0105': '88',
      'BATT': '13.9',
    }, firmware: const FirmwareInfo.legacy());
    final controller = await _connectedController(device);

    controller.toggleLive(true);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(controller.liveSpeed, 45);
    expect(controller.liveValue('speed_kph')?.count, greaterThanOrEqualTo(1));

    final cleared = await controller.clearFaultCodes();
    expect(cleared, isNull);
    expect(controller.error, contains('حركة'));
    expect(device.sent, isNot(contains('DTCCLR')));
    controller.toggleLive(false);
    controller.dispose();
  });
}
