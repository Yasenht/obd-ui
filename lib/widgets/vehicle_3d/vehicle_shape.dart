/// أشكال هياكل السيارات: أبعاد كل نوع، ورياضيات سطحه.
///
/// المصدر الواحد للشكل. يستخدمه الرسّام المدمج (vehicle_mesh.dart) وصانع
/// ملفات GLB للمرآب الافتراضي (tool/virtual_garage/build_models.dart).
///
/// المسافات بالأمتار من مقدمة السيارة، Y جانبي، Z للأعلى. الشكل يمثل **نوع
/// الهيكل**، لا الموديل نفسه.
library;

import 'dart:math' as math;

import '../../models/vehicle_catalog_data.dart';

typedef ShapePoint = (double, double);
typedef ShapeVector = (double, double, double);

/// وصف هيكل: الأبعاد، وخط المنتصف العلوي [top]، وخط الكتف [belt]، وحدود
/// الزجاج. المسافات من مقدمة السيارة.
class VehicleShape {
  const VehicleShape({
    required this.length,
    required this.width,
    required this.top,
    required this.belt,
    required this.frontAxle,
    required this.rearAxle,
    this.wheel = .33,
    this.clearance = .20,
    this.windshield = (0, 0),
    this.rearGlass = (0, 0),
    this.sideGlass = (0, 0),
    this.pillars = const [],
    this.doors = const [],
    this.roofWidth = .77,
    this.noseTaper = .16,
    this.tailTaper = .12,
    this.taperLength = .9,
    this.cladding = false,
    this.roofRails = false,
    this.bed,
    this.cockpit,
    this.cargo,
    this.spoiler = false,
    this.boxy = false,
    this.mirror,
  });

  final double length;
  final double width;
  final List<ShapePoint> top;
  final List<ShapePoint> belt;
  final double frontAxle;
  final double rearAxle;
  final double wheel;
  final double clearance;
  final ShapePoint windshield;
  final ShapePoint rearGlass;
  final ShapePoint sideGlass;
  final List<double> pillars;
  final List<double> doors;
  final double roofWidth;
  final double noseTaper;
  final double tailTaper;
  final double taperLength;
  final bool cladding;
  final bool roofRails;

  /// صندوق بيك أب مكشوف.
  final ShapePoint? bed;

  /// مقصورة مكشوفة (كابريوليه/رودستر) بصفّي مقاعد أو صف.
  final ({ShapePoint range, List<double> seats, double frame})? cockpit;

  /// صندوق شحن منفصل خلف الكابينة: (بداية، نهاية) وارتفاعه.
  final ({ShapePoint range, double height})? cargo;
  final bool spoiler;
  final bool boxy;
  final double? mirror;
}

const Map<VehicleBodyType, VehicleShape> vehicleShapes = {
  VehicleBodyType.sedan: VehicleShape(
    length: 4.72,
    width: 1.84,
    top: [
      (0, .70), (.12, .78), (.6, .90), (1.28, .985), //
      (2.12, 1.40), (2.7, 1.46), (3.25, 1.42), (4.06, 1.10), (4.5, 1.075),
      (4.72, 1.0),
    ],
    belt: [
      (0, .66),
      (.5, .80),
      (1.3, .92),
      (2.6, .955),
      (4.1, 1.0),
      (4.72, .94)
    ],
    frontAxle: .93,
    rearAxle: 3.72,
    windshield: (1.32, 2.10),
    rearGlass: (3.34, 4.02),
    sideGlass: (1.48, 3.80),
    pillars: [2.50, 3.40],
    doors: [1.46, 2.50, 3.42],
    mirror: 1.66,
  ),
  VehicleBodyType.hatchback: VehicleShape(
    length: 4.05,
    width: 1.78,
    top: [
      (0, .72), (.1, .80), (.5, .93), (1.02, 1.02), //
      (1.78, 1.42), (2.4, 1.49), (3.3, 1.45), (3.62, 1.40), (3.95, 1.02),
      (4.05, .92),
    ],
    belt: [
      (0, .68),
      (.5, .84),
      (1.1, .95),
      (2.4, .98),
      (3.6, 1.04),
      (4.05, .88)
    ],
    frontAxle: .82,
    rearAxle: 3.36,
    windshield: (1.06, 1.76),
    rearGlass: (3.62, 3.90),
    sideGlass: (1.22, 3.52),
    pillars: [2.16, 3.02],
    doors: [1.18, 2.16, 3.02],
    spoiler: true,
    mirror: 1.40,
  ),
  VehicleBodyType.liftback: VehicleShape(
    length: 4.75,
    width: 1.85,
    top: [
      (0, .68), (.12, .76), (.6, .88), (1.25, .97), //
      (2.1, 1.38), (2.65, 1.44), (3.2, 1.40), (4.3, 1.12), (4.6, 1.06),
      (4.75, .96),
    ],
    belt: [
      (0, .64),
      (.5, .79),
      (1.3, .91),
      (2.6, .94),
      (4.2, 1.02),
      (4.75, .92)
    ],
    frontAxle: .9,
    rearAxle: 3.78,
    windshield: (1.29, 2.08),
    rearGlass: (3.36, 4.26),
    sideGlass: (1.46, 3.92),
    pillars: [2.50, 3.42],
    doors: [1.44, 2.50, 3.42],
    mirror: 1.64,
  ),
  VehicleBodyType.wagon: VehicleShape(
    length: 4.75,
    width: 1.84,
    top: [
      (0, .70), (.12, .78), (.6, .90), (1.28, .985), //
      (2.1, 1.40), (2.7, 1.47), (3.9, 1.45), (4.3, 1.40), (4.66, 1.02),
      (4.75, .94),
    ],
    belt: [
      (0, .66),
      (.5, .80),
      (1.3, .92),
      (2.6, .955),
      (4.3, 1.0),
      (4.75, .90)
    ],
    frontAxle: .93,
    rearAxle: 3.74,
    windshield: (1.32, 2.08),
    rearGlass: (4.32, 4.62),
    sideGlass: (1.48, 4.28),
    pillars: [2.48, 3.40],
    doors: [1.46, 2.48, 3.42],
    roofRails: true,
    mirror: 1.66,
  ),
  VehicleBodyType.coupe: VehicleShape(
    length: 4.55,
    width: 1.88,
    top: [
      (0, .62), (.12, .70), (.7, .84), (1.45, .93), //
      (2.25, 1.30), (2.7, 1.345), (3.1, 1.31), (3.98, 1.03), (4.35, 1.01),
      (4.55, .92),
    ],
    belt: [
      (0, .58),
      (.6, .75),
      (1.5, .87),
      (2.7, .90),
      (3.9, .98),
      (4.55, .88)
    ],
    frontAxle: .9,
    rearAxle: 3.58,
    wheel: .35,
    clearance: .15,
    windshield: (1.49, 2.22),
    rearGlass: (3.22, 3.94),
    sideGlass: (1.64, 3.46),
    pillars: [2.86],
    doors: [1.58, 2.90],
    roofWidth: .72,
    mirror: 1.82,
  ),
  VehicleBodyType.convertible: VehicleShape(
    length: 4.55,
    width: 1.86,
    top: [
      (0, .64), (.12, .72), (.7, .86), (1.45, .95), //
      (1.6, .95), (3.4, .96), (3.6, 1.0), (4.35, .99), (4.55, .90),
    ],
    belt: [
      (0, .60),
      (.6, .78),
      (1.5, .90),
      (2.7, .92),
      (3.8, .96),
      (4.55, .86)
    ],
    frontAxle: .9,
    rearAxle: 3.6,
    wheel: .34,
    clearance: .16,
    cockpit: (range: (1.66, 3.36), seats: [2.35, 3.0], frame: 1.36),
    doors: [1.60, 2.86],
    mirror: 1.84,
  ),
  VehicleBodyType.roadster: VehicleShape(
    length: 4.0,
    width: 1.76,
    top: [
      (0, .58), (.12, .66), (.7, .80), (1.5, .89), //
      (1.65, .89), (2.7, .92), (2.9, .98), (3.75, .93), (4.0, .82),
    ],
    belt: [(0, .54), (.6, .72), (1.5, .84), (2.6, .86), (3.3, .90), (4.0, .78)],
    frontAxle: .82,
    rearAxle: 3.14,
    wheel: .32,
    clearance: .14,
    cockpit: (range: (1.72, 2.66), seats: [2.34], frame: 1.24),
    doors: [1.64, 2.66],
    mirror: 1.86,
  ),
  VehicleBodyType.crossover: VehicleShape(
    length: 4.5,
    width: 1.86,
    top: [
      (0, .84), (.1, .93), (.55, 1.05), (1.12, 1.13), //
      (1.9, 1.56), (2.5, 1.64), (3.5, 1.60), (3.9, 1.53), (4.34, 1.14),
      (4.5, 1.02),
    ],
    belt: [
      (0, .80),
      (.5, .96),
      (1.2, 1.07),
      (2.5, 1.10),
      (3.9, 1.19),
      (4.5, .98)
    ],
    frontAxle: .88,
    rearAxle: 3.58,
    wheel: .37,
    clearance: .25,
    windshield: (1.16, 1.88),
    rearGlass: (3.92, 4.28),
    sideGlass: (1.34, 3.80),
    pillars: [2.36, 3.26],
    doors: [1.30, 2.36, 3.26],
    cladding: true,
    roofRails: true,
    spoiler: true,
    mirror: 1.52,
  ),
  VehicleBodyType.suv: VehicleShape(
    length: 4.9,
    width: 1.96,
    top: [
      (0, 1.0), (.08, 1.09), (.5, 1.16), (1.3, 1.21), //
      (1.95, 1.72), (2.4, 1.82), (4.2, 1.80), (4.62, 1.74), (4.84, 1.2),
      (4.9, 1.08),
    ],
    belt: [
      (0, .95),
      (.5, 1.09),
      (1.3, 1.16),
      (2.5, 1.18),
      (4.6, 1.20),
      (4.9, 1.04)
    ],
    frontAxle: .92,
    rearAxle: 3.78,
    wheel: .40,
    clearance: .29,
    windshield: (1.34, 1.93),
    rearGlass: (4.64, 4.80),
    sideGlass: (1.48, 4.54),
    pillars: [2.50, 3.46],
    doors: [1.46, 2.50, 3.46],
    roofWidth: .83,
    noseTaper: .10,
    tailTaper: .07,
    taperLength: .6,
    cladding: true,
    roofRails: true,
    mirror: 1.68,
  ),
  VehicleBodyType.pickup: VehicleShape(
    length: 5.35,
    width: 1.92,
    top: [
      (0, 1.0), (.08, 1.08), (.5, 1.14), (1.3, 1.19), //
      (1.95, 1.70), (2.35, 1.79), (3.3, 1.76), (3.46, 1.70), (3.56, 1.12),
      (3.6, 1.10), (5.35, 1.10),
    ],
    belt: [
      (0, .95), (.5, 1.07), (1.3, 1.13), (3.4, 1.13), (3.6, 1.10), //
      (5.35, 1.09),
    ],
    frontAxle: .95,
    rearAxle: 4.18,
    wheel: .40,
    clearance: .32,
    windshield: (1.34, 1.93),
    rearGlass: (3.47, 3.55),
    sideGlass: (1.48, 3.36),
    pillars: [2.46],
    doors: [1.46, 2.46, 3.42],
    roofWidth: .82,
    noseTaper: .09,
    tailTaper: .02,
    taperLength: .6,
    cladding: true,
    bed: (3.68, 5.27),
    mirror: 1.68,
  ),
  VehicleBodyType.minivan: VehicleShape(
    length: 4.95,
    width: 1.94,
    top: [
      (0, .84), (.1, .94), (.5, 1.06), (.98, 1.16), //
      (2.0, 1.68), (2.6, 1.76), (4.2, 1.74), (4.6, 1.68), (4.88, 1.1),
      (4.95, .98),
    ],
    belt: [
      (0, .80),
      (.5, .97),
      (1.1, 1.06),
      (2.5, 1.09),
      (4.6, 1.12),
      (4.95, .94)
    ],
    frontAxle: .92,
    rearAxle: 3.94,
    wheel: .35,
    clearance: .20,
    windshield: (1.04, 1.98),
    rearGlass: (4.62, 4.82),
    sideGlass: (1.24, 4.52),
    pillars: [2.44, 3.56],
    doors: [1.52, 2.44, 3.56],
    roofWidth: .83,
    mirror: 1.50,
  ),
  VehicleBodyType.van: VehicleShape(
    length: 5.4,
    width: 2.02,
    top: [
      (0, 1.0), (.1, 1.10), (.5, 1.22), (.86, 1.32), //
      (1.6, 2.10), (2.0, 2.26), (4.9, 2.27), (5.28, 2.24), (5.38, 2.1),
      (5.4, 1.3),
    ],
    belt: [
      (0, .96),
      (.5, 1.14),
      (1.0, 1.24),
      (2.2, 1.27),
      (5.3, 1.27),
      (5.4, 1.2)
    ],
    frontAxle: .98,
    rearAxle: 4.32,
    wheel: .36,
    clearance: .24,
    windshield: (.92, 1.58),
    sideGlass: (1.12, 2.28),
    doors: [1.26, 2.36, 3.56],
    roofWidth: .88,
    noseTaper: .12,
    tailTaper: .03,
    taperLength: .6,
    boxy: true,
    mirror: 1.34,
  ),
  VehicleBodyType.truck: VehicleShape(
    length: 6.4,
    width: 2.12,
    top: [
      (0, 1.24), (.06, 1.36), (.12, 1.42), (.46, 2.14), //
      (.72, 2.30), (1.6, 2.32), (1.74, 2.26), (1.78, 1.0), (1.84, .86),
      (6.4, .84),
    ],
    belt: [(0, 1.18), (.14, 1.34), (1.7, 1.36), (1.8, .84), (6.4, .80)],
    frontAxle: 1.0,
    rearAxle: 4.9,
    wheel: .42,
    clearance: .44,
    windshield: (.13, .45),
    sideGlass: (.34, 1.46),
    doors: [.42, 1.60],
    roofWidth: .90,
    noseTaper: .06,
    tailTaper: 0,
    taperLength: .4,
    cargo: (range: (1.92, 6.42), height: 2.78),
    boxy: true,
    mirror: .46,
  ),
  VehicleBodyType.bus: VehicleShape(
    length: 8.6,
    width: 2.36,
    top: [
      (0, 1.34), (.05, 1.44), (.1, 1.5), (.3, 2.56), //
      (.6, 2.86), (8.2, 2.86), (8.48, 2.74), (8.58, 1.6), (8.6, 1.4),
    ],
    belt: [(0, 1.28), (.12, 1.42), (8.4, 1.42), (8.6, 1.32)],
    frontAxle: 1.9,
    rearAxle: 6.4,
    wheel: .46,
    clearance: .34,
    windshield: (.11, .34),
    rearGlass: (8.49, 8.57),
    sideGlass: (.34, 8.2),
    pillars: [1.3, 2.7, 4.1, 5.5, 6.9],
    doors: [.40, 1.3],
    roofWidth: .92,
    noseTaper: .06,
    tailTaper: .04,
    taperLength: .5,
    boxy: true,
    mirror: .30,
  ),
};

/// استيفاء ناعم بلا تجاوز (monotone cubic) بين نقاط الخط.
double curveAt(List<ShapePoint> points, double x) {
  if (x <= points.first.$1) return points.first.$2;
  if (x >= points.last.$1) return points.last.$2;
  var i = 0;
  while (points[i + 1].$1 < x) {
    i++;
  }
  double slope(int k) =>
      (points[k + 1].$2 - points[k].$2) / (points[k + 1].$1 - points[k].$1);
  double tangent(int k) {
    if (k == 0) return slope(0);
    if (k == points.length - 1) return slope(k - 1);
    final a = slope(k - 1), b = slope(k);
    return a * b <= 0 ? 0 : 2 * a * b / (a + b);
  }

  final (x0, y0) = points[i];
  final (x1, y1) = points[i + 1];
  final h = x1 - x0, t = (x - x0) / h;
  final t2 = t * t, t3 = t2 * t;
  return y0 * (2 * t3 - 3 * t2 + 1) +
      tangent(i) * h * (t3 - 2 * t2 + t) +
      y1 * (3 * t2 - 2 * t3) +
      tangent(i + 1) * h * (t3 - t2);
}

double mix(double a, double b, double t) => a + (b - a) * t;

ShapeVector unitVector(ShapeVector v) {
  final l = math.sqrt(v.$1 * v.$1 + v.$2 * v.$2 + v.$3 * v.$3);
  return l == 0 ? v : (v.$1 / l, v.$2 / l, v.$3 / l);
}

/// سطح هيكل واحد: عرضه وخط سقفه وقوس عجلاته ومقطعه عند أي مسافة.
class VehicleSurface {
  const VehicleSurface(this.shape);

  final VehicleShape shape;

  // ---- المقطع العرضي ----

  double get archRadius => shape.wheel + .065;

  double halfWidth(double x) {
    final s = shape;
    final nose = (1 - x / s.taperLength).clamp(0.0, 1.0);
    final tail = (1 - (s.length - x) / s.taperLength).clamp(0.0, 1.0);
    return s.width /
        2 *
        (1 -
            s.noseTaper * nose * nose -
            s.tailTaper * tail * tail -
            (s.boxy ? .05 : .085) * _corner(math.min(x, s.length - x)));
  }

  /// استدارة زاوية المصد في آخر 24 سم.
  double _corner(double fromEnd) {
    final t = (1 - fromEnd / .24).clamp(0.0, 1.0);
    return t * t;
  }

  double arch(double x) {
    var z = 0.0;
    for (final axle in [shape.frontAxle, shape.rearAxle]) {
      final d = x - axle, r = archRadius;
      if (d.abs() < r) z = math.max(z, shape.wheel + math.sqrt(r * r - d * d));
    }
    return z;
  }

  double top(double x) => curveAt(shape.top, x);
  double belt(double x) => math.min(curveAt(shape.belt, x), top(x) - .025);

  double floorAt(double x) {
    // ارتفاع طفيف للقاع عند الطرفين (زاوية الاقتراب).
    final ends = math.max(0.0, 1 - math.min(x, shape.length - x) / .55);
    return shape.clearance + .06 * ends * ends;
  }

  /// منحنى الباب من العتبة إلى الكتف، قبل قص أقواس العجلات.
  List<ShapePoint> doorCurve(double x) {
    final w = halfWidth(x), low = floorAt(x), b = belt(x), h = b - low;
    return [
      (w * .84, low),
      (w * .955, low + .05),
      (w * .995, low + h * .30),
      (w, low + h * .55),
      (w * .992, low + h * .76),
      (w * .965, b),
    ];
  }

  double doorY(double x, double z) {
    final door = doorCurve(x);
    if (z <= door.first.$2) return door.first.$1;
    for (var i = 0; i + 1 < door.length; i++) {
      final (y0, z0) = door[i];
      final (y1, z1) = door[i + 1];
      if (z <= z1) return mix(y0, y1, (z - z0) / (z1 - z0));
    }
    return door.last.$1;
  }

  /// اتجاه سطح الباب محسوباً من منحناه لا من المثلثات: قوس العجلة يغيّر
  /// شكل المثلثات فقط، فلا يظهر تموّج في الإضاءة حوله.
  ShapeVector doorNormal(double x, double z) {
    final lo = floorAt(x) + .10, hi = belt(x) - .02;
    final at = z.clamp(math.min(lo, hi), hi);
    final slope = (doorY(x, math.min(at + .11, belt(x))) -
            doorY(x, math.max(at - .11, floorAt(x) + .04))) /
        (math.min(at + .11, belt(x)) - math.max(at - .11, floorAt(x) + .04));
    final a = math.max(0.0, x - .06), b = math.min(shape.length, x + .06);
    final along = (halfWidth(b) - halfWidth(a)) / (b - a);
    return unitVector((-along, 1, -slope));
  }

  /// نقاط نصف المقطع عند [x] من أسفل المنتصف إلى أعلاه (Y ≥ 0).
  ///
  /// الفهارس: 0 القاع، 1-2 العتبة، 3-5 الباب، 6 الكتف، 7-9 الزجاج الجانبي،
  /// 10 حافة السقف، 11-13 السقف/غطاء المحرك.
  List<ShapePoint> section(double x) {
    final s = shape;
    final w = halfWidth(x), t = top(x), b = belt(x), open = arch(x);
    final low = floorAt(x);
    final cabin = ((t - b) / (s.boxy ? .5 : .42)).clamp(0.0, 1.0);
    final smooth = cabin * cabin * (3 - 2 * cabin);
    final roof = mix(w * .90, s.width / 2 * s.roofWidth, smooth);
    final railZ = t - mix(.012, .075, smooth);
    final edge = roof - mix(.02, .075, smooth);
    final shoulder = w * .965;
    final door = doorCurve(x);
    // فوق العجلة ترتفع حافة الباب السفلى على منحنى الباب نفسه، فلا يتموّج
    // السطح حول القوس.
    ShapePoint lifted(ShapePoint p) {
      if (p.$2 >= open) return p;
      for (var i = 0; i + 1 < door.length; i++) {
        final (y0, z0) = door[i];
        final (y1, z1) = door[i + 1];
        if (open <= z1) return (mix(y0, y1, (open - z0) / (z1 - z0)), open);
      }
      return (shoulder, b);
    }

    return [
      (0, low),
      (w * .84, math.max(low, open)),
      for (final p in door.skip(1)) lifted(p),
      (mix(shoulder, roof, .36), mix(b, railZ, .36)),
      (mix(shoulder, roof, .70), mix(b, railZ, .70)),
      (roof, railZ),
      (edge, t - mix(.004, .022, smooth)),
      (edge * .70, t + .012),
      (edge * .36, t + .022),
      (0, t + .026),
    ];
  }

  /// نقطة على سطح الجانب عند [x] بين حلقتين، مزاحة للخارج [out].
  ShapeVector side(double x, double ring, int sign, [double out = .006]) {
    final p = section(x);
    final i = ring.floor().clamp(0, p.length - 2);
    final f = ring - i;
    return (
      x,
      sign * (mix(p[i].$1, p[i + 1].$1, f) + out),
      mix(p[i].$2, p[i + 1].$2, f),
    );
  }
}
