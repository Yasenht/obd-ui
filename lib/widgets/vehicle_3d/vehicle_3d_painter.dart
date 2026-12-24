import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'vehicle_mesh.dart';

/// زاوية النظر: دوران حول السيارة [yaw]، وارتفاع الكاميرا [pitch]، والتقريب.
@immutable
class VehiclePose {
  const VehiclePose(
      {this.yaw = restYaw, this.pitch = restPitch, this.zoom = 1});

  /// ثلاثة أرباع من الأمام: أوضح زاوية لشكل السيارة.
  static const double restYaw = -.62;
  static const double restPitch = .20;
  static const double minPitch = .04;
  static const double maxPitch = 1.15;
  static const double minZoom = .8;
  static const double maxZoom = 2.4;

  final double yaw;
  final double pitch;
  final double zoom;

  VehiclePose copyWith({double? yaw, double? pitch, double? zoom}) =>
      VehiclePose(
        yaw: yaw ?? this.yaw,
        pitch: (pitch ?? this.pitch).clamp(minPitch, maxPitch),
        zoom: (zoom ?? this.zoom).clamp(minZoom, maxZoom),
      );

  @override
  bool operator ==(Object other) =>
      other is VehiclePose &&
      other.yaw == yaw &&
      other.pitch == pitch &&
      other.zoom == zoom;

  @override
  int get hashCode => Object.hash(yaw, pitch, zoom);
}

/// يرسم [VehicleMesh] على Canvas: إسقاط منظوري، إضاءة استوديو لكل رأس،
/// وترتيب المثلثات من البعيد إلى القريب. لا مكتبة ولا كود أصلي للمنصة.
class Vehicle3DPainter extends CustomPainter {
  Vehicle3DPainter({
    required this.mesh,
    required this.paintColor,
    required this.pose,
    this.center = .56,
  });

  final VehicleMesh mesh;
  final Color paintColor;
  final VehiclePose pose;

  /// موضع منتصف السيارة من ارتفاع اللوحة.
  final double center;

  static const double _focal = 3.4;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final distance = math.max(mesh.length, mesh.height * 2.1) * 2.3;
    // أعرض امتداد ممكن أثناء الدوران حتى لا تُقص السيارة في أي زاوية.
    final reach =
        math.sqrt(mesh.length * mesh.length + mesh.width * mesh.width * 1.2);
    final fit = math.min(
        size.width * .90 / reach,
        size.height *
            .84 /
            (mesh.height * math.cos(pose.pitch) +
                reach * math.sin(pose.pitch)));
    final scale = fit * distance / _focal * pose.zoom;
    final camera = _Camera(
      yaw: pose.yaw,
      pitch: pose.pitch,
      distance: distance,
      scale: scale,
      origin: Offset(size.width / 2, size.height * center),
      lift: mesh.height * .46,
    );
    _paintShadow(canvas, camera);
    _paintMesh(canvas, camera);
  }

  void _paintShadow(Canvas canvas, _Camera camera) {
    Path ground(List<(double, double)> corners) => Path()
      ..addPolygon([
        for (final (x, y) in corners) camera.project(x, y, 0),
      ], true);
    final l = mesh.length / 2, w = mesh.width / 2;
    final outline = [
      for (var i = 0; i < 32; i++)
        () {
          final a = 2 * math.pi * i / 32;
          double soft(double v) => v.sign * math.pow(v.abs(), .42);
          return (l * 1.02 * soft(math.cos(a)), w * 1.06 * soft(math.sin(a)));
        }(),
    ];
    final blur = camera.unit * .10;
    canvas
      ..drawPath(
          ground(outline),
          Paint()
            ..color = Colors.black.withValues(alpha: .62)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur))
      ..drawPath(
          ground([for (final (x, y) in outline) (x * .97, y * .88)]),
          Paint()
            ..color = Colors.black.withValues(alpha: .75)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * .35));
  }

  void _paintMesh(Canvas canvas, _Camera camera) {
    final count = mesh.vertexCount;
    final p = mesh.positions, n = mesh.normals;
    final screen = Float32List(count * 2);
    final depth = Float32List(count);
    final colors = Int32List(count);
    final r = paintColor.r, g = paintColor.g, b = paintColor.b;
    for (var i = 0; i < count; i++) {
      final k = i * 3;
      final point = camera.view(p[k], p[k + 1], p[k + 2]);
      final f = camera.perspective(point.$3);
      screen[i * 2] = camera.origin.dx + point.$1 * f;
      screen[i * 2 + 1] = camera.origin.dy - point.$2 * f;
      depth[i] = point.$3;
      colors[i] = _shade(MeshMaterial.values[mesh.materials[i]],
          camera.turn(n[k], n[k + 1], n[k + 2]), point, camera, r, g, b);
    }

    final source = mesh.triangles;
    final order = <int>[];
    final keys = Float32List(mesh.triangleCount);
    for (var t = 0; t < mesh.triangleCount; t++) {
      final a = source[t * 3], c = source[t * 3 + 1], e = source[t * 3 + 2];
      final ax = screen[a * 2], ay = screen[a * 2 + 1];
      final cross = (screen[c * 2] - ax) * (screen[e * 2 + 1] - ay) -
          (screen[c * 2 + 1] - ay) * (screen[e * 2] - ax);
      final under = mesh.materials[a] == MeshMaterial.under.index;
      // الوجوه المدبرة لا تُرسم؛ القاع والتجاويف من الجهتين.
      if (cross <= 0 && !under) continue;
      keys[t] = (depth[a] + depth[c] + depth[e]) / 3 +
          (under ? .12 : 0) -
          (mesh.decals[t] == 1 ? .30 : 0);
      order.add(t);
    }
    order.sort((x, y) => keys[y].compareTo(keys[x]));
    final indices = Uint16List(order.length * 3);
    for (var i = 0; i < order.length; i++) {
      final t = order[i] * 3;
      indices[i * 3] = source[t];
      indices[i * 3 + 1] = source[t + 1];
      indices[i * 3 + 2] = source[t + 2];
    }
    canvas.drawVertices(
      ui.Vertices.raw(ui.VertexMode.triangles, screen,
          colors: colors, indices: indices),
      BlendMode.dst,
      Paint()..isAntiAlias = true,
    );
  }

  static double _step(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// لون الرأس: إضاءة منتشرة + انعكاس استوديو (سقف ضوئي وشريط جانبي).
  int _shade(
      MeshMaterial material,
      (double, double, double) normal,
      (double, double, double) point,
      _Camera camera,
      double pr,
      double pg,
      double pb) {
    if (material == MeshMaterial.under) return 0xFF07090B;
    final (nx, ny, nz) = normal;
    // متجه النظر في فضاء الكاميرا (العمق موجب بعيداً عنها).
    final vx = -point.$1, vy = -point.$2, vz = -(point.$3 + camera.distance);
    final vl = 1 / math.sqrt(vx * vx + vy * vy + vz * vz);
    final ex = vx * vl, ey = vy * vl, ez = vz * vl;
    final facing = math.max(0.0, nx * ex + ny * ey + nz * ez);
    // الاتجاه «لأعلى» الحقيقي للعمود والانعكاس، بعد إلغاء ميل الكاميرا.
    final up = camera.up(nx, ny, nz);
    final dot2 = 2 * (nx * ex + ny * ey + nz * ez);
    final rx = dot2 * nx - ex, ry = dot2 * ny - ey, rz = dot2 * nz - ez;
    final rUp = camera.up(rx, ry, rz);

    final key = math.max(0.0, nx * -.42 + ny * .72 + nz * -.55);
    final diffuse = .35 + .20 * (up * .5 + .5) + .66 * key;
    final studio = .10 +
        .34 * _step(-.05, .55, rUp) +
        .85 * _step(.62, .90, rUp) +
        .55 * _step(.10, .22, rUp) * (1 - _step(.26, .42, rUp)) +
        .18 * _step(.2, .9, -rx);
    final rim = math.pow(1 - facing, 4).toDouble();

    double red, green, blue, gloss;
    switch (material) {
      case MeshMaterial.paint:
        (red, green, blue) = (pr, pg, pb);
        gloss = .17 + .60 * rim;
      case MeshMaterial.glass:
        (red, green, blue) = (.045, .06, .075);
        gloss = .34 + .55 * rim;
      case MeshMaterial.black:
        (red, green, blue) = (.055, .06, .068);
        gloss = .07 + .20 * rim;
      case MeshMaterial.trim:
        (red, green, blue) = (.10, .105, .115);
        gloss = .10 + .2 * rim;
      case MeshMaterial.rubber:
        (red, green, blue) = (.052, .054, .058);
        gloss = .035 + .10 * rim;
      case MeshMaterial.rim:
        (red, green, blue) = (.62, .64, .67);
        gloss = .34 + .3 * rim;
      case MeshMaterial.headlight:
        (red, green, blue) = (.86, .92, 1.0);
        gloss = .45;
      case MeshMaterial.taillight:
        (red, green, blue) = (.72, .05, .06);
        gloss = .28;
      case MeshMaterial.plate:
        (red, green, blue) = (.88, .88, .86);
        gloss = .05;
      case MeshMaterial.cargo:
        (red, green, blue) = (.84, .85, .86);
        gloss = .05;
      case MeshMaterial.seat:
        (red, green, blue) = (.30, .22, .17);
        gloss = .05;
      case MeshMaterial.clear:
        (red, green, blue) = (.10, .13, .16);
        gloss = .40 + .5 * rim;
      case MeshMaterial.under:
        return 0xFF07090B;
    }
    int channel(double base) {
      final value = base * diffuse + studio * gloss;
      // كبح ناعم للإضاءة الزائدة.
      final mapped =
          value < .8 ? value : .8 + .2 * (1 - math.exp((.8 - value) * 5));
      return (mapped.clamp(0.0, 1.0) * 255).round();
    }

    final alpha = material == MeshMaterial.clear ? 0x78000000 : 0xFF000000;
    return alpha | channel(red) << 16 | channel(green) << 8 | channel(blue);
  }

  @override
  bool shouldRepaint(Vehicle3DPainter oldDelegate) =>
      oldDelegate.mesh != mesh ||
      oldDelegate.paintColor != paintColor ||
      oldDelegate.pose != pose ||
      oldDelegate.center != center;
}

class _Camera {
  _Camera({
    required double yaw,
    required double pitch,
    required this.distance,
    required this.scale,
    required this.origin,
    required this.lift,
  })  : _cy = math.cos(yaw),
        _sy = math.sin(yaw),
        _cp = math.cos(pitch),
        _sp = math.sin(pitch);

  final double distance;
  final double scale;
  final Offset origin;

  /// ارتفاع نقطة النظر عن الأرض.
  final double lift;
  final double _cy, _sy, _cp, _sp;

  /// بكسل لكل متر عند مركز السيارة.
  double get unit => perspective(0);

  double perspective(double depth) =>
      scale * Vehicle3DPainter._focal / (distance + depth);

  /// اتجاه من فضاء السيارة إلى الكاميرا: (يمين، أعلى، عمق).
  (double, double, double) turn(double x, double y, double z) {
    final right = x * _cy - y * _sy;
    final away = x * _sy + y * _cy;
    return (right, z * _cp + away * _sp, away * _cp - z * _sp);
  }

  (double, double, double) view(double x, double y, double z) =>
      turn(x, y, z - lift);

  /// مركّبة «الأعلى» الحقيقي لاتجاه في فضاء الكاميرا.
  double up(double x, double y, double z) => y * _cp - z * _sp;

  Offset project(double x, double y, double z) {
    final (right, up, depth) = view(x, y, z);
    final f = perspective(depth);
    return Offset(origin.dx + right * f, origin.dy - up * f);
  }
}
