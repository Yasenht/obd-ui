import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// Shared timing and motion primitives. They never change diagnostic values.
///
/// كل حركة في التطبيق تأخذ مددها ومنحنياتها من هنا. «تقليل الحركة»
/// يُقرأ من [MediaQuery.disableAnimationsOf]، والتطبيق يضبطه عند:
/// إعداد النظام، أو خيار المستخدم في الإعدادات، أو حركة المركبة
/// (سرعة حديثة مقروءة فعلاً) — انظر main.dart.
abstract final class AppMotion {
  /// ردود فعل فورية (ضغط، تبديل).
  static const instant = Duration(milliseconds: 90);
  static const quick = Duration(milliseconds: 150);

  /// تغيّر حالة مكوّن (شارة، لون، أيقونة).
  static const short = Duration(milliseconds: 200);
  static const card = Duration(milliseconds: 260);
  static const page = Duration(milliseconds: 300);

  /// ظهور عنصر مهم (ورقة، نتيجة فحص، رسالة).
  static const emphasis = Duration(milliseconds: 420);

  /// انتقال قراءة حية بين قيمتين حقيقيتين. أقصر بكثير من فترة
  /// الاستطلاع (≥ 1 ث) حتى لا تتأخر القيمة المعروضة عن الحقيقية.
  static const value = Duration(milliseconds: 320);

  /// امتلاء مؤشر صحة/تقدم من قيمته السابقة إلى الحقيقية.
  static const progress = Duration(milliseconds: 700);

  /// دورة مؤشرات الانتظار غير المحددة (نبض، رادار).
  static const ambient = Duration(milliseconds: 1600);

  /// منحنيات موحدة.
  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;
  static const Curve exit = Curves.easeInCubic;
  static const Curve spring = Curves.easeOutBack;

  /// حركة عنصر على الشاشة من موضع لآخر (طيّ بطاقة الترحيب وصعود بطاقة
  /// المركبة): توزيع متماثل على كامل المدة، بخلاف [emphasized] الذي ينجز
  /// معظم الحركة في أولها فتبدو الحركات القصيرة (~350ms) قفزة.
  static const Curve move = Curves.easeInOutCubic;

  /// هل يجب تقليل الحركة الآن؟
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  static Duration duration(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;

  /// مدة [AnimatedSize]: لا تُمرَّر لها [duration] مباشرة لأنها ترمي خطأ
  /// تخطيط بمدة صفرية. عند تقليل الحركة يتغيّر الحجم في الإطار التالي.
  static Duration sizeDuration(BuildContext context, Duration duration) =>
      reduced(context) ? const Duration(milliseconds: 1) : duration;

  /// نمط حركة الأوراق السفلية والحوارات (صفر عند تقليل الحركة).
  static AnimationStyle sheetStyle(BuildContext context) => reduced(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: Duration(milliseconds: 340),
          reverseDuration: Duration(milliseconds: 220),
          curve: emphasized,
        );
}

// ============================================================
// إعدادات الحركة والاهتزاز على مستوى التطبيق
// ============================================================

/// يمرّر تفضيلات الحركة غير الموجودة في [MediaQuery] (الاهتزاز اللمسي)
/// لكل الشجرة. يُركّب مرة واحدة في main.dart.
class MotionSettings extends InheritedWidget {
  const MotionSettings({
    super.key,
    required this.hapticsEnabled,
    required super.child,
  });

  final bool hapticsEnabled;

  static MotionSettings? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionSettings>();

  @override
  bool updateShouldNotify(MotionSettings oldWidget) =>
      hapticsEnabled != oldWidget.hapticsEnabled;
}

/// اهتزاز لمسي خفيف عند التفاعلات المهمة، فقط إذا فعّله المستخدم.
///
/// لا يُستدعى أبداً بديلاً عن رسالة مرئية: هو تأكيد إضافي فقط.
abstract final class AppHaptics {
  static bool _enabled(BuildContext context) =>
      MotionSettings.maybeOf(context)?.hapticsEnabled ?? false;

  /// تبديل تبويب، اختيار عنصر، مفتاح.
  static void selection(BuildContext context) {
    if (_enabled(context)) HapticFeedback.selectionClick();
  }

  /// إجراء ناجح (حفظ، اكتمال فحص).
  static void success(BuildContext context) {
    if (_enabled(context)) HapticFeedback.lightImpact();
  }

  /// تحذير/خطأ (فشل اتصال، عطل حرج جديد).
  static void warning(BuildContext context) {
    if (_enabled(context)) HapticFeedback.mediumImpact();
  }
}

// ============================================================
// ردود فعل الضغط والظهور
// ============================================================

/// Visual pointer feedback without intercepting the child's tap or semantics.
class MotionPress extends StatefulWidget {
  const MotionPress({super.key, required this.child, this.scale = .97});
  final Widget child;

  /// مقياس العنصر أثناء الضغط.
  final double scale;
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
          scale: _pressed && !MediaQuery.disableAnimationsOf(context)
              ? widget.scale
              : 1,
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
      // المحتوى يُرسم مرة ثم تُحرَّك طبقته، بدل رسمه في كل إطار.
      child: RepaintBoundary(child: child),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
            offset: Offset(0, 8 * (1 - value)), child: child),
      ),
    );
  }
}

/// تبديل محتوى متحرك موحّد (تحميل ← محتوى، حالة ← حالة).
///
/// يتلاشى المحتوى القديم ويظهر الجديد مع انزلاق خفيف للأعلى.
/// أعطِ كل حالة مفتاحاً مختلفاً ([ValueKey]) حتى يُلاحظ التبديل.
class MotionSwitcher extends StatelessWidget {
  const MotionSwitcher({
    super.key,
    required this.child,
    this.duration = AppMotion.card,
    this.alignment = AlignmentDirectional.topCenter,
  });

  final Widget child;
  final Duration duration;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : duration,
      switchInCurve: AppMotion.standard,
      switchOutCurve: AppMotion.exit,
      layoutBuilder: (current, previous) => Stack(
        alignment: alignment,
        children: [...previous, if (current != null) current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

// ============================================================
// التحميل: هياكل عظمية بوميض خفيف
// ============================================================

/// A low-cost placeholder that stops when its subtree is offstage.
///
/// وميض متدرّج يمرّ عبر العنصر. يتوقف تماماً عند تقليل الحركة أو عندما
/// تكون الشاشة غير مرئية ([TickerMode])، فلا يستهلك المعالج في الخلفية.
class MotionSkeleton extends StatefulWidget {
  const MotionSkeleton({
    super.key,
    this.height = 64,
    this.width,
    this.radius = AppRadius.md,
  });
  final double height;
  final double? width;
  final double radius;

  @override
  State<MotionSkeleton> createState() => _MotionSkeletonState();
}

class _MotionSkeletonState extends State<MotionSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      _controller.stop();
      _controller.value = .5;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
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
    final base = color.withValues(alpha: .07);
    final highlight = color.withValues(alpha: .13);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
            height: widget.height,
            width: widget.width,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                // يتحرك الوميض باتجاه القراءة (يمين ← يسار في العربية).
                final t = rtl ? 1 - _controller.value : _controller.value;
                final center = -1.0 + 3.0 * t;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.radius),
                    gradient: LinearGradient(
                      begin: Alignment(center - 1, 0),
                      end: Alignment(center + 1, 0),
                      colors: [base, highlight, base],
                      stops: const [0.1, 0.5, 0.9],
                    ),
                  ),
                );
              },
            )),
      ),
    );
  }
}

/// قائمة هياكل جاهزة لحالة التحميل، مع وصف مقروء لقارئ الشاشة.
class SkeletonList extends StatelessWidget {
  const SkeletonList({
    super.key,
    this.count = 3,
    this.itemHeight = 72,
    this.label = 'جارٍ التحميل',
    this.leading,
  });

  final int count;
  final double itemHeight;
  final String label;

  /// عنصر اختياري أعلى القائمة (هيكل بطاقة رئيسية أكبر مثلاً).
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(height: AppSpace.md)
          ],
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.md),
            MotionSkeleton(height: itemHeight),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// أرقام وتقدّم متحركة (من قيمة حقيقية إلى قيمة حقيقية فقط)
// ============================================================

/// عدّاد رقمي متحرك لقراءات حقيقية.
///
/// ينتقل من القيمة المعروضة سابقاً إلى الجديدة خلال [AppMotion.value]
/// فقط، ولا يخترع قيماً: قارئ الشاشة يسمع القيمة النهائية دائماً، و
/// `null` يُعرض كـ «—» دون حركة. عند تقليل الحركة تظهر القيمة فوراً.
class AnimatedNumber extends StatelessWidget {
  const AnimatedNumber({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.duration = AppMotion.value,
    this.placeholder = '—',
    this.semanticsLabel,
    this.textAlign,
  });

  final num? value;
  final String Function(num value) format;
  final TextStyle? style;
  final Duration duration;
  final String placeholder;

  /// بادئة مقروءة (مثل «سرعة المركبة») تُضاف قبل القيمة النهائية.
  final String? semanticsLabel;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final target = value;
    final finalText = target == null ? placeholder : format(target);
    final label =
        semanticsLabel == null ? finalText : '$semanticsLabel: $finalText';
    if (target == null || AppMotion.reduced(context)) {
      return Semantics(
        label: label,
        excludeSemantics: true,
        child: Text(finalText, style: style, textAlign: textAlign),
      );
    }
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: target.toDouble()),
        duration: duration,
        curve: AppMotion.standard,
        builder: (context, shown, _) => Text(
          // القيمة النهائية بالتنسيق الأصلي عند الوصول (تفادي فروق التقريب).
          shown == target.toDouble() ? finalText : format(shown),
          style: style,
          textAlign: textAlign,
        ),
      ),
    );
  }
}

/// شريط تقدّم يمتلئ بحركة من قيمته السابقة إلى الحقيقية.
///
/// [value] بين 0 و1. `null` مع [busy] = شريط غير محدد (عملية لا تعطي
/// تقدماً قابلاً للقياس)، و `null` دون [busy] = مسار فارغ بلا حركة.
class AnimatedProgressBar extends StatelessWidget {
  const AnimatedProgressBar({
    super.key,
    required this.value,
    this.color,
    this.trackColor,
    this.height = 6,
    this.busy = false,
    this.semanticsLabel,
  });

  final double? value;
  final Color? color;
  final Color? trackColor;
  final double height;
  final bool busy;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final fill = color ?? palette.onPrimary;
    final track = trackColor ?? palette.border.withValues(alpha: 0.6);
    final radius = BorderRadius.circular(height);
    final semanticsValue =
        value == null ? null : '${(value!.clamp(0, 1) * 100).round()}%';

    Widget bar(double? v) => ClipRRect(
          borderRadius: radius,
          child: LinearProgressIndicator(
            value: v,
            minHeight: height,
            color: fill,
            backgroundColor: track,
          ),
        );

    final Widget child;
    if (value == null) {
      child = busy ? bar(null) : bar(0);
    } else if (AppMotion.reduced(context)) {
      child = bar(value!.clamp(0, 1));
    } else {
      child = TweenAnimationBuilder<double>(
        tween: Tween<double>(end: value!.clamp(0, 1).toDouble()),
        duration: AppMotion.progress,
        curve: AppMotion.standard,
        builder: (context, v, _) => bar(v),
      );
    }
    return Semantics(
      label: semanticsLabel,
      value: semanticsValue,
      excludeSemantics: true,
      child: child,
    );
  }
}

/// حلقة مؤشر (0–100) تمتلئ بحركة حتى القيمة الحقيقية.
///
/// `null` = حلقة فارغة مع «—» (لا قيمة مختلقة). اللون يحدده المستدعي
/// حسب النبرة الدلالية، والتسمية النصية [caption] ترافقه دائماً.
class ScoreRing extends StatelessWidget {
  const ScoreRing({
    super.key,
    required this.score,
    required this.color,
    this.size = 96,
    this.strokeWidth = 9,
    this.caption,
    this.semanticsLabel = 'مؤشر الصحة',
    this.max = 100,
  });

  final num? score;
  final Color color;
  final double size;
  final double strokeWidth;
  final String? caption;
  final String semanticsLabel;
  final num max;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final target = score == null ? 0.0 : (score! / max).clamp(0, 1).toDouble();
    final valueText = score == null ? '—' : '${score!.round()}';
    final semantics = score == null
        ? '$semanticsLabel: غير متاح'
        : '$semanticsLabel: $valueText من ${max.round()}'
            '${caption == null ? '' : '، $caption'}';

    Widget ring(double fraction) => CustomPaint(
          painter: _RingPainter(
            fraction: fraction,
            color: color,
            track: palette.border.withValues(alpha: palette.isDark ? .55 : .8),
            strokeWidth: strokeWidth,
          ),
        );

    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: AppMotion.reduced(context)
                    ? ring(target)
                    : TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: target),
                        duration: const Duration(milliseconds: 900),
                        curve: AppMotion.emphasized,
                        builder: (context, v, _) => ring(v),
                      ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(strokeWidth + 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedNumber(
                      value: score,
                      format: (v) => '${v.round()}',
                      duration: const Duration(milliseconds: 900),
                      style: TextStyle(
                        fontSize: size * 0.30,
                        fontWeight: FontWeight.w900,
                        color: score == null ? palette.textMuted : color,
                        height: 1.05,
                      ),
                    ),
                    if (caption != null)
                      Text(
                        caption!,
                        style: TextStyle(
                          fontSize: AppFontSize.micro,
                          fontWeight: FontWeight.w700,
                          color: palette.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.fraction,
    required this.color,
    required this.track,
    required this.strokeWidth,
  });

  final double fraction;
  final Color color;
  final Color track;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    if (fraction <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * fraction, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction ||
      old.color != color ||
      old.track != track ||
      old.strokeWidth != strokeWidth;
}

// ============================================================
// مؤشرات الحالة الحية
// ============================================================

/// نقطة حالة تنبض فقط أثناء نشاط حقيقي ([active]).
///
/// تُستخدم للاتصال الحي والبث المباشر. ساكنة عند التوقف أو تقليل
/// الحركة أو عندما تكون الشاشة مخفية.
class PulseDot extends StatefulWidget {
  const PulseDot({
    super.key,
    required this.color,
    this.active = true,
    this.size = 10,
  });

  final Color color;
  final bool active;
  final double size;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: AppMotion.ambient);

  void _sync() {
    final run = widget.active &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (run && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!run && _controller.isAnimating) {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(PulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
    );
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.size * 2.2,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final t = _controller.value;
              return Stack(
                alignment: Alignment.center,
                children: [
                  if (_controller.isAnimating)
                    Container(
                      width: widget.size * (1 + 1.2 * t),
                      height: widget.size * (1 + 1.2 * t),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.color.withValues(alpha: .35 * (1 - t)),
                      ),
                    ),
                  child!,
                ],
              );
            },
            child: dot,
          ),
        ),
      ),
    );
  }
}

/// مؤشر عملية غير محددة التقدّم (بحث بلوتوث، كشف بروتوكول، فحص).
///
/// موجات تنتشر من أيقونة مركزية ما دامت [active]. لا يدّعي أي نسبة
/// إنجاز. عند تقليل الحركة تبقى الأيقونة ومؤشر دوّار صغير فقط
/// (الانشغال معلومة أساسية لا تُحذف).
class ScanPulse extends StatefulWidget {
  const ScanPulse({
    super.key,
    required this.icon,
    required this.color,
    this.active = true,
    this.size = 88,
    this.semanticsLabel,
  });

  final IconData icon;
  final Color color;
  final bool active;
  final double size;
  final String? semanticsLabel;

  @override
  State<ScanPulse> createState() => _ScanPulseState();
}

class _ScanPulseState extends State<ScanPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: AppMotion.ambient);

  bool get _shouldRun =>
      widget.active &&
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.valuesOf(context).enabled;

  void _sync() {
    if (_shouldRun) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ScanPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    final core = Container(
      width: widget.size * .5,
      height: widget.size * .5,
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: .14),
        shape: BoxShape.circle,
        border: Border.all(color: widget.color.withValues(alpha: .45)),
      ),
      child: Icon(widget.icon, color: widget.color, size: widget.size * .24),
    );
    return Semantics(
      label: widget.semanticsLabel,
      liveRegion: widget.semanticsLabel != null,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox.square(
            dimension: widget.size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (widget.active && !reduced)
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => CustomPaint(
                      size: Size.square(widget.size),
                      painter: _RipplePainter(
                        progress: _controller.value,
                        color: widget.color,
                      ),
                    ),
                  ),
                if (widget.active && reduced)
                  SizedBox.square(
                    dimension: widget.size * .66,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: widget.color,
                    ),
                  ),
                core,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RipplePainter extends CustomPainter {
  const _RipplePainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxRadius = size.shortestSide / 2;
    for (var i = 0; i < 2; i++) {
      final t = (progress + i * .5) % 1.0;
      final radius = maxRadius * (.45 + .55 * t);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = color.withValues(alpha: .45 * (1 - t));
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_RipplePainter old) =>
      old.progress != progress || old.color != color;
}

/// علامة نجاح تظهر بارتداد خفيف (اكتمال حفظ/فحص). ساكنة عند تقليل الحركة.
class SuccessCheck extends StatelessWidget {
  const SuccessCheck({super.key, this.size = 56, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? Palette.of(context).success;
    final icon = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: .14),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.check_rounded, color: tone, size: size * .55),
    );
    if (AppMotion.reduced(context)) return icon;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: .6, end: 1),
      duration: AppMotion.emphasis,
      curve: AppMotion.spring,
      builder: (context, v, child) => Transform.scale(scale: v, child: child),
      child: icon,
    );
  }
}

// ============================================================
// أقسام قابلة للتوسيع (الإفصاح التدريجي)
// ============================================================

/// قسم يُطوى ويُفتح بحركة حجم + تلاشٍ، مع سهم يدور.
///
/// يُستخدم لإخفاء التفاصيل التقنية (أكواد خام، إطار التجميد، معرّفات
/// ECU) خلف ملخص مبسّط. الحالة محفوظة داخل الويدجت طوال عمر الشاشة.
class MotionExpandable extends StatefulWidget {
  const MotionExpandable({
    super.key,
    required this.title,
    required this.child,
    this.expandedTitle,
    this.subtitle,
    this.icon,
    this.initiallyExpanded = false,
    this.onExpansionChanged,
  });

  final String title;

  /// عنوان الحالة المفتوحة (مثل «إظهار أقل»)، أو null ليبقى [title].
  final String? expandedTitle;
  final String? subtitle;
  final IconData? icon;
  final Widget child;
  final bool initiallyExpanded;
  final ValueChanged<bool>? onExpansionChanged;

  @override
  State<MotionExpandable> createState() => _MotionExpandableState();
}

class _MotionExpandableState extends State<MotionExpandable> {
  late bool _expanded = widget.initiallyExpanded;

  void _toggle() {
    setState(() => _expanded = !_expanded);
    AppHaptics.selection(context);
    widget.onExpansionChanged?.call(_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final duration = AppMotion.duration(context, AppMotion.card);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _expanded,
          child: InkWell(
            onTap: _toggle,
            borderRadius: AppRadius.mdAll,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(minHeight: AppSizes.minTouchTarget),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.xs, vertical: AppSpace.sm),
                child: Row(
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon,
                          size: AppSizes.iconMd, color: palette.onPrimary),
                      const SizedBox(width: AppSpace.sm),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _expanded
                                ? widget.expandedTitle ?? widget.title
                                : widget.title,
                            style: TextStyle(
                              fontSize: AppFontSize.bodySmall,
                              fontWeight: FontWeight.w700,
                              color: palette.text,
                            ),
                          ),
                          if (widget.subtitle != null)
                            Text(
                              widget.subtitle!,
                              style: TextStyle(
                                fontSize: AppFontSize.caption,
                                color: palette.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: _expanded ? .5 : 0,
                      duration: duration,
                      curve: AppMotion.standard,
                      child: Icon(Icons.expand_more_rounded,
                          color: palette.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: AppMotion.sizeDuration(context, AppMotion.card),
            curve: AppMotion.emphasized,
            alignment: AlignmentDirectional.topStart,
            child: _expanded
                ? AnimatedOpacity(
                    opacity: 1,
                    duration: duration,
                    child: Padding(
                      padding: const EdgeInsets.only(top: AppSpace.xs),
                      child: widget.child,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// انتقالات الشاشات
// ============================================================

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
    // الشاشة السابقة تنزاح قليلاً وتخفت لتوضيح العمق (تحديد الموقع).
    final outgoing =
        CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic);
    final direction =
        Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    return SlideTransition(
      position: Tween(begin: Offset.zero, end: Offset(-.02 * direction, 0))
          .animate(outgoing),
      child: FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: Offset(.04 * direction, 0), end: Offset.zero)
                .animate(curved),
            child: child,
          )),
    );
  }
}
