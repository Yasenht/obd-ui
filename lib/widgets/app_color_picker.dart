import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// منتقي ألوان مدمج (بلا مكتبة خارجية): مربع التشبّع والسطوع، شريط الدرجة،
/// وحقل الرمز `#RRGGBB`.
///
/// يُشعر [onChanged] مع كل حركة حتى تتحدث المعاينة فوراً. المربع والشريط
/// يبقيان من اليسار لليمين في العربية أيضاً: هما مقياس لوني لا نص.
class AppColorPicker extends StatefulWidget {
  const AppColorPicker({
    super.key,
    required this.color,
    required this.onChanged,
    required this.hueLabel,
    required this.shadeLabel,
    required this.hexLabel,
    required this.hexError,
  });

  final Color color;
  final ValueChanged<Color> onChanged;
  final String hueLabel;
  final String shadeLabel;
  final String hexLabel;
  final String hexError;

  static const Key shadeKey = ValueKey<String>('color-picker-shade');
  static const Key hueKey = ValueKey<String>('color-picker-hue');
  static const Key hexKey = ValueKey<String>('color-picker-hex');

  @override
  State<AppColorPicker> createState() => _AppColorPickerState();
}

class _AppColorPickerState extends State<AppColorPicker> {
  // الدرجة محفوظة هنا لأن الرمادي والأسود يفقدانها عند التحويل من RGB.
  late HSVColor _hsv = HSVColor.fromColor(widget.color);
  late final TextEditingController _hex =
      TextEditingController(text: ThemeColorMath.toHex(widget.color));
  bool _hexInvalid = false;

  @override
  void didUpdateWidget(AppColorPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    // تغيير من الخارج (طقم آخر) فقط، لا صدى اختيارنا نفسه.
    if (widget.color != _rgb(_hsv)) {
      _hsv = HSVColor.fromColor(widget.color);
      _hex.text = ThemeColorMath.toHex(widget.color);
      _hexInvalid = false;
    }
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  static Color _rgb(HSVColor hsv) =>
      Color(0xFF000000 | hsv.toColor().toARGB32());

  void _pick(HSVColor value) {
    final color = _rgb(value);
    setState(() {
      _hsv = value;
      _hex.text = ThemeColorMath.toHex(color);
      _hexInvalid = false;
    });
    widget.onChanged(color);
  }

  void _typeHex(String text) {
    final color = ThemeColorMath.tryParseHex(text);
    setState(() {
      // لا يظهر الخطأ أثناء الكتابة، بل حين يكتمل الطول بصيغة غير صالحة.
      _hexInvalid = color == null && text.replaceAll('#', '').length >= 6;
      if (color != null) _hsv = HSVColor.fromColor(color);
    });
    if (color != null) widget.onChanged(color);
  }

  void _shiftBrightness(double delta) =>
      _pick(_hsv.withValue((_hsv.value + delta).clamp(0.0, 1.0)));

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _shadeArea(palette),
              const SizedBox(height: AppSpace.sm),
              _hueSlider(palette),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        TextField(
          key: AppColorPicker.hexKey,
          controller: _hex,
          onChanged: _typeHex,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]')),
            LengthLimitingTextInputFormatter(7),
          ],
          decoration: InputDecoration(
            labelText: widget.hexLabel,
            errorText: _hexInvalid ? widget.hexError : null,
            prefixIcon: Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: ColorDot(color: _rgb(_hsv)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _shadeArea(Palette palette) {
    return Semantics(
      slider: true,
      label: widget.shadeLabel,
      value: ThemeColorMath.toHex(_rgb(_hsv)),
      increasedValue: ThemeColorMath.toHex(
          _rgb(_hsv.withValue((_hsv.value + .05).clamp(0, 1)))),
      decreasedValue: ThemeColorMath.toHex(
          _rgb(_hsv.withValue((_hsv.value - .05).clamp(0, 1)))),
      onIncrease: () => _shiftBrightness(0.05),
      onDecrease: () => _shiftBrightness(-0.05),
      child: SizedBox(
        height: 148,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, 148);
            void move(Offset position) => _pick(_hsv
                .withSaturation((position.dx / size.width).clamp(0.0, 1.0))
                .withValue(1 - (position.dy / size.height).clamp(0.0, 1.0)));
            // اللمسة ملك المربع من بدايتها، فلا تمرّر الصفحة بدل اختيار اللون.
            return RawGestureDetector(
              key: AppColorPicker.shadeKey,
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              gestures: <Type, GestureRecognizerFactory>{
                EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                    EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {}),
              },
              child: Listener(
                onPointerDown: (event) => move(event.localPosition),
                onPointerMove: (event) => move(event.localPosition),
                child: CustomPaint(
                  size: size,
                  painter: _ShadePainter(hsv: _hsv, border: palette.border),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _hueSlider(Palette palette) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 14,
        trackShape: const _HueTrackShape(),
        thumbColor: HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor(),
        thumbShape: const _RingThumbShape(),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
        showValueIndicator: ShowValueIndicator.never,
      ),
      child: Slider(
        key: AppColorPicker.hueKey,
        value: _hsv.hue.clamp(0.0, 360.0),
        max: 360,
        semanticFormatterCallback: (value) =>
            '${widget.hueLabel} ${value.round()}°',
        onChanged: (hue) => _pick(_hsv.withHue(hue)),
      ),
    );
  }
}

/// نقطة لون بحافة، تبقى مرئية حتى لو طابق اللون الخلفية.
class ColorDot extends StatelessWidget {
  const ColorDot({super.key, required this.color, this.size = 24});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
                color: Palette.of(context).textMuted.withValues(alpha: 0.6)),
          ),
        ),
      );
}

class _ShadePainter extends CustomPainter {
  const _ShadePainter({required this.hsv, required this.border});

  final HSVColor hsv;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape =
        RRect.fromRectAndRadius(rect, const Radius.circular(AppRadius.md));
    final hue = HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor();
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawRect(
          rect,
          Paint()
            ..shader =
                LinearGradient(colors: [Colors.white, hue]).createShader(rect))
      ..drawRect(
          rect,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black],
            ).createShader(rect))
      ..restore()
      ..drawRRect(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = border);
    const radius = 11.0;
    final center = Offset(
      (hsv.saturation * size.width).clamp(radius, size.width - radius),
      ((1 - hsv.value) * size.height).clamp(radius, size.height - radius),
    );
    _paintRing(canvas, center, radius, hsv.toColor());
  }

  @override
  bool shouldRepaint(_ShadePainter oldDelegate) =>
      oldDelegate.hsv != hsv || oldDelegate.border != border;
}

/// حلقة بيضاء بحافة داكنة: تُرى فوق أي لون.
void _paintRing(Canvas canvas, Offset center, double radius, Color fill) {
  canvas
    ..drawCircle(center, radius, Paint()..color = Colors.black54)
    ..drawCircle(center, radius - 1, Paint()..color = Colors.white)
    ..drawCircle(center, radius - 4, Paint()..color = fill);
}

class _RingThumbShape extends SliderComponentShape {
  const _RingThumbShape();

  static const double _radius = 13;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.fromRadius(_radius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) =>
      _paintRing(context.canvas, center, _radius, sliderTheme.thumbColor!);
}

class _HueTrackShape extends RoundedRectSliderTrackShape {
  const _HueTrackShape();

  static final List<Color> _colors = [
    for (var hue = 0; hue <= 360; hue += 60)
      HSVColor.fromAHSV(1, hue.toDouble(), 1, 1).toColor(),
  ];

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      Paint()..shader = LinearGradient(colors: _colors).createShader(rect),
    );
  }
}
