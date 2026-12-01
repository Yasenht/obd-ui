import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/live_value.dart';
import '../theme/app_colors.dart';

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

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = invalid
        ? AppColors.error
        : stale
            ? palette.textMuted
            : palette.onPrimary;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: LiveGaugePainter(
                value: value,
                min: min,
                max: max,
                sessionMin: sessionMin,
                sessionMax: sessionMax,
                color: color,
                trackColor: palette.border,
                markerColor: palette.textMuted,
              ),
            ),
          ),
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
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: value == null ? palette.textMuted : palette.text,
                      ),
                    ),
                  ),
                  if (unit.isNotEmpty)
                    Text(
                      unit,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: unitDirection(unit),
                      style: TextStyle(fontSize: 10, color: palette.textMuted),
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
        style: TextStyle(fontSize: 9, color: Palette.of(context).textMuted),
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
      oldDelegate.trackColor != trackColor;
}

/// مخطط خطي أكبر لسجل قراءة حية: المحور الأفقي زمني فعلي (الفجوات تظهر
/// كما هي)، مع تسميات أدنى/أعلى على المحور الرأسي وبداية/نهاية الفترة.
class LiveLineChart extends StatelessWidget {
  const LiveLineChart({
    super.key,
    required this.points,
    this.color,
    this.height = 180,
    this.format,
  });

  final List<LivePoint> points;
  final Color? color;
  final double height;
  final String Function(num value)? format;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    if (points.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'قراءتان على الأقل لرسم المخطط',
            style: TextStyle(fontSize: 11.5, color: palette.textMuted),
          ),
        ),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: LiveLineChartPainter(
          points: points,
          color: color ?? palette.onPrimary,
          gridColor: palette.border,
          labelColor: palette.textMuted,
          format: format ?? LiveGauge.compactNumber,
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
  });

  final List<LivePoint> points;
  final Color color;
  final Color gridColor;
  final Color labelColor;
  final String Function(num value) format;

  static String clock(DateTime time) {
    final t = time.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  TextPainter _label(String text) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontSize: 9.5, color: labelColor),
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
  }

  @override
  bool shouldRepaint(covariant LiveLineChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor;
}
