/// يصنع نماذج المرآب الافتراضي (GLB) وفهرسها من أشكال الهياكل.
///
///     dart run tool/virtual_garage/build_models.dart
///
/// المخرجات: `assets/virtual_garage/models/<body>.glb` و
/// `assets/virtual_garage/library.json`. النماذج عمل أصلي لهذا المشروع: لا
/// ملفات من جهة أخرى، ولا علامات تجارية، ولا تمثل موديلاً حقيقياً.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/widgets/vehicle_3d/vehicle_shape.dart';

import 'glb_writer.dart';

const String _copyright =
    'DriveScope original procedural model. Generic body type, not a real car.';
const String _version = '1.1.0';

const List<GlbMaterial> _materials = [
  GlbMaterial('paint', (.52, .55, .58),
      metallic: .35, roughness: .32, clearcoat: 1, doubleSided: true),
  GlbMaterial('glass', (.02, .025, .03), roughness: .04, alpha: .55),
  GlbMaterial('black_trim', (.018, .019, .021),
      roughness: .55, doubleSided: true),
  GlbMaterial('seam', (.004, .004, .005), roughness: .9, doubleSided: true),
  GlbMaterial('chrome', (.78, .79, .80), metallic: 1, roughness: .16),
  GlbMaterial('rubber', (.016, .016, .017), roughness: .88),
  GlbMaterial('rim', (.60, .61, .63), metallic: .9, roughness: .28),
  GlbMaterial('rim_inner', (.03, .03, .033), metallic: .6, roughness: .6),
  GlbMaterial('brake', (.36, .36, .37), metallic: .9, roughness: .42),
  GlbMaterial('headlight', (.80, .83, .86),
      roughness: .08, clearcoat: 1, doubleSided: true),
  GlbMaterial('taillight', (.42, .01, .012),
      roughness: .12, clearcoat: 1, doubleSided: true),
  GlbMaterial('turn_left', (.30, .29, .28),
      roughness: .14, clearcoat: 1, doubleSided: true),
  GlbMaterial('turn_right', (.30, .29, .28),
      roughness: .14, clearcoat: 1, doubleSided: true),
  GlbMaterial('plate', (.05, .05, .055), roughness: .4, doubleSided: true),
  GlbMaterial('cargo', (.74, .75, .76), roughness: .45),
  GlbMaterial('interior', (.045, .046, .05), roughness: .82, doubleSided: true),
  GlbMaterial('seat', (.07, .068, .066), roughness: .7),
  GlbMaterial('dashboard', (.03, .031, .034), roughness: .7),
  GlbMaterial('display', (.01, .03, .05),
      roughness: .1, emissive: (.02, .09, .13)),
  GlbMaterial('underbody', (.006, .006, .007), roughness: 1, doubleSided: true),
  GlbMaterial('engine', (.10, .105, .115), metallic: .4, roughness: .5),
];

/// أين تنفصل أجزاء كل هيكل. الغائب لا يُصنع، فلا يظهر زره في التطبيق.
class _Openings {
  const _Openings(
      {this.hood, this.trunk, this.tailgate = false, this.doors = 0});

  final ShapePoint? hood;
  final ShapePoint? trunk;
  final bool tailgate;

  /// عدد الأبواب في كل جهة.
  final int doors;
}

_Openings _openingsFor(VehicleBodyType type, VehicleShape s) {
  final cowl = s.cockpit != null ? s.cockpit!.range.$1 : s.windshield.$1;
  return switch (type) {
    VehicleBodyType.truck => const _Openings(doors: 1),
    VehicleBodyType.bus => const _Openings(),
    VehicleBodyType.van => _Openings(hood: (.16, cowl - .05), doors: 1),
    VehicleBodyType.pickup => _Openings(hood: (.16, cowl - .05), doors: 2),
    VehicleBodyType.sedan || VehicleBodyType.coupe => _Openings(
        hood: (.16, cowl - .05),
        trunk: (s.rearGlass.$2 + .05, s.length - .07),
        doors: s.doors.length - 1,
      ),
    VehicleBodyType.convertible || VehicleBodyType.roadster => _Openings(
        hood: (.16, cowl - .05),
        trunk: (s.cockpit!.range.$2 + .26, s.length - .07),
        doors: 1,
      ),
    _ => _Openings(
        hood: (.16, cowl - .05), tailgate: true, doors: s.doors.length - 1),
  };
}

class _Panel {
  _Panel(this.name, this.node, this.pivot);

  final String name;
  final GlbNode node;

  /// موضع المفصل بإحداثيات glTF؛ رؤوس الجزء نسبة إليه.
  final V3 pivot;
}

class _ModelBuilder {
  _ModelBuilder(this.type, this.shape)
      : surface = VehicleSurface(shape),
        openings = _openingsFor(type, shape);

  final VehicleBodyType type;
  final VehicleShape shape;
  final VehicleSurface surface;
  final _Openings openings;

  final GlbMesh body = GlbMesh();
  final Map<String, _Panel> panels = {};
  final List<GlbHinge> hinges = [];
  late final GlbNode root;

  /// (مسافة عن المقدمة، جانب، ارتفاع) ← إحداثيات glTF.
  V3 at(double x, double y, double z) => (y, z, shape.length / 2 - x);
  V3 direction(double x, double y, double z) => (y, z, -x);

  V3 local(String? part, V3 point) =>
      part == null ? point : sub(point, panels[part]!.pivot);
  GlbMesh meshOf(String? part) =>
      part == null ? body : panels[part]!.node.mesh!;

  double get cowl =>
      shape.cockpit != null ? shape.cockpit!.range.$1 : shape.windshield.$1;

  /// نهاية المقصورة (للأرضية والمقاعد).
  double get cabinEnd {
    final s = shape;
    if (s.cockpit != null) return s.cockpit!.range.$2;
    if (type == VehicleBodyType.van) return s.sideGlass.$2 + .12;
    if (s.rearGlass.$2 > 0) {
      return openings.tailgate ? s.length - .12 : s.rearGlass.$1 + .12;
    }
    return s.sideGlass.$2 + .1;
  }

  double get floorZ => shape.clearance + (shape.boxy ? .16 : .10);

  // ---------------- السطح ----------------

  static const List<double> _doorLines = [
    0, .07, .15, .23, .30, .40, .50, .60, .68, .76, .88, 1, //
  ];

  /// نقطة على الباب عند خط [v] (كسر من الارتفاع)، مرفوعة فوق قوس العجلة.
  (V3, V3) sidePoint(double x, double v, int sign, [double out = 0]) {
    final low = surface.floorAt(x);
    final z = math.max(mix(low, surface.belt(x), v), surface.arch(x));
    final clamped = math.min(z, surface.belt(x));
    final (nx, ny, nz) = surface.doorNormal(x, clamped);
    final y = surface.doorY(x, clamped);
    return (
      at(x + nx * out, sign * (y + ny * out), clamped + nz * out),
      direction(nx, sign * ny, nz),
    );
  }

  /// منحنى من الكتف إلى منتصف السقف: v من 0 (الكتف) إلى 1 (حافة السقف) هو
  /// الزجاج الجانبي، ومن 1 إلى 2 السقف أو غطاء المحرك.
  ShapePoint upperPoint(double x, double v) {
    final p = surface.section(x.clamp(0, shape.length).toDouble());
    if (v <= 1) {
      final bow = .010 * math.sin(math.pi * v);
      return (mix(p[6].$1, p[9].$1, v) + bow, mix(p[6].$2, p[9].$2, v));
    }
    // Catmull-Rom بين حافة الزجاج والمنتصف، متماثل عند المنتصف.
    final points = [
      p[8],
      p[9],
      p[10],
      p[11],
      p[12],
      p[13],
      (-p[12].$1, p[12].$2)
    ];
    final t = ((v - 1) * 4).clamp(0.0, 4.0);
    final i = math.min(3, t.floor());
    final f = t - i;
    double spline(double a, double b, double c, double d) =>
        .5 *
        (2 * b +
            (c - a) * f +
            (2 * a - 5 * b + 4 * c - d) * f * f +
            (3 * b - a - 3 * c + d) * f * f * f);
    final [a, b, c, d] = points.sublist(i, i + 4);
    return (
      math.max(0, spline(a.$1, b.$1, c.$1, d.$1)),
      spline(a.$2, b.$2, c.$2, d.$2),
    );
  }

  (V3, V3) upper(double x, double v, int sign, [double out = 0]) {
    const ex = .03, ev = .04;
    final (y, z) = upperPoint(x, v);
    final xa = math.max(0.0, x - ex), xb = math.min(shape.length, x + ex);
    final side = v < 1;
    final va = math.max(side ? 0.0 : 1.0, v - ev);
    final vb = math.min(side ? 1.0 : 2.0, v + ev);
    final (ya, za) = upperPoint(xa, v);
    final (yb, zb) = upperPoint(xb, v);
    final (yc, zc) = upperPoint(x, va);
    final (yd, zd) = upperPoint(x, vb);
    final along = (xb - xa, yb - ya, zb - za);
    final across = (0.0, yd - yc, zd - zc);
    var n = unitVector(cross(across, along));
    if (v >= 2) n = unitVector((n.$1, 0, n.$3));
    if (n.$3 < 0 || (n.$3.abs() < .02 && n.$2 < 0)) n = scale(n, -1);
    // الكتف في غطاء المحرك والصندوق: انتقال ناعم من الباب إلى الأعلى.
    final cabin = surface.top(x) - surface.belt(x);
    if (v < .35 && cabin < .16) {
      final door = surface.doorNormal(x, surface.belt(x));
      n = unitVector(add(scale(door, 1 - v / .35 * .6), n));
    }
    return (
      at(x + n.$1 * out, sign * (y + n.$2 * out), z + n.$3 * out),
      direction(n.$1, sign * n.$2, n.$3),
    );
  }

  List<double> _stations() {
    final s = shape;
    final exact = <double>{0, s.length};
    void range(ShapePoint? r) {
      if (r != null && r.$2 > r.$1) exact.addAll([r.$1, r.$2]);
    }

    for (final r in [
      s.windshield, s.rearGlass, s.sideGlass, s.bed, //
      s.cockpit?.range, openings.hood, openings.trunk,
    ]) {
      range(r);
    }
    for (final p in s.pillars) {
      exact.addAll([p - .03, p, p + .03]);
    }
    exact
      ..addAll(s.doors)
      ..addAll([.22, .30, s.length - .26]);
    for (final axle in [s.frontAxle, s.rearAxle]) {
      exact.addAll([axle - surface.archRadius, axle + surface.archRadius]);
    }
    final soft = <double>{
      .02,
      .05,
      .09,
      .14,
      s.length - .02,
      s.length - .05,
      s.length - .09,
      s.length - .14,
      s.length - .20
    };
    for (final axle in [s.frontAxle, s.rearAxle]) {
      for (var a = 1; a < 20; a++) {
        soft.add(axle - surface.archRadius * math.cos(math.pi * a / 20));
      }
    }
    final result = exact.where((x) => x >= 0 && x <= s.length).toList()..sort();
    for (final x in soft) {
      if (x > 0 && x < s.length && result.every((e) => (e - x).abs() > .014)) {
        result.add(x);
      }
    }
    result.sort();
    for (var i = 0; i + 1 < result.length; i++) {
      final gap = result[i + 1] - result[i];
      if (gap <= .09) continue;
      result.insert(i + 1, result[i] + gap / (gap / .085).ceil());
    }
    return [
      for (var i = 0; i < result.length; i++)
        if (i == 0 || result[i] - result[i - 1] > 1e-4) result[i],
    ];
  }

  String? _doorAt(double x, int sign) {
    final side = sign > 0 ? 'left' : 'right';
    for (var i = 0; i < openings.doors; i++) {
      if (x > shape.doors[i] && x < shape.doors[i + 1]) {
        return 'door_${i == 0 ? 'front' : 'rear'}_$side';
      }
    }
    return null;
  }

  static bool _in(ShapePoint? r, double x) => r != null && x > r.$1 && x < r.$2;

  (String, String?)? _sideCell(double x, double v, int sign) {
    final s = shape;
    if (s.cargo != null && x > s.cargo!.range.$1 - .14) {
      return ('black_trim', null);
    }
    if (v < .07 || (s.cladding && v < .23)) return ('black_trim', null);
    final turn = sign > 0 ? 'turn_left' : 'turn_right';
    if (v > .76 && !s.boxy) {
      if (x < .30) return (v < .88 ? turn : 'headlight', null);
      if (x > s.length - .26 && s.bed == null) {
        return (v < .88 ? turn : 'taillight', null);
      }
    }
    return ('paint', _doorAt(x, sign));
  }

  (String, String?)? _upperCell(double x, double v, int sign) {
    final s = shape;
    if (s.cargo != null && x > s.cargo!.range.$1 - .14) {
      return ('black_trim', null);
    }
    if (v < 1) {
      if (s.bed != null && _in(s.bed, x)) return ('black_trim', null);
      if (_in(s.sideGlass, x)) {
        final pillar = s.pillars.any((p) => (x - p).abs() < .03);
        return (pillar ? 'black_trim' : 'glass', _doorAt(x, sign));
      }
      return ('paint', null);
    }
    if (_in(s.cockpit?.range, x) || _in(s.bed, x)) return null;
    if (v > 1.25 && _in(s.windshield, x)) return ('glass', null);
    final gate = openings.tailgate && x > s.rearGlass.$1;
    if (v > 1.25 && _in(s.rearGlass, x)) {
      return ('glass', gate ? 'tailgate' : null);
    }
    if (v > 1.25 && gate) return ('paint', 'tailgate');
    if (v > 1.25 && _in(openings.hood, x)) return ('paint', 'hood');
    if (v > 1.25 && _in(openings.trunk, x)) return ('paint', 'trunk');
    return ('paint', null);
  }

  /// يرسم شبكة موزعة على أجزاء: كل خلية تذهب إلى مادتها وجزئها.
  void _surface(
    List<double> xs,
    List<double> vs,
    (V3, V3) Function(double x, double v) point,
    (String, String?)? Function(double x, double v) cell,
  ) {
    final parts = <String?>{};
    final table = [
      for (var i = 0; i + 1 < xs.length; i++)
        [
          for (var j = 0; j + 1 < vs.length; j++)
            () {
              final c = cell((xs[i] + xs[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2);
              if (c != null) parts.add(c.$2);
              return c;
            }(),
        ],
    ];
    for (final part in parts) {
      meshOf(part).grid(
        xs.length - 1,
        vs.length - 1,
        (i, j) {
          final (p, n) = point(xs[i], vs[j]);
          return (local(part, p), n);
        },
        (i, j) {
          final c = table[i][j];
          return c != null && c.$2 == part ? c.$1 : null;
        },
      );
    }
  }

  // ---------------- التجميع ----------------

  GlbNode build() {
    final s = shape;
    root = GlbNode('vehicle');
    final bodyNode = GlbNode('body', mesh: body);
    root.children.add(bodyNode);
    _createPanels();

    final xs = _stations();
    const upperLines = [
      0.0, .2, .4, .6, .8, 1.0, 1.12, 1.25, 1.4, 1.55, 1.7, 1.85, 2.0, //
    ];
    for (final sign in [1, -1]) {
      _surface(xs, _doorLines, (x, v) => sidePoint(x, v, sign),
          (x, v) => _sideCell(x, v, sign));
      _surface(xs, upperLines, (x, v) => upper(x, v, sign),
          (x, v) => _upperCell(x, v, sign));
    }
    _cap(front: true);
    _cap(front: false);
    _seams();
    _lining();
    _underbody();
    _engineBay();
    if (openings.trunk != null) _trunkWell();
    if (s.bed != null) _bed();
    if (s.cargo != null) _cargo();
    _cabin();
    _trim();
    _wheels();
    _anchors();
    return root;
  }

  void _createPanels() {
    void panel(String name, V3 pivot, V3 axis, double angle) {
      final node = GlbNode(name, mesh: GlbMesh(), translation: pivot);
      panels[name] = _Panel(name, node, pivot);
      root.children.add(node);
      hinges.add(GlbHinge(node, axis, angle));
    }

    for (var i = 0; i < openings.doors; i++) {
      final x = shape.doors[i];
      for (final sign in [1, -1]) {
        final z = surface.floorAt(x) + .3;
        panel(
          'door_${i == 0 ? 'front' : 'rear'}_${sign > 0 ? 'left' : 'right'}',
          at(x + .01, sign * (surface.doorY(x, z) - .03), z),
          (0, 1, 0),
          // الباب الأيسر (+X) يفتح للخارج بالدوران السالب حول Y.
          -sign * 1.08,
        );
      }
    }
    if (openings.hood case final hood?) {
      panel(
          'hood', at(hood.$2, 0, surface.top(hood.$2) - .02), (1, 0, 0), -.95);
    }
    if (openings.trunk case final trunk?) {
      panel('trunk', at(trunk.$1, 0, surface.top(trunk.$1) - .02), (1, 0, 0),
          1.05);
    }
    if (openings.tailgate) {
      final x = shape.rearGlass.$1;
      panel('tailgate', at(x, 0, surface.top(x) - .01), (1, 0, 0),
          type == VehicleBodyType.liftback ? .95 : 1.25);
    }
  }

  // ---------------- المقدمة والمؤخرة ----------------

  void _cap({required bool front}) {
    final s = shape;
    final end = front ? 0.0 : s.length;
    final low = surface.floorAt(end), high = surface.belt(end);
    final bulge = s.boxy ? .05 : .13;
    const rows = [
      0.0, .07, .16, .24, .34, .44, .55, .64, .74, .84, .92, 1.0, //
    ];
    const half = [0.0, .1, .2, .34, .48, .6, .7, .8, .9, .96, 1.0];
    final columns = [
      for (final t in half.reversed)
        if (t > 0) -t,
      ...half
    ];
    V3 position(double t, double f) {
      final z = mix(low, high, f);
      final y = t * surface.doorY(end, z);
      final out = bulge * (1 - t * t) * (1 - .25 * f) * (front ? -1 : 1);
      return (end + out, y, z);
    }

    (V3, V3) point(double t, double f) {
      final p = position(t, f);
      final a = position(math.max(-1, t - .04), f);
      final b = position(math.min(1, t + .04), f);
      final c = position(t, math.max(0, f - .06));
      final d = position(t, math.min(1, f + .06));
      var n = unitVector(cross(sub(b, a), sub(d, c)));
      if ((n.$1 > 0) == front) n = scale(n, -1);
      if (t.abs() > .9) {
        // زاوية المصد: تلتقي إضاءة الوجه بإضاءة الجانب.
        final side = surface.doorNormal(end, p.$3);
        final k = (t.abs() - .9) / .1;
        n = unitVector(add(n, scale((side.$1, side.$2 * t.sign, side.$3), k)));
      }
      return (at(p.$1, p.$2, p.$3), direction(n.$1, n.$2, n.$3));
    }

    (String, String?) cell(double t, double f) {
      final a = t.abs();
      final turn = t > 0 ? 'turn_left' : 'turn_right';
      if (front) {
        if (f < .07) return ('black_trim', null);
        // وجه حديث: مصباحان نحيفان، وتحتهما شريط الإشارة، وشبك داكن بينهما.
        if (f > .74 && f < .92 && a > .48) return ('headlight', null);
        if (f > .64 && f < .74 && a > .70) return (turn, null);
        if (f > .55 && f < .92 && a < .70) return ('black_trim', null);
        if (f > .16 && f < .34 && a < .20) return ('plate', null);
        if (f > .07 && f < .44 && a < .70) return ('black_trim', null);
        return ('paint', null);
      }
      if (s.cargo != null) return ('black_trim', null);
      final gate = openings.tailgate && f > .24 && a < .60 ? 'tailgate' : null;
      if (f < .16 || (s.cladding && f < .24)) return ('black_trim', null);
      if (f > .55 && f < .92 && a > (s.bed != null || s.boxy ? .80 : .60)) {
        return (f < .64 ? turn : 'taillight', null);
      }
      if (f > .44 && f < .64 && a < .20) return ('plate', gate);
      return ('paint', gate);
    }

    _surface(columns, rows, point, cell);

    // الشفة بين الوجه والسطح العلوي.
    double height(double y) {
      for (var i = 0; i < 24; i++) {
        final a = upperPoint(end, i / 12), b = upperPoint(end, (i + 1) / 12);
        if (y <= a.$1 && y >= b.$1) {
          final w = a.$1 - b.$1;
          return w < 1e-6 ? b.$2 : mix(b.$2, a.$2, (y - b.$1) / w);
        }
      }
      return upperPoint(end, y < .01 ? 2 : 0).$2;
    }

    _surface(columns, const [0, .5, 1], (t, k) {
      final base = position(t, 1);
      final y = t.abs() * surface.doorY(end, high);
      final p = (
        mix(base.$1, end, k),
        base.$2,
        mix(high, height(y), k),
      );
      final n = unitVector((front ? -1 + k * .7 : 1 - k * .7, 0, .3 + k));
      return (at(p.$1, p.$2, p.$3), direction(n.$1, n.$2, n.$3));
    },
        (t, k) => (
              s.cargo != null && !front ? 'black_trim' : 'paint',
              !front && openings.tailgate && t.abs() < .60 ? 'tailgate' : null
            ));

    if (front && !s.boxy) {
      // عدستان داخل كل مصباح.
      for (final t in [.67, .79]) {
        for (final sign in [1, -1]) {
          final p = position(sign * t, .83);
          final lens = GlbMesh()
            ..lathe('rim', const [(0, .034), (.010, .033), (.012, .027)], 20)
            ..lathe('display',
                const [(.010, .027), (.016, .018), (.018, .0005)], 20);
          root.children.add(GlbNode('lens',
              mesh: lens,
              translation: at(p.$1 - .004, p.$2, p.$3),
              rotationY: -math.pi / 2 + sign * .30));
        }
      }
    }
    if (front) {
      // أضلاع الشبك.
      for (final f in s.boxy ? [.64, .74, .84] : [.60, .66, .72, .78, .84]) {
        body.tube(
            'chrome',
            [
              for (final t in [-.46, -.3, -.15, 0.0, .15, .3, .46])
                () {
                  final p = position(t, f);
                  return at(p.$1 - .006, p.$2, p.$3);
                }(),
            ],
            .0055,
            sides: 6);
      }
    }
  }

  // ---------------- الفواصل ----------------

  void _seams() {
    final s = shape;
    void ribbon(List<(V3, V3)> path, [double width = .009]) {
      body.grid(path.length - 1, 1, (i, j) {
        final (p, n) = path[i];
        final t = sub(path[math.min(path.length - 1, i + 1)].$1,
            path[math.max(0, i - 1)].$1);
        final side = unitVector(cross(unitVector(t), n));
        return (add(p, scale(side, (j - .5) * width)), n);
      }, (_, __) => 'seam');
    }

    const out = .0025;
    for (final sign in [1, -1]) {
      if (openings.doors > 0) {
        final sill = s.cladding ? .23 : .07;
        for (final x in s.doors.take(openings.doors + 1)) {
          ribbon([
            for (var i = 0; i <= 14; i++)
              sidePoint(x, mix(sill, 1, i / 14), sign, out),
          ]);
        }
        final from = s.doors.first, to = s.doors[openings.doors];
        ribbon([
          for (var i = 0; i <= 24; i++)
            sidePoint(mix(from, to, i / 24), sill, sign, out),
        ]);
      } else if (type == VehicleBodyType.bus) {
        // باب الركاب مرسوم فقط (لا يفتح).
        for (final x in s.doors) {
          ribbon([
            for (var i = 0; i <= 14; i++)
              sidePoint(x, mix(.07, 1, i / 14), sign, out),
          ]);
        }
      }
      for (final r in [openings.hood, openings.trunk]) {
        if (r == null) continue;
        ribbon([
          for (var i = 0; i <= 18; i++)
            upper(mix(r.$1, r.$2, i / 18), 1.25, sign, out),
        ]);
        for (final x in [r.$1, r.$2]) {
          ribbon([
            for (var i = 0; i <= 12; i++)
              upper(x, mix(1.25, 2, i / 12), sign, out),
          ]);
        }
      }
    }
  }

  // ---------------- الداخل ----------------

  /// بطانة داخلية: لا يُرى لون الطلاء ولا الشارع من داخل المقصورة.
  void _lining() {
    final s = shape;
    final from = cowl + .02, to = cabinEnd;
    final xs = [
      for (final x in _stations())
        if (x >= from && x <= to) x
    ];
    if (xs.length < 2) return;
    (V3, V3) flip((V3, V3) p) => (p.$1, scale(p.$2, -1));
    for (final sign in [1, -1]) {
      _surface(xs, const [.07, .3, .55, .8, 1.0],
          (x, v) => flip(sidePoint(x, v, sign, -.055)), (x, v) {
        final door = _doorAt(x, sign);
        return ('interior', door);
      });
      if (s.cockpit != null) continue;
      _surface(xs, const [0, .5, 1, 1.12, 1.25, 1.5, 1.75, 2],
          (x, v) => flip(upper(x, v, sign, -.022)), (x, v) {
        final outside = _upperCell(x, v, sign);
        if (outside == null || outside.$1 == 'glass') return null;
        return ('interior', outside.$2);
      });
    }
    // حواف الأبواب بين الجلد الخارجي والبطانة.
    for (final sign in [1, -1]) {
      for (var i = 0; i < openings.doors; i++) {
        for (final x in [s.doors[i], s.doors[i + 1]]) {
          final inside = x == s.doors[i] ? x + 1e-3 : x - 1e-3;
          final part = _doorAt(inside, sign)!;
          const lines = [.07, .3, .55, .8, 1.0];
          final facing = direction(x == s.doors[i] ? -1 : 1, 0, 0);
          meshOf(part).grid(lines.length - 1, 1, (a, b) {
            final (p, _) =
                sidePoint(inside, lines[a], sign, b == 0 ? 0 : -.055);
            return (local(part, p), facing);
          }, (_, __) => 'black_trim');
        }
        // مسند الذراع.
        final middle = (s.doors[i] + s.doors[i + 1]) / 2;
        final part = _doorAt(middle, sign)!;
        final (p, _) = sidePoint(middle, .66, sign, -.085);
        meshOf(part)
            .pad('dashboard', local(part, p), (.07, .07, .46), radius: .025);
      }
    }
  }

  void _underbody() {
    final s = shape;
    final xs = [for (final x in _stations()) x];
    body.grid(xs.length - 1, 2, (i, j) {
      final x = xs[i];
      final z = math.max(surface.floorAt(x), surface.arch(x) > 0 ? 0 : 0);
      final y = surface.halfWidth(x) * .85 * (j - 1);
      return (at(x, y, z.toDouble()), (0, -1, 0));
    }, (_, __) => 'underbody');
    // تجاويف العجلات.
    for (final axle in [s.frontAxle, s.rearAxle]) {
      for (final sign in [1, -1]) {
        final outer = surface.halfWidth(axle) - .012;
        final inner = outer - .30, r = surface.archRadius;
        const n = 20;
        V3 rim(int i, double y) {
          final a = math.pi * 1.16 * i / n - math.pi * .08;
          return at(
            axle - r * math.cos(a),
            sign * y,
            math.max(surface.floorAt(axle), s.wheel + r * math.sin(a)),
          );
        }

        body.grid(n, 1, (i, j) {
          final p = rim(i, j == 0 ? inner : outer);
          final c = at(axle, sign * (j == 0 ? inner : outer), s.wheel);
          return (p, unitVector(sub(c, p)));
        }, (_, __) => 'underbody');
        body.grid(n, 1, (i, j) {
          final c = at(axle, sign * inner,
              math.max(surface.floorAt(axle), s.wheel * .6));
          return (j == 0 ? c : rim(i, inner), (sign * 1.0, 0, 0));
        }, (_, __) => 'underbody');
      }
    }
    // فاصل المحرك وأرضية المقصورة.
    final w = surface.halfWidth(cowl + .3) - .07;
    final fire = cowl + .04;
    body
      ..quad(
          'interior',
          at(fire, -w, floorZ),
          at(fire, w, floorZ),
          at(fire, w, surface.belt(fire) - .02),
          at(fire, -w, surface.belt(fire) - .02),
          direction(1, 0, 0))
      ..quad('interior', at(fire, -w, floorZ), at(fire, w, floorZ),
          at(cabinEnd, w, floorZ), at(cabinEnd, -w, floorZ), (0, 1, 0));
    if (!openings.tailgate) {
      final z = surface.belt(cabinEnd) - .03;
      body.quad('interior', at(cabinEnd, -w, floorZ), at(cabinEnd, w, floorZ),
          at(cabinEnd, w, z), at(cabinEnd, -w, z), direction(-1, 0, 0));
      if (s.cockpit == null && s.rearGlass.$2 > 0 && s.bed == null) {
        // الرف خلف المقعد الخلفي.
        final back = s.rearGlass.$2 - .02;
        body.quad(
            'interior',
            at(cabinEnd, -w, z),
            at(cabinEnd, w, z),
            at(back, w * .94, surface.belt(back) - .03),
            at(back, -w * .94, surface.belt(back) - .03),
            (0, 1, 0));
      }
    }
  }

  void _engineBay() {
    final hood = openings.hood;
    if (hood == null) return;
    final s = shape;
    final base = s.clearance + .16;
    final roof = surface.top(hood.$1 + .35) - .10;
    final room = hood.$2 - .30;
    final w = surface.halfWidth(s.frontAxle) - .40;
    final mesh = GlbMesh();
    V3 p(double x, double y, double z) => at(x, y, z);
    final middle = .24 + room * .52;
    final h = roof - base;
    mesh
      ..pad('engine', p(middle, 0, base + h * .40),
          (w * 1.1, h * .78, room * .50),
          radius: .05)
      ..pad('black_trim', p(middle, 0, base + h * .86),
          (w * .92, h * .16, room * .46),
          radius: .04)
      ..pad('underbody', p(.24, 0, base + h * .40), (w * 1.7, h * .74, .05),
          radius: .01)
      ..pad('black_trim', p(hood.$2 - .22, w * .98, base + h * .58),
          (.24, .20, .18),
          radius: .015)
      ..pad('chrome', p(hood.$2 - .17, w * .98, base + h * .58 + .108),
          (.03, .02, .03),
          radius: .008)
      ..pad('taillight', p(hood.$2 - .27, w * .98, base + h * .58 + .108),
          (.03, .02, .03),
          radius: .008)
      ..pad(
          'plate', p(hood.$2 - .20, -w * 1.0, base + h * .62), (.16, .14, .14),
          radius: .03)
      ..pad('black_trim', p(.44, -w * .85, base + h * .60), (.26, .18, .24),
          radius: .03)
      ..tube(
          'black_trim',
          [
            p(.30, w * .55, base + h * .80),
            p(.42, w * .62, base + h * .90),
            p(middle - room * .22, w * .42, base + h * .84),
          ],
          .028);
    root.children.add(GlbNode('engine', mesh: mesh));
  }

  void _trunkWell() {
    final (a, b) = openings.trunk!;
    final w = surface.halfWidth((a + b) / 2) - .16;
    final z = shape.clearance + .20;
    final from = cabinEnd + .02, to = b + .01;
    final top = surface.top(a) - .07;
    body
      ..quad('interior', at(from, -w, z), at(from, w, z), at(to, w, z),
          at(to, -w, z), (0, 1, 0))
      ..quad(
          'interior',
          at(to, -w, z),
          at(to, w, z),
          at(to, w, surface.belt(to) - .02),
          at(to, -w, surface.belt(to) - .02),
          direction(-1, 0, 0));
    for (final sign in [1, -1]) {
      body.quad(
          'interior',
          at(from, sign * w, z),
          at(to, sign * w, z),
          at(to, sign * w, surface.belt(to) - .02),
          at(from, sign * w, top),
          (-sign * 1.0, 0, 0));
    }
  }

  void _bed() {
    final (a, b) = shape.bed!;
    final w = surface.halfWidth(a) - .11;
    final z = shape.wheel + surface.archRadius + .03;
    final top = surface.belt((a + b) / 2) + .01;
    body
      ..quad('black_trim', at(a, -w, z), at(a, w, z), at(b, w, z), at(b, -w, z),
          (0, 1, 0))
      ..quad('black_trim', at(a, -w, z), at(a, w, z), at(a, w, top),
          at(a, -w, top), direction(1, 0, 0))
      ..quad('black_trim', at(b, -w, z), at(b, w, z), at(b, w, top),
          at(b, -w, top), direction(-1, 0, 0));
    for (final sign in [1, -1]) {
      body.quad('black_trim', at(a, sign * w, z), at(b, sign * w, z),
          at(b, sign * w, top), at(a, sign * w, top), (-sign * 1.0, 0, 0));
      body.pad('black_trim', at((a + b) / 2, sign * (w + .045), top + .005),
          (.13, .035, b - a + .08),
          radius: .015);
    }
    body.pad('black_trim', at(b + .03, 0, top + .005), (w * 2, .035, .09),
        radius: .015);
  }

  void _cargo() {
    final cargo = shape.cargo!;
    final (a, b) = cargo.range;
    body.pad('cargo', at((a + b) / 2, 0, (cargo.height + .92) / 2),
        (shape.width + .06, cargo.height - .92, b - a),
        radius: .03);
    for (final sign in [1, -1]) {
      body.pad(
          'taillight', at(b, sign * shape.width * .38, .76), (.26, .10, .04),
          radius: .012);
    }
  }

  void _cabin() {
    final s = shape;
    final mesh = GlbMesh();
    final wide = surface.halfWidth(cowl + .5);
    final isBus = type == VehicleBodyType.bus;
    final dashX = math.max(cowl + .22, (s.boxy ? .55 : cowl + .30));
    final dashZ = surface.belt(dashX) - .06;
    // لوحة القيادة والشاشات.
    mesh
      ..pad('dashboard', at(dashX, 0, dashZ - .10), (wide * 2 - .16, .24, .40),
          radius: .07)
      ..pad('display', at(dashX + .205, .36, dashZ - .02), (.34, .11, .02),
          radius: .012)
      ..pad('display', at(dashX + .215, 0, dashZ - .04), (.28, .17, .02),
          radius: .012)
      ..pad('dashboard', at(dashX + .62, 0, floorZ + .22), (.20, .30, .95),
          radius: .05);
    // المقاعد.
    final step = isBus ? .95 : .88;
    final first = dashX + (s.boxy ? .95 : 1.02);
    final backLimit = cabinEnd - (openings.tailgate ? .55 : .12);
    var rows = 0;
    for (var x = first; x < math.max(first + .01, backLimit); x += step) {
      if (rows >= (isBus ? 7 : 3)) break;
      if (rows == 2 &&
          type != VehicleBodyType.minivan &&
          type != VehicleBodyType.suv &&
          !isBus) {
        break;
      }
      final low = floorZ + .24;
      final roofZ = s.cockpit != null ? 2.0 : surface.top(x) - .12;
      final backHeight = math.min(.62, roofZ - low - .30);
      void seat(double y, double width) {
        mesh
          ..pad('seat', at(x - .22, y, low), (width, .16, .50),
              radius: .06, tilt: -.07)
          ..pad('seat', at(x + .06, y, low + .08 + backHeight / 2),
              (width, backHeight, .14),
              radius: .06, tilt: -.20);
      }

      void head(double y) => mesh.pad(
          'seat', at(x + .13, y, low + .17 + backHeight), (.26, .16, .09),
          radius: .04, tilt: -.14);
      if (isBus) {
        for (final y in [-.82, -.36, .36, .82]) {
          seat(y, .42);
        }
      } else if (rows == 0 || s.width > 2) {
        for (final y in [-.37, .37]) {
          seat(y, .50);
          head(y);
        }
      } else {
        seat(0, wide * 2 - .44);
        for (final y in [-.38, .38]) {
          head(y);
        }
      }
      rows++;
    }
    root.children.add(GlbNode('interior', mesh: mesh));

    // المقود: عقدة مستقلة محورها Z المحلي مائل نحو السائق.
    final wheel = GlbMesh();
    const tilt = .42;
    final ct = math.cos(tilt), st = math.sin(tilt);
    V3 plane(double a, double r, [double depth = 0]) => (
          r * math.cos(a),
          r * math.sin(a) * ct + depth * st,
          -r * math.sin(a) * -st - depth * ct,
        );
    wheel.tube('dashboard',
        [for (var i = 0; i < 32; i++) plane(2 * math.pi * i / 32, .185)], .015,
        closed: true);
    for (final a in [0.0, math.pi, -math.pi / 2]) {
      wheel.tube('dashboard', [plane(a, .04), plane(a, .18)], .013);
    }
    wheel.pad('dashboard', (0, 0, 0), (.13, .10, .05),
        radius: .02, tilt: -tilt);
    final hub = at(dashX + .34, .37, dashZ - .02);
    root.children
        .add(GlbNode('steering_wheel', mesh: wheel, translation: hub, extras: {
      'axis': [0, st, -ct],
    }));
    mesh.tube('dashboard', [hub, at(dashX + .12, .37, dashZ - .12)], .03);

    if (s.cockpit case final cockpit?) {
      // زجاج أمامي بإطار.
      final base = surface.belt(cowl) + .02;
      final w = surface.halfWidth(cowl) * .86;
      final back = cowl + (cockpit.frame - base) * 1.25;
      final corners = [
        at(cowl, w, base), at(cowl, -w, base), //
        at(back, -w * .84, cockpit.frame), at(back, w * .84, cockpit.frame),
      ];
      body
        ..quad('glass', corners[0], corners[1], corners[2], corners[3],
            direction(-.6, 0, .8))
        ..tube('black_trim', [corners[1], corners[2], corners[3], corners[0]],
            .022);
    }
  }

  // ---------------- الزوائد ----------------

  void _trim() {
    final s = shape;
    for (final sign in [1, -1]) {
      final door = s.doors.isEmpty ? null : _doorAt(s.doors.first + .02, sign);
      if (s.mirror case final x?) {
        final part = _doorAt(x, sign) ?? door;
        final (p, _) = upper(x, .04, sign);
        final big = s.boxy;
        final y = p.$1 + sign * (big ? .15 : .14);
        final mesh = meshOf(part);
        mesh
          ..pad(
              big ? 'black_trim' : 'paint',
              local(part, (y, p.$2 + (big ? .16 : .09), p.$3)),
              (big ? .16 : .20, big ? .30 : .13, big ? .10 : .12),
              radius: .045)
          ..pad(
              'chrome',
              local(part,
                  (y, p.$2 + (big ? .16 : .09), p.$3 - (big ? .052 : .062))),
              (big ? .13 : .17, big ? .25 : .10, .006),
              radius: .003)
          ..pad(
              'black_trim',
              local(part, (p.$1 + sign * .04, p.$2 + .03, p.$3)),
              (.11, .035, .05),
              radius: .015);
      }
      for (var i = 0; i < openings.doors; i++) {
        final x = s.doors[i + 1] - .16;
        final part = _doorAt(x, sign)!;
        final (p, _) = sidePoint(x, .84, sign, .014);
        meshOf(part).pad(s.cladding ? 'black_trim' : 'chrome', local(part, p),
            (.022, .026, .19),
            radius: .010);
      }
      if (s.roofRails) {
        final from = s.windshield.$2 + .25, to = s.sideGlass.$2 - .15;
        body.tube(
            'black_trim',
            [
              for (var i = 0; i <= 14; i++)
                () {
                  final (p, n) = upper(mix(from, to, i / 14), 1.18, sign,
                      i == 0 || i == 14 ? .002 : .040);
                  return (p.$1 + n.$1 * 0, p.$2, p.$3);
                }(),
            ],
            .013);
      }
      if (s.cladding) _archTrim(sign);
      // العادم.
      if (s.cargo == null && sign < 0) {
        final z = s.clearance + .045;
        body.tube(
            'chrome',
            [
              at(s.length - .40, sign * s.width * .28, z),
              at(s.length + .04, sign * s.width * .28, z),
            ],
            .034,
            sides: 14);
      }
    }
    if (s.spoiler && openings.tailgate) {
      final x = s.rearGlass.$1 + .03;
      final (y, z) = upperPoint(x, 1.25);
      meshOf('tailgate').pad('paint',
          local('tailgate', at(x + .03, 0, z + .03)), (y * 1.9, .03, .24),
          radius: .014);
    }
  }

  void _archTrim(int sign) {
    final r = surface.archRadius;
    for (final axle in [shape.frontAxle, shape.rearAxle]) {
      const n = 24;
      body.grid(n, 2, (i, j) {
        final a = math.pi * i / n;
        final radius = r - .006 + .032 * j;
        final x = axle - radius * math.cos(a);
        final z =
            math.max(surface.floorAt(x), shape.wheel + radius * math.sin(a));
        final y = surface.doorY(x, math.min(z, surface.belt(x)));
        final out = [.004, .020, .003][j];
        return (
          at(x, sign * (y + out), z),
          unitVector((
            sign * 1.0,
            (j - 1) * .7 * math.sin(a),
            (j - 1) * .7 * math.cos(a)
          )),
        );
      }, (_, __) => 'black_trim');
    }
  }

  // ---------------- العجلات ----------------

  void _wheels() {
    final s = shape;
    final r = s.wheel, rim = r * .735;
    const width = .22;
    final tire = GlbMesh()
      ..lathe(
          'rubber',
          [
            (-width / 2 + .01, rim), (-width / 2, rim + .02),
            (-width / 2 - .002, r * .86), (-width / 2 + .02, r - .012),
            (-width / 2 + .05, r), (width / 2 - .05, r),
            (width / 2 - .02, r - .012),
            (width / 2 + .002, r * .86), (width / 2, rim + .02),
            (width / 2 - .01, rim), //
          ],
          44);
    final brake = GlbMesh()
      ..lathe(
          'brake',
          [
            (.028, .03), (.028, rim * .74), (.020, rim * .76),
            (0, rim * .76), //
          ],
          36)
      ..pad('taillight', (.02, rim * .20, -rim * .62), (.08, rim * .52, .09),
          radius: .02);

    GlbMesh barrel() => GlbMesh()
      ..lathe(
          'rim',
          [
            (width / 2 - .004, rim + .001), (width / 2 + .002, rim - .006),
            (width / 2 - .004, rim - .014), (width / 2 - .03, rim - .020), //
          ],
          44)
      ..lathe(
          'rim_inner',
          [
            (width / 2 - .03, rim - .020), (-width / 2 + .02, rim - .030), //
          ],
          44)
      ..lathe(
          'rim',
          [
            (width / 2 - .075, rim * .17), (width / 2 - .030, rim * .16),
            (width / 2 - .022, rim * .10), (width / 2 - .020, .0005), //
          ],
          24);

    /// ضلع من المحور إلى الحافة بوجه أمامي ووجهين جانبيين.
    void spoke(GlbMesh mesh, double angle, double inner, double outer,
        {double lean = 0, double depth = .045}) {
      const r0 = .13, r1 = 1.0;
      V3 p(double radius, double side, double x) {
        final a = angle + lean * (radius - r0);
        final rr = radius * (rim - .012);
        return (
          x,
          rr * math.sin(a) + side * math.cos(a),
          rr * math.cos(a) - side * math.sin(a),
        );
      }

      const n = 4;
      double face(double t) =>
          width / 2 - .026 + .014 * t - .020 * math.sin(math.pi * t);
      for (final (from, to) in [(-1.0, 1.0), (-1.0, -1.0), (1.0, 1.0)]) {
        mesh.grid(n, 1, (i, j) {
          final t = i / n, half = mix(inner, outer, t);
          final radius = mix(r0, r1, t);
          if (from != to) {
            final side = j == 0 ? -1.0 : 1.0;
            return (p(radius, side * half, face(t)), (1, 0, 0));
          }
          final a = angle + lean * (radius - r0);
          return (
            p(radius, from * half * (j == 0 ? 1 : 1.12),
                face(t) - (j == 0 ? 0 : depth)),
            (.25, from * math.cos(a), -from * math.sin(a)),
          );
        }, (_, __) => 'rim');
      }
    }

    final designs = [barrel(), barrel(), barrel()];
    for (var k = 0; k < 5; k++) {
      for (final o in [-.14, .14]) {
        spoke(designs[0], 2 * math.pi * k / 5 + o, .016, .013);
      }
    }
    for (var k = 0; k < 12; k++) {
      spoke(designs[1], 2 * math.pi * k / 12, .010, .009, lean: .18);
    }
    for (var k = 0; k < 6; k++) {
      spoke(designs[2], 2 * math.pi * k / 6, .030, rim * .38, depth: .02);
    }

    for (final (axle, name) in [(s.frontAxle, 'front'), (s.rearAxle, 'rear')]) {
      for (final sign in [1, -1]) {
        final y = sign * (surface.halfWidth(axle) - .03 - width / 2);
        root.children.add(GlbNode(
          'wheel_${name}_${sign > 0 ? 'left' : 'right'}',
          translation: at(axle, y, r),
          rotationY: sign > 0 ? null : math.pi,
          extras: {'radius': r},
          children: [
            GlbNode('brake', mesh: brake),
            GlbNode('spin', children: [
              GlbNode('tire', mesh: tire),
              for (var d = 0; d < designs.length; d++)
                GlbNode('rim_design_${d + 1}', mesh: designs[d]),
            ]),
          ],
        ));
      }
    }
  }

  // ---------------- نقاط الربط ----------------

  late final Map<String, V3> hotspots = () {
    final s = shape;
    final front = openings.hood != null;
    final engineX = front ? (openings.hood!.$1 + openings.hood!.$2) / 2 : .5;
    final side = surface.halfWidth(s.frontAxle);
    return {
      'engine': at(engineX, 0, surface.top(engineX) + .06),
      'cooling': at(-.16, 0, mix(surface.floorAt(0), surface.belt(0), .72)),
      'battery': at(front ? openings.hood!.$2 - .22 : 1.2, side * .62,
          surface.top(front ? openings.hood!.$2 - .22 : 1.2) + .05),
      'brakes': at(s.frontAxle, side + .04, s.wheel),
      'transmission': at(
          cowl + .55, surface.halfWidth(cowl + .55) + .03, s.clearance + .06),
      'fuel': at(
          s.rearAxle + (s.cargo == null ? .34 : -.9),
          -surface.halfWidth(s.rearAxle) - .03,
          mix(surface.floorAt(s.rearAxle), surface.belt(s.rearAxle), .84)),
      'exhaust': at(s.length + .10, -s.width * .28, s.clearance + .05),
    };
  }();

  V3 get driverEye {
    final x = math.max(cowl + .22, (shape.boxy ? .55 : cowl + .30)) +
        (shape.boxy ? .80 : .86);
    final roof = shape.cockpit != null ? 9.0 : surface.top(x) - .16;
    return at(x, .37, math.min(roof, floorZ + .24 + .74));
  }

  void _anchors() {
    for (final MapEntry(key: name, value: position) in hotspots.entries) {
      root.children.add(GlbNode('hotspot_$name', translation: position));
    }
    root.children.add(GlbNode('camera_driver', translation: driverEye));
  }
}

int _triangles(GlbNode node) =>
    (node.mesh?.triangleCount ?? 0) +
    node.children.fold(0, (sum, child) => sum + _triangles(child));

/// الأنواع التي لا يوجد لها نموذج حديث مرخّص. البقية من importer/cars.mjs، وهو
/// يركّب عجلاته الحديثة على هذه أيضاً، فيُشغَّل بعد هذا الملف.
const _procedural = [
  VehicleBodyType.pickup,
  VehicleBodyType.minivan,
  VehicleBodyType.van,
  VehicleBodyType.bus,
  VehicleBodyType.truck,
];

void main() {
  final models = <Map<String, dynamic>>[];
  var total = 0;
  for (final type in _procedural) {
    final shape = vehicleShapes[type]!;
    final builder = _ModelBuilder(type, shape);
    final root = builder.build();
    final bytes = writeGlb(
      root: root,
      materials: _materials,
      hinges: builder.hinges,
      copyright: _copyright,
    );
    final file = File('assets/virtual_garage/models/${type.code}.glb')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    total += bytes.length;
    models.add({
      'id': 'generic-${type.code}',
      'version': _version,
      'format': 'glb',
      'asset': file.path,
      'sizeBytes': bytes.length,
      'sha256': '${sha256.convert(bytes)}',
      'coverage': {
        'kind': 'bodyType',
        'bodyType': type.code,
      },
      'dimensions': {
        'length': shape.length,
        'width': shape.width,
        'height': double.parse(
            builder.surface.top(shape.length / 2).toStringAsFixed(2)),
      },
      'triangles': _triangles(root),
      'source': 'DriveScope',
      'license': {
        'name': 'DriveScope original work',
        'attribution': null,
        'redistributable': true,
      },
      'verification': 'approved',
      'publication': 'published',
    });
    stdout.writeln('${type.code.padRight(12)} '
        '${(bytes.length / 1024).toStringAsFixed(0).padLeft(5)} KB  '
        '${_triangles(root)} tri  ${builder.hinges.length} hinges');
  }
  File('assets/virtual_garage/library.json')
      .writeAsStringSync('${const JsonEncoder.withIndent('  ').convert({
        'schema': 1,
        'version': _version,
        'models': models,
      })}\n');
  stdout.writeln('المجموع ${(total / 1024 / 1024).toStringAsFixed(2)} MB');
}
