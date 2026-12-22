import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// DS-31: ما يعطّل بناء iOS أو قبوله في المتجر، دون الحاجة إلى Xcode.
void main() {
  test('لا بقايا CocoaPods في مشروع iOS', () {
    expect(File('ios/Podfile').existsSync(), isFalse);
    for (final name in ['Debug', 'Release']) {
      expect(File('ios/Flutter/$name.xcconfig').readAsStringSync(),
          isNot(contains('Pods')));
    }
  });

  test('ملف الخصوصية مضمّن في التطبيق ويصرّح بما يُرسل', () {
    expect(File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
        contains('/* PrivacyInfo.xcprivacy in Resources */,'));
    final manifest =
        File('ios/Runner/PrivacyInfo.xcprivacy').readAsStringSync();
    for (final type in [
      'Name',
      'EmailAddress',
      'PhoneNumber',
      'UserID',
      'PreciseLocation',
      'PhotosorVideos',
      'OtherUserContent',
      'OtherDataTypes',
    ]) {
      expect(manifest,
          contains('<string>NSPrivacyCollectedDataType$type</string>'));
    }
  });
}
