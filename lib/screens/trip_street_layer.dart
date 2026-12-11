import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/street_tile_service.dart';
import '../theme/app_colors.dart';
import 'trip_route_screen.dart' show TripRouteProjection;

// ============================================================
// TripStreetLayer — خريطة الشوارع خلف مسار الرحلة
// ============================================================

/// موضع مربع على الشاشة بعد التكبير والسحب.
Rect streetTileRect(
    StreetTileId id, TripRouteProjection projection, Matrix4 view) {
  final n = 1 << id.z;
  Offset corner(int x, int y) => MatrixUtils.transformPoint(
        view,
        projection.fromWorld(
          x / n * 2 * math.pi - math.pi,
          math.pi - y / n * 2 * math.pi,
        ),
      );
  return Rect.fromPoints(corner(id.x, id.y), corner(id.x + 1, id.y + 1));
}

/// المربعات التي تغطي الشاشة الآن، الأقرب إلى الوسط أولاً.
List<StreetTileId> visibleStreetTiles(
  TripRouteProjection projection,
  Matrix4 view, {
  int maxTiles = 40,
}) {
  final zoom = view.getMaxScaleOnAxis();
  final pixels = projection.pixelsPerWorld * zoom;
  if (!pixels.isFinite || pixels <= 0) return const <StreetTileId>[];
  var z = (math.log(pixels / 256) / math.ln2)
      .round()
      .clamp(0, StreetMapConfig.maxZoom);
  final inverse = Matrix4.inverted(view);
  Offset world(Offset screen) =>
      projection.toWorld(MatrixUtils.transformPoint(inverse, screen));
  final topLeft = world(Offset.zero);
  final bottomRight =
      world(Offset(projection.size.width, projection.size.height));
  while (true) {
    final n = 1 << z;
    int column(double x) =>
        ((x + math.pi) / (2 * math.pi) * n).floor().clamp(0, n - 1);
    int row(double y) =>
        ((math.pi - y) / (2 * math.pi) * n).floor().clamp(0, n - 1);
    final x0 = column(topLeft.dx), x1 = column(bottomRight.dx);
    final y0 = row(topLeft.dy), y1 = row(bottomRight.dy);
    if (z > 0 && (x1 - x0 + 1) * (y1 - y0 + 1) > maxTiles) {
      z--;
      continue;
    }
    final centerX = (x0 + x1) / 2, centerY = (y0 + y1) / 2;
    double distance(StreetTileId id) =>
        math.pow(id.x - centerX, 2) + math.pow(id.y - centerY, 2).toDouble();
    return <StreetTileId>[
      for (var y = y0; y <= y1; y++)
        for (var x = x0; x <= x1; x++) (z: z, x: x, y: y),
    ]..sort((a, b) => distance(a).compareTo(distance(b)));
  }
}

class TripStreetLayer extends StatefulWidget {
  const TripStreetLayer({
    super.key,
    required this.tiles,
    required this.projection,
    required this.view,
  });

  final StreetTileService tiles;
  final TripRouteProjection projection;
  final TransformationController view;

  @override
  State<TripStreetLayer> createState() => _TripStreetLayerState();
}

class _TripStreetLayerState extends State<TripStreetLayer> {
  /// يُطلب ما استقر عليه العرض، لا كل ما مرّ أثناء السحب.
  static const Duration _settle = Duration(milliseconds: 200);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.view.addListener(_onView);
    _timer = Timer(Duration.zero, _request);
  }

  @override
  void didUpdateWidget(TripStreetLayer old) {
    super.didUpdateWidget(old);
    if (!identical(old.view, widget.view)) {
      old.view.removeListener(_onView);
      widget.view.addListener(_onView);
    }
    if (old.projection.size != widget.projection.size) _onView();
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.view.removeListener(_onView);
    widget.tiles.want(const <StreetTileId>[]);
    super.dispose();
  }

  void _onView() {
    _timer?.cancel();
    _timer = Timer(_settle, _request);
  }

  void _request() {
    if (!mounted) return;
    widget.tiles.want(visibleStreetTiles(widget.projection, widget.view.value));
  }

  /// خريطة فاتحة مقلوبة الألوان للوضع الداكن (رمادية، فيبقى المسار بارزاً).
  static const ColorFilter _dark = ColorFilter.matrix(<double>[
    -0.2126, -0.7152, -0.0722, 0, 255, //
    -0.2126, -0.7152, -0.0722, 0, 255,
    -0.2126, -0.7152, -0.0722, 0, 255,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final layer = ListenableBuilder(
      listenable: Listenable.merge([widget.view, widget.tiles]),
      builder: (context, _) {
        final view = widget.view.value;
        final tiles = widget.tiles;
        final visible = visibleStreetTiles(widget.projection, view);
        // ما لم يصل بعد: أقرب مربع أكبر محفوظ بدل فراغ أثناء التكبير.
        final shown = <StreetTileId>{};
        for (final id in visible) {
          if (tiles.tile(id) != null) continue;
          for (var up = 1; up <= 4 && up <= id.z; up++) {
            final parent = (z: id.z - up, x: id.x >> up, y: id.y >> up);
            if (tiles.tile(parent) != null) {
              shown.add(parent);
              break;
            }
          }
        }
        final ordered = shown.toList()..sort((a, b) => a.z.compareTo(b.z));
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (final id in [...ordered, ...visible])
              if (tiles.tile(id) case final bytes?)
                Positioned.fromRect(
                  key: ValueKey(id),
                  // تداخل بسيط: لا خطوط فاصلة بين المربعات.
                  rect: streetTileRect(id, widget.projection, view).inflate(.4),
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    excludeFromSemantics: true,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
          ],
        );
      },
    );
    return RepaintBoundary(
      child: Palette.of(context).isDark
          ? ColorFiltered(colorFilter: _dark, child: layer)
          : layer,
    );
  }
}
