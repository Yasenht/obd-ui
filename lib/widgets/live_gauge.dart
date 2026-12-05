import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/live_value.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';

/// مقياس دائري لقراءة حية واحدة، مُدرَّج على المجال الفيزيائي للـ PID
/// (حدود الترميز في الكتالوج) — وليس على "مجال طبيعي" عام.
///
/// لا يلوّن القيمة أخضر/أحمر حسب عتبات عامة: اللون محايد، ويتغيّر فقط
/// عندما تكون القراءة قديمة ([stale]) أو خارج المجال الفيزيائي ([invalid]).
class LiveGauge extends StatelessWidget {
  const LiveGauge({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.valueText,
    required this.unit,
    this.sessionMin,
    this.sessionMax,
    this.stale = false,
    this.invalid = false,
    this.height = 104,
    this.semanticsLabel,
  });

  /// null = لم تُقرأ بعد (يُرسم المسار فقط بلا مؤشر).
  final num? value;
  final double min;
  final double max;
  final String valueText;
  final String unit;
  final num? sessionMin;
  final num? sessionMax;
  final bool stale;
  final bool invalid;
  final double height;

  /// اسم القراءة لقارئ الشاشة (مثل «دوران المحرك»).
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = invalid
        ? palette.error
        : stale
            ? palette.textMuted
            : palette.onPrimary;
    LiveGaugePainter painter(num? shown) => LiveGaugePainter(
          value: shown,
          min: min,
          max: max,
          sessionMin: sessionMin,
          sessionMax: sessionMax,
          color: color,
          trackColor: palette.border,
          markerColor: palette.textMuted,
        );
    final v = value;
    // الرقم يُعرض فوراً بالقيمة الحقيقية؛ القوس وحده ينزلق نحوها خلال
    // ~0.3 ث (أقصر بكثير من فترة الاستطلاع) فلا يتأخر أو يُحرَّف شيء.
    final Widget arc = v == null || AppMotion.reduced(context)
        ? CustomPaint(painter: painter(v))
        : TweenAnimationBuilder<double>(
            tween: Tween<double>(end: v.toDouble()),
            duration: AppMotion.value,
            curve: AppMotion.standard,
            builder: (context, shown, _) =>
                CustomPaint(painter: painter(shown)),
          );
    final state = invalid
        ? '، خارج المجال الفيزيائي'
        : stale
            ? '، قراءة قديمة'
            : '';
    return Semantics(
      label: '${semanticsLabel == null ? '' : '$semanticsLabel: '}'
          '${v == null ? 'لم تُقرأ بعد' : '$valueText $unit'}$state',
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          children: [
            Positioned.fill(child: RepaintBoundary(child: arc)),
            Align(
              alignment: const Alignment(0, 0.05),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        valueText,
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: AppFontSize.titleLarge,
                          fontWeight: FontWeight.w800,
                          color:
                              value == null ? palette.textMuted : palette.text,
                        ),
                      ),
                    ),
                    if (unit.isNotEmpty)
                      Text(
                        unit,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: unitDirection(unit),
                        style: TextStyle(
                            fontSize: AppFontSize.micro,
                            color: palette.textMuted),
                      ),
                  ],
                ),
              ),
            ),
            // حدّا المقياس عند طرفي القوس: القوس يُملأ مع عقارب الساعة دائماً
            // (استعارة مادية)، لذا لا يُعكس الاتجاه في RTL.
            Positioned(
              left: 0,
              bottom: 0,
              child: _EdgeLabel(text: compactNumber(min)),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: _EdgeLabel(text: compactNumber(max)),
            ),
          ],
        ),
      ),
    );
  }

  /// اتجاه عرض الوحدة: الوحدات العربية (ث، دقيقة) RTL، وغيرها LTR.
  static TextDirection unitDirection(String unit) =>
      RegExp(r'[؀-ۿ]').hasMatch(unit) ? TextDirection.rtl : TextDirection.ltr;

  /// تنسيق مختصر لحدود المقياس (16384 → 16k).
  static String compactNumber(num value) {
    final v = value.toDouble();
    if (v.abs() >= 10000) return '${(v / 1000).round()}k';
    if (v == v.roundToDouble()) return v.round().toString();
    if (v.abs() >= 10) return v.toStringAsFixed(0);
    return v.toStringAsFixed(1);
  }
}

class _EdgeLabel extends StatelessWidget {
  const _EdgeLabel({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        textDirection: TextDirection.ltr,
        style: TextStyle(
            fontSize: AppFontSize.tick, color: Palette.of(context).textMuted),
      );
}

/// رسام القوس: 270° تبدأ من أسفل اليسار (135°) وتنتهي أسفل اليمين (45°).
class LiveGaugePainter extends CustomPainter {
  LiveGaugePainter({
    required this.value,
    required this.min,
    required this.max,
    required this.color,
    required this.trackColor,
    required this.markerColor,
    this.sessionMin,
    this.sessionMax,
    this.strokeWidth = 9,
  });

  /// زاوية البداية (راديان، باتجاه عقارب الساعة من محور x الموجب).
  static const double startAngle = 0.75 * math.pi;

  /// طول القوس الكامل.
  static const double sweepAngle = 1.5 * math.pi;

  final num? value;
  final double min;
  final double max;
  final num? sessionMin;
  final num? sessionMax;
  final Color color;
  final Color trackColor;
  final Color markerColor;
  final double strokeWidth;

  /// نسبة القيمة ضمن [min, max] مقصوصة إلى [0, 1]. مجال غير صالح → 0.
  static double fractionFor(num value, double min, double max) {
    if (!min.isFinite || !max.isFinite || !(max > min)) return 0;
    final fraction = (value.toDouble() - min) / (max - min);
    if (fraction.isNaN) return 0;
    return fraction.clamp(0.0, 1.0);
  }

  /// زاوية المؤشر للقيمة (مقصوصة إلى طرفي القوس).
  static double angleFor(num value, double min, double max) =>
      startAngle + sweepAngle * fractionFor(value, min, max);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // ارتفاع القوس = r (أعلى المركز) + r·sin(45°) (أسفله).
    const below = 0.7071;
    final radius = math.max(
      0.0,
      math.min(
            size.width / 2,
            (size.height - strokeWidth) / (1 + below),
          ) -
          strokeWidth / 2,
    );
    if (radius <= 0) return;
    final center = Offset(size.width / 2, strokeWidth / 2 + radius + 1);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, startAngle, sweepAngle, false, track);

    final v = value;
    if (v != null) {
      final fraction = fractionFor(v, min, max);
      final arc = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      // قوس صغير جداً عند الصفر حتى يظهر طرف المؤشر.
      canvas.drawArc(
        rect,
        startAngle,
        math.max(sweepAngle * fraction, 0.001),
        false,
        arc,
      );
    }

    // علامتا أدنى/أعلى الجلسة على المسار (إن وُجدتا).
    final marker = Paint()
      ..color = markerColor
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final mark in <num?>[sessionMin, sessionMax]) {
      if (mark == null) continue;
      final angle = angleFor(mark, min, max);
      final inner = radius - strokeWidth / 2 - 4;
      final outer = radius + strokeWidth / 2 + 1;
      canvas.drawLine(
        center + Offset(math.cos(angle) * inner, math.sin(angle) * inner),
        center + Offset(math.cos(angle) * outer, math.sin(angle) * outer),
        marker,
      );
    }
  }

  @override
  bool shouldRepaint(covariant LiveGaugePainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.min != min ||
      oldDelegate.max != max ||
      oldDelegate.sessionMin != sessionMin ||
      oldDelegate.sessionMax != sessionMax ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.markerColor != markerColor ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// مخطط خطي أكبر لسجل قراءة حية: المحور الأفقي زمني فعلي (الفجوات تظهر
/// كما هي)، مع تسميات أدنى/أعلى على المحور الرأسي وبداية/نهاية الفترة،
/// وخط المتوسط. لمس المخطط أو السحب عليه يحدد أقرب قراءة فعلية ويعرض
/// قيمتها ووقتها (لا قيم مُستكملة بين النقاط).
class LiveLineChart extends StatefulWidget {
  const LiveLineChart({
    super.key,
    required this.points,
    this.color,
    this.height = 180,
    this.format,
    this.unit = '',
  });

  final List<LivePoint> points;
  final Color? color;
  final double height;
  final String Function(num value)? format;

  /// وحدة القياس في تلميح النقطة المحددة.
  final String unit;

  @override
  State<LiveLineChart> createState() => _LiveLineChartState();
}

class _LiveLineChartState extends State<LiveLineChart> {
  double? _touchX;

  void _select(Offset local) {
    setState(() => _touchX = local.dx);
    AppHaptics.selection(context);
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final points = widget.points;
    if (points.length < 2) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'قراءتان على الأقل لرسم المخطط',
            style: TextStyle(
                fontSize: AppFontSize.caption, color: palette.textMuted),
          ),
        ),
      );
    }
    final format = widget.format ?? LiveGauge.compactNumber;
    var lo = points.first.value;
    var hi = lo;
    var sum = 0.0;
    for (final p in points) {
      if (p.value < lo) lo = p.value;
      if (p.value > hi) hi = p.value;
      sum += p.value.toDouble();
    }
    return Semantics(
      label: 'مخطط ${points.length} قراءة: الأدنى ${format(lo)}، '
          'الأعلى ${format(hi)}، المتوسط ${format(sum / points.length)} '
          '${widget.unit}',
      hint: 'المس المخطط لعرض قيمة قراءة محددة',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _select(d.localPosition),
        onHorizontalDragStart: (d) => _select(d.localPosition),
        onHorizontalDragUpdate: (d) =>
            setState(() => _touchX = d.localPosition.dx),
        onHorizontalDragEnd: (_) {},
        onLongPressEnd: (_) => setState(() => _touchX = null),
        child: RepaintBoundary(
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: CustomPaint(
              painter: LiveLineChartPainter(
                points: points,
                color: widget.color ?? palette.onPrimary,
                gridColor: palette.border,
                labelColor: palette.textMuted,
                format: format,
                touchX: _touchX,
                tooltipColor: palette.isDark
                    ? AppColors.lightBorder
                    : AppColors.oliveDark,
                tooltipTextColor:
                    palette.isDark ? AppColors.oliveDark : Colors.white,
                unit: widget.unit,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LiveLineChartPainter extends CustomPainter {
  LiveLineChartPainter({
    required this.points,
    required this.color,
    required this.gridColor,
    required this.labelColor,
    required this.format,
    this.touchX,
    this.tooltipColor = AppColors.oliveDark,
    this.tooltipTextColor = Colors.white,
    this.unit = '',
  });

  final List<LivePoint> points;
  final Color color;
  final Color gridColor;
  final Color labelColor;
  final String Function(num value) format;

  /// موضع اللمس الأفقي (null = لا تحديد).
  final double? touchX;
  final Color tooltipColor;
  final Color tooltipTextColor;
  final String unit;

  static String clock(DateTime time) {
    final t = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  TextPainter _label(String text) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontSize: AppFontSize.tick, color: labelColor),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.isEmpty) return;

    var lo = points.first.value.toDouble();
    var hi = lo;
    for (final p in points) {
      final v = p.value.toDouble();
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
    // سلسلة ثابتة: خط في المنتصف وتسمية واحدة (لا حدود مصطنعة للمحور).
    final flat = hi - lo == 0;
    final span = flat ? 1.0 : hi - lo;

    final maxLabel = _label(format(hi));
    final minLabel = _label(flat ? '' : format(lo));
    final startLabel = _label(clock(points.first.at));
    final endLabel = _label(clock(points.last.at));

    final left = math.max(maxLabel.width, minLabel.width) + 6;
    final bottom = startLabel.height + 4;
    final plot = Rect.fromLTRB(left, 6, size.width - 4, size.height - bottom);
    if (plot.width <= 0 || plot.height <= 0) return;

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    canvas.drawLine(plot.topLeft, plot.topRight, grid);
    canvas.drawLine(
      Offset(plot.left, plot.center.dy),
      Offset(plot.right, plot.center.dy),
      grid,
    );
    canvas.drawLine(plot.bottomLeft, plot.bottomRight, grid);
    canvas.drawLine(plot.topLeft, plot.bottomLeft, grid);

    maxLabel.paint(
      canvas,
      Offset(0, (flat ? plot.center.dy : plot.top) - maxLabel.height / 2),
    );
    if (!flat) {
      minLabel.paint(canvas, Offset(0, plot.bottom - minLabel.height / 2));
    }
    startLabel.paint(canvas, Offset(plot.left, plot.bottom + 3));
    endLabel.paint(
      canvas,
      Offset(plot.right - endLabel.width, plot.bottom + 3),
    );

    final t0 = points.first.at.microsecondsSinceEpoch.toDouble();
    final t1 = points.last.at.microsecondsSinceEpoch.toDouble();
    final tSpan = t1 - t0 <= 0 ? 1.0 : t1 - t0;
    double x(LivePoint p) =>
        plot.left + (p.at.microsecondsSinceEpoch - t0) / tSpan * plot.width;
    double y(LivePoint p) => flat
        ? plot.center.dy
        : plot.top + (1 - (p.value.toDouble() - lo) / span) * plot.height;

    final path = Path()..moveTo(x(points.first), y(points.first));
    for (var i = 1; i < points.length; i++) {
      path.lineTo(x(points[i]), y(points[i]));
    }
    final fill = Path.from(path)
      ..lineTo(x(points.last), plot.bottom)
      ..lineTo(x(points.first), plot.bottom)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.10));
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
        Offset(x(points.last), y(points.last)), 3.2, Paint()..color = color);

    // خط المتوسط (متقطع) مع تسميته — مرجع من البيانات نفسها، لا "مجال طبيعي".
    if (!flat) {
      var sum = 0.0;
      for (final p in points) {
        sum += p.value.toDouble();
      }
      final mean = sum / points.length;
      final my = plot.top + (1 - (mean - lo) / span) * plot.height;
      final dash = Paint()
        ..color = labelColor.withValues(alpha: 0.7)
        ..strokeWidth = 1;
      for (var dx = plot.left; dx < plot.right; dx += 7) {
        canvas.drawLine(
            Offset(dx, my), Offset(math.min(dx + 3.5, plot.right), my), dash);
      }
      final meanLabel = _label('متوسط ${format(mean)}');
      meanLabel.paint(canvas,
          Offset(plot.right - meanLabel.width, my - meanLabel.height - 1));
    }

    // تحديد نقطة: أقرب قراءة فعلية لموضع اللمس + تلميح بالقيمة والوقت.
    final tx = touchX;
    if (tx != null) {
      var nearest = points.first;
      var best = double.infinity;
      for (final p in points) {
        final d = (x(p) - tx).abs();
        if (d < best) {
          best = d;
          nearest = p;
        }
      }
      final px = x(nearest);
      final py = y(nearest);
      canvas.drawLine(
          Offset(px, plot.top),
          Offset(px, plot.bottom),
          Paint()
            ..color = color.withValues(alpha: 0.5)
            ..strokeWidth = 1);
      canvas.drawCircle(Offset(px, py), 5, Paint()..color = color);
      canvas.drawCircle(
          Offset(px, py),
          5,
          Paint()
            ..color = tooltipTextColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
      final tip = TextPainter(
        text: TextSpan(
          text: '${format(nearest.value)}${unit.isEmpty ? '' : ' $unit'}'
              '  •  ${clock(nearest.at)}',
          style: TextStyle(
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w700,
              color: tooltipTextColor),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      const pad = 6.0;
      final w = tip.width + pad * 2;
      final h = tip.height + pad;
      final left =
          (px - w / 2).clamp(0.0, math.max(0.0, size.width - w)).toDouble();
      final top = math.max(0.0, py - h - 10);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(left, top, w, h), const Radius.circular(6)),
        Paint()..color = tooltipColor,
      );
      tip.paint(canvas, Offset(left + pad, top + pad / 2));
    }
  }

  @override
  bool shouldRepaint(covariant LiveLineChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.labelColor != labelColor ||
      oldDelegate.touchX != touchX ||
      oldDelegate.unit != unit;
}
