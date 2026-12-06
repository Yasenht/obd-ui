// أدوات الاتصال بالمركبة (فيرموير 5.2.0): الخدمة والمتحكم مع جهاز وهمي.
//
// الردود منسوخة من مخرجات اختبارات الفيرموير على المضيف
// (firmware_tests/engine_tests.cpp). لا يوجد عتاد حقيقي هنا.
import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/models/protocol_detection.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/obd_protocol.dart' show ObdProtocolException;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDevice extends BleObdService {
  _FakeDevice(this.responses, {required this.firmware});

  final Map<String, String> responses;
  final FirmwareInfo firmware;
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];
  ObdConnectionStatus link = ObdConnectionStatus.connected;

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  ObdConnectionStatus get currentStatus => link;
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
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async => null;

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final normalized = command.replaceAll('\r', '').trim();
    sent.add(normalized);
    return responses[normalized] ?? 'ERROR';
  }

  @override
  Future<void> dispose() => states.close();
}

FirmwareInfo _fw520() =>
    FirmwareInfo.parseVersion('FW=telelogger 5.2.0;BLEP=2;BUILD=Dec  2 2026')!
        .withCapabilities('BLEP=2;TAGS=1;DEV=14;CMDS=VER?,CAP?,STAT?,PROTO?,'
            'OBD,OBDH,UDS,DET?,PROTOS?,DETLOG?,DETECT,OBDRESET,PROTO=,'
            'PROTOCLR,PHINT=;OBDMODES=01,03,09');

FirmwareInfo _fw510() =>
    FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!.withCapabilities(
        'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS');

const _protos = 'PROTOS=0:AUTO:-:0:AUTO:M,6:CAN11_500:CAN:500000:CAN:AM,'
    '7:CAN29_500:CAN:500000:CAN:AM,9:CAN11_250:CAN:250000:CAN:AM,'
    '8:CAN29_250:CAN:250000:CAN:AM,5:KWP_FAST:K:10400:FAST:AM,'
    '4:KWP_5BAUD:K:10400:5BAUD:AM,3:ISO9141:K:10400:5BAUD:AM,'
    '10:KW1281:K:0:5BAUD@01:MX;NOTSUP=J1850_PWM,J1850_VPW';

/// متصل بـ ISO 9141-2 بعد جولة كاملة (حالة Golf Mk4 المتوقعة).
const _detIso = 'DET=OK;MODE=FULL;ROUND=2;STEP=7;STEPS=8;TRY=-;PASS=-;T=0;'
    'ARES=OK;ECU=1;ACTIVE=3;AUTO=0;BITS=0;SEL=AUTO;CACHED=3;HINT=-;LAST=OK;'
    'LASTMS=31280;FAILS=1;NEXT=-1;PID00=BE3EB811;V=12.3;DESC=ISO 9141-2';

const _detFailed = 'DET=FAILED;MODE=FULL;ROUND=2;STEP=8;STEPS=8;TRY=-;'
    'PASS=-;T=0;ARES=TIMEOUT;ECU=0;ACTIVE=-;AUTO=0;BITS=0;SEL=AUTO;CACHED=-;'
    'HINT=-;LAST=TIMEOUT;LASTMS=59670;FAILS=2;NEXT=60000;PID00=-;V=12.1;'
    'DESC=-';

const _detRunning = 'DET=RUNNING;MODE=USER_FULL;ROUND=3;STEP=4;STEPS=8;'
    'TRY=5;PASS=STD;T=9120;ARES=TIMEOUT;ECU=0;ACTIVE=-;AUTO=0;BITS=0;'
    'SEL=AUTO;CACHED=-;HINT=-;LAST=TIMEOUT;LASTMS=59670;FAILS=2;NEXT=-1;'
    'PID00=-;V=12.1;DESC=-';

const _vin = 'WVWZZZ1JZ2W000000';

Future<AppController> _controller(_FakeDevice device) async {
  final controller = AppController(
    bleService: device,
    healthRepository: LocalHealthRecordRepository(),
  )..startServices();
  final now = DateTime.utc(2026, 12, 1);
  controller.selectVehicle(Vehicle(
      id: 'golf',
      vin: _vin,
      vehicleName: 'Golf Mk4',
      createdAt: now,
      updatedAt: now));
  device.states.add(ObdConnectionStatus.connected);
  await Future<void>.delayed(const Duration(milliseconds: 20));
  return controller;
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('BleObdService detection', () {
    test('DET? updates the vehicle link only from the device verdict',
        () async {
      final device = _FakeDevice({'DET?': _detRunning}, firmware: _fw520());
      final running = await device.refreshDetectionStatus();
      expect(running!.running, isTrue);
      expect(device.vehicleLink, isNot(VehicleLinkState.active));

      device.responses['DET?'] = _detFailed;
      await device.refreshDetectionStatus();
      expect(device.vehicleLink, VehicleLinkState.noResponse);

      device.responses['DET?'] = _detIso;
      final ok = await device.refreshDetectionStatus();
      expect(ok!.activeProtocol, 3);
      expect(device.vehicleLink, VehicleLinkState.active);
      expect(device.detectionStatus, same(ok));
      device.link = ObdConnectionStatus.disconnected;
    });

    test('DETLOG? is read page by page', () async {
      final device = _FakeDevice({
        'DETLOG?': 'DETLOG=0-3;NEXT=2;NOW=40000\n'
            '#0,T=1000,R=1,K=A,P=0,PS=AUTO,Q=0100,RES=TIMEOUT,PR=1,RT=0,'
            'D=6000,X=0/0,RX=SEARCHING...\n'
            '#1,T=7000,R=1,K=E,P=FF,M=BOOT,RES=TIMEOUT,N=1,D=6010,V=12.1,'
            'RX=SEARCHING...',
        'DETLOG? 2': 'DETLOG=0-3;NEXT=3;NOW=40100\n'
            '#2,T=13000,R=2,K=A,P=3,PS=STD,Q=0100,RES=OK,PR=1,RT=2840,'
            'D=3120,X=0/0,RX=48 6B 10 41 00 BE 3E B8 11 C9',
      }, firmware: _fw520());
      final entries = await device.fetchDetectionLog();
      expect(device.sent, ['DETLOG?', 'DETLOG? 2']);
      expect(entries.map((e) => e.seq), [0, 1, 2]);
      expect(entries[1].isRoundEnd, isTrue);
      expect(entries[1].protocol, 0xFF);
      expect(entries[2].protocol, 3);
      expect(entries[2].responseMs, 2840);
      // الوقت الفعلي يُقدّر من NOW: السطر #0 أقدم من #2 بـ 12 ثانية
      final gap = entries[2].time!.difference(entries[0].time!);
      expect(gap.inMilliseconds, closeTo(12000, 200));
      device.link = ObdConnectionStatus.disconnected;
    });

    test('device errors are reported, not swallowed', () async {
      final device =
          _FakeDevice({'OBDRESET': 'ERR:STANDBY'}, firmware: _fw520());
      await expectLater(device.sendDetectionCommand('OBDRESET'),
          throwsA(isA<ObdProtocolException>()));
      device.link = ObdConnectionStatus.disconnected;
    });

    test('firmware 5.1.0: no detection commands are sent', () async {
      final device = _FakeDevice({}, firmware: _fw510());
      expect(await device.refreshDetectionStatus(), isNull);
      expect(await device.loadProtocolCatalog(), isNull);
      await expectLater(device.sendDetectionCommand('DETECT'),
          throwsA(isA<ObdProtocolException>()));
      await expectLater(
          device.fetchDetectionLog(), throwsA(isA<ObdProtocolException>()));
      expect(device.sent, isEmpty);
    });
  });

  group('AppController connection tools', () {
    test('Bluetooth connected is not vehicle connected', () async {
      final device = _FakeDevice({'DET?': _detRunning, 'PROTOS?': _protos},
          firmware: _fw520());
      final controller = await _controller(device);
      expect(controller.connected, isTrue);
      expect(controller.supportsDetection, isTrue);
      expect(controller.connectionPhase.isVehicleConnected, isFalse);

      await controller.refreshDetectionStatus();
      expect(controller.connectionPhase, VehicleConnectionPhase.detecting);

      device.responses['DET?'] = _detFailed;
      await controller.refreshDetectionStatus();
      expect(controller.connectionPhase, VehicleConnectionPhase.noEcuResponse);

      device.responses['DET?'] = _detIso;
      await controller.refreshDetectionStatus();
      expect(controller.connectionPhase, VehicleConnectionPhase.ecuConnected);
      device.link = ObdConnectionStatus.disconnected;
      controller.dispose();
    });

    test('manual selection accepts only protocols the device lists', () async {
      final device = _FakeDevice({
        'PROTOS?': _protos,
        'DET?': _detFailed,
        'PROTO=3': 'OK',
        'PROTO=10': 'OK',
        'PROTO=AUTO': 'OK:VOLATILE',
      }, firmware: _fw520());
      final controller = await _controller(device);
      await device.loadProtocolCatalog();

      // J1850 غير موجود في العتاد
      expect(await controller.selectVehicleProtocol(1), isNull);
      expect(controller.error, isNotNull);
      expect(device.sent.where((c) => c.startsWith('PROTO=')), isEmpty);

      expect(await controller.selectVehicleProtocol(3), contains('ISO 9141-2'));
      expect(device.sent, contains('PROTO=3'));
      expect(await controller.selectVehicleProtocol(0x10), isNotNull);
      expect(device.sent, contains('PROTO=10'));
      expect(
          await controller.selectVehicleProtocol(null), contains('تعذر حفظه'));
      expect(device.sent, contains('PROTO=AUTO'));
      device.link = ObdConnectionStatus.disconnected;
      controller.dispose();
    });

    test('retry, full detection, reset and clear map to device commands',
        () async {
      final device = _FakeDevice({
        'PROTOS?': _protos,
        'DET?': _detIso,
        'DETECT': 'OK:CONNECTED',
        'DETECT FULL': 'OK',
        'OBDRESET': 'ERR:STANDBY',
        'PROTOCLR': 'OK',
      }, firmware: _fw520());
      final controller = await _controller(device);

      expect(
          await controller.retryVehicleConnection(), contains('متصلة بالفعل'));
      expect(await controller.restartProtocolDetection(), isNotNull);
      expect(await controller.resetDiagnosticSession(), isNull);
      expect(controller.error, contains('ERR:STANDBY'));
      expect(await controller.clearProtocolCache(), isNotNull);
      expect(controller.savedVehicleProtocol, isNull);
      expect(
          device.sent,
          containsAllInOrder(
              ['DETECT', 'DETECT FULL', 'OBDRESET', 'PROTOCLR']));
      // أدوات الاتصال قراءة/تحكم بالجهاز فقط: لا مسح أعطال ولا أوامر UDS
      expect(device.sent.where((c) => c.startsWith('UDS') || c == 'DTCCLR'),
          isEmpty);
      device.link = ObdConnectionStatus.disconnected;
      controller.dispose();
    });

    test('remembers the working protocol per vehicle and hints it once',
        () async {
      final device = _FakeDevice({
        'PROTOS?': _protos,
        'DET?': _detIso,
        'PHINT=3': 'OK',
      }, firmware: _fw520());
      final controller = await _controller(device);
      await device.loadProtocolCatalog();
      await controller.refreshDetectionStatus();
      await _settle();
      final prefs = await SharedPreferences.getInstance();
      expect(
          jsonDecode(prefs.getString('vehicle_protocol_map_v1')!), {'golf': 3});
      expect(controller.savedVehicleProtocol, 3);
      expect(device.sent, isNot(contains('PHINT=3')));

      // الجهاز نسي البروتوكول (مُسح أو جهاز آخر): يقترحه التطبيق مرة واحدة
      device.responses['DET?'] = _detFailed;
      await controller.refreshDetectionStatus();
      await _settle();
      device.responses['DET?'] = _detFailed.replaceFirst('V=12.1', 'V=12.0');
      await controller.refreshDetectionStatus();
      await _settle();
      expect(device.sent.where((c) => c == 'PHINT=3'), hasLength(1));
      device.link = ObdConnectionStatus.disconnected;
      controller.dispose();
    });

    test('exported log has no VIN and a masked device id', () async {
      final device = _FakeDevice({
        'PROTOS?': _protos,
        'DET?': _detIso,
        'DETLOG?': 'DETLOG=0-1;NEXT=1;NOW=5000\n'
            '#0,T=1000,R=1,K=E,P=3,M=FULL,RES=OK,N=7,D=31280,V=12.3,'
            'RX=ISO 9141-2',
      }, firmware: _fw520());
      final controller = await _controller(device);
      await device.loadProtocolCatalog();
      final report = await controller.buildDetectionLogReport();
      expect(report, contains('firmware: telelogger 5.2.0'));
      expect(report, contains('device type: 14'));
      expect(report, contains('active protocol: 0x3 ISO9141'));
      expect(report, contains('round 1 END mode=FULL result=OK'));
      expect(report, isNot(contains(_vin)));
      expect(report, isNot(contains('VIN')));
      device.link = ObdConnectionStatus.disconnected;
      controller.dispose();
    });
  });
}
