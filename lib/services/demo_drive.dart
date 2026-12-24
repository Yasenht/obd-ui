/// رحلة تجريبية لرؤية الحركة بلا سيارة — نسخة التطوير فقط.
///
/// معزولة تماماً: تنتج [VehicleMotionSample] للمرآب وحده، ولا تمر بخدمة
/// البيانات الحية، فلا تصل إلى الرحلات ولا العداد ولا التنبيهات ولا الخادم.
/// الشاشة تعلن أنها تجريبية طوال عملها.
library;

import '../models/body_signals.dart';
import 'vehicle_motion_tracker.dart';

class DemoDrive {
  DemoDrive(this.startedAt);

  final DateTime startedAt;

  /// (ثانية، كم/س، دورة/د). السرعة null = انقطاع البيانات.
  static const List<(int, double?, double)> _route = [
    (0, 0, 780),
    (6, 0, 820),
    (16, 62, 2600),
    (24, 88, 2300),
    (32, 91, 2250),
    (38, 46, 1500),
    (44, 58, 1900),
    (54, 0, 800),
    (62, 0, 790),
    (72, 74, 2500),
    (78, 76, 2100),
    (79, null, 0),
    (87, null, 0),
    (88, 70, 2100),
    (98, 0, 780),
    (130, 0, 780),
  ];

  static const Duration _interval = Duration(seconds: 2);

  /// قراءة كل ثانيتين كالجهاز الحقيقي، لا قيمة ناعمة كل إطار.
  VehicleMotionSample at(DateTime now) {
    final elapsed = now.difference(startedAt).inSeconds;
    final second =
        elapsed % _route.last.$1 ~/ _interval.inSeconds * _interval.inSeconds;
    final readAt = now.subtract(Duration(
        milliseconds: now.difference(startedAt).inMilliseconds %
            _interval.inMilliseconds));
    var i = 0;
    while (i + 2 < _route.length && _route[i + 1].$1 <= second) {
      i++;
    }
    final (from, speed, rpm) = _route[i];
    final (to, nextSpeed, nextRpm) = _route[i + 1];
    if (speed == null) return const VehicleMotionSample(connected: false);
    final t = (second - from) / (to - from);
    return VehicleMotionSample(
      connected: true,
      speedKmh: nextSpeed == null
          ? speed
          : (speed + (nextSpeed - speed) * t).roundToDouble(),
      speedAt: readAt,
      rpm:
          nextSpeed == null ? rpm : (rpm + (nextRpm - rpm) * t).roundToDouble(),
      rpmAt: readAt,
      refresh: _interval,
      body: {
        BodySignal.doorFrontLeft: second < 4,
        BodySignal.trunk: second >= 98 && second < 110,
        BodySignal.headlights: second >= 4 && second < 98,
        BodySignal.leftIndicator: second >= 6 && second < 12,
        BodySignal.rightIndicator: second >= 32 && second < 40,
        BodySignal.brakeLight: (nextSpeed ?? speed) < speed,
      },
    );
  }
}
