import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../app_motion.dart';
import 'welcome_motion.dart';
import 'welcome_scene.dart';

/// زر الترحيب: سيارة على طريق تُسحب إلى اليسار.
///
/// اللمسة لا تفتح من أول مرة بل تشرح السحب ([onExplain])، والثانية تفتح.
/// لوحة المفاتيح وقارئ الشاشة يفتحان مباشرة.
class DriveButton extends StatefulWidget {
  const DriveButton({
    super.key,
    required this.motion,
    required this.word,
    required this.label,
    required this.onExplain,
  });

  final WelcomeMotion motion;

  /// المكتوب على الطريق، واسم الزر لقارئ الشاشة.
  final String word;
  final String label;
  final VoidCallback onExplain;

  @override
  State<DriveButton> createState() => _DriveButtonState();
}

class _DriveButtonState extends State<DriveButton> {
  Offset _from = Offset.zero;
  DateTime? _explained;
  bool _focused = false;

  void _open() {
    if (widget.motion.finishing) return;
    AppHaptics.success(context);
    widget.motion.open();
  }

  void _tap() {
    final at = _explained;
    if (at != null && DateTime.now().difference(at).inSeconds < 3) {
      return _open();
    }
    _explained = DateTime.now();
    widget.motion.nudge();
    widget.onExplain();
  }

  @override
  Widget build(BuildContext context) {
    final motion = widget.motion;
    final palette = Palette.of(context);
    final color = AppAccentColor.of(context).accentForegroundColor;
    final word = Text(widget.word,
        maxLines: 1, style: Theme.of(context).textTheme.titleLarge);

    final car = Semantics(
      button: true,
      label: widget.label,
      onTap: _open,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.grab,
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            _open();
            return null;
          }),
        },
        child: GestureDetector(
          key: const ValueKey('welcome-car'),
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          onHorizontalDragStart: (details) {
            _from = details.globalPosition;
            motion.grab();
          },
          onHorizontalDragUpdate: (details) {
            final moved = details.globalPosition - _from;
            motion.drag(-moved.dx, moved.dy);
          },
          onHorizontalDragEnd: (details) {
            if (motion.release(-(details.primaryVelocity ?? 0))) {
              AppHaptics.success(context);
            }
          },
          onHorizontalDragCancel: () => motion.release(0),
          child: SizedBox.fromSize(
            size: DriveCar.size,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: RepaintBoundary(child: _Car(color))),
              Positioned.fill(
                child:
                    CustomPaint(painter: _BrakePainter(motion, palette.error)),
              ),
              if (_focused)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: AppRadius.pillAll,
                      border: Border.all(color: palette.text, width: 3),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );

    return SizedBox(
      height: DriveCar.roadHeight,
      child: LayoutBuilder(builder: (context, constraints) {
        motion.travel =
            constraints.maxWidth - DriveCar.size.width - DriveCar.inset * 2;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: AppRadius.pillAll,
                border: Border.all(color: palette.border),
              ),
            ),
          ),
          Positioned.fill(
              child: CustomPaint(painter: _RoadPainter(motion, color))),
          Positioned(
            top: 0,
            bottom: 0,
            left: 80,
            right: DriveCar.size.width + DriveCar.inset + AppSpace.md,
            child: ExcludeSemantics(
              child: ListenableBuilder(
                listenable: motion,
                builder: (context, child) => Opacity(
                    opacity: (1 - motion.progress * 3.4).clamp(0, 1),
                    child: child),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: word,
                ),
              ),
            ),
          ),
          Positioned(
            right: DriveCar.inset,
            top: (DriveCar.roadHeight - DriveCar.size.height) / 2,
            child: ListenableBuilder(
              listenable: motion,
              builder: (context, child) => Transform.translate(
                offset: Offset(
                    -motion.offset - motion.exit * (DriveCar.size.width + 76),
                    motion.sway),
                child: Transform.rotate(angle: motion.tilt, child: child),
              ),
              child: car,
            ),
          ),
        ]);
      }),
    );
  }
}

/// السيارة من الأعلى: دهان أبيض يُلوّن بلون التطبيق، وفوقه انعكاساتها.
class _Car extends StatelessWidget {
  const _Car(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: AppRadius.pillAll,
          boxShadow: AppElevation.level2(true),
        ),
        child: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/welcome/car_white.webp',
              color: color,
              colorBlendMode: BlendMode.modulate,
              filterQuality: FilterQuality.medium),
          ColorFiltered(
            colorFilter: const ColorFilter.matrix(<double>[
              ...[0, 0, 0, 0, 255],
              ...[0, 0, 0, 0, 255],
              ...[0, 0, 0, 0, 255],
              ...[.42, 0, 0, 0, 0],
            ]),
            child: Image.asset('assets/welcome/car_black.webp',
                filterQuality: FilterQuality.medium),
          ),
        ]),
      );
}

class _BrakePainter extends CustomPainter {
  _BrakePainter(this.motion, this.color) : super(repaint: motion);
  final WelcomeMotion motion;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (!motion.braking) return;
    for (final y in [size.height * .28, size.height * .72]) {
      final at = Offset(size.width - 1, y);
      canvas.drawCircle(
          at,
          9,
          Paint()
            ..shader = ui.Gradient.radial(at, 9, [
              color,
              color.withValues(alpha: .5),
              color.withValues(alpha: 0)
            ], const [
              0,
              .4,
              1
            ]));
    }
  }

  @override
  bool shouldRepaint(_BrakePainter old) => old.color != color;
}

/// ما على الطريق: أثر العجلات خلف السيارة، وضوؤها أمامها، والأسهم.
class _RoadPainter extends CustomPainter {
  _RoadPainter(this.motion, this.color) : super(repaint: motion);
  final WelcomeMotion motion;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    canvas.clipRRect(RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(1), Radius.circular(middle)));
    final offset = motion.offset + motion.exit * (DriveCar.size.width + 76);
    final carRight = size.width - DriveCar.inset - offset;
    final carLeft = carRight - DriveCar.size.width;

    if (offset > 1) {
      final fade = (offset / 24).clamp(0.0, 1.0) * .75;
      for (final y in [middle - 19.5, middle + 19.5]) {
        canvas.drawRect(
          Rect.fromLTRB(carRight - 16, y - 2.5, size.width, y + 2.5),
          Paint()
            ..shader = ui.Gradient.linear(
                Offset(carRight - 16, y),
                Offset(size.width, y),
                [color.withValues(alpha: fade), color.withValues(alpha: 0)]),
        );
      }
    }

    final beam = .3 + .7 * motion.progress;
    // ثلاث طبقات متدرجة العرض بدل التمويه: حافة ناعمة بلا كلفة في كل إطار.
    for (final spread in const [0.0, 2.0, 4.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(carLeft + 6, middle - 19 - spread / 2)
          ..lineTo(carLeft - 144, middle - 33 - spread)
          ..lineTo(carLeft - 144, middle + 33 + spread)
          ..lineTo(carLeft + 6, middle + 19 + spread / 2)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(carLeft + 6, middle),
            Offset(carLeft - 144, middle),
            [
              Colors.white.withValues(alpha: .4 * beam),
              Colors.white.withValues(alpha: .1 * beam),
              Colors.white.withValues(alpha: 0),
            ],
            const [0, .45, 1],
          ),
      );
    }

    final arrows = (1 - (motion.progress - .45) * 4).clamp(0.0, 1.0);
    if (arrows <= 0) return;
    for (var i = 0; i < 3; i++) {
      final (glow, shift) = _arrow(i);
      final x = 29.0 + i * 18 - shift;
      canvas.drawPath(
        Path()
          ..moveTo(x + 7, middle - 7)
          ..lineTo(x, middle)
          ..lineTo(x + 7, middle + 7),
        Paint()
          ..color = color.withValues(alpha: glow * arrows)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  /// إضاءة السهم [i] من اليسار: الأقرب إلى السيارة يضيء أولاً ثم ما بعده.
  (double, double) _arrow(int i) {
    if (motion.still) return (const [1.0, .65, .35][i], 0);
    const cycle = 1.7;
    final t = ((motion.clock - (2 - i) * .2) / cycle) % 1;
    final lit = t < .16
        ? t / .16
        : t < .48
            ? 1 - (t - .16) / .32
            : 0.0;
    return (.2 + .8 * lit, 3 * math.sin(lit * math.pi / 2));
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.color != color;
}
