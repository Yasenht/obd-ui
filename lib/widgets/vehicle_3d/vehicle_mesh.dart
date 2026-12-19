/// مجسّمات السيارات ثلاثية الأبعاد: تُولَّد بالحساب من أبعاد كل نوع هيكل.
///
/// لا ملفات نماذج ولا تنزيل ولا تراخيص: كل هيكل سطح ملفوف (loft) حول مقاطع
/// عرضية تتبع خط السقف وخط النوافذ، مع عجلات ومصابيح وتفاصيل.
///
/// الإحداثيات بالأمتار: X للأمام، Y جانبي، Z للأعلى، والأصل على الأرض في
/// منتصف السيارة. الشكل يمثل **نوع الهيكل**، لا الموديل نفسه.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../../models/vehicle_catalog_data.dart';
import 'vehicle_shape.dart';

/// مادة كل وجه؛ اللون والإضاءة في الرسّام.
enum MeshMaterial {
  paint,
  glass,
  black,
  trim,
  rubber,
  rim,
  headlight,
  taillight,
  plate,
  cargo,
  seat,

  /// زجاج شفاف (المكشوفة).
  clear,
  under,
}

/// مجسّم جاهز للرسم: رؤوس بموضع واتجاه ومادة، ومثلثات.
class VehicleMesh {
  VehicleMesh._({
    required this.positions,
    required this.normals,
    required this.materials,
    required this.triangles,
    required this.decals,
    required this.length,
    required this.width,
    required this.height,
    required this.wheels,
  });

  final Float32List positions;
  final Float32List normals;

  /// فهرس [MeshMaterial] لكل رأس (رؤوس المثلث الواحد من مادة واحدة).
  final Uint8List materials;
  final Uint16List triangles;

  /// 1 لكل مثلث ملصوق على سطح (خط باب، مقبض، حافة): يُرسم فوق ما تحته.
  final Uint8List decals;
  final double length;
  final double width;
  final double height;

  /// مراكز العجلات (x، y) لظلال التلامس.
  final List<(double, double)> wheels;

  int get vertexCount => materials.length;
  int get triangleCount => triangles.length ~/ 3;

  static final Map<VehicleBodyType, VehicleMesh> _cache =
      <VehicleBodyType, VehicleMesh>{};

  /// يُبنى مرة واحدة لكل نوع.
  static VehicleMesh of(VehicleBodyType type) =>
      _cache[type] ??= _build(vehicleShapes[type]!);
}

class _Builder extends VehicleSurface {
  _Builder(super.shape);

  final List<double> _positions = [];
  final List<double> _normals = [];
  final List<int> _materials = [];
  final List<int> _triangles = [];
  final List<int> _decals = [];
  bool _decal = false;
  final Map<(int, int), int> _vertices = {};
  final List<ShapeVector> _points = [];

  /// اتجاهات مفروضة لنقاط الأبواب (بدل متوسط المثلثات).
  final Map<int, ShapeVector> _fixedNormals = {};

  int point(double x, double y, double z) {
    _points.add((x, y, z));
    return _points.length - 1;
  }

  int _vertex(int point, MeshMaterial material) =>
      _vertices.putIfAbsent((point, material.index), () {
        // من «المسافة عن المقدمة» إلى X للأمام حول المنتصف.
        final (x, y, z) = _points[point];
        _positions.addAll([shape.length / 2 - x, y, z]);
        _normals.addAll([0, 0, 0]);
        _materials.add(material.index);
        return _materials.length - 1;
      });

  /// مثلث يُقلب عند الحاجة حتى يتجه بعيداً عن [inside].
  void triangle(
      int a, int b, int c, MeshMaterial material, ShapeVector inside) {
    final (ax, ay, az) = _points[a];
    final (bx, by, bz) = _points[b];
    final (cx, cy, cz) = _points[c];
    final ux = bx - ax, uy = by - ay, uz = bz - az;
    final vx = cx - ax, vy = cy - ay, vz = cz - az;
    var nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    if (nx * nx + ny * ny + nz * nz < 1e-12) return;
    final out = nx * ((ax + bx + cx) / 3 - inside.$1) +
        ny * ((ay + by + cy) / 3 - inside.$2) +
        nz * ((az + bz + cz) / 3 - inside.$3);
    var p = b, q = c;
    if (out < 0) {
      (p, q) = (c, b);
      nx = -nx;
      ny = -ny;
      nz = -nz;
    }
    _decals.add(_decal ? 1 : 0);
    for (final index in [a, p, q]) {
      final v = _vertex(index, material);
      // X معكوس بين الإطارين.
      _normals[v * 3] -= nx;
      _normals[v * 3 + 1] += ny;
      _normals[v * 3 + 2] += nz;
      _triangles.add(v);
    }
  }

  void quad(
      int a, int b, int c, int d, MeshMaterial material, ShapeVector inside) {
    triangle(a, b, c, material, inside);
    triangle(a, c, d, material, inside);
  }

  /// صندوق محاوره مع الإحداثيات، بحواف مشطوفة الاتجاه (كل وجه مستقل).
  void box(ShapeVector min, ShapeVector max, MeshMaterial material) {
    final center =
        ((min.$1 + max.$1) / 2, (min.$2 + max.$2) / 2, (min.$3 + max.$3) / 2);
    // الوجوه الكبيرة تُقسَّم حتى يصح ترتيبها من البعيد إلى القريب.
    void face(List<ShapeVector> c) {
      double size(ShapeVector a, ShapeVector b) => math.max((a.$1 - b.$1).abs(),
          math.max((a.$2 - b.$2).abs(), (a.$3 - b.$3).abs()));
      final nu = (size(c[0], c[1]) / .35).ceil().clamp(1, 16);
      final nv = (size(c[0], c[3]) / .35).ceil().clamp(1, 16);
      ShapeVector blend(ShapeVector a, ShapeVector b, double t) => (
            mix(a.$1, b.$1, t),
            mix(a.$2, b.$2, t),
            mix(a.$3, b.$3, t),
          );
      final grid = [
        for (var i = 0; i <= nu; i++)
          [
            for (var j = 0; j <= nv; j++)
              () {
                final (x, y, z) = blend(blend(c[0], c[1], i / nu),
                    blend(c[3], c[2], i / nu), j / nv);
                return point(x, y, z);
              }(),
          ],
      ];
      for (var i = 0; i < nu; i++) {
        for (var j = 0; j < nv; j++) {
          quad(grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1],
              material, center);
        }
      }
    }

    final (x0, y0, z0) = min;
    final (x1, y1, z1) = max;
    face([(x0, y0, z0), (x0, y1, z0), (x0, y1, z1), (x0, y0, z1)]);
    face([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)]);
    face([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)]);
    face([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)]);
    face([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]);
    face([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)]);
  }

  List<double> stations() {
    final s = shape;
    final values = <double>{0, .03, .08, .16, .26, .38, .52};
    for (final edge in [.03, .08, .16, .26, .38, .52, 0.0]) {
      values.add(s.length - edge);
    }
    for (var x = .65; x < s.length - .6; x += .14) {
      values.add(x);
    }
    for (final axle in [s.frontAxle, s.rearAxle]) {
      for (var a = 0; a <= 12; a++) {
        values.add(axle - archRadius * math.cos(math.pi * a / 12) * .9999);
      }
    }
    for (final (a, b) in [
      s.windshield,
      s.rearGlass,
      s.sideGlass,
      if (s.bed case final bed?) bed,
      if (s.cockpit case final cockpit?) cockpit.range,
    ]) {
      if (b > a) values.addAll([a, b]);
    }
    for (final p in s.pillars) {
      values.addAll([p - .035, p + .035]);
    }
    for (final (x, _) in s.top) {
      values.add(x);
    }
    final sorted = values.where((x) => x >= 0 && x <= s.length).toList()
      ..sort();
    return [
      for (var i = 0; i < sorted.length; i++)
        if (i == 0 || sorted[i] - sorted[i - 1] > .006) sorted[i],
    ];
  }

  MeshMaterial _bodyMaterial(double x, int ring) {
    final s = shape;
    bool within(ShapePoint range) => x > range.$1 && x < range.$2;
    if (ring <= 0) return MeshMaterial.under;
    if (s.cargo != null && x > s.cargo!.range.$1 - .14) {
      return MeshMaterial.black;
    }
    if (ring == 1 || (ring == 2 && s.cladding)) return MeshMaterial.black;
    if (ring == 5 && x < .30 && !s.boxy) return MeshMaterial.headlight;
    if (ring == 5 && x > s.length - .26 && s.bed == null && !s.boxy) {
      return MeshMaterial.taillight;
    }
    if (ring >= 6 && ring <= 8 && within(s.sideGlass)) {
      final pillar = s.pillars.any((p) => (x - p).abs() < .035);
      return pillar ? MeshMaterial.black : MeshMaterial.glass;
    }
    if (ring >= 10 && (within(s.windshield) || within(s.rearGlass))) {
      return MeshMaterial.glass;
    }
    if (ring >= 10 && s.cockpit != null && within(s.cockpit!.range)) {
      return MeshMaterial.black;
    }
    if (ring >= 6 && s.bed != null && within(s.bed!)) {
      return MeshMaterial.black;
    }
    return MeshMaterial.paint;
  }

  void body() {
    final xs = stations();
    final rings = section(0).length;
    // [محطة][جهة][حلقة]، ونقاط المنتصف مشتركة بين الجهتين.
    final grid = <List<List<int>>>[];
    for (final x in xs) {
      final p = section(x);
      final right = [for (final (y, z) in p) point(x, y, z)];
      final left = [
        for (var i = 0; i < rings; i++)
          i == 0 || i == rings - 1 ? right[i] : point(x, -p[i].$1, p[i].$2),
      ];
      grid.add([right, left]);
      final shoulder = () {
        // الكتف: بين الباب وما فوقه (غطاء المحرك أو الزجاج).
        final (_, ny, nz) = doorNormal(x, p[6].$2);
        final dy = p[7].$1 - p[6].$1, dz = p[7].$2 - p[6].$2;
        final upper = unitVector((0, dz, -dy));
        final (nx, _, _) = doorNormal(x, p[6].$2);
        return unitVector((nx, ny + upper.$2, nz + upper.$3));
      }();
      for (var r = 2; r <= 6; r++) {
        final (nx, ny, nz) = r == 6 ? shoulder : doorNormal(x, p[r].$2);
        _fixedNormals[right[r]] = (nx, ny, nz);
        _fixedNormals[left[r]] = (nx, -ny, nz);
      }
    }
    for (var i = 0; i + 1 < xs.length; i++) {
      final x = (xs[i] + xs[i + 1]) / 2;
      final inside = (x, 0.0, (shape.clearance + belt(x)) / 2);
      for (var side = 0; side < 2; side++) {
        final a = grid[i][side], b = grid[i + 1][side];
        for (var r = 0; r + 1 < rings; r++) {
          quad(a[r], b[r], b[r + 1], a[r + 1], _bodyMaterial(x, r), inside);
        }
      }
    }
    _cap(front: true);
    _cap(front: false);
  }

  /// وجه المقدمة/المؤخرة: شبكة منحنية قليلاً بمصابيح وشبك ولوحة.
  void _cap({required bool front}) {
    final s = shape;
    final x = front ? 0.0 : s.length;
    final p = section(x);
    final low = p[1].$2, high = p[6].$2;
    double edge(double z) {
      for (var i = 1; i < 6; i++) {
        if (z <= p[i + 1].$2) {
          final h = p[i + 1].$2 - p[i].$2;
          return h < 1e-6
              ? p[i + 1].$1
              : mix(p[i].$1, p[i + 1].$1, (z - p[i].$2) / h);
        }
      }
      return p[6].$1;
    }

    const rows = [0.0, .07, .16, .24, .34, .44, .55, .64, .74, .84, .92, 1.0];
    const columns = [0.0, .10, .20, .34, .48, .58, .68, .80, .90, .96, 1.0];
    final sides = [-1, 1];
    final bulge = s.boxy ? .05 : .13;
    final grid = [
      for (final f in rows)
        {
          for (final sign in sides)
            for (final t in columns)
              if (!(sign < 0 && t == 0))
                (sign * t): () {
                  final z = mix(low, high, f);
                  final y = sign * t * edge(z);
                  final out = bulge * (1 - t * t) * (1 - .25 * f);
                  return point(front ? x - out : x + out, y, z);
                }(),
        },
    ];
    final inside = (front ? .5 : s.length - .5, 0.0, (low + high) / 2);
    for (var r = 0; r + 1 < rows.length; r++) {
      for (final sign in sides) {
        for (var c = 0; c + 1 < columns.length; c++) {
          final t0 = columns[c] == 0 ? 0.0 : sign * columns[c];
          final t1 = sign * columns[c + 1];
          quad(
            grid[r][t0]!,
            grid[r][t1]!,
            grid[r + 1][t1]!,
            grid[r + 1][t0]!,
            _capMaterial(front, (rows[r] + rows[r + 1]) / 2,
                (columns[c] + columns[c + 1]) / 2),
            inside,
          );
        }
      }
    }
    // الشفة العلوية: من حافة الوجه إلى خط المنتصف العلوي.
    for (final sign in sides) {
      final ring = [
        for (var i = 6; i < p.length; i++) point(x, sign * p[i].$1, p[i].$2),
      ];
      for (var c = 0; c + 1 < columns.length; c++) {
        final t0 = columns[c] == 0 ? 0.0 : sign * columns[c];
        final t1 = sign * columns[c + 1];
        double height(double t) {
          final y = t.abs() * p[6].$1;
          for (var i = 6; i + 1 < p.length; i++) {
            if (y >= p[i + 1].$1) {
              final w = p[i].$1 - p[i + 1].$1;
              return w < 1e-6
                  ? p[i].$2
                  : mix(p[i + 1].$2, p[i].$2, (y - p[i + 1].$1) / w);
            }
          }
          return p.last.$2;
        }

        quad(
          grid.last[t0]!,
          grid.last[t1]!,
          point(x, t1 * p[6].$1, height(t1)),
          point(x, t0 * p[6].$1, height(t0)),
          s.cargo != null && !front ? MeshMaterial.black : MeshMaterial.paint,
          (inside.$1, 0, low),
        );
      }
      ring.clear();
    }
  }

  MeshMaterial _capMaterial(bool front, double f, double t) {
    final s = shape;
    if (front) {
      if (f < .07) return MeshMaterial.black;
      if (f > .64 && f < .92 && t > .58) return MeshMaterial.headlight;
      if (f > .55 && f < .92 && t < .48) return MeshMaterial.black;
      if (f > .16 && f < .34 && t < .20) return MeshMaterial.plate;
      if (f > .07 && f < .44 && t < .68) return MeshMaterial.black;
      return MeshMaterial.paint;
    }
    if (s.cargo != null) return MeshMaterial.black;
    if (f < .16 || (s.cladding && f < .24)) return MeshMaterial.black;
    if (f > .55 && f < .92 && t > (s.bed != null || s.boxy ? .84 : .60)) {
      return MeshMaterial.taillight;
    }
    if (f > .44 && f < .64 && t < .20) return MeshMaterial.plate;
    return MeshMaterial.paint;
  }

  // ---- العجلات ----

  List<(double, double)> wheels() {
    final s = shape;
    final centers = <(double, double)>[];
    for (final axle in [s.frontAxle, s.rearAxle]) {
      for (final sign in [1, -1]) {
        final outer = halfWidth(axle) - .025;
        _wheel(axle, sign, outer);
        centers.add((s.length / 2 - axle, sign * (outer - .1)));
      }
    }
    return centers;
  }

  void _wheel(double cx, int sign, double outer) {
    final r = shape.wheel;
    const segments = 28;
    final inner = outer - .22;
    final center = (cx, sign * (outer - .11), r);
    List<int> ring(double radius, double y, [double turn = 0]) => [
          for (var i = 0; i < segments; i++)
            point(
                cx + radius * math.cos(2 * math.pi * i / segments + turn),
                sign * y,
                r + radius * math.sin(2 * math.pi * i / segments + turn)),
        ];
    void band(
        List<int> a, List<int> b, MeshMaterial material, ShapeVector inside) {
      for (var i = 0; i < segments; i++) {
        final j = (i + 1) % segments;
        quad(a[i], a[j], b[j], b[i], material, inside);
      }
    }

    void disc(double radius, double y, MeshMaterial material) {
      final rim = ring(radius, y);
      final middle = point(cx, sign * y, r);
      for (var i = 0; i < segments; i++) {
        triangle(middle, rim[i], rim[(i + 1) % segments], material,
            (cx, sign * (y - 1), r));
      }
    }

    // تجويف داكن خلف العجلة وفوقها: لا تُرى الأرض من خلال القوس، ولا ينزل
    // التجويف عن قاع السيارة.
    List<int> well(double y) => [
          for (var i = 0; i < segments; i++)
            point(
                cx + archRadius * math.cos(2 * math.pi * i / segments),
                sign * y,
                math.max(shape.clearance,
                    r + archRadius * math.sin(2 * math.pi * i / segments))),
        ];
    final back = well(inner - .05);
    final hub = point(cx, sign * (inner - .05), r);
    for (var i = 0; i < segments; i++) {
      triangle(hub, back[i], back[(i + 1) % segments], MeshMaterial.under,
          (cx, 0, r));
    }
    band(back, well(outer - .01), MeshMaterial.under, center);
    final tread = ring(r, outer - .025);
    band(ring(r, inner), tread, MeshMaterial.rubber, center);
    final shoulder = ring(r, outer - .025);
    final wall = ring(r * .74, outer);
    band(shoulder, wall, MeshMaterial.rubber, (cx, sign * (inner - .5), r));
    final lip = ring(r * .74, outer + .002);
    final barrel = ring(r * .68, outer - .02);
    band(lip, barrel, MeshMaterial.rim, (cx, sign * (inner - .5), r));
    disc(r * .70, outer - .075, MeshMaterial.trim);
    // خمسة أضلاع مزدوجة.
    for (var k = 0; k < 5; k++) {
      for (final offset in [-.13, .13]) {
        final angle = 2 * math.pi * k / 5 + math.pi / 2 + offset;
        final dx = math.cos(angle), dz = math.sin(angle);
        final px = -dz, pz = dx;
        int at(double radius, double half, double y) => point(
            cx + dx * radius + px * half,
            sign * y,
            r + dz * radius + pz * half);
        quad(
          at(r * .12, -.022, outer - .03),
          at(r * .12, .022, outer - .03),
          at(r * .70, .017, outer - .014),
          at(r * .70, -.017, outer - .014),
          MeshMaterial.rim,
          (cx, sign * (outer - 1), r),
        );
      }
    }
    disc(r * .17, outer - .012, MeshMaterial.rim);
  }

  // ---- تفاصيل ----

  void _ribbon(List<ShapeVector> line, double width, MeshMaterial material,
      {bool vertical = true}) {
    final inside = (line.first.$1, 0.0, line.first.$3);
    for (var i = 0; i + 1 < line.length; i++) {
      final (ax, ay, az) = line[i];
      final (bx, by, bz) = line[i + 1];
      final h = width / 2;
      final p = vertical
          ? [
              point(ax - h, ay, az),
              point(ax + h, ay, az),
              point(bx + h, by, bz),
              point(bx - h, by, bz),
            ]
          : [
              point(ax, ay, az - h),
              point(ax, ay, az + h),
              point(bx, by, bz + h),
              point(bx, by, bz - h),
            ];
      quad(p[0], p[1], p[2], p[3], material, inside);
    }
  }

  void details() {
    final s = shape;
    for (final sign in [1, -1]) {
      _decal = true;
      for (final x in s.doors) {
        _ribbon([
          for (var r = 2.2; r <= 6.0; r += .38) side(x, r, sign),
        ], .014, MeshMaterial.black);
      }
      // مقبض في نهاية كل باب.
      for (final x in s.doors.skip(1)) {
        _ribbon([
          side(x - .24, 5.45, sign, .014),
          side(x - .07, 5.45, sign, .014),
        ], .028, s.cladding ? MeshMaterial.black : MeshMaterial.rim,
            vertical: false);
      }
      if (s.cladding) _archTrim(sign);
      _decal = false;
      if (s.mirror case final x?) _mirror(x, sign);
      if (s.roofRails) {
        _decal = true;
        final from = s.windshield.$2 + .25, to = s.sideGlass.$2 - .15;
        for (var i = 0; i < 6; i++) {
          final a = mix(from, to, i / 6), b = mix(from, to, (i + 1) / 6);
          final (ya, za) = section(a)[10];
          final (yb, zb) = section(b)[10];
          final p = [
            point(a, sign * (ya + .01), za + .015),
            point(b, sign * (yb + .01), zb + .015),
            point(b, sign * (yb + .005), zb + .055),
            point(a, sign * (ya + .005), za + .055),
          ];
          final inside = (a, sign * (ya - .02), za - .2);
          quad(p[0], p[1], p[2], p[3], MeshMaterial.trim, inside);
        }
        _decal = false;
      }
    }
    if (s.spoiler) {
      final x = s.rearGlass.$1 - .02;
      final (y, z) = section(x)[10];
      box((x - .06, -y * .96, z - .012), (x + .13, y * .96, z + .022),
          MeshMaterial.paint);
    }
    if (s.cockpit != null) _cockpit();
    if (s.bed case final bed?) _bed(bed);
    if (s.cargo case final cargo?) {
      final w = s.width / 2 + .03;
      box((cargo.range.$1, -w, .92), (cargo.range.$2, w, cargo.height),
          MeshMaterial.cargo);
      for (final sign in [1, -1]) {
        box(
            (cargo.range.$2 - .01, sign * w * .74 - .14, .70),
            (cargo.range.$2 + .02, sign * w * .74 + .14, .82),
            MeshMaterial.taillight);
      }
    }
  }

  void _archTrim(int sign) {
    final r = archRadius;
    for (final axle in [shape.frontAxle, shape.rearAxle]) {
      const n = 16;
      int at(int i, double radius, double out) {
        final a = math.pi * i / n;
        final x = axle - radius * math.cos(a);
        return point(
            x, sign * (halfWidth(x) + out), shape.wheel + radius * math.sin(a));
      }

      for (var i = 0; i < n; i++) {
        quad(
            at(i, r - .006, .004),
            at(i + 1, r - .006, .004),
            at(i + 1, r + .055, .012),
            at(i, r + .055, .012),
            MeshMaterial.black,
            (axle, 0, shape.wheel));
      }
    }
  }

  void _mirror(double x, int sign) {
    final (_, y, z) = side(x, 6.1, sign, 0);
    final big = shape.boxy;
    final h = big ? .26 : .13;
    final y0 = y + sign * .05, y1 = y + sign * (big ? .22 : .24);
    final z0 = z + .02;
    box(
      (x - .05, math.min(y0, y1), z0),
      (x + .07, math.max(y0, y1), z0 + h),
      big ? MeshMaterial.black : MeshMaterial.paint,
    );
    box((x - .01, math.min(y, y0), z0 + .01),
        (x + .03, math.max(y, y0), z0 + .045), MeshMaterial.black);
  }

  void _cockpit() {
    final s = shape;
    final cockpit = s.cockpit!;
    final (from, to) = cockpit.range;
    final base = belt(from);
    final w = halfWidth(from) * .86;
    // الزجاج الأمامي: لوح مائل بإطار.
    final high = cockpit.frame;
    final back = from + (high - base) * 1.25;
    final inside = (from + 1.5, 0.0, base - .6);
    final a = point(from, -w, base + .02), b = point(from, w, base + .02);
    final c = point(back, w * .84, high), d = point(back, -w * .84, high);
    quad(a, b, c, d, MeshMaterial.clear, inside);
    final behind = (from - 2.0, 0.0, base + .4);
    quad(
        point(from + .012, -w, base + .02),
        point(from + .012, w, base + .02),
        point(back + .012, w * .84, high),
        point(back + .012, -w * .84, high),
        MeshMaterial.clear,
        behind);
    box((back - .03, -w * .84, high - .012), (back + .03, w * .84, high + .022),
        MeshMaterial.black);
    for (final sign in [1, -1]) {
      _ribbon([
        (from, sign * (w + .01), base + .02),
        (back, sign * (w * .84 + .01), high),
      ], .05, MeshMaterial.black);
    }
    for (final x in cockpit.seats) {
      for (final y in [-.36, .36]) {
        final z = top(x) + .13;
        box((x - .42, y - .22, z - .10), (x - .02, y + .22, z + .035),
            MeshMaterial.seat);
        box((x, y - .22, z - .10), (x + .15, y + .22, z + .20),
            MeshMaterial.seat);
        box((x + .03, y - .12, z + .22), (x + .12, y + .12, z + .36),
            MeshMaterial.seat);
      }
    }
    box((to + .02, -w * .7, top(to) + .02), (to + .10, w * .7, top(to) + .05),
        MeshMaterial.trim);
  }

  void _bed(ShapePoint range) {
    final (a, b) = range;
    final w = halfWidth(a) * .84;
    final z = top(b) + .03;
    // حافتا الصندوق أعلى من أرضيته الداكنة.
    for (final sign in [1, -1]) {
      box(
          (a - .04, math.min(sign * w, sign * (w + .10)), z - .02),
          (b + .05, math.max(sign * w, sign * (w + .10)), z + .035),
          MeshMaterial.black);
    }
    box((b - .02, -w, z - .02), (b + .06, w, z + .035), MeshMaterial.black);
  }

  VehicleMesh finish(List<(double, double)> wheelCenters) {
    var height = 0.0;
    for (var i = 2; i < _positions.length; i += 3) {
      height = math.max(height, _positions[i]);
    }
    for (final MapEntry(key: (point, _), value: vertex) in _vertices.entries) {
      final fixed = _fixedNormals[point];
      if (fixed == null) continue;
      _normals[vertex * 3] = -fixed.$1;
      _normals[vertex * 3 + 1] = fixed.$2;
      _normals[vertex * 3 + 2] = fixed.$3;
    }
    for (var i = 0; i < _normals.length; i += 3) {
      final l = math.sqrt(_normals[i] * _normals[i] +
          _normals[i + 1] * _normals[i + 1] +
          _normals[i + 2] * _normals[i + 2]);
      if (l == 0) continue;
      for (var k = 0; k < 3; k++) {
        _normals[i + k] /= l;
      }
    }
    return VehicleMesh._(
      positions: Float32List.fromList(_positions),
      normals: Float32List.fromList(_normals),
      materials: Uint8List.fromList(_materials),
      triangles: Uint16List.fromList(_triangles),
      decals: Uint8List.fromList(_decals),
      length: shape.length,
      width: shape.width,
      height: height,
      wheels: wheelCenters,
    );
  }
}

VehicleMesh _build(VehicleShape shape) {
  final builder = _Builder(shape)..body();
  final wheels = builder.wheels();
  builder.details();
  return builder.finish(wheels);
}
