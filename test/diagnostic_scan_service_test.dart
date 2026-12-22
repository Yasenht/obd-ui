import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/obd_frames.dart';
import 'package:drive_scope/services/diagnostic_scan_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// جهاز وهمي للاختبار فقط: يرد بردود مكتوبة مسبقاً بصيغة فيرموير v2
/// (أسطر داخلية مفصولة بـ \n). ليست بيانات مركبة حقيقية.
class _ScriptedDevice extends BleObdService {
  _ScriptedDevice(this.responses, {this.firmware, this.obdReady = true});

  final Map<String, String> responses;
  final FirmwareInfo? firmware;
  final bool obdReady;
  final sent = <String>[];

  @override
  FirmwareInfo? get firmwareInfo => firmware;

  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async =>
      DeviceRuntimeStatus(receivedAt: DateTime.utc(2026), obdReady: obdReady);

  /// يُستدعى مع كل أمر قبل الرد (لمحاكاة ضغط «إلغاء الفحص» أثناء خطوة بعينها).
  void Function(String command)? onSend;

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    sent.add(command);
    onSend?.call(command);
    return responses[command] ?? 'NO DATA';
  }
}

FirmwareInfo _v2() =>
    FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2;BUILD=Dec 1 2026')!
        .withCapabilities(
            'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;'
            'OBDMODES=01,02,03,05,06,07,09,0A;UDS=1901,1902,22');

const _v2Responses = <String, String>{
  'PROTO?': 'DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)',
  'OBDH 0100': '7E8 06 41 00 BE 3F A8 13\n7E9 06 41 00 98 18 80 01',
  'OBDH 0120': '7E8 06 41 20 80 01 A0 01\n7E9 06 41 20 00 00 00 00',
  'OBDH 0140': '7E8 06 41 40 40 00 00 00',
  'OBDH 0101': '7E8 06 41 01 81 07 65 04\n7E9 06 41 01 00 00 00 00',
  'OBDH 03': '7E8 04 43 01 03 01\n7E9 02 43 00',
  'OBDH 07': '7E8 04 47 01 01 71\n7E9 02 47 00',
  'OBDH 020200': '7E8 05 42 02 00 03 01',
  'OBDH 020000': '7E8 07 42 00 00 98 18 00 00',
  'OBDH 020C00': '7E8 05 42 0C 00 0B B8',
  'OBDH 020D00': '7E8 04 42 0D 00 00',
  'OBDH 020500': '7E8 04 42 05 00 7B',
  'OBDH 020400': '7E8 04 42 04 00 66',
  'VIN': '1G1JC5444R7252367',
  'OBDH 090A': '7E8 10 17 49 0A 01 45 43 4D\n7E8 21 00 2D 45 6E 67 69 6E\n'
      '7E8 22 65 43 6F 6E 74 72 6F\n7E8 23 6C 00 00 00 00 00 00',
  'OBD 0131': '41 31 00 2A',
  'OBD 0130': '41 30 05',
  'OBD 0121': '41 21 00 00',
  'OBD 0600': '46 00 C0 00 00 01',
  'OBD 0620': '46 20 80 00 00 00',
  'OBDH 0601': '7E8 10 0A 46 01 01 0A 0B 54\n7E8 21 00 00 FF FF 00 00 00',
  'OBDH 0621': '7E8 10 0A 46 21 80 01 00 32\n7E8 21 00 64 01 F4 00 00 00',
  'OBD 010C0D050411': '41 0C 0B B8 0D 00 05 7B 04 66 11 20',
  'BATT': '12.61',
};

void main() {
  group('DiagnosticScanService — فيرموير v2', () {
    late ComprehensiveScanResult result;
    late _ScriptedDevice device;

    setUpAll(() async {
      device = _ScriptedDevice(_v2Responses, firmware: _v2());
      final progress = <ScanProgress>[];
      result = await DiagnosticScanService(device,
              clock: () => DateTime.utc(2026, 12, 1, 10))
          .run(onProgress: progress.add);
      expect(progress, isNotEmpty);
      expect(progress.last.step, progress.last.total);
    });

    test('يكتشف وحدات التحكم ويقرأ أسماءها من 090A متعدد الإطارات', () {
      expect(result.ecus.map((ecu) => ecu.id), ['7E8', '7E9']);
      expect(result.ecus.first.name, 'ECM -EngineControl');
      expect(result.ecus.first.requestId, '7E0');
      expect(result.supportedPids, containsAll(<int>[0x0C, 0x31, 0x42]));
    });

    test('يفصل الأكواد المخزّنة والمعلّقة وينسبها إلى ECU', () {
      final stored = result.dtcs.where((d) => d.state == DtcState.stored);
      final pending = result.dtcs.where((d) => d.state == DtcState.pending);
      expect(stored.map((d) => '${d.code}@${d.ecuId}'), ['P0301@7E8']);
      expect(pending.map((d) => '${d.code}@${d.ecuId}'), ['P0171@7E8']);
      expect(result.permanentCodes, isEmpty);
      final permanentStep =
          result.steps.firstWhere((step) => step.id == 'dtc_permanent');
      expect(permanentStep.status, ScanStepStatus.unsupported);
    });

    test('إطار التجميد حقيقي (Mode 02) ومرتبط بالكود الذي سجّله', () {
      expect(result.freezeFrames, hasLength(1));
      final frame = result.freezeFrames.single;
      expect(frame.triggerDtc, 'P0301');
      expect(frame.ecuId, '7E8');
      final byPid = {for (final v in frame.values) v.pid: v.value};
      expect(byPid[0x0C], 750);
      expect(byPid[0x05], 83);
      expect(byPid[0x04], closeTo(40, 0.01));
      expect(byPid[0x0D], 0);
    });

    test('MIL والجاهزية حسب SAE J1979', () {
      expect(result.milOn, isTrue);
      expect(result.milDtcCount, 1);
      expect(result.readinessReported, isTrue);
      expect(result.readinessIncomplete, ['نظام التبخير (EVAP)']);
    });

    test('Mode 06: يحدد الاختبارات خارج الحدود', () {
      expect(result.monitorTests, hasLength(2));
      final failed = result.monitorTests.where((t) => t['passed'] == false);
      expect(failed.single['mid'], 0x21);
    });

    test('لا يعرض العدّاد عند عدم دعم PID A6، ويقرأ المسافة منذ المسح', () {
      expect(result.odometer, isNull);
      expect(result.distanceSinceClearKm, 42);
      expect(device.sent, isNot(contains('OBD 01A6')));
    });

    test('يجمّع PIDs في طلب واحد على CAN', () {
      expect(result.liveSnapshot[HealthSensorKeys.rpm], 750);
      expect(result.liveSnapshot[HealthSensorKeys.coolant], 83);
      expect(device.sent, contains('OBD 010C0D050411'));
    });

    test('تصنيف الأنظمة لا يعلن الأنظمة غير المفحوصة سليمة', () {
      SystemScanState stateOf(VehicleSystemId id) =>
          result.systems.firstWhere((s) => s.system == id).state;
      expect(stateOf(VehicleSystemId.ignition), SystemScanState.faultDetected);
      expect(stateOf(VehicleSystemId.fuel), SystemScanState.inspectionRequired);
      expect(stateOf(VehicleSystemId.emissions),
          SystemScanState.inspectionRequired);
      expect(stateOf(VehicleSystemId.engine), SystemScanState.noFaults);
      expect(stateOf(VehicleSystemId.transmission), SystemScanState.noFaults);
      for (final id in [
        VehicleSystemId.abs,
        VehicleSystemId.srs,
        VehicleSystemId.tpms,
        VehicleSystemId.steering,
      ]) {
        expect(stateOf(id), SystemScanState.unsupported, reason: id.name);
      }
    });

    test('لا يرسل أي أمر كتابة أو مسح', () {
      expect(
          device.sent.where((cmd) =>
              cmd.contains('04') &&
                  cmd.startsWith('OBD') &&
                  cmd.endsWith(' 04') ||
              cmd == 'DTCCLR' ||
              cmd.startsWith('OBD 08') ||
              cmd.startsWith('OBDH 08')),
          isEmpty);
      expect(device.sent, isNot(contains('DTCCLR')));
    });

    test('الفحص مكتمل', () {
      expect(result.completeness, ScanCompleteness.complete);
      expect(result.adapterVoltage, 12.61);
      expect(result.vin, '1G1JC5444R7252367');
    });
  });

  test('المركبة لا تستجيب (OBD=0): فشل اتصال بلا أنظمة "سليمة"', () async {
    final device = _ScriptedDevice(const {}, firmware: _v2(), obdReady: false);
    final result = await DiagnosticScanService(device).run();
    expect(result.completeness, ScanCompleteness.failed);
    expect(result.systems.where((s) => s.state == SystemScanState.noFaults),
        isEmpty);
    expect(device.sent, isEmpty);
  });

  // كان الإلغاء قبل خطوة Mode 06 يرمي «Null check operator» عند midReply!،
  // فتظهر رسالة «تعذر إكمال الفحص الشامل» بدل نتيجة الإلغاء.
  for (final at in ['OBDH 0100', 'OBDH 03', 'VIN', 'OBD 0131']) {
    test('الإلغاء أثناء "$at" ينتهي بنتيجة ملغاة جزئية بلا استثناء', () async {
      final device = _ScriptedDevice(_v2Responses, firmware: _v2());
      final service = DiagnosticScanService(device,
          clock: () => DateTime.utc(2026, 12, 1, 10));
      device.onSend = (command) {
        if (command == at) service.cancel();
      };
      final result = await service.run();
      expect(result.cancelled, isTrue);
      expect(result.completeness, ScanCompleteness.partial);
      expect(device.sent, isNot(contains('OBD 0600')));
      final mode06 = result.steps.singleWhere((s) => s.id == 'mode06');
      expect(mode06.status, ScanStepStatus.skipped);
      expect(mode06.detail, 'أُلغي الفحص قبل هذه الخطوة.');
    });
  }

  test('فيرموير v1: مسار محدود يوسم الميزات غير المتاحة', () async {
    final device = _ScriptedDevice(const {
      'VIN': 'N/A',
      '0101': '129',
      '03': '43 01 01 71',
      '010C': '750',
      'BATT': '12.40',
    }, firmware: const FirmwareInfo.legacy());
    final result = await DiagnosticScanService(device).run();
    expect(result.legacyFirmware, isTrue);
    expect(result.storedCodes, ['P0171']);
    expect(result.steps.firstWhere((s) => s.id == 'dtc_pending').status,
        ScanStepStatus.unsupported);
    expect(result.steps.firstWhere((s) => s.id == 'freeze_frame').status,
        ScanStepStatus.unsupported);
    final engine =
        result.systems.firstWhere((s) => s.system == VehicleSystemId.engine);
    expect(engine.state, SystemScanState.inspectionRequired);
    expect(result.completeness, ScanCompleteness.partial);
  });

  group('ObdFrameParser / DtcCodec / UdsParser', () {
    test('CAN 29-bit', () {
      final messages =
          ObdFrameParser.parse('18 DA F1 10 04 43 01 03 01', headers: true);
      expect(messages.single.ecuId, '18DAF110');
      expect(DtcCodec.decodeServicePayload(messages.single), ['P0301']);
    });

    test('K-Line: يزيل الرأس وبايت التدقيق ولا يوجد بايت عدد', () {
      final messages = ObdFrameParser.parse('48 6B 10 43 01 33 00 00 00 00 75',
          headers: true);
      expect(messages.single.ecuId, '10');
      expect(messages.single.canFormat, isFalse);
      expect(DtcCodec.decodeServicePayload(messages.single), ['P0133']);
    });

    test('بلا رؤوس: يستنتج بايت العدد في صيغة CAN', () {
      final messages =
          ObdFrameParser.parse('43 02 01 08 01 09', headers: false);
      expect(
          DtcCodec.decodeServicePayload(messages.single), ['P0108', 'P0109']);
    });

    // DS-04: رد ELM حقيقي لـ 3-5 أكواد على CAN بلا رؤوس: سطر الطول، ثم
    // الإطار 0 بستة بايتات بيانات، ثم الإطار 1 بسبعة مع البطانة — عدد
    // البايتات بعد بايت الخدمة زوجي، فكانت تظهر أكواد وهمية.
    test('بلا رؤوس، إطاران مرقّمان (وضع 07، 3 أكواد): لا أكواد وهمية', () {
      final messages = ObdFrameParser.parse(
          '008\r0: 47 03 01 33 02 00\r1: 03 00 00 00 00 00 00\r\r>',
          headers: false);
      final message = messages.firstWhere((m) => m.service == 0x47);
      expect(message.canFormat, isTrue);
      expect(DtcCodec.decodeServicePayload(message),
          ['P0133', 'P0200', 'P0300']);
    });

    test('بلا رؤوس، إطاران مرقّمان (وضع 0A، 5 أكواد) ببطانة غير صفرية', () {
      final messages = ObdFrameParser.parse(
          '00C\r0: 4A 05 01 01 01 02\r1: 01 03 01 04 01 05 AA\r',
          headers: false);
      final message = messages.firstWhere((m) => m.service == 0x4A);
      expect(DtcCodec.decodeServicePayload(message),
          ['P0101', 'P0102', 'P0103', 'P0104', 'P0105']);
    });

    test('بلا رؤوس، سطر واحد بلا ترقيم: يبقى الاستنتاج كما كان', () {
      final message =
          ObdFrameParser.parse('43 01 33 00 00 00 00', headers: false).single;
      expect(message.canFormat, isNull);
      expect(DtcCodec.decodeServicePayload(message), ['P0133']);
    });

    test('UDS 59 02: أكواد بحالتها', () {
      final uds = UdsParser.parse('59 02 FF 03 01 00 2F 41 23 13 08');
      expect(uds.positive, isTrue);
      expect(uds.dtcs.map((d) => d.code), ['P0301', 'C0123']);
      expect(uds.dtcs.first.testFailed, isTrue);
      expect(uds.dtcs.first.confirmed, isTrue);
      expect(uds.dtcs.last.confirmed, isTrue);
      expect(uds.dtcs.last.testFailed, isFalse);
    });

    test('UDS رد سلبي', () {
      final uds = UdsParser.parse('7F 19 11');
      expect(uds.positive, isFalse);
      expect(uds.negativeCode, 0x11);
    });

    test('decodeMultiPid يتوقف عند PID غير معروف', () {
      final values = DiagnosticScanService.decodeMultiPid('41 0C 0B B8 0D 32');
      expect(values[0x0C], 750);
      expect(values[0x0D], 0x32);
    });

    test('systemForCode', () {
      expect(DiagnosticScanService.systemForCode('P0301'),
          VehicleSystemId.ignition);
      expect(DiagnosticScanService.systemForCode('P0128'),
          VehicleSystemId.cooling);
      expect(DiagnosticScanService.systemForCode('P0700'),
          VehicleSystemId.transmission);
      expect(DiagnosticScanService.systemForCode('B0012'), VehicleSystemId.srs);
      expect(DiagnosticScanService.systemForCode('U0100'),
          VehicleSystemId.network);
      expect(DiagnosticScanService.systemForCode('C0035'), VehicleSystemId.abs);
    });
  });
}
