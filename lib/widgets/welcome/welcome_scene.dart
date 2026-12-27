import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'welcome_motion.dart';

/// مقاسات المشهد: أين تقع صورة الفيلم وأين الطريق على الشاشة.
class WelcomeFrame {
  WelcomeFrame({required this.size, required this.road})
      : scale = math.max(size.width / WelcomeFilm.panelWidth,
                size.height / WelcomeFilm.fullHeight) *
            1.005; // يخفي خط التقاء الخانات عند الحافة

  final Size size;

  /// مستطيل الطريق (الزر) بإحداثيات الشاشة.
  final Rect road;
  final double scale;

  double get width => WelcomeFilm.panelWidth * scale;
  double get height => WelcomeFilm.panelHeight * scale;
  double get left => (size.width - width) / 2;

  /// مقدمة السيارة الصغيرة (0..1 من العرض).
  double nose(double offset) =>
      (road.right - DriveCar.inset - DriveCar.size.width - offset) / size.width;
}

/// مقاسات السيارة الصغيرة فوق الطريق.
abstract final class DriveCar {
  static const Size size = Size(114, 60);
  static const double inset = 9;
  static const double roadHeight = 76;
}

/// الفيلم: السيارة ومصابيحها، وما بداخلها على يمين خط الكشف.
///
/// [source] هو المشغّل أو الصورة الثابتة، ويُعرض منه أربع خانات.
///
/// مع [shader] (محرك Impeller) يُرسم [source] مرة واحدة ويركّب المظلل المشهد:
/// على أندرويد كل رسم إضافي للفيديو في الإطار نفسه يسحب صورة أخرى من المشغّل،
/// فتضيع صور وتختلط لحظتان. بلا [shader] تُركّب الخانات طبقات.
class WelcomeFilmView extends StatelessWidget {
  const WelcomeFilmView({
    super.key,
    required this.motion,
    required this.frame,
    required this.source,
    required this.partColor,
    required this.bodyColor,
    this.shader,
  });

  final WelcomeMotion motion;
  final WelcomeFrame frame;
  final Widget source;
  final Color partColor;
  final Color bodyColor;
  final ui.FragmentShader? shader;

  Widget _panel(int index) => Positioned(
        left: frame.left,
        top: 0,
        width: frame.width,
        height: frame.height,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment(index.isEven ? -1 : 1, index < 2 ? -1 : 1),
            minWidth: frame.width * 2,
            maxWidth: frame.width * 2,
            minHeight: frame.height * 2,
            maxHeight: frame.height * 2,
            child: source,
          ),
        ),
      );

  /// الرمادي يصير شفافية بلون [color]: الخطوط وحدها تظهر، بأي لون.
  static ColorFilter _ink(Color color) => ColorFilter.matrix(<double>[
        ...[0, 0, 0, 0, color.r * 255],
        ...[0, 0, 0, 0, color.g * 255],
        ...[0, 0, 0, 0, color.b * 255],
        ...[1.06, 0, 0, 0, -8],
      ]);

  @override
  Widget build(BuildContext context) {
    final shader = this.shader;
    return shader == null ? _layers() : _onePass(context, shader);
  }

  Widget _onePass(BuildContext context, ui.FragmentShader shader) {
    // أول موضعين (المقاس) يضعهما المحرك.
    shader
      ..setFloat(2, frame.size.width / frame.width)
      ..setFloat(3, frame.size.height / frame.height)
      ..setFloat(4, .5 / WelcomeFilm.panelWidth)
      ..setFloat(5, .5 / WelcomeFilm.panelHeight)
      ..setFloat(10, bodyColor.r)
      ..setFloat(11, bodyColor.g)
      ..setFloat(12, bodyColor.b)
      ..setFloat(13, partColor.r)
      ..setFloat(14, partColor.g)
      ..setFloat(15, partColor.b);
    return ClipRect(
      child: ListenableBuilder(
        listenable: motion,
        child: SizedBox.expand(child: source),
        builder: (context, child) {
          shader
            ..setFloat(6, motion.lamps.clamp(0, 1))
            ..setFloat(7, motion.inside)
            ..setFloat(8, motion.line(frame.nose(motion.offset)))
            ..setFloat(9, motion.tail);
          return ImageFiltered(
              imageFilter: ui.ImageFilter.shader(shader), child: child);
        },
      ),
    );
  }

  Widget _layers() {
    final off = _panel(0);
    final on = Stack(children: [_panel(1)]);
    final inside = ColoredBox(
      color: Colors.black,
      child: Stack(fit: StackFit.expand, children: [
        ColorFiltered(
            colorFilter: _ink(bodyColor), child: Stack(children: [_panel(2)])),
        ColorFiltered(
            colorFilter: _ink(partColor), child: Stack(children: [_panel(3)])),
      ]),
    );
    return ListenableBuilder(
      listenable: motion,
      builder: (context, _) {
        final line = motion.line(frame.nose(motion.offset));
        final tail = motion.tail;
        final visible = line < 1 ? motion.inside : 0.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            off,
            // المصابيح يسار الخط فقط: ما على يمينه مغطى بما في الداخل.
            Opacity(
              opacity: motion.lamps.clamp(0, 1),
              child: ClipRect(
                clipper: _Band(0, visible == 1 && tail > 2 ? line : 1),
                child: on,
              ),
            ),
            Opacity(
              opacity: visible,
              child: ClipRect(
                clipper: _Band(line, line + tail),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => ui.Gradient.linear(
                    Offset(rect.left + line * rect.width, 0),
                    Offset(rect.left + (line + tail) * rect.width, 0),
                    [
                      Colors.black.withValues(alpha: .93),
                      Colors.black.withValues(alpha: .93),
                      Colors.black.withValues(alpha: tail > 2 ? .93 : 0),
                    ],
                    const [0, .42, 1],
                  ),
                  child: inside,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// شريط من عرض الشاشة. الطبقات تُحسب داخله فقط، فكل ما لا يُرى لا يكلّف شيئاً
/// (وأسفل [bottom] يغطيه التظليل كاملاً).
class _Band extends CustomClipper<Rect> {
  const _Band(this.from, this.to);
  final double from;
  final double to;
  static const double bottom = .77;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(from.clamp(0, 1) * size.width, 0,
      to.clamp(0, 1) * size.width, size.height * bottom);

  @override
  bool shouldReclip(_Band old) => old.from != from || old.to != to;
}

/// وهج يسبق خط الكشف. يُرسم تحت التظليل فيخفت أسفله بلا طبقة إضافية.
class ScanGlowPainter extends CustomPainter {
  ScanGlowPainter(
      {required this.motion, required this.frame, required this.color})
      : super(repaint: motion);

  final WelcomeMotion motion;
  final WelcomeFrame frame;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final x = motion.line(frame.nose(motion.offset)) * size.width;
    if (motion.inside <= 0 || x < 0 || x > size.width + 55) return;
    final glow = Rect.fromLTWH(x - 55, 0, 54, size.height * .77);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = ui.Gradient.linear(glow.centerRight, glow.centerLeft, [
          color.withValues(alpha: .2 * motion.inside),
          color.withValues(alpha: 0),
        ]),
    );
  }

  @override
  bool shouldRepaint(ScanGlowPainter old) =>
      old.color != color || old.frame.size != frame.size;
}

/// أين يوضع اسم الجزء: فوق السيارة، أو تحتها، أو على جانب الشاشة.
enum PartSide { above, below, left, right }

class PartLabel {
  PartLabel(this.shot, this.part, this.side, this.text);
  final int shot;
  final String part;
  final PartSide side;
  final TextPainter text;
}

/// خط الكشف وأسماء الأجزاء خلفه.
class ScanPainter extends CustomPainter {
  ScanPainter({
    required this.motion,
    required this.frame,
    required this.color,
    required this.labels,
    required this.tracks,
  }) : super(repaint: motion);

  final WelcomeMotion motion;
  final WelcomeFrame frame;
  final Color color;
  final List<PartLabel> labels;

  /// لكل لقطة: مواضع كل جزء على مدتها.
  final List<Map<String, PartTrack>> tracks;

  @override
  void paint(Canvas canvas, Size size) {
    final line = motion.line(frame.nose(motion.offset));
    final shown = motion.inside;
    if (shown <= 0) return;
    if (line <= 1.01 && line >= -.01) _line(canvas, size, line, shown);
    // على شاشة قصيرة لا مكان للأسماء بين الشعار والعنوان.
    if (size.height >= 520 && tracks.isNotEmpty) {
      for (final label in labels) {
        if (label.shot == motion.shot) _label(canvas, size, line, label, shown);
      }
    }
  }

  void _line(Canvas canvas, Size size, double line, double shown) {
    final x = line * size.width;
    final bottom = frame.road.top;
    Color at(double alpha) => color.withValues(alpha: alpha * shown);
    // خافت خلف النص حتى يبقى مقروءاً.
    canvas.drawRect(
      Rect.fromLTRB(x - 1, 0, x + 1, bottom),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, bottom),
          [at(0), at(.95), at(.95), at(.16), at(.16), at(.7)],
          const [0, .12, .6, .68, .88, 1],
        ),
    );
  }

  void _label(
      Canvas canvas, Size size, double line, PartLabel label, double shown) {
    final track = tracks[label.shot][label.part];
    if (track == null || track.isEmpty) return;
    final at = motion.shotProgress * (track.length - 1);
    final a = track[at.floor()];
    final b = track[math.min(at.floor() + 1, track.length - 1)];
    final t = at - at.floor();
    final x = (a.$1 + (b.$1 - a.$1) * t) * frame.width + frame.left;
    final y = (a.$2 + (b.$2 - a.$2) * t) * WelcomeFilm.fullHeight * frame.scale;
    double ramp(double v) => v.clamp(0.0, 1.0);
    final f = motion.shotProgress;
    final alpha = shown *
        ramp((x - 34) / 14) *
        ramp((size.width - 34 - x) / 14) *
        ramp((x / size.width - line) / .05) *
        ramp((line + motion.tail * .62 - x / size.width) / .1) *
        ramp((f - .17) / .05) *
        ramp((1 - f) / .05);
    if (alpha <= 0) return;

    final text = label.text;
    final width = text.width;
    const margin = 14.0;
    final maxLeft = math.max(margin, size.width - margin - width);
    final centered = (x - width / 2).clamp(margin, maxLeft).toDouble();
    final (Offset end, Offset place) = switch (label.side) {
      PartSide.above => (
          Offset(x, size.height * .165),
          Offset(centered, size.height * .165 - text.height - 2)
        ),
      PartSide.below => (Offset(x, y + 58), Offset(centered, y + 60)),
      PartSide.right => (
          Offset(maxLeft - 8, y),
          Offset(maxLeft, y - text.height / 2)
        ),
      PartSide.left => (
          Offset(margin + width + 8, y),
          Offset(margin, y - text.height / 2)
        ),
    };
    if (alpha < 1) {
      final area = Rect.fromPoints(Offset(x, y), end)
          .expandToInclude(place & text.size)
          .inflate(6);
      canvas.saveLayer(
          area, Paint()..color = Colors.black.withValues(alpha: alpha));
    }
    canvas.drawLine(
        Offset(x, y), end, Paint()..color = color.withValues(alpha: .85));
    canvas.drawCircle(Offset(x, y), 3.5, Paint()..color = color);
    text.paint(canvas, place);
    if (alpha < 1) canvas.restore();
  }

  @override
  bool shouldRepaint(ScanPainter old) =>
      old.motion != motion ||
      old.color != color ||
      old.labels != labels ||
      old.tracks != tracks ||
      old.frame.size != frame.size ||
      old.frame.road != frame.road;
}

/// الضوء الذي يملأ الشاشة من مكان السيارة ثم تظهر بعده شاشة الدخول.
class BloomPainter extends CustomPainter {
  BloomPainter({required this.motion, required this.frame, required this.color})
      : super(repaint: motion);

  final WelcomeMotion motion;
  final WelcomeFrame frame;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = motion.bloom;
    if (t <= 0) return;
    final from = Offset(0, frame.road.center.dy);
    final reach = (Offset(size.width, 0) - from).distance + 20;
    Color warm(double k) => Color.lerp(Colors.white, color, k)!;
    canvas.drawCircle(
      from,
      reach * t,
      Paint()
        ..shader = ui.Gradient.radial(from, reach,
            [Colors.white, warm(.26), warm(.7)], const [0, .45, 1]),
    );
  }

  @override
  bool shouldRepaint(BloomPainter old) =>
      old.color != color || old.frame.road != frame.road;
}
