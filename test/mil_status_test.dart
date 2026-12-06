import 'package:flutter_test/flutter_test.dart';

import 'package:drive_scope/obd_protocol.dart';

void main() {
  group('parseMilStatus — فك حالة MIL وجاهزية I/M من رد 0101', () {
    test('الصيغة القياسية 41 01 A B C D — MIL مطفأ بلا أكواد', () {
      // A=00: MIL مطفأ (البت الأعلى 0) وعدد أكواد 0.
      final status = ObdParser.parseMilStatus('41 01 00 00 00 00\r');
      expect(status, isNotNull);
      expect(status!.milOn, isFalse);
      expect(status.dtcCount, 0);
      // B=C=D=00: لا تعلن ECU دعم أي مراقبة (SAE J1979) — القائمة فارغة
      // لكن الجاهزية "مقروءة" (ليست غائبة).
      expect(status.readinessReported, isTrue);
      expect(status.readiness, isEmpty);
      expect(status.incompleteTests, isEmpty);
    });

    test('الصيغة القياسية — MIL مضاء مع ثلاثة أكواد', () {
      // A=83: 0x80 (MIL مضاء) + 0x03 (ثلاثة أكواد).
      final status = ObdParser.parseMilStatus('41 01 83 00 00 00\r');
      expect(status!.milOn, isTrue);
      expect(status.dtcCount, 3);
    });

    test('SAE J1979 — بتات B الدنيا تعني "مدعومة" لا "غير مكتملة"', () {
      // B=05: مراقبتا الاشتعال (0x01) والمكونات (0x04) مدعومتان ومكتملتان.
      final status = ObdParser.parseMilStatus('41 01 82 05 00 00\r');
      expect(status!.milOn, isTrue);
      expect(status.dtcCount, 2);
      expect(status.readiness.map((t) => t.name),
          containsAll(['أخطاء الاشتعال (Misfire)', 'المكونات الرئيسية']));
      expect(
          status.readiness.map((t) => t.name), isNot(contains('نظام الوقود')));
      expect(status.incompleteTests, isEmpty);
    });

    test('SAE J1979 — بتات B العليا تعني "غير مكتملة" للمراقبة المدعومة', () {
      // B=0x13: misfire مدعومة (0x01) وغير مكتملة (0x10)، fuel مدعومة مكتملة.
      final status = ObdParser.parseMilStatus('41 01 00 13 00 00\r');
      final incomplete = status!.incompleteTests.map((t) => t.name).toList();
      expect(incomplete, ['أخطاء الاشتعال (Misfire)']);
      expect(status.readiness.length, 2);
    });

    test('SAE J1979 — C = مدعومة و D = غير مكتملة (EVAP = البت 2)', () {
      // C=0x05: المحفّز (bit0) و EVAP (bit2) مدعومان؛ D=0x04: EVAP غير مكتمل.
      final status = ObdParser.parseMilStatus('41 01 00 00 05 04\r');
      expect(status!.readiness.map((t) => t.name),
          containsAll(['المحفّز (Catalyst)', 'نظام التبخير (EVAP)']));
      expect(
          status.incompleteTests.map((t) => t.name), ['نظام التبخير (EVAP)']);
    });

    test('SAE J1979 — محرك ديزل يستخدم جدول مراقبات الاشتعال بالضغط', () {
      // B=0x08 (ديزل)، C=0x40 (PM مدعوم)، D=0x40 (غير مكتمل).
      final status = ObdParser.parseMilStatus('41 01 00 08 40 40\r');
      expect(status!.compressionIgnition, isTrue);
      expect(status.incompleteTests.map((t) => t.name),
          ['مرشّح الجسيمات (PM/DPF)']);
    });

    test('رد الفيرموير الرقمي المباشر: بايت A فقط بلا جاهزية', () {
      // الفيرموير يرد بقيمة بايت A الخام (131 = MIL مضاء + 3 أكواد).
      final status = ObdParser.parseMilStatus('131\r');
      expect(status!.milOn, isTrue);
      expect(status.dtcCount, 3);
      expect(status.readiness, isEmpty);
      expect(status.readinessReported, isFalse);
      expect(status.incompleteTests, isEmpty);
    });

    test('الرد الخطأ وأشكال غير قابلة للفك تعيد null', () {
      expect(ObdParser.parseMilStatus('ERROR\r'), isNull);
      expect(ObdParser.parseMilStatus('NO DATA\r'), isNull);
      expect(ObdParser.parseMilStatus('SEARCHING...\r\nSTOPPED\r'), isNull);
    });
  });
}
