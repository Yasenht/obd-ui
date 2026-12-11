/// نقاط مسار الرحلة كما سجّلها جهاز Freematics (لا مسار مفترض ولا مستنتج).
library;

import 'dart:math' as math;

/// مصدر الموقع. موقع الهاتف غير مستخدم، ولا يُخلط أبداً بموقع الجهاز.
abstract final class TripLocationSource {
  static const String freematicsGnss = 'freematics_gnss';
}

class TripLocationPoint {
  const TripLocationPoint({
    required this.at,
    required this.latitude,
    required this.longitude,
    this.speedKph,
    this.altitudeM,
    this.headingDeg,
    this.satellites,
  });

  /// وقت استلام القراءة على الهاتف (الفيرموير لا يرسل وقت GNSS عبر BLE).
  final DateTime at;
  final double latitude;
  final double longitude;

  /// سرعة GNSS من الجهاز إن قُرئت مع هذه النقطة.
  final double? speedKph;
  final double? altitudeM;
  final int? headingDeg;
  final int? satellites;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180 &&
      !(latitude == 0 && longitude == 0);

  bool sameCoordinates(TripLocationPoint other) =>
      latitude == other.latitude && longitude == other.longitude;

  /// المسافة على سطح الأرض (متر).
  double distanceTo(TripLocationPoint other) {
    const radius = 6371000.0;
    double rad(double deg) => deg * math.pi / 180;
    final dLat = rad(other.latitude - latitude);
    final dLng = rad(other.longitude - longitude);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(latitude)) *
            math.cos(rad(other.latitude)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * radius * math.asin(math.min(1, math.sqrt(a)));
  }

  /// السرعة اللازمة للوصول إلى [other] (كم/س)؛ لا نهائية إن لم يتقدم الوقت.
  double impliedKphTo(TripLocationPoint other) {
    final seconds = other.at.difference(at).inMilliseconds / 1000;
    if (seconds <= 0) return double.infinity;
    return distanceTo(other) / seconds * 3.6;
  }

  /// صف مضغوط لملف المسار.
  List<Object?> toRow() => <Object?>[
        at.millisecondsSinceEpoch,
        latitude,
        longitude,
        speedKph,
        altitudeM,
        headingDeg,
        satellites,
      ];

  static TripLocationPoint? fromRow(Object? raw) {
    if (raw is! List || raw.length < 3) return null;
    final at = raw[0];
    final lat = raw[1];
    final lng = raw[2];
    if (at is! int || lat is! num || lng is! num) return null;
    num? extra(int i) => raw.length > i && raw[i] is num ? raw[i] as num : null;
    final point = TripLocationPoint(
      at: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
      latitude: lat.toDouble(),
      longitude: lng.toDouble(),
      speedKph: extra(3)?.toDouble(),
      altitudeM: extra(4)?.toDouble(),
      headingDeg: extra(5)?.toInt(),
      satellites: extra(6)?.toInt(),
    );
    return point.isValid ? point : null;
  }
}

/// قواعد تسجيل المسار — المكان الوحيد لتعديلها.
abstract final class TripRoutePolicy {
  /// أقل فاصل بين قراءتي موقع.
  static const Duration sampleInterval = Duration(seconds: 5);

  /// أقل حركة تستحق نقطة جديدة (متر): تمنع التكرار أثناء الوقوف.
  static const double minDistanceM = 8;

  /// قفزة تتطلب سرعة أعلى من هذه خطأ في القراءة.
  static const double maxSpeedKph = 250;

  /// انقطاع: وقت ومسافة معاً (الوقوف الطويل ليس انقطاعاً).
  static const Duration gapAfter = Duration(seconds: 30);
  static const double gapDistanceM = 150;

  /// الحفظ على دفعات.
  static const int flushPoints = 10;
  static const Duration flushEvery = Duration(seconds: 30);
}

/// مسار رحلة: أجزاء متصلة فعلاً. لا يُرسم خط عبر ما لم يُسجَّل.
class TripRoute {
  TripRoute(List<TripLocationPoint> points)
      : points = List<TripLocationPoint>.unmodifiable(points),
        segments = List<List<TripLocationPoint>>.unmodifiable(_split(points));

  final List<TripLocationPoint> points;
  final List<List<TripLocationPoint>> segments;

  bool get isDrawable => points.length >= 2;
  bool get isEmpty => points.isEmpty;
  TripLocationPoint? get start => points.firstOrNull;
  TripLocationPoint? get end => points.lastOrNull;
  int get gapCount => segments.isEmpty ? 0 : segments.length - 1;

  static bool isGap(TripLocationPoint a, TripLocationPoint b) {
    final distance = a.distanceTo(b);
    return (b.at.difference(a.at) > TripRoutePolicy.gapAfter &&
            distance > TripRoutePolicy.gapDistanceM) ||
        (distance > TripRoutePolicy.gapDistanceM &&
            a.impliedKphTo(b) > TripRoutePolicy.maxSpeedKph);
  }

  static List<List<TripLocationPoint>> _split(List<TripLocationPoint> points) {
    final result = <List<TripLocationPoint>>[];
    for (final point in points) {
      if (result.isEmpty || isGap(result.last.last, point)) {
        result.add(<TripLocationPoint>[point]);
      } else {
        result.last.add(point);
      }
    }
    return result;
  }
}

/// ملخص المسار داخل سجل الرحلة (بلا إحداثيات: تبقى في ملف المسار فقط).
class TripRouteInfo {
  const TripRouteInfo({
    required this.pointCount,
    this.gapCount = 0,
    this.source = TripLocationSource.freematicsGnss,
  });

  final int pointCount;
  final int gapCount;
  final String source;

  bool get isDrawable => pointCount >= 2;
  bool get isComplete => isDrawable && gapCount == 0;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'pointCount': pointCount,
        'gapCount': gapCount,
        'source': source,
      };

  static TripRouteInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final count = raw['pointCount'];
    final gaps = raw['gapCount'];
    if (count is! int || count < 0) return null;
    return TripRouteInfo(
      pointCount: count,
      gapCount: gaps is int && gaps >= 0 ? gaps : 0,
      source: raw['source'] is String
          ? raw['source'] as String
          : TripLocationSource.freematicsGnss,
    );
  }
}
