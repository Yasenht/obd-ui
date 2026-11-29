import 'package:flutter/material.dart';

/// Shared timing and motion primitives. They never change diagnostic values.
abstract final class AppMotion {
  static const quick = Duration(milliseconds: 150);
  static const card = Duration(milliseconds: 260);
  static const page = Duration(milliseconds: 300);
  static Duration duration(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

/// Visual pointer feedback without intercepting the child's tap or semantics.
class MotionPress extends StatefulWidget {
  const MotionPress({super.key, required this.child});
  final Widget child;
  @override
  State<MotionPress> createState() => _MotionPressState();
}

class _MotionPressState extends State<MotionPress> {
  bool _pressed = false;
  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: AnimatedScale(
          scale: _pressed && !MediaQuery.disableAnimationsOf(context) ? .97 : 1,
          duration: AppMotion.duration(context, AppMotion.quick),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

/// Animates once when mounted; ordinary parent rebuilds do not replay it.
class MotionEntrance extends StatelessWidget {
  const MotionEntrance({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 550),
      curve: Interval((index.clamp(0, 4)) * .10, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
            offset: Offset(0, 8 * (1 - value)), child: child),
      ),
    );
  }
}

/// A low-cost placeholder that stops when its subtree is offstage.
class MotionSkeleton extends StatefulWidget {
  const MotionSkeleton({super.key, this.height = 64});
  final double height;

  @override
  State<MotionSkeleton> createState() => _MotionSkeletonState();
}

class _MotionSkeletonState extends State<MotionSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      _controller.stop();
      _controller.value = .5;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return ExcludeSemantics(
      child: SizedBox(
          height: widget.height,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => DecoratedBox(
                decoration: BoxDecoration(
              color: color.withValues(alpha: .06 + .05 * _controller.value),
              borderRadius: BorderRadius.circular(12),
            )),
          )),
    );
  }
}

/// Native route transition with directional movement for both RTL and LTR.
class AppPageTransitions extends PageTransitionsBuilder {
  const AppPageTransitions();
  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic);
    final direction =
        Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: Offset(.04 * direction, 0), end: Offset.zero)
              .animate(curved),
          child: child,
        ));
  }
}
