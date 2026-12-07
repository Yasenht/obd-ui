import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/obd_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FirmwareInfo (VER?/CAP?)', () {
    test('يفك VER? ويعرّف البروتوكول v2', () {
      final info = FirmwareInfo.parseVersion(
          'FW=telelogger 5.1.0;BLEP=2;BUILD=Dec  1 2026')!;
      expect(info.name, 'telelogger');
      expect(info.version, '5.1.0');
      expect(info.protocolVersion, 2);
      expect(info.isLegacy, isFalse);
    });

    test('رد ERROR من فيرموير v1 لا يُفك كنسخة', () {
      expect(FirmwareInfo.parseVersion('ERROR'), isNull);
      expect(const FirmwareInfo.legacy().isLegacy, isTrue);
      expect(const FirmwareInfo.legacy().supportsTags, isFalse);
    });

    test('CAP? يفعّل الوسوم والأوضاع المسموحة', () {
      final info = FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!
          .withCapabilities('BLEP=2;OBD=1;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,'
              'OBD,OBDH,UDS;OBDMODES=01,02,03,05,06,07,09,0A;UDS=1901,1902,22');
      expect(info.supportsTags, isTrue);
      expect(info.supportsObdPassthrough, isTrue);
      expect(info.supportsHeaders, isTrue);
      expect(info.supportsUds, isTrue);
      expect(info.supportsObdMode('0a'), isTrue);
      expect(info.supportsObdMode('04'), isFalse);
      expect(info.supportsObdMode('08'), isFalse);
    });
  });

  test('STAT? يميّز اتصال المركبة عن اتصال البلوتوث', () {
    final status = DeviceRuntimeStatus.parse(
        'OBD=0;STBY=0;WORK=1;GPS=1;MEMS=1;STOR=1;V=12.43;UP=5000;OBDERR=2;OBDTO=7;VIN=1',
        DateTime.utc(2026))!;
    expect(status.obdReady, isFalse);
    expect(status.standby, isFalse);
    expect(status.voltage, 12.43);
    expect(status.obdTimeouts, 7);
    expect(DeviceRuntimeStatus.parse('ERROR', DateTime.utc(2026)), isNull);
  });

  group('ObdResponseClassifier', () {
    test('أخطاء v2 المهيكلة', () {
      expect(ObdResponseClassifier.classify('ERR:NO_OBD'),
          ObdErrorKind.obdConnection);
      expect(ObdResponseClassifier.classify('ERR:DENIED'),
          ObdErrorKind.safetyBlocked);
      expect(ObdResponseClassifier.classify('ERR:MOVING'),
          ObdErrorKind.safetyBlocked);
      expect(ObdResponseClassifier.classify('ERR:BUSY'), ObdErrorKind.busy);
      expect(ObdResponseClassifier.classify('ERR:TIMEOUT'),
          ObdErrorKind.ecuCommunication);
    });

    test('ردود v1 وELM', () {
      expect(ObdResponseClassifier.classify('ERROR'),
          ObdErrorKind.unsupportedCommand);
      expect(
          ObdResponseClassifier.classify('N/A'), ObdErrorKind.unsupportedPid);
      expect(ObdResponseClassifier.classify('NO DATA'),
          ObdErrorKind.unsupportedPid);
      expect(ObdResponseClassifier.classify('UNABLE TO CONNECT'),
          ObdErrorKind.ecuCommunication);
      expect(ObdResponseClassifier.classify('41 0C 1A F8'), isNull);
      expect(
          ObdResponseClassifier.classify('FW=telelogger 5.1.0;BLEP=2'), isNull);
    });

    test('ObdParser.isError يتعرف على ERR: ولا يعتبر CAP? خطأ عبر المصنّف', () {
      expect(ObdParser.isError('ERR:NO_OBD'), isTrue);
      expect(ObdResponseClassifier.classify('CMDS=VER?,CAP?'), isNull);
    });
  });

  test('قائمة الأوامر المدعومة تشمل أوامر v2 مع أو بلا وسم', () {
    expect(BleObdService.isCommandSupported('VER?'), isTrue);
    expect(BleObdService.isCommandSupported('CAP?'), isTrue);
    expect(BleObdService.isCommandSupported('STAT?'), isTrue);
    expect(BleObdService.isCommandSupported('OBDH 0100'), isTrue);
    expect(BleObdService.isCommandSupported('UDS 7E0 1902FF'), isTrue);
    expect(BleObdService.isCommandSupported('#a1:OBD 0902'), isTrue);
    // ما زالت أوامر ELM الخام غير مدعومة مباشرة (تمر عبر OBD فقط).
    expect(BleObdService.isCommandSupported('0902'), isFalse);
    expect(BleObdService.isCommandSupported('ATH1'), isFalse);
  });

  test('رسائل الأخطاء للمستخدم بالعربية لكل نوع', () {
    for (final kind in ObdErrorKind.values) {
      expect(kind.userMessage, isNotEmpty, reason: kind.name);
    }
  });
}
