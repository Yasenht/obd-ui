import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// رسم مصغّر لسلسلة قراءات حساس واحد.
///
/// يرسم فقط النقاط المتاحة فعلاً (لا استيفاء ولا قيم مصطنعة)، ويُظهر
/// أحدث قيمة بجانب المخطط خارج هذا الودجت.
class SensorSparkline extends StatelessWidget {
  const SensorSparkline({
    super.key,
    required this.values,
    this.color,
    this.height = 52,
    this.showLastPoint = true,
  });

  final List<double> values;
  final Color? color;
  final double height;
  final bool showLastPoint;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final lineColor = color ?? palette.onPrimary;
    if (values.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'قراءتان على الأقل لرسم الاتجاه',
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
        ),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      // طبقة مستقلة: نص يتغير كل ثانية بجوار المخطط لا يعيد رسمه.
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _SparklinePainter(
            values: values,
            color: lineColor,
            gridColor: palette.border,
            fillColor: lineColor.withValues(alpha: 0.12),
            showLastPoint: showLastPoint,
          ),
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({
    required this.values,
    required this.color,
    required this.gridColor,
    required this.fillColor,
    required this.showLastPoint,
  });

  final List<double> values;
  final Color color;
  final Color gridColor;
  final Color fillColor;
  final bool showLastPoint;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.isEmpty) return;

    var min = values.first;
    var max = values.first;
    for (final value in values) {
      if (value < min) min = value;
      if (value > max) max = value;
    }
    final range = max - min;
    final span = range == 0 ? 1.0 : range;

    const padding = 4.0;
    final usableHeight = size.height - padding * 2;
    final step = size.width / (values.length - 1);

    double x(int index) => index * step;
    double y(double value) =>
        padding + (1 - (value - min) / span) * usableHeight;

    // خط أفقي مرجعي خفيف (المتوسط) لتسهيل القراءة البصرية.
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    final average = values.reduce((a, b) => a + b) / values.length;
    canvas.drawLine(
      Offset(0, y(average)),
      Offset(size.width, y(average)),
      gridPaint,
    );

    final path = Path()..moveTo(x(0), y(values.first));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }

    final fillPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fillPath, Paint()..color = fillColor);

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    if (showLastPoint) {
      canvas.drawCircle(
        Offset(x(values.length - 1), y(values.last)),
        3.2,
        Paint()..color = color,
      );
      canvas.drawCircle(
        Offset(x(values.length - 1), y(values.last)),
        1.4,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.color != color ||
        oldDelegate.gridColor != gridColor;
  }
}
