/// سجل الهاتف: صامت في نسخة الإصدار، وبلا أرقام هياكل في غيرها.
library;

import 'package:flutter/foundation.dart';

/// رقم هيكل كامل: 17 خانة بلا I وO وQ، فيها حرف ورقم على الأقل.
final RegExp _vin = RegExp(
    r'(?<![A-Za-z0-9])(?=[A-Z0-9]*[0-9])(?=[A-Z0-9]*[A-Z])[A-HJ-NPR-Z0-9]{17}(?![A-Za-z0-9])');

/// يُبقي أول 3 خانات وآخر 4، كما في التقرير.
String maskVins(String text) => text.replaceAllMapped(_vin, (match) {
      final vin = match[0]!;
      return '${vin.substring(0, 3)}${'•' * 10}${vin.substring(13)}';
    });

/// يُستدعى مرة عند الإقلاع. كل `debugPrint` في التطبيق وFlutter يمر من هنا.
void installAppLog({bool release = kReleaseMode}) {
  debugPrint = release
      ? (String? message, {int? wrapWidth}) {}
      : (String? message, {int? wrapWidth}) => debugPrintThrottled(
          message == null ? null : maskVins(message),
          wrapWidth: wrapWidth);
}
