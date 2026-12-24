// DS-41: سجل الهاتف كان يحمل رقم الهيكل حتى في نسخة الإصدار.
import 'dart:async';
import 'dart:io';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/services/app_log.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const _vin = '1G1JC5444R7252367';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('رقم الهيكل يُخفى أينما ورد، وغيره يبقى', () {
    expect(maskVins('(VIN=$_vin) و"$_vin"'),
        '(VIN=1G1••••••••••2367) و"1G1••••••••••2367"');
    expect(maskVins('GET /decodevin/$_vin?format=json'), isNot(contains(_vin)));
    for (final text in [
      'BLE RX 49 02 01 31 47 31 4A 43',
      '4902013147314A4335343434523732353233363700',
      'trip-mxyk24n4-gmxo3e',
      '12345678901234567',
      'ABCDEFGHJKLMNPRST',
      'OBD 010C → 41 0C 0B B8',
      '',
    ]) {
      expect(maskVins(text), text);
    }
  });

  test('الإصدار لا يكتب شيئاً، والتطوير يكتب بلا رقم الهيكل', () {
    final original = debugPrint;
    List<String> written({required bool release}) {
      final lines = <String>[];
      runZoned(() {
        installAppLog(release: release);
        debugPrint('VIN=$_vin');
        debugPrint(null, wrapWidth: 10);
      },
          zoneSpecification:
              ZoneSpecification(print: (_, __, ___, line) => lines.add(line)));
      return lines;
    }

    try {
      expect(written(release: true), isEmpty);
      final shown = written(release: false).join();
      expect(shown, contains('VIN=1G1'));
      expect(shown, isNot(contains(_vin)));
    } finally {
      debugPrint = original;
    }
  });

  test('سجل BLE داخل التطبيق يصل مخفي الرقم', () async {
    final original = debugPrint;
    final printed = <String>[];
    debugPrint = (message, {wrapWidth}) => printed.add(message ?? '');
    final ble = BleObdService();
    try {
      final line = ble.debugLogs.first;
      ble.appLog('VEHICLE DETAILS: (VIN=$_vin)');
      expect(await line, endsWith('VEHICLE DETAILS: (VIN=1G1••••••••••2367)'));
      expect(printed.single, isNot(contains(_vin)));
    } finally {
      debugPrint = original;
      ble.dispose();
    }
  });

  test('كل كتابة تمر من debugPrint: لا print ولا غيره', () {
    final direct = RegExp(
        r'(?<![A-Za-z_.])print\(|developer\.log\(|debugPrintSynchronously\(|'
        r'\bstdout\.|\bstderr\.');
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            direct.hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(offenders, isEmpty);
    expect(
        File('lib/main.dart').readAsStringSync(), contains('installAppLog();'));
  });
}
