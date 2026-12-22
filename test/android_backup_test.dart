// DS-24: بيانات المستخدم لا تغادر الهاتف في نسخة احتياطية.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const main = 'android/app/src/main';

  test('النسخ الاحتياطي والنقل إلى هاتف آخر موقوفان', () {
    final manifest = File('$main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:fullBackupContent="false"'));
    expect(manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'));

    final rules =
        File('$main/res/xml/data_extraction_rules.xml').readAsStringSync();
    expect(rules, isNot(contains('<include')));
    for (final section in ['cloud-backup', 'device-transfer']) {
      final body = rules.split('<$section>')[1].split('</$section>').first;
      for (final domain in ['root', 'file', 'database', 'sharedpref']) {
        expect(body, contains('<exclude domain="$domain" path="." />'),
            reason: '$section: $domain');
      }
    }
  });
}
