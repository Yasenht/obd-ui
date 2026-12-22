/// تقدير مسافة الفترات التي انقطعت فيها قراءات السرعة أثناء الرحلة.
///
/// القراءة المتتابعة تُقاس في `TripRecorder`. هنا فقط ما بينها، وكل ناتج
/// تقدير يُحفظ منفصلاً ويُعرض بعلامة ≈. عند الشك يعيد null: لا مسافة.
library;

import 'dart:math' as math;

import '../models/trip.dart';
import '../models/trip_location.dart';

abstract final class TripGapEstimator {
  /// أطول انقطاع يُقدَّر من السرعتين حوله.
  static const Duration maxSpeedGap = Duration(seconds: 60);

  /// أطول انقطاع يُقدَّر من موقعين حوله.
  static const Duration maxRouteGap = Duration(minutes: 30);

  /// أبعد وقت مقبول بين طرف الانقطاع وأقرب موقع مسجّل.
  static const Duration maxPointAge = Duration(seconds: 30);

  static const double _movingKph = 0.5;
  static const double _maxKph = 200;

  /// قراءة الموقع أثناء الوقوف تتذبذب: أقل من هذا (متر) ليس حركة.
  static const double _minRouteM = 150;

  /// انقطاع قصير تتحرك السيارة قبله وبعده: متوسط السرعتين × المدة.
  static double? fromSpeeds(TripGap gap) {
    if (gap.durationMs <= 0 ||
        gap.durationMs > maxSpeedGap.inMilliseconds ||
        gap.startKph <= _movingKph ||
        gap.endKph <= _movingKph) {
      return null;
    }
    return (gap.startKph + gap.endKph) /
        2 *
        gap.durationMs /
        Duration.millisecondsPerHour;
  }

  /// خط مستقيم بين آخر موقع قبل الانقطاع وأول موقع بعده، ناقصاً ما قيس
  /// فعلاً بين كل موقع وطرف الانقطاع. الطريق أطول من الخط المستقيم، فالناتج
  /// حد أدنى.
  static double? fromRoute(TripGap gap, List<TripLocationPoint> points) {
    if (gap.durationMs <= 0 || gap.durationMs > maxRouteGap.inMilliseconds) {
      return null;
    }
    TripLocationPoint? before, after;
    for (final point in points) {
      final at = point.at.millisecondsSinceEpoch;
      if (at <= gap.startMs) before = point;
      if (at >= gap.endMs) {
        after = point;
        break;
      }
    }
    if (before == null || after == null) return null;
    final lead = gap.startMs - before.at.millisecondsSinceEpoch;
    final tail = after.at.millisecondsSinceEpoch - gap.endMs;
    // سيارة واقفة لا تسجّل مواقع جديدة، فقِدم موقعها لا يعني أنه خاطئ.
    if (lead > maxPointAge.inMilliseconds && gap.startKph > _movingKph) {
      return null;
    }
    if (tail > maxPointAge.inMilliseconds) return null;
    final metres = before.distanceTo(after);
    if (metres < _minRouteM || before.impliedKphTo(after) > _maxKph) {
      return null;
    }
    final measured = (gap.startKph * lead + gap.endKph * tail) /
        Duration.millisecondsPerHour;
    final km = math.max(0.0, metres / 1000 - measured);
    final kph = km / gap.durationMs * Duration.millisecondsPerHour;
    return km <= 0 || kph > _maxKph ? null : km;
  }

  /// يضيف إلى رحلة منتهية ما يمكن تقديره من مسارها.
  static TripSummary applyRoute(
      TripSummary trip, List<TripLocationPoint> points) {
    if (trip.distanceGaps.isEmpty || points.length < 2) return trip;
    var km = 0.0;
    final open = <TripGap>[];
    for (final gap in trip.distanceGaps) {
      final estimate = fromRoute(gap, points);
      if (estimate == null) {
        open.add(gap);
      } else {
        km += estimate;
      }
    }
    return km <= 0 ? trip : trip.withEstimatedDistance(km, open: open);
  }
}
