/// PA-01: لا يُقال «لا أعطال» إلا بعد جواب إيجابي كامل من كل وحدة ردّت.
library;

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/diagnostic_scan_service.dart';
import 'package:drive_scope/services/drive_verdict.dart';
import 'package:drive_scope/services/local_alert_rules.dart';
import 'package:drive_scope/obd_frames.dart';
import 'package:flutter_test/flutter_test.dart';

class Dev extends BleObdService {
  Dev(this.responses);
  final Map<String, String> responses;

  /// ردود تُستهلك بالترتيب قبل [responses]: لاختبار إعادة المحاولة.
  final Map<String, List<String>> first = {};
  final sent = <String>[];
  @override
  FirmwareInfo? get firmwareInfo =>
      FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!.withCapabilities(
          'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;'
          'OBDMODES=01,02,03,05,06,07,09,0A;UDS=1901,1902,22');
  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async =>
      DeviceRuntimeStatus(receivedAt: DateTime.now(), obdReady: true);
  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    sent.add(command);
    final queue = first[command];
    if (queue != null && queue.isNotEmpty) return queue.removeAt(0);
    return responses[command] ?? 'NO DATA';
  }
}

Map<String, String> base(String stored,
        {String pending = '7E8 02 47 00', String perm = '7E8 02 4A 00'}) =>
    {
      'PROTO?': 'DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)',
      'OBDH 0100': '7E8 06 41 00 BE 3F A8 10\n7E9 06 41 00 80 00 00 00',
      'OBDH 0101': '7E8 06 41 01 00 07 65 00',
      'OBDH 03': stored,
      'OBDH 07': pending,
      'OBDH 0A': perm,
      'VIN': '1G1JC5444R7252367',
      'BATT': '12.6',
    };

Future<(ComprehensiveScanResult, DriveVerdict)> scan(
    Map<String, String> r) async {
  final result = await DiagnosticScanService(Dev(r)).run();
  final verdict = DriveVerdict.evaluate(
      result: result,
      currentDtcs: result.dtcs,
      thresholds: const AlertThresholds(),
      now: DateTime.now());
  printOnFailure('completeness=${result.completeness} '
      'faultsRead=${result.faultsRead} unread=${result.unreadStates}\n'
      'engine=${result.systems.first.state} "${result.systems.first.reason}"\n'
      'steps=${result.steps.where((s) => s.id.startsWith("dtc")).map((s) => "${s.id}:${s.status.name}:${s.detail}")}\n'
      'dtcs=${result.dtcs.map((d) => d.code)} answer=${verdict.answer.name} ${verdict.unknownReason?.name}');
  return (result, verdict);
}

void main() {
  test('رفض الوحدة طلب الأكواد (7F 03 22) ليس «لا أعطال»', () async {
    final (r, v) = await scan(base('7E8 03 7F 03 22'));
    expect(r.faultsRead, isFalse);
    expect(v.answer, isNot(DriveAnswer.nothingFound));
  });

  test('القراءة السريعة: انشغال الوحدة (7F 03 21) ليس قراءة خالية', () async {
    final read = await DiagnosticScanService(Dev(base('7E8 03 7F 03 21')))
        .readDtcsQuick();
    printOnFailure('ok=${read.ok} unread=${read.unread} dtcs=${read.dtcs}');
    expect(read.ok, isFalse);
  });

  test('رد المحرك فقد إطاراً وناقل الحركة سليم: ليس «لا أعطال»', () async {
    // 7E8 وعد بعشرة بايتات (4 أكواد) ولم يصل إطاره الأخير.
    final (r, v) =
        await scan(base('7E8 10 0A 43 04 03 01 02 17\n7E9 02 43 00'));
    expect(v.answer, isNot(DriveAnswer.nothingFound));
    expect(r.completeness, isNot(ScanCompleteness.complete));
  });

  test('مهلة المعلّقة: الأنظمة لا تدّعي خلوّها من الأكواد المعلّقة', () async {
    final (r, _) = await scan(base('7E8 02 43 00', pending: 'ERR:TIMEOUT'));
    expect(r.systems.first.state, isNot(SystemScanState.noFaults));
  });

  test('رد سليم يبقى «لم يجد الفحص ما يمنع القيادة»', () async {
    final (r, v) = await scan(base('7E8 02 43 00\n7E9 02 43 00'));
    expect(r.faultsRead, isTrue);
    expect(r.unreadStates, isEmpty);
    expect(r.systems.first.state, SystemScanState.noFaults);
    expect(v.answer, DriveAnswer.nothingFound);
  });

  test('وحدة لا تدعم الوضع بجانب وحدة أجابت: القراءة كاملة', () async {
    final (r, v) = await scan(
        base('7E8 02 43 00\n7E9 03 7F 03 11', perm: '7E8 03 7F 0A 11'));
    expect(r.unreadStates, isEmpty);
    expect(v.answer, DriveAnswer.nothingFound);
  });

  test('كود حرج من وحدة وانشغال أخرى: يظهر الكود والقراءة ناقصة', () async {
    final responses = base('7E8 04 43 01 02 17\n7E9 03 7F 03 21');
    final (r, v) = await scan(responses);
    expect(r.storedCodes, ['P0217']);
    expect(r.faultsRead, isFalse);
    expect(r.faultsPartlyRead, isTrue);
    expect(r.unreadStates, {DtcState.stored});
    expect(v.answer, DriveAnswer.stop);
    expect(
        r.systems.firstWhere((s) => s.system == VehicleSystemId.cooling).state,
        SystemScanState.faultDetected);

    final quick = await DiagnosticScanService(Dev(responses)).readDtcsQuick();
    expect(quick.ok, isTrue);
    expect(quick.dtcs.map((d) => d.code), ['P0217']);
    expect(quick.unread, {DtcState.stored});
  });

  test('انشغال عابر: محاولة ثانية واحدة تكفي', () async {
    final device = Dev(base('7E8 04 43 01 03 01\n7E9 02 43 00'))
      ..first['OBDH 03'] = ['7E8 03 7F 03 21'];
    final read = await DiagnosticScanService(device).readDtcsQuick();
    expect(read.ok, isTrue);
    expect(read.unread, isEmpty);
    expect(read.dtcs.map((d) => d.code), ['P0301']);
    expect(device.sent.where((c) => c == 'OBDH 03'), hasLength(2));
  });

  group('الحكم على الرد', () {
    DtcReadOutcome outcome(String raw, {bool headers = true, int mode = 3}) {
      final reply = ObdFrameParser.parseReply(raw, headers: headers);
      return DtcCodec.outcome(reply.messages,
          mode: mode, complete: reply.complete);
    }

    test('«انتظر» ثم الجواب من الوحدة نفسها قراءة كاملة', () {
      expect(
          outcome('7E8 03 7F 03 78\n7E8 04 43 01 03 01'), DtcReadOutcome.read);
      expect(outcome('7E8 03 7F 03 78'), DtcReadOutcome.busy);
      expect(outcome('7E8 03 7F 03 78\n7E9 02 43 00'), DtcReadOutcome.busy);
    });

    test('رسالة متعددة الإطارات كاملة، ثم مبتورة بذاكرة الجهاز', () {
      const whole = '7E8 10 0A 43 04 03 01 02 17\n7E8 21 04 20 01 71';
      expect(outcome(whole), DtcReadOutcome.read);
      expect(outcome('7E9 02 43 00\n7E8 10 0A 43 04 03 01 02 17\n7E8 21 04'),
          DtcReadOutcome.incomplete);
      expect(outcome('7E9 02 43 00\n7E'), DtcReadOutcome.incomplete);
      expect(outcome('7E9 02 43 00\n7E8'), DtcReadOutcome.incomplete);
      expect(outcome('7E9 02 43 00\n7E8 04 43 01'), DtcReadOutcome.incomplete);
    });

    test('خطأ الناقل وسط الرد يجعله ناقصاً، ورسالة البحث لا', () {
      expect(outcome('7E9 02 43 00\n<DATA ERROR'), DtcReadOutcome.incomplete);
      expect(outcome('7E9 02 43 00\nBUFFER FULL'), DtcReadOutcome.incomplete);
      expect(outcome('SEARCHING...\n7E8 02 43 00'), DtcReadOutcome.read);
    });

    test('CAN 29-bit وK-Line', () {
      expect(outcome('18 DA F1 10 02 43 00'), DtcReadOutcome.read);
      expect(outcome('18 DA F1 10 03 7F 03 22'), DtcReadOutcome.refused);
      expect(outcome('48 6B 10 43 03 01 00 00 00 00 05'), DtcReadOutcome.read);
      // آخر بايت تدقيق، فيبقى نصف كود: السطر مبتور.
      expect(outcome('48 6B 10 43 03 01 00 05'), DtcReadOutcome.incomplete);
    });

    test('بلا رؤوس', () {
      expect(outcome('43 00', headers: false), DtcReadOutcome.read);
      expect(
          outcome('43 03 01 00 00 00 00', headers: false), DtcReadOutcome.read);
      expect(outcome('7F 03 22', headers: false), DtcReadOutcome.refused);
      expect(
          outcome('00A\n0: 43 04 03 01 02 17\n1: 04 20 01 71 00 00 00',
              headers: false),
          DtcReadOutcome.read);
      expect(outcome('00A\n0: 43 04 03 01 02 17', headers: false),
          DtcReadOutcome.incomplete);
    });

    test('رد لا يخص الطلب ليس جواباً', () {
      expect(outcome('7E8 03 41 0D 00'), DtcReadOutcome.noAnswer);
      expect(outcome('7E8 03 7F 0A 11', mode: 10), DtcReadOutcome.unsupported);
    });
  });
}
