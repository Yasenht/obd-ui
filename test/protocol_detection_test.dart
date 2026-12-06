// اختبارات نماذج كشف البروتوكول (فيرموير 5.2.0).
//
// الردود هنا منسوخة حرفياً من مخرجات اختبارات الفيرموير على المضيف
// (firmware_tests/engine_tests.cpp)، فهي تثبت توافق صيغة الفيرموير مع
// المحلل في التطبيق.
import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/models/protocol_detection.dart';
import 'package:flutter_test/flutter_test.dart';

const _protos = 'PROTOS=0:AUTO:-:0:AUTO:M,6:CAN11_500:CAN:500000:CAN:AM,'
    '7:CAN29_500:CAN:500000:CAN:AM,9:CAN11_250:CAN:250000:CAN:AM,'
    '8:CAN29_250:CAN:250000:CAN:AM,5:KWP_FAST:K:10400:FAST:AM,'
    '4:KWP_5BAUD:K:10400:5BAUD:AM,3:ISO9141:K:10400:5BAUD:AM,'
    '10:KW1281:K:0:5BAUD@01:MX;NOTSUP=J1850_PWM,J1850_VPW';

const _detConnected = 'DET=OK;MODE=BOOT;ROUND=1;STEP=0;STEPS=1;TRY=-;PASS=-;'
    'T=0;ARES=OK;ECU=1;ACTIVE=6;AUTO=1;BITS=11;SEL=AUTO;CACHED=6;HINT=-;'
    'LAST=OK;LASTMS=695;FAILS=0;NEXT=-1;PID00=BE1FB810;V=12.4;'
    'DESC=AUTO ISO 15765-4 (CAN 11/500)';

const _detRunning = 'DET=RUNNING;MODE=FULL;ROUND=2;STEP=7;STEPS=8;TRY=4;'
    'PASS=STD;T=21540;ARES=TIMEOUT;ECU=0;ACTIVE=-;AUTO=0;BITS=0;SEL=AUTO;'
    'CACHED=-;HINT=-;LAST=UNABLE;LASTMS=12030;FAILS=1;NEXT=-1;PID00=-;'
    'V=12.4;DESC=-';

const _detLog = 'DETLOG=0-2;NEXT=2;NOW=1705\n'
    '#0,T=1000,R=1,K=A,P=0,PS=AUTO,Q=0100,RES=OK,PR=1,RT=85,D=690,X=1/0,'
    'RX=41 00 BE 1F B8 10\n'
    '#1,T=1000,R=1,K=E,P=6,M=BOOT,RES=OK,N=1,D=695,V=12.4,'
    'RX=AUTO ISO 15765-4 (CAN 11/500)';

DetectionStatus _det(String raw) =>
    DetectionStatus.parse(raw, DateTime.utc(2026, 12, 2, 10))!;

void main() {
  group('PROTOS?', () {
    test('lists supported protocols with bus, baud, init and flags', () {
      final catalog = ObdProtocolCatalog.parse(_protos)!;
      expect(catalog.protocols, hasLength(9));
      expect(catalog.notSupported, ['J1850_PWM', 'J1850_VPW']);
      final can = catalog.byId(6)!;
      expect(can.code, 'CAN11_500');
      expect(can.isCan, isTrue);
      expect(can.baud, 500000);
      expect(can.autoCandidate && can.manual && !can.experimental, isTrue);
      final iso = catalog.byId(3)!;
      expect(iso.isKLine, isTrue);
      expect(iso.init, '5BAUD');
      expect(iso.baudLabel, '10.4 kbps');
      final kw = catalog.byId(0x10)!;
      expect(kw.experimental, isTrue);
      expect(kw.autoCandidate, isFalse);
      expect(kw.label, contains('تجريبي'));
      // J1850 never selectable
      expect(catalog.selectable.map((p) => p.id), isNot(contains(1)));
      expect(catalog.selectable.map((p) => p.id), isNot(contains(2)));
    });

    test('rejects unrelated replies', () {
      expect(ObdProtocolCatalog.parse('ERROR'), isNull);
      expect(ObdProtocolCatalog.parse('PROTOS='), isNull);
    });
  });

  group('DET?', () {
    test('connected status', () {
      final s = _det(_detConnected);
      expect(s.state, DetectionState.ok);
      expect(s.ecuConnected, isTrue);
      expect(s.activeProtocol, 6);
      expect(s.activeAuto, isTrue);
      expect(s.canBits, 11);
      expect(s.selectedProtocol, isNull);
      expect(s.cachedProtocol, 6);
      expect(s.hintProtocol, isNull);
      expect(s.lastResult, InitResultKind.ok);
      expect(s.nextRoundMs, isNull);
      expect(s.supportedPidsInFirstRange, 16);
      expect(s.voltage, 12.4);
      expect(s.description, 'AUTO ISO 15765-4 (CAN 11/500)');
    });

    test('running status with progress', () {
      final s = _det(_detRunning);
      expect(s.running, isTrue);
      expect(s.mode, 'FULL');
      expect(s.step, 7);
      expect(s.steps, 8);
      expect(s.tryingProtocol, 4);
      expect(s.elapsedMs, 21540);
      expect(s.lastAttemptResult, InitResultKind.timeout);
      expect(s.lastResult, InitResultKind.unableToConnect);
      expect(s.failedRounds, 1);
      expect(s.activeProtocol, isNull);
      expect(s.pid00, isNull);
      expect(s.description, isNull);
    });

    test('manual selection is reported', () {
      final s = _det(_detRunning.replaceFirst('SEL=AUTO', 'SEL=3'));
      expect(s.selectedProtocol, 3);
    });

    test('non DET replies are rejected', () {
      expect(DetectionStatus.parse('ERROR', DateTime.now()), isNull);
      expect(DetectionStatus.parse('OBD=1;STBY=0', DateTime.now()), isNull);
    });
  });

  group('DETLOG?', () {
    test('header and entries', () {
      final page = DetectionLogPage.parse(_detLog)!;
      expect(page.first, 0);
      expect(page.end, 2);
      expect(page.next, 2);
      expect(page.complete, isTrue);
      expect(page.deviceNowMs, 1705);
      expect(page.entries, hasLength(2));
      final attempt = page.entries[0];
      expect(attempt.isRoundEnd, isFalse);
      expect(attempt.protocol, 0); // P=0 = automatic search (ATSP 0)
      expect(attempt.pass, 'AUTO');
      expect(attempt.request, '0100');
      expect(attempt.result, InitResultKind.ok);
      expect(attempt.probes, 1);
      expect(attempt.responseMs, 85);
      expect(attempt.durationMs, 690);
      expect(attempt.extraAccepted, 1);
      expect(attempt.extraRejected, 0);
      expect(attempt.reply, '41 00 BE 1F B8 10');
      final end = page.entries[1];
      expect(end.isRoundEnd, isTrue);
      expect(end.protocol, 6);
      expect(end.mode, 'BOOT');
      expect(end.attempts, 1);
      expect(end.voltage, 12.4);
    });

    test('incomplete page', () {
      final page = DetectionLogPage.parse('DETLOG=10-34;NEXT=14;NOW=99000\n'
          '#10,T=50000,R=3,K=A,P=4,PS=STD,Q=0100,RES=BUS_INIT,PR=2,RT=0,'
          'D=14020,X=0/0,RX=BUS INIT: ...ERROR')!;
      expect(page.complete, isFalse);
      expect(page.entries.single.result, InitResultKind.busInit);
      expect(page.entries.single.probes, 2);
    });
  });

  group('connection phase', () {
    final ok = _det(_detConnected);
    final running = _det(_detRunning);
    DetectionStatus failed(String reason) => _det(_detRunning
        .replaceFirst('DET=RUNNING', 'DET=FAILED')
        .replaceFirst('LAST=UNABLE', 'LAST=$reason'));

    test('Bluetooth alone is never a vehicle connection', () {
      expect(deriveConnectionPhase(bluetoothConnected: false),
          VehicleConnectionPhase.bluetoothDisconnected);
      expect(deriveConnectionPhase(bluetoothConnected: true),
          VehicleConnectionPhase.bluetoothConnected);
      expect(
          deriveConnectionPhase(bluetoothConnected: true, firmwareKnown: true),
          VehicleConnectionPhase.interfaceAvailable);
      for (final phase in VehicleConnectionPhase.values) {
        expect(phase.isVehicleConnected,
            phase == VehicleConnectionPhase.ecuConnected);
      }
    });

    test('all phases', () {
      VehicleConnectionPhase p(DetectionStatus? d, {bool active = false}) =>
          deriveConnectionPhase(
            bluetoothConnected: true,
            firmwareKnown: true,
            detection: d,
            ecuActive: active,
          );
      expect(p(running), VehicleConnectionPhase.detecting);
      expect(p(ok), VehicleConnectionPhase.protocolDetected);
      expect(p(ok, active: true), VehicleConnectionPhase.ecuConnected);
      expect(p(failed('TIMEOUT')), VehicleConnectionPhase.noEcuResponse);
      expect(
          p(failed('BUS_INIT')), VehicleConnectionPhase.initializationFailed);
      expect(
          p(failed('DATA_ERROR')), VehicleConnectionPhase.initializationFailed);
      expect(p(failed('PROTO_REJECTED')),
          VehicleConnectionPhase.unsupportedProtocol);
      expect(p(_det(_detRunning.replaceFirst('DET=RUNNING', 'DET=ABORTED'))),
          VehicleConnectionPhase.interrupted);
      expect(
          deriveConnectionPhase(bluetoothConnected: false, reconnecting: true),
          VehicleConnectionPhase.interrupted);
      expect(
          deriveConnectionPhase(
              bluetoothConnected: true, firmwareKnown: true, standby: true),
          VehicleConnectionPhase.interrupted);
    });

    test('firmware without DET? falls back to STAT?/OBD replies', () {
      expect(
          deriveConnectionPhase(
              bluetoothConnected: true, firmwareKnown: true, ecuActive: true),
          VehicleConnectionPhase.ecuConnected);
      expect(
          deriveConnectionPhase(
              bluetoothConnected: true, firmwareKnown: true, ecuSilent: true),
          VehicleConnectionPhase.noEcuResponse);
    });
  });

  group('PROTO? bus type', () {
    test('5.2.0 BUS/BITS fields win', () {
      final r = sessionBusFromProtoFields(FirmwareInfo.parseFields(
          'DPN=A8;DP=AUTO, ISO 15765-4 (CAN 29/250);SEL=AUTO;CACHED=8;'
          'BUS=CAN;BITS=29'));
      expect(r.isCan, isTrue);
      expect(r.canBits, 29);
    });

    test('DP text decides the identifier length, not DPN 8', () {
      // 5.1.0 treated DPN 8 as 11-bit; in the Freematics enum 8 = 29/250
      final r = sessionBusFromProtoFields(
          FirmwareInfo.parseFields('DPN=8;DP=ISO 15765-4 (CAN 29/250)'));
      expect(r.isCan, isTrue);
      expect(r.canBits, 29);
      final r11 = sessionBusFromProtoFields(
          FirmwareInfo.parseFields('DPN=A9;DP=AUTO, ISO 15765-4 (CAN 11/250)'));
      expect(r11.canBits, 11);
    });

    test('number only: 6 is 11-bit, 8/9 unknown length', () {
      expect(sessionBusFromProtoFields({'DPN': 'A6', 'DP': '?'}).canBits, 11);
      final r8 = sessionBusFromProtoFields({'DPN': '8', 'DP': '?'});
      expect(r8.isCan, isTrue);
      expect(r8.canBits, 0);
    });

    test('K-Line protocols are not CAN', () {
      expect(sessionBusFromProtoFields({'DPN': '3', 'DP': 'ISO 9141-2'}).isCan,
          isFalse);
      expect(
          sessionBusFromProtoFields(
              {'DPN': 'A5', 'DP': 'AUTO, ISO 14230-4 (KWP FAST)'}).isCan,
          isFalse);
      expect(
          sessionBusFromProtoFields({'BUS': 'K', 'BITS': '0'}).isCan, isFalse);
    });
  });

  group('STAT? / CAP? additive fields', () {
    test('STAT? DET and PROTO', () {
      final s = DeviceRuntimeStatus.parse(
          'OBD=0;STBY=0;WORK=1;GPS=0;MEMS=1;STOR=1;V=12.40;UP=5000;OBDERR=0;'
          'OBDTO=0;VIN=0;DET=RUNNING;PROTO=FF',
          DateTime.now())!;
      expect(s.detection, 'RUNNING');
      expect(s.protocol, isNull);
      final c = DeviceRuntimeStatus.parse(
          'OBD=1;STBY=0;V=12.40;DET=OK;PROTO=3', DateTime.now())!;
      expect(c.protocol, 3);
      final old = DeviceRuntimeStatus.parse(
          'OBD=1;STBY=0;WORK=1;GPS=0;MEMS=1;STOR=1;V=12.40;UP=5000;'
          'OBDERR=0;OBDTO=0;VIN=1',
          DateTime.now())!;
      expect(old.detection, isNull);
      expect(old.protocol, isNull);
    });

    test('CAP? advertises detection support', () {
      final info = FirmwareInfo.parseVersion(
              'FW=telelogger 5.2.0;BLEP=2;BUILD=Dec  2 2026')!
          .withCapabilities('BLEP=2;OBD=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,'
              'OBDH,UDS,DET?,PROTOS?,DETLOG?,DETECT,OBDRESET,PROTO=,PROTOCLR,'
              'PHINT=;OBDMODES=01');
      expect(info.supportsDetection, isTrue);
      final old = FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!
          .withCapabilities('BLEP=2;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS');
      expect(old.supportsDetection, isFalse);
    });

    test('new commands are whitelisted and fit the 20-byte limit', () {
      for (final cmd in [
        'DET?',
        'PROTOS?',
        'DETLOG?',
        'DETLOG? 1234',
        'DETECT',
        'DETECT FULL',
        'OBDRESET',
        'PROTO=AUTO',
        'PROTO=10',
        'PROTOCLR',
        'PHINT=6',
      ]) {
        expect(BleObdService.isCommandSupported(cmd), isTrue, reason: cmd);
        expect('#zz:$cmd\r'.length, lessThanOrEqualTo(20), reason: cmd);
      }
    });
  });

  group('export report', () {
    test('contains the logged fields and no personal data', () {
      final page = DetectionLogPage.parse(_detLog)!;
      final report = buildDetectionReport(
        generatedAt: DateTime.utc(2026, 12, 2, 10),
        appVersion: '0.1.0+1',
        firmware: 'telelogger 5.2.0 (BLE protocol v2)',
        deviceType: '14',
        deviceId: 'AA:BB:CC:DD:EE:FF',
        bluetoothState: 'connected',
        mtu: 185,
        phase: VehicleConnectionPhase.ecuConnected,
        status: _det(_detConnected),
        catalog: ObdProtocolCatalog.parse(_protos),
        entries: page.entries
            .map((e) => e.withTime(DateTime.utc(2026, 12, 2, 9, 59)))
            .toList(),
      );
      expect(report, contains('generated: 2026-12-02T10:00:00.000Z'));
      expect(report, contains('firmware: telelogger 5.2.0'));
      expect(report, contains('device id: **:**:**:**:EE:FF'));
      expect(report, isNot(contains('AA:BB')));
      expect(report, contains('bluetooth: connected (MTU 185)'));
      expect(
          report,
          contains(
              'active protocol: 0x6 CAN11_500 (automatic search) CAN 11-bit'));
      expect(report, contains('not supported: J1850_PWM, J1850_VPW'));
      expect(
          report,
          contains('TRY protocol=0x0 AUTO init=AUTO baud=0 pass=AUTO '
              'request=0100 result=OK probes=1 response=85ms duration=690ms '
              'adapter-cmds ok/rejected=1/0 reply="41 00 BE 1F B8 10"'));
      expect(report, contains('battery voltage: 12.4 V'));
      expect(report, contains('PIDs 01-20: BE1FB810'));
      expect(report,
          contains('round 1 END mode=BOOT result=OK protocol=0x6 CAN11_500'));
      expect(report, isNot(contains('VIN')));
    });

    test('device id masking', () {
      expect(maskDeviceId(null), '-');
      expect(maskDeviceId('AA:BB:CC:DD:EE:FF'), '**:**:**:**:EE:FF');
      expect(maskDeviceId('0123456789AB'), '********89AB');
      expect(maskDeviceId('abc'), '****');
    });
  });
}
