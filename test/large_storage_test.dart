// تشفير القيم الكبيرة خارج خيط الواجهة، وحفظ القراءات في كتلة حديثة وأرشيف.
import 'dart:convert';

import 'package:drive_scope/data/account_storage.dart';
import 'package:drive_scope/data/data_cipher.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final large = 'قيمة' * DataCipher.largeText;
  late SharedPreferences all;
  late DataCipher cipher;

  ScopedPreferences open() => ScopedPreferences(all, 'acct/a/', cipher);

  /// قراءة بعد إعادة تشغيل: لا ذاكرة سابقة، والمفتاح نفسه.
  ScopedPreferences reopen() {
    cipher = DataCipher(List<int>.filled(32, 7));
    return open();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    all = await SharedPreferences.getInstance();
    cipher = DataCipher(List<int>.filled(32, 7));
  });

  group('القيم الكبيرة', () {
    test('تُقرأ فور كتابتها، وتُحفظ مشفّرة، وتعود بعد إعادة التشغيل',
        () async {
      final prefs = open();
      final writing = prefs.setString('k', large);
      // لم يكتمل التشفير بعد، والقيمة مرئية لكل من يقرأ.
      expect(all.containsKey('acct/a/k'), isFalse);
      expect(open().getString('k'), large);
      expect(prefs.get('k'), large);
      expect(prefs.containsKey('k'), isTrue);
      expect(prefs.getKeys(), {'k'});
      expect(await writing, isTrue);
      expect(DataCipher.isEncrypted(all.getString('acct/a/k')!), isTrue);
      expect(await reopen().loadString('k'), large);
      expect(reopen().getString('k'), large);
    });

    test('قائمة نصوص كبيرة', () async {
      final prefs = open();
      final writing = prefs.setStringList('k', [large, 'ب']);
      expect(prefs.getStringList('k'), [large, 'ب']);
      expect(prefs.get('k'), [large, 'ب']);
      await writing;
      expect(reopen().getStringList('k'), [large, 'ب']);
    });

    test('كتابة أحدث تبقى، صغيرة كانت أو كبيرة', () async {
      final prefs = open();
      final first = prefs.setString('k', large);
      final second = prefs.setString('k', 'صغيرة');
      expect(prefs.getString('k'), 'صغيرة');
      await Future.wait([first, second]);
      expect(prefs.getString('k'), 'صغيرة');
      expect(reopen().getString('k'), 'صغيرة');

      final again = open();
      await Future.wait([
        again.setString('k', '${large}1'),
        again.setString('k', '${large}2'),
      ]);
      expect(again.getString('k'), '${large}2');
      expect(reopen().getString('k'), '${large}2');
    });

    test('حذف القيمة أو مسح الحساب أثناء التشفير لا يعيدها', () async {
      final prefs = open();
      final removed = prefs.setString('k', large);
      await prefs.remove('k');
      final cleared = prefs.setString('m', large);
      await prefs.clear();
      await Future.wait([removed, cleared]);
      expect(prefs.getString('k'), isNull);
      expect(prefs.containsKey('m'), isFalse);
      expect(all.getKeys(), isEmpty);
    });

    test('قيمة نُقلت إلى مفتاح آخر أو تلفت لا تُقرأ', () async {
      await open().setString('k', large);
      final stored = all.getString('acct/a/k')!;
      await all.setString('acct/a/other', stored);
      await all.setString('acct/a/bad', '${stored.substring(0, 40000)}====');
      expect(await reopen().loadString('other'), isNull);
      expect(await reopen().loadString('bad'), isNull);
    });
  });

  group('قراءات الحساسات', () {
    const car = 'vehicle:1';
    final start = DateTime.utc(2026, 12, 1);

    SensorReading reading(int i) => SensorReading(
          id: 'read-$i',
          vehicleId: car,
          key: HealthSensorKeys.coolant,
          label: 'x',
          value: 80 + i % 10,
          unit: 'C',
          recordedAt: start.add(Duration(seconds: i)),
          source: ObservationOrigin.ecu,
        );

    LocalHealthRecordRepository repo({int max = 4000}) =>
        LocalHealthRecordRepository(
            preferencesLoader: () async => open(), maxReadingsPerVehicle: max);

    String key(String suffix) => 'vehicle_health_v1.vehicle.'
        '${base64Url.encode(utf8.encode(car)).replaceAll('=', '')}.$suffix';

    Future<void> seedArchive(int count) => open().setString(key('readings'),
        jsonEncode([for (var i = 0; i < count; i++) reading(i).toJson()]));

    Future<List<String>> ids(LocalHealthRecordRepository r) async =>
        [for (final item in await r.getReadings(car, limit: 9999)) item.id];

    test('دفعة جديدة لا تعيد كتابة الأرشيف القديم', () async {
      await seedArchive(3000);
      final before = all.getString('acct/a/${key('readings')}');
      await repo().addReadings([for (var i = 3000; i < 3016; i++) reading(i)]);
      expect(all.getString('acct/a/${key('readings')}'), before);
      expect(all.getString('acct/a/${key('readings_recent')}')!.length,
          lessThan(before!.length ~/ 50));
      reopen();
      expect(await ids(repo()), [for (var i = 0; i < 3016; i++) 'read-$i']);
    });

    test('الكتلة الممتلئة تُدمج بلا فقد ولا تكرار، وضمن الحد', () async {
      await seedArchive(900);
      final r = repo(max: 1000);
      for (var i = 900; i < 1500; i += 20) {
        await r.addReadings([for (var j = i; j < i + 20; j++) reading(j)]);
        final now = await ids(r);
        expect(now.last, 'read-${i + 19}');
        expect(now.length, i + 20 > 1000 ? 1000 : i + 20);
        expect(now.toSet().length, now.length);
      }
      reopen();
      expect(await ids(repo(max: 1000)),
          [for (var i = 500; i < 1500; i++) 'read-$i']);
    });

    test('انقطاع بعد حفظ الأرشيف وقبل حذف الكتلة لا يكرر القراءات', () async {
      await seedArchive(300);
      await open().setString(key('readings_recent'),
          jsonEncode([for (var i = 290; i < 310; i++) reading(i).toJson()]));
      expect(await ids(repo()), [for (var i = 0; i < 310; i++) 'read-$i']);
    });

    test('قراءة متزامنة مع الدمج ترى كل القراءات', () async {
      await seedArchive(2000);
      final r = repo();
      await r.addReadings([for (var i = 2000; i < 2230; i++) reading(i)]);
      final merging =
          r.addReadings([for (var i = 2230; i < 2250; i++) reading(i)]);
      final during = await Future.wait([for (var i = 0; i < 5; i++) ids(r)]);
      await merging;
      for (final seen in during) {
        expect(seen.length, anyOf(2230, 2250));
      }
      expect((await ids(r)).length, 2250);
    });

    test('الترحيل والحذف يشملان الكتلة الحديثة', () async {
      await seedArchive(300);
      final r = repo();
      await r.addReadings([for (var i = 300; i < 310; i++) reading(i)]);
      await r.migrate(car, 'vehicle:2');
      expect(await ids(r), isEmpty);
      expect((await r.getReadings('vehicle:2')).length, 310);
      await r.addReadings([reading(400)]);
      await r.deleteVehicleData(car);
      expect(open().getKeys().where((k) => k.contains(key('readings'))),
          isEmpty);
    });

    test('جلسات فحص كبيرة تُحفظ وتُستبدل بالمعرّف نفسه', () async {
      DiagnosticScanSession scan(int i, String notes) => DiagnosticScanSession(
            id: 's$i',
            vehicleId: car,
            mode: ScanMode.dtcScan,
            startedAt: start.add(Duration(minutes: i)),
            completedAt: start.add(Duration(minutes: i, seconds: 5)),
            status: ScanStatus.completed,
            readOnly: true,
            dtcCodes: const ['P0300'],
            dataCoverage: 0.5,
            dtcAnalysis: {'text': notes},
          );
      final r = repo();
      for (var i = 0; i < 5; i++) {
        await r.saveScan(scan(i, 'نص' * 20000));
      }
      await r.saveScan(scan(2, 'أحدث'));
      reopen();
      final scans = await repo().getScans(car);
      expect(scans.map((s) => s.id), ['s4', 's3', 's2', 's1', 's0']);
      expect(scans[2].dtcAnalysis?['text'], 'أحدث');
    });
  });
}
