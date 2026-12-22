import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/obd_frames.dart';
import 'package:drive_scope/obd_monitor_units.dart';
import 'package:drive_scope/services/diagnostic_scan_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// جهاز وهمي للاختبار فقط: ردود مكتوبة مسبقاً، وليست بيانات مركبة حقيقية.
class _Device extends BleObdService {
  _Device(this.responses);
  final Map<String, List<String>> responses;
  final sent = <String>[];

  @override
  FirmwareInfo? get firmwareInfo =>
      FirmwareInfo.parseVersion('FW=telelogger 5.3.1;BLEP=2;BUILD=x')!
          .withCapabilities(
              'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH;'
              'OBDMODES=01,02,03,05,06,07,09,0A');

  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async =>
      DeviceRuntimeStatus(receivedAt: DateTime.utc(2026), obdReady: true);

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    sent.add(command);
    final list = responses[command];
    if (list == null) return 'NO DATA';
    return list.length > 1 ? list.removeAt(0) : list.first;
  }
}

Map<String, List<String>> _base([Map<String, String> extra = const {}]) => {
      for (final entry in {
        'PROTO?': 'DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)',
        'OBDH 0100': '7E8 06 41 00 98 18 00 00',
        'OBDH 03': '7E8 04 43 01 03 01',
        'OBDH 020200': '7E8 05 42 02 00 03 01',
        'OBDH 020000': '7E8 07 42 00 00 00 18 00 00',
        'OBDH 020C00': '7E8 05 42 0C 00 0B B8',
        'OBDH 020D00': '7E8 04 42 0D 00 00',
        ...extra,
      }.entries)
        entry.key: [entry.value],
    };

/// النص بلا رموز عزل الاتجاه.
String _plain(String text) => text.replaceAll(RegExp('[\u2066\u2069]'), '');

String _format(int id, int raw) => MonitorUnit.of(id)!.format(raw);

void main() {
  group('وحدات Mode 06', () {
    // المدى المنشور في وثيقتي GM لأقصى قيمة خام (وأدناها للموقّعة).
    test('أقصى قيمة تطابق المدى المنشور', () {
      const published = <int, (int, double)>{
        0x0A: (0xFFFF, 7.99),
        0x0F: (0xFFFF, 655.35),
        0x11: (0xFFFF, 6553.5),
        0x16: (0xFFFF, 6513.5),
        0x17: (0xFFFF, 655.35),
        0x1E: (0xFFFF, 1.999),
        0x20: (0xFFFF, 255.996),
        0x2F: (0xFFFF, 655.35),
        0x30: (0xFFFF, 100),
        0x39: (0xFFFF, 327.67),
        0x3C: (0xFFFF, 6553.5),
        0x96: (-0x8000, -3276.8),
        0x9C: (-0x8000, -327.68),
        0xB0: (-0x8000, -100.01),
        0xB1: (-0x8000, -65536),
        0xFB: (-0x8000, -327680),
        0xFD: (-0x8000, -32.768),
        0xFE: (0x7FFF, 8191.75),
      };
      published.forEach((id, item) {
        expect(MonitorUnit.of(id)!.convert(item.$1), closeTo(item.$2, 0.01),
            reason: 'UASID ${id.toRadixString(16)}');
      });
    });

    test('النص: خانات بقدر دقة الوحدة', () {
      expect(_format(0x0A, 3689), '0.4501 V');
      expect(_format(0x10, 65), '65 ms');
      expect(_format(0x16, 0), '-40 °C');
      expect(_format(0xFE, 1), '0.25 Pa');
      expect(_format(0x24, 100), '100');
      expect(_format(0x1B, 10), '100 kPa');
    });

    test('الحدود: ما لم تضعه السيارة لا يُعرض', () {
      String limits(int id, int min, int max) => _plain(
          MonitorTestText(unitId: id, value: 5, min: min, max: max).limitsText);
      expect(limits(0x10, 0, 100), '100 ms أو أقل');
      expect(limits(0x10, 10, 0xFFFF), '10 ms أو أكثر');
      expect(limits(0x10, 10, 100), 'من 10 ms إلى 100 ms');
      expect(limits(0x24, 0, 0xFFFF), 'بلا حدود');
      expect(limits(0xFE, -0x8000, 8), '2 Pa أو أقل');
    });

    test('أصفار كلها = لم يكتمل؛ وحدة مجهولة تبقى خاماً', () {
      const empty = MonitorTestText(unitId: 0x10, value: 0, min: 0, max: 0);
      expect(empty.notCompleted, isTrue);
      const zero = MonitorTestText(unitId: 0x10, value: 0, min: 0, max: 9);
      expect(zero.notCompleted, isFalse);
      const unknown = MonitorTestText(unitId: 0x7A, value: 12, min: 0, max: 20);
      expect(unknown.hasUnit, isFalse);
      expect(_plain(unknown.valueText), '12');
    });

    test('الأسماء: البنك والحساس، والاختبار القياسي فقط', () {
      expect(MonitorTestResult.monitorName(0x01),
          'حساس الأكسجين — البنك 1، الحساس 1 (MID 01)');
      expect(MonitorTestResult.monitorName(0x06),
          'حساس الأكسجين — البنك 2، الحساس 2 (MID 06)');
      expect(MonitorTestResult.monitorName(0x35), contains('VVT'));
      expect(MonitorTestResult.monitorName(0x85), contains('التوربيني'));
      expect(MonitorTestResult.monitorName(0xA2), contains('الأسطوانة 1'));
      expect(monitorTestName(0x01, 0x05), 'زمن التحول من غني إلى فقير');
      expect(monitorTestName(0xA2, 0x0C), contains('الرحلة الحالية'));
      expect(monitorTestName(0x21, 0x80), isNull);
      expect(monitorTestName(0x21, 0x05), isNull);
    });
  });

  group('نسخة برنامج وحدة التحكم', () {
    // CAL-ID «ABC123» + CVN ‏1791BC82.
    const calId = '7E8 10 13 49 04 01 41 42 43\n'
        '7E8 21 31 32 33 00 00 00 00\n7E8 22 00 00 00 00 00 00 00';
    const cvn = '7E8 07 49 06 01 17 91 BC 82';

    test('CAL-ID وCVN يُنسبان إلى وحدتهما', () async {
      final device =
          _Device(_base(const {'OBDH 0904': calId, 'OBDH 0906': cvn}));
      final result = await DiagnosticScanService(device).run();
      expect(result.ecus.single.calibrationIds, ['ABC123']);
      expect(result.ecus.single.cvns, ['1791BC82']);
      final step = result.steps.singleWhere((s) => s.id == 'calibration');
      expect(step.status, ScanStepStatus.ok);
      expect(step.detail, '7E8: ABC123 (CVN 1791BC82)');
      // عقد الخادم لوحدات التحكم لا يتغير.
      expect(result.ecus.single.toJson().keys,
          isNot(anyOf(contains('calibrationIds'), contains('cvns'))));
    });

    test('وحدة تطلب الانتظار (7F 09 78) تُسأل مرة ثانية', () async {
      final responses = _base(const {'OBDH 0904': calId});
      responses['OBDH 0906'] = ['7E8 03 7F 09 78', cvn];
      final device = _Device(responses);
      final result = await DiagnosticScanService(device).run();
      expect(result.ecus.single.cvns, ['1791BC82']);
      expect(device.sent.where((c) => c == 'OBDH 0906'), hasLength(2));
    });

    test('غير مدعوم: لا يُسأل عن CVN ولا يصير الفحص جزئياً', () async {
      final device = _Device(_base());
      final result = await DiagnosticScanService(device).run();
      expect(result.steps.singleWhere((s) => s.id == 'calibration').status,
          ScanStepStatus.unsupported);
      expect(device.sent, isNot(contains('OBDH 0906')));
      expect(result.completeness, ScanCompleteness.complete);
    });

    test('رقم مبتور لا يُعرض', () {
      const message = EcuPayload(
          ecuId: '7E8', data: [0x49, 0x06, 2, 1, 2, 3, 4, 5], canFormat: true);
      expect(EcuCalibration.decodeCvns(message), ['01020304']);
    });
  });

  group('إطارات التجميد بعد الإطار 0', () {
    Future<(ComprehensiveScanResult, _Device)> scan(
        Map<String, String> extra) async {
      final device = _Device(_base(extra));
      return (await DiagnosticScanService(device).run(), device);
    }

    test('إطار ثانٍ بكوده وقيمه، ثم يتوقف', () async {
      final (result, device) = await scan(const {
        'OBDH 020201': '7E8 05 42 02 01 01 71',
        'OBDH 020C01': '7E8 05 42 0C 01 17 70',
        'OBDH 020D01': '7E8 04 42 0D 01 50',
      });
      expect(result.freezeFrames.map((f) => '${f.frame}:${f.triggerDtc}'),
          ['0:P0301', '1:P0171']);
      expect(result.freezeFrames.last.values.map((v) => v.value), [1500, 80]);
      expect(device.sent, contains('OBDH 020202'));
      expect(device.sent, isNot(contains('OBDH 020203')));
    });

    test('لا إطار ثانٍ: طلب واحد إضافي فقط', () async {
      final (result, device) = await scan(const {});
      expect(result.freezeFrames, hasLength(1));
      expect(device.sent.where((c) => c.startsWith('OBDH 0202')),
          ['OBDH 020200', 'OBDH 020201']);
    });

    test('وحدة تعيد الإطار 0 مهما كان الرقم لا تُكرَّر', () async {
      final (wrongEcho, _) =
          await scan(const {'OBDH 020201': '7E8 05 42 02 00 03 01'});
      expect(wrongEcho.freezeFrames, hasLength(1));
      final (sameData, _) = await scan(const {
        'OBDH 020201': '7E8 05 42 02 01 03 01',
        'OBDH 020C01': '7E8 05 42 0C 01 0B B8',
        'OBDH 020D01': '7E8 04 42 0D 01 00',
      });
      expect(sameData.freezeFrames, hasLength(1));
    });
  });
}
