/// PA-26: رد «انتظر» (7F xx 78) ليس جواباً، فلا يخفي الجواب الذي يليه.
library;

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/obd_frames.dart';
import 'package:drive_scope/services/diagnostic_scan_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Device extends BleObdService {
  _Device(this.uds);

  /// ردود طلب UDS بالترتيب، والأخير يتكرر.
  final List<String> uds;
  int udsRequests = 0;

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
    if (command.startsWith('UDS ')) {
      return uds[udsRequests++ < uds.length ? udsRequests - 1 : uds.length - 1];
    }
    return switch (command) {
      'PROTO?' => 'DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)',
      'OBDH 0100' => '7E8 06 41 00 BE 3F A8 10',
      'OBDH 03' => '7E8 02 43 00',
      'OBDH 07' => '7E8 02 47 00',
      _ => 'NO DATA',
    };
  }
}

void main() {
  group('فك الرد', () {
    test('«انتظر» مرة أو أكثر ثم الجواب', () {
      for (final wait in ['7F 19 78', '7F 19 78\n7F 19 78']) {
        final uds = UdsParser.parse('$wait\n59 02 FF 03 01 00 2F');
        expect(uds.positive, isTrue, reason: wait);
        expect(uds.dtcs.single.code, 'P0301');
      }
    });

    test('«انتظر» ثم جواب متعدد الإطارات', () {
      final uds = UdsParser.parse('7F 19 78\n00B\n'
          '0: 59 02 FF 03 01 00\n1: 2F 41 23 13 08 00 00');
      expect(uds.dtcs.map((d) => d.code), ['P0301', 'C0123']);
    });

    test('«انتظر» ثم رفض: السبب هو الرفض', () {
      final uds = UdsParser.parse('7F 19 78\n7F 19 22');
      expect(uds.positive, isFalse);
      expect(uds.negativeCode, 0x22);
    });

    test('«انتظر» وحدها ليست جواباً ولا رفضاً', () {
      final uds = UdsParser.parse('7F 19 78');
      expect(uds.positive, isFalse);
      expect(uds.waiting, isTrue);
      expect(uds.negativeMeaning, isNot('رد سلبي'));
      expect(UdsParser.parse('7F 19 11').waiting, isFalse);
    });
  });

  group('الفحص الشامل المحسّن', () {
    test('يعيد الطلب مرة واحدة إن لم يصل بعد «انتظر» جواب', () async {
      final device = _Device(['7F 19 78', '59 02 FF 03 01 00 2F']);
      final result = await DiagnosticScanService(device).run(enhanced: true);
      expect(result.dtcs.map((d) => d.code), ['P0301']);
      expect(device.udsRequests, 2);
    });

    test('وحدة تبقى على «انتظر»: لا إعادة بلا نهاية، والسبب ظاهر', () async {
      final device = _Device(['7F 19 78']);
      final result = await DiagnosticScanService(device).run(enhanced: true);
      expect(device.udsRequests, 2);
      expect(result.dtcs, isEmpty);
      expect(result.ecus.single.udsResult, contains('لم يصل الجواب'));
    });
  });
}
