import 'package:drive_scope/services/engine_idle_watch.dart';
import 'package:flutter_test/flutter_test.dart';

/// DS-38: متى تهدأ المراقبة في الخلفية.
void main() {
  late EngineIdleWatch watch;
  final start = DateTime.utc(2026, 12, 22);
  DateTime at(int seconds) => start.add(Duration(seconds: seconds));
  void feed(int from, int to, {num? rpm = 0, num? speed = 0}) {
    for (var s = from; s <= to; s += 15) {
      watch.update(at(s), rpm: rpm, speed: speed);
    }
  }

  setUp(() => watch = EngineIdleWatch());

  test('بعد دقيقتين من التوقف، لا قبلها', () {
    feed(0, 105);
    expect(watch.isIdle(at(119)), isFalse);
    watch.update(at(120), rpm: 0, speed: 0);
    expect(watch.isIdle(at(120)), isTrue);
  });

  test('تشغيل المحرك ينهيه فوراً ويبدأ العدّ من جديد', () {
    feed(0, 150);
    watch.update(at(165), rpm: 800, speed: 0);
    expect(watch.isIdle(at(165)), isFalse);
    feed(180, 285);
    expect(watch.isIdle(at(285)), isFalse);
  });

  test('هجينة تسير ومحركها متوقف: سرعة كاملة', () {
    feed(0, 300, speed: 40);
    expect(watch.isIdle(at(300)), isFalse);
  });

  test('بلا قراءة لا حكم، والدليل القديم يسقط', () {
    feed(0, 300, rpm: null);
    expect(watch.isIdle(at(300)), isFalse);
    feed(300, 450);
    expect(watch.isIdle(at(450)), isTrue);
    watch.update(at(465), rpm: null, speed: null); // دورة فاشلة واحدة.
    expect(watch.isIdle(at(465)), isTrue);
    expect(watch.isIdle(at(520)), isFalse);
    watch.update(at(530), rpm: 0, speed: 0);
    expect(watch.isIdle(at(530)), isFalse, reason: 'عدّ جديد بعد الفجوة');
  });

  test('وحدة التحكم لا ترد', () {
    for (var s = 0; s <= 120; s += 15) {
      watch.update(at(s), rpm: null, speed: null, ecuSilent: true);
    }
    expect(watch.isIdle(at(120)), isTrue);
  });
}
