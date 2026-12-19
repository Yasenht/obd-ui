// الأبواب والأضواء: فك ردود الفيرموير 5.3.0، والتعلّم، والخدمة مع جهاز وهمي.
//
// شكل الردود من اختبارات الفيرموير على المضيف (firmware_tests). لا سيارة هنا.
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/models/body_signals.dart';
import 'package:drive_scope/services/body_signal_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// سيارة تبث رسائلها، وجهاز يجيب كالفيرموير.
class _Car {
  /// الباب الأمامي الأيسر: بت خاص به، وبت «أي باب» المشترك.
  bool left = false;
  bool right = false;
  bool blinking = false;
  int tick = 0;

  final List<String> sent = [];
  List<int> watched = [];
  int window = 0;
  int count = 4;
  String error = 'NONE';
  int bits = 11;
  bool silent = false;
  List<String> page = [];
  String? Function(String command)? intercept;

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// 0x680: بايت0 ثابت، بايت1 = أي باب(0) أيسر(1) أيمن(2)، بايت2 عدّاد،
  /// بايت3 إشارة وامضة (5). 0x2A0: سرعة المحرك المتغيرة.
  Map<int, (List<int>, List<int>)> get frames {
    final doors =
        (left || right ? 1 : 0) | (left ? 2 : 0) | (right ? 4 : 0) | 0x40;
    return {
      0x680: (
        [0x11, doors, 0x00, 0x00],
        [0x11, doors, 0xFF, blinking ? 0x20 : 0x00],
      ),
      0x2A0: ([tick++ & 0xFF, 0x10], [0xFF, 0x1F]),
    };
  }

  String _entry(int id) {
    final frame = silent ? null : frames[id];
    final name = id.toRadixString(16).toUpperCase();
    if (frame == null) return '$name:0:0:-:-';
    return '$name:${frame.$1.length}:$count:${_hex(frame.$1)}:${_hex(frame.$2)}';
  }

  Future<String> send(String command) async {
    sent.add(command);
    final special = intercept?.call(command);
    if (special != null) return special;
    if (command == 'MON?') {
      return 'MON=${watched.length};MAX=6;BITS=$bits;N=$window;FR=1;BAD=0;'
          'LAY=0;ERR=$error;SCAN=DONE;IDS=';
    }
    if (command == 'MON=0') {
      watched = [];
      window = 0;
      error = 'NONE';
      return 'OK';
    }
    if (command.startsWith('MON+')) {
      if (bits == 0) return 'ERR:NOT_CAN';
      watched.add(int.parse(command.substring(4), radix: 16));
      return 'OK';
    }
    if (command == 'MONV?') {
      if (watched.isNotEmpty) window++;
      return ['N=$window', 'AGE=100', 'ERR=$error', ...watched.map(_entry)]
          .join(';');
    }
    if (command.startsWith('MONSCAN=')) {
      page = [for (final id in frames.keys) _entry(id)];
      return 'OK';
    }
    if (command.startsWith('MONP=')) {
      final from = int.parse(command.substring(5));
      final next = from + 1 < page.length ? from + 1 : -1;
      return 'OFF=$from;TOT=${page.length};FR=9;BAD=0;ERR=NONE;${page[from]};NEXT=$next';
    }
    return 'ERROR';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Car car;
  late BodySignalService service;
  late DateTime now;

  BodySignalService create() => BodySignalService(
      send: car.send, clock: () => now, scanPoll: Duration.zero);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 17, 12);
    car = _Car();
    service = create()..setVehicle('vehicle:a');
  });

  Future<bool> teach(BodySignal signal, void Function(bool on) set) async {
    set(false);
    final before = await service.scan();
    set(true);
    final during = await service.scan();
    set(false);
    final after = await service.scan();
    return service.learn(signal, before: before, during: during, after: after);
  }

  group('فك الردود', () {
    test('رد القراءة كما يكتبه الفيرموير', () {
      final reply = MonitorReply.parse(
          'N=1;AGE=0;ERR=NONE;680:3:8:010000:01F000;5A0:0:0:-:-');
      expect(reply.number('N'), 1);
      expect(reply.frames, hasLength(2));
      final frame = reply.frames.first;
      expect((frame.id, frame.count), (0x680, 8));
      expect(frame.steady(const CanBit(0x680, 0, 0)), isTrue);
      expect(frame.steady(const CanBit(0x680, 2, 0)), isFalse);
      expect(frame.steady(const CanBit(0x680, 1, 7)), isNull);
      expect(frame.steady(const CanBit(0x680, 7, 0)), isNull);
      expect(reply.frames.last.seen, isFalse);
    });

    test('رسالة ناقصة أو تالفة تُهمل', () {
      for (final text in [
        '680:3:8:0100:01F000',
        '680:3:8:01000G:01F000',
        '680:9:1:00:00',
        'x:1:1:00:00',
        '680:1:1'
      ]) {
        expect(CanFrame.parse(text), isNull, reason: text);
      }
    });

    test('البت يُحفظ ويُسترجع', () {
      const bit = CanBit(0x18FF1234, 3, 5, onHigh: false);
      expect(CanBit.decode(bit.encode()), bit);
      expect(CanBit.decode('680:9:0:1'), isNull);
      expect(CanBit.decode(7), isNull);
    });
  });

  group('التعلّم', () {
    test('العدّادات والأرقام المتغيرة لا تُعتمد باباً', () async {
      expect(
          await teach(BodySignal.doorFrontLeft, (on) => car.left = on), isTrue);
      final bits = service.learned[BodySignal.doorFrontLeft]!;
      expect(bits, [const CanBit(0x680, 1, 0), const CanBit(0x680, 1, 1)]);
    });

    test('بت «أي باب» يُستبعد بعد تعريف باب ثانٍ', () async {
      await teach(BodySignal.doorFrontLeft, (on) => car.left = on);
      await teach(BodySignal.doorFrontRight, (on) => car.right = on);
      expect(service.bits, {
        BodySignal.doorFrontLeft: const CanBit(0x680, 1, 1),
        BodySignal.doorFrontRight: const CanBit(0x680, 1, 2),
      });
    });

    test('بابان لا تفرّق السيارة بينهما: لا تخمين', () async {
      await teach(BodySignal.doorRearLeft, (on) => car.left = on);
      await teach(BodySignal.doorRearRight, (on) => car.left = on);
      expect(service.bits.values, everyElement(isNull));
    });

    test('لم يتغير شيء: لا يُحفظ شيء', () async {
      expect(await teach(BodySignal.hood, (_) {}), isFalse);
      expect(service.learned, isEmpty);
    });

    test('الباب لم يُغلق في الخطوة الأخيرة: لا يُعتمد', () async {
      final before = await service.scan();
      car.left = true;
      final open = await service.scan();
      expect(
          await service.learn(BodySignal.doorFrontLeft,
              before: before, during: open, after: open),
          isFalse);
    });

    test('إشارة الانعطاف تُعرف من وميضها', () async {
      expect(await teach(BodySignal.leftIndicator, (on) => car.blinking = on),
          isTrue);
      expect(service.bits[BodySignal.leftIndicator], const CanBit(0x680, 3, 5));
      // والباب لا يُعتمد من بت وامض.
      expect(await teach(BodySignal.doorFrontLeft, (on) => car.blinking = on),
          isFalse);
    });

    test('بايت تتغير فيه بتات كثيرة رقم وليس باباً', () {
      CanFrame frame(int value) => CanFrame(0x100, 5, [value], [value]);
      expect(
          BodySignalLearning.candidates(
              before: [frame(0x00)],
              during: [frame(0x0F)],
              after: [frame(0x00)],
              blinks: false),
          isEmpty);
    });

    test('إعادة التعريف تضيّق المرشحين', () async {
      await teach(BodySignal.doorFrontLeft, (on) => car.left = on);
      final before = await service.scan();
      car.left = true;
      final during = [
        for (final frame in await service.scan())
          // هذه المرة بت «أي باب» كان ثابتاً (باب آخر مفتوح مثلاً).
          if (frame.id == 0x680)
            CanFrame(0x680, 4, [0x11, 0x42, 0, 0], [0x11, 0x42, 0xFF, 0])
          else
            frame,
      ];
      await service.learn(BodySignal.doorFrontLeft,
          before: before, during: during, after: before);
      expect(service.learned[BodySignal.doorFrontLeft],
          [const CanBit(0x680, 1, 1)]);
    });

    test('يبقى محفوظاً لكل مركبة وحدها', () async {
      await teach(BodySignal.doorFrontLeft, (on) => car.left = on);
      service.setVehicle('vehicle:b');
      expect(service.learned, isEmpty);
      final again = create()..setVehicle('vehicle:a');
      await again.load();
      expect(again.learned.keys, [BodySignal.doorFrontLeft]);
      await again.forget(BodySignal.doorFrontLeft);
      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString(BodySignalService.storageKey)!), {});
    });

    test('تخزين تالف لا يوقف التطبيق', () async {
      for (final raw in ['{', '[]', '{"vehicle:a":{"hood":"x","trunk":[1]}}']) {
        SharedPreferences.setMockInitialValues(
            {BodySignalService.storageKey: raw});
        final broken = create()..setVehicle('vehicle:a');
        await broken.load();
        expect(broken.learned, isEmpty);
      }
    });

    test('رفض الجهاز يصل بسببه', () async {
      car.intercept =
          (command) => command.startsWith('MONSCAN') ? 'ERR:MOVING' : null;
      await expectLater(
          service.scan(),
          throwsA(isA<BodySignalException>()
              .having((e) => e.issue, 'issue', BodySignalIssue.moving)));
      expect(service.scanning, isFalse);
    });
  });

  group('القراءة', () {
    setUp(() async {
      await teach(BodySignal.doorFrontLeft, (on) => car.left = on);
      await teach(BodySignal.doorFrontRight, (on) => car.right = on);
      car.sent.clear();
    });

    test('بلا شاشة لا يُطلب شيء من الجهاز', () async {
      await service.poll();
      expect(car.sent, isEmpty);
    });

    test('فتح الباب وإغلاقه', () async {
      service.watch();
      await service.poll();
      expect(car.sent, ['MON=0', 'MON+680', 'MONV?']);
      expect(service.states, {
        BodySignal.doorFrontLeft: false,
        BodySignal.doorFrontRight: false,
      });
      car.left = true;
      await service.poll();
      expect(service.states[BodySignal.doorFrontLeft], isTrue);
      expect(service.states[BodySignal.doorFrontRight], isFalse);
      expect(car.sent.last, 'MONV?');
      car.left = false;
      await service.poll();
      expect(service.states[BodySignal.doorFrontLeft], isFalse);
    });

    test('لا يُرسل إلا أوامر الاستماع', () async {
      service.watch();
      await service.poll();
      await service.probe();
      await service.scan();
      expect(car.sent, everyElement(startsWith('MON')));
    });

    test('رسالة واحدة تخالف المعروض تنتظر نافذة ثانية', () async {
      service.watch();
      await service.poll();
      car
        ..left = true
        ..count = 1;
      await service.poll();
      expect(service.states[BodySignal.doorFrontLeft], isFalse);
      await service.poll();
      expect(service.states[BodySignal.doorFrontLeft], isTrue);
    });

    test('قراءة قديمة تصبح غير معروفة لا مغلقة', () async {
      service.watch();
      await service.poll();
      now = now.add(const Duration(seconds: 11));
      expect(service.states, isEmpty);
    });

    test('رسالة لم تصل لا تغيّر الحالة ولا تجددها', () async {
      car.left = true;
      service.watch();
      await service.poll();
      car.silent = true;
      now = now.add(const Duration(seconds: 6));
      await service.poll();
      expect(service.states[BodySignal.doorFrontLeft], isTrue);
      now = now.add(const Duration(seconds: 6));
      await service.poll();
      expect(service.states, isEmpty);
    });

    test('الجهاز أعاد التشغيل ونسي القائمة: تُرسل من جديد', () async {
      service.watch();
      await service.poll();
      car
        ..watched = []
        ..window = 0;
      for (var i = 0; i < 4; i++) {
        await service.poll();
      }
      expect(car.sent.where((c) => c == 'MON+680'), hasLength(2));
      expect(service.states, isNotEmpty);
    });

    test('الجهاز أوقف الاستماع: لا إلحاح حتى تُفتح الشاشة من جديد', () async {
      service.watch();
      await service.poll();
      car
        ..error = 'CONFLICT'
        ..watched = [];
      await service.poll();
      expect(service.issue, BodySignalIssue.stopped);
      final sent = car.sent.length;
      await service.poll();
      expect(car.sent, hasLength(sent));
      service
        ..unwatch()
        ..watch();
      await service.poll();
      expect(service.issue, isNull);
    });

    test('سيارة بلا CAN: سبب واضح ولا تكرار', () async {
      car.bits = 0;
      service.watch();
      await service.poll();
      expect(service.issue, BodySignalIssue.notCan);
      final sent = car.sent.length;
      await service.poll();
      expect(car.sent, hasLength(sent));
      service.onDisconnected();
      expect(service.issue, isNull);
    });

    test('الانقطاع وتبديل المركبة يمسحان الحالة', () async {
      car.left = true;
      service.watch();
      await service.poll();
      service.onDisconnected();
      expect(service.states, isEmpty);
      await service.poll();
      expect(service.states, isNotEmpty);
      service.setVehicle('vehicle:b');
      expect(service.states, isEmpty);
    });

    test('فشل الاتصال لا يرمي خطأ في دورة البيانات الحية', () async {
      car.intercept = (_) => throw Exception('timeout');
      service.watch();
      await service.poll();
      expect(service.issue, BodySignalIssue.failed);
      car.intercept = null;
      await service.poll();
      expect(service.issue, isNull);
    });
  });

  test('الإشارة الوامضة لا تنطفئ بين الومضات', () async {
    await teach(BodySignal.leftIndicator, (on) => car.blinking = on);
    service.watch();
    car.blinking = true;
    await service.poll();
    expect(service.states[BodySignal.leftIndicator], isTrue);
    car.blinking = false;
    now = now.add(const Duration(seconds: 2));
    await service.poll();
    expect(service.states[BodySignal.leftIndicator], isTrue);
    now = now.add(const Duration(seconds: 3));
    await service.poll();
    expect(service.states[BodySignal.leftIndicator], isFalse);
  });

  test('الأوامر ضمن حد الخاصية، ومعروفة للتطبيق', () {
    for (final command in [
      'MON?', 'MON=0', 'MONV?', 'MONRAW?', 'MON+18FF1234', 'MONSCAN=3000',
      'MONP=127', //
    ]) {
      expect(BleObdService.isCommandSupported(command), isTrue,
          reason: command);
      expect('#AA:$command\r'.length,
          lessThanOrEqualTo(BleObdService.maxCommandBytes));
    }
  });

  test('القدرة تُقرأ من CAP?', () {
    FirmwareInfo firmware(String commands) =>
        FirmwareInfo.parseVersion('FW=telelogger 5.3.0;BLEP=2')!
            .withCapabilities('BLEP=2;CMDS=$commands');
    expect(firmware('VER?,PHINT=,MON?').supportsBodySignals, isTrue);
    expect(firmware('VER?,PHINT=').supportsBodySignals, isFalse);
  });
}
