// DS-24: بيانات الحساب ومساراته كانت نصاً صريحاً على الهاتف.
import 'dart:convert';
import 'dart:io';

import 'package:drive_scope/data/account_storage.dart';
import 'package:drive_scope/data/data_cipher.dart';
import 'package:drive_scope/data/trip_route_storage.dart';
import 'package:drive_scope/models/trip_location.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late Map<String, String> vault;
  late bool broken;
  late Directory root;
  const account = AccountStorage('u1');

  /// تشغيل جديد للتطبيق: المفتاح يُقرأ من المخزن مرة أخرى.
  void restart() => AccountStorage.reset();

  setUp(() async {
    vault = {};
    broken = false;
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(_channel, (call) async {
      if (broken) throw PlatformException(code: 'keystore');
      final args = (call.arguments as Map).cast<String, Object?>();
      final key = args['key'] as String?;
      switch (call.method) {
        case 'read':
          return vault[key];
        case 'write':
          vault[key!] = args['value']! as String;
        case 'delete':
          vault.remove(key);
        case 'containsKey':
          return vault.containsKey(key);
      }
      return null;
    });
    restart();
    root = await Directory.systemTemp.createTemp('cipher');
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(_channel, null);
    AccountStorage.reset();
    await root.delete(recursive: true);
  });

  Future<String> onDisk() async {
    final all = await SharedPreferences.getInstance();
    return [for (final k in all.getKeys()) '$k=${all.get(k)}'].join('\n');
  }

  test('ما يُحفظ مشفّر، ويُقرأ كما كان بعد إعادة التشغيل', () async {
    final prefs = await account.prefs();
    await prefs.setString('vehicle', '{"vin":"1G1JC5444R7252367","n":"سيارة"}');
    await prefs.setStringList('trips', ['طرابلس', 'enc1:x']);
    await prefs.setStringList('empty', []);
    await prefs.setString('app_theme_mode_v1', 'dark');
    final disk = await onDisk();
    expect(disk, isNot(contains('1G1JC5444R7252367')));
    expect(disk, isNot(contains('طرابلس')));
    expect(disk, contains('app_theme_mode_v1=dark'));

    restart();
    final again = await account.prefs();
    expect(again.getString('vehicle'), contains('1G1JC5444R7252367'));
    expect(again.get('vehicle'), contains('سيارة'));
    expect(again.getStringList('trips'), ['طرابلس', 'enc1:x']);
    expect(again.getStringList('empty'), isEmpty);
    expect(again.getString('app_theme_mode_v1'), 'dark');
  });

  test('البيانات القديمة تُحوَّل دون ضياع، ومخبأ VIN الظاهر يُحذف', () async {
    final p = account.prefix;
    SharedPreferences.setMockInitialValues({
      '${p}history': '{"vin":"1G1JC5444R7252367"}',
      '${p}list': <String>['a', 'b'],
      '${p}count': 7,
      'vin_decode_nhtsa_v1:1G1JC5444R7252367': '{}',
      'other': 'device',
    });
    final prefs = await account.prefs();
    expect(prefs.getString('history'), '{"vin":"1G1JC5444R7252367"}');
    expect(prefs.getStringList('list'), ['a', 'b']);
    expect(prefs.getInt('count'), 7);
    final disk = await onDisk();
    expect(disk, isNot(contains('1G1JC5444R7252367')));
    expect(disk, contains('other=device'));
  });

  test('بيانات الهاتف تُشفَّر عند نقلها إلى الحساب', () async {
    SharedPreferences.setMockInitialValues(
        {'selected_vehicle_v1': '{"vin":"1G1JC5444R7252367"}'});
    final mine = AccountStorage('u1', baseDirectory: () async => root);
    await mine.claimDeviceData();
    expect((await mine.prefs()).getString('selected_vehicle_v1'),
        contains('1G1JC5444R7252367'));
    expect(await onDisk(), isNot(contains('1G1JC5444R7252367')));
  });

  test('المخزن لا يجيب: لا نص صريح ولا استبدال، ويعود كل شيء بعده', () async {
    await (await account.prefs()).setString('trips', 'old');
    restart();
    broken = true;
    final prefs = await account.prefs();
    expect(prefs.getString('trips'), isNull);
    expect(await prefs.setString('trips', 'new'), isFalse);
    expect(await prefs.setString('fresh', 'secret'), isFalse);
    expect(await onDisk(), isNot(contains('secret')));
    broken = false;
    expect((await account.prefs()).getString('trips'), 'old');
  });

  test('مفتاح تالف نهائياً: يُصنع غيره بعد عدة مرات تشغيل', () async {
    await (await account.prefs()).setString('trips', 'old');
    var reads = 0;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      final args = (call.arguments as Map).cast<String, Object?>();
      if (call.method == 'read' && vault.isNotEmpty && reads >= 0) {
        reads++;
        if (vault['data_key_v1'] != null && reads < 100) {
          throw PlatformException(code: 'keystore');
        }
      }
      if (call.method == 'delete') {
        vault.clear();
        reads = 100;
      }
      if (call.method == 'write') {
        vault[args['key']! as String] = args['value']! as String;
      }
      return call.method == 'read' ? vault[args['key']] : null;
    });
    for (var i = 1; i < DataKeyStore.maxFailures; i++) {
      restart();
      expect((await account.cipher())!.locked, isTrue, reason: 'تشغيل $i');
      expect((await account.cipher())!.locked, isTrue,
          reason: 'التشغيل الواحد يُعدّ مرة');
    }
    restart();
    final prefs = await account.prefs();
    expect(prefs.getString('trips'), isNull);
    expect(await prefs.setString('trips', 'new'), isTrue);
    expect(prefs.getString('trips'), 'new');
  });

  test('قيمة معدّلة أو منقولة إلى موضع آخر لا تُقرأ', () {
    final cipher = DataCipher(List.filled(32, 1));
    final value = cipher.encrypt('سر', 'a');
    expect(cipher.decrypt(value, 'a'), 'سر');
    expect(cipher.decrypt(value, 'b'), isNull);
    expect(cipher.decrypt('${value.substring(0, value.length - 6)}AAAAAA', 'a'),
        isNull);
    expect(cipher.decrypt('enc1:!!', 'a'), isNull);
    expect(cipher.decrypt('enc1:', 'a'), isNull);
    expect(DataCipher(List.filled(32, 2)).decrypt(value, 'a'), isNull);
    expect(cipher.encrypt('سر', 'a'), isNot(value), reason: 'nonce جديد');
  });

  group('مسارات الرحلات', () {
    final start = DateTime.utc(2026, 12, 22, 10);
    List<TripLocationPoint> points(int from, int count) => [
          for (var i = from; i < from + count; i++)
            TripLocationPoint(
                at: start.add(Duration(seconds: i)),
                latitude: 32.8872 + i / 10000,
                longitude: 13.1913),
        ];
    FileTripRouteStorage open([AccountStorage? of]) => FileTripRouteStorage(
        baseDirectory: () async => root, cipher: (of ?? account).cipher);
    Future<File> only() async =>
        (await root.list(recursive: true).where((f) => f is File).toList())
            .single as File;

    test('الدفعات مشفّرة وتُقرأ كاملة، والسطر الناقص وحده يضيع', () async {
      await open().append('v', 't1', points(0, 5));
      await open().append('v', 't1', points(5, 5));
      final file = await only();
      expect(await file.readAsString(), isNot(contains('32.88')));
      restart();
      expect(await open().read('v', 't1'), hasLength(10));
      final text = await file.readAsString();
      await file.writeAsString(text.substring(0, text.length - 20));
      expect(await open().read('v', 't1'), hasLength(5));
    });

    test('المسار القديم يُشفَّر دون ضياع نقطة، ومعه ما أُلحق بعده', () async {
      await FileTripRouteStorage(baseDirectory: () async => root)
          .append('v', 't1', points(0, 50));
      final file = await only();
      expect(await file.readAsString(), contains('32.88'));
      await open().append('v', 't1', points(50, 10));
      expect(await open().read('v', 't1'), hasLength(60),
          reason: 'ملف مختلط يُقرأ قبل التحويل');
      expect(await open().protectExisting(), isTrue);
      expect(await (await only()).readAsString(), isNot(contains('32.88')));
      final read = await open().read('v', 't1');
      expect(read, hasLength(60));
      expect(jsonEncode(read.last.toRow()),
          jsonEncode(points(59, 1).single.toRow()));
      await open().append('v', 't1', points(60, 1));
      expect(await open().read('v', 't1'), hasLength(61));
    });

    test('المفتاح غير متاح: الإلحاق يفشل، ولا شيء صريح ولا تحويل', () async {
      await open().append('v', 't1', points(0, 5));
      final before = await (await only()).readAsString();
      restart();
      broken = true;
      await expectLater(
          open().append('v', 't1', points(5, 5)), throwsStateError);
      expect(await open().protectExisting(), isFalse,
          reason: 'تُفحص من جديد في التشغيل التالي');
      expect(await (await only()).readAsString(), before);
    });
  });
}
