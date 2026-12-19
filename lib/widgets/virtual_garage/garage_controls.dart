import 'dart:async';

import 'package:flutter/material.dart';

import '../../screens/appearance_screen.dart' show AppearanceStrings;
import '../../theme/app_colors.dart';
import '../app_color_picker.dart';
import '../app_motion.dart';
import '../vehicle_3d/vehicle_3d_view.dart';

/// سطح زجاجي فوق المشهد: شبه معتم بلا تمويه حقيقي. التمويه فوق مشهد متحرك
/// يعيد الرسم كل إطار ويُبطئ الهواتف الضعيفة، والنص هنا يحتاج خلفية ثابتة.
class GarageGlass extends StatelessWidget {
  const GarageGlass({
    super.key,
    required this.child,
    this.radius = AppRadius.xxl,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.card.withValues(alpha: .93),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: palette.border.withValues(alpha: .8)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 8)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// زر دائري صغير فوق المشهد (إعادة الزاوية، الدوران، ملء الشاشة).
class GarageRoundButton extends StatelessWidget {
  const GarageRoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final accent = AppAccentColor.of(context);
    return Semantics(
      toggled: selected ? true : null,
      child: MotionPress(
        scale: .92,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed == null
              ? null
              : () {
                  AppHaptics.selection(context);
                  onPressed!();
                },
          style: IconButton.styleFrom(
            fixedSize: const Size.square(44),
            minimumSize: const Size.square(44),
            tapTargetSize: MaterialTapTargetSize.padded,
            backgroundColor: selected
                ? accent.accentColor
                : const Color(0xFF0F1216).withValues(alpha: .62),
            disabledBackgroundColor:
                const Color(0xFF0F1216).withValues(alpha: .4),
            foregroundColor: selected ? accent.onAccentColor : Colors.white,
            disabledForegroundColor: Colors.white54,
            shape: CircleBorder(
                side: BorderSide(color: Colors.white.withValues(alpha: .16))),
          ),
          icon: Icon(icon, size: 21),
        ),
      ),
    );
  }
}

/// عنوان صغير داخل لوحة.
class GarageLabel extends StatelessWidget {
  const GarageLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.sm),
        child: Row(
          children: [
            Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      fontWeight: FontWeight.w800,
                      color: Palette.of(context).text)),
            ),
            if (trailing != null) Flexible(flex: 2, child: trailing!),
          ],
        ),
      );
}

/// خيار ضمن مجموعة أو مفتاح تشغيل، بأيقونة ونص.
class GarageChoice extends StatelessWidget {
  const GarageChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.toggle = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  /// مفتاح مستقل (باب، ضوء) لا خيار ضمن مجموعة.
  final bool toggle;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      selected: toggle ? null : selected,
      toggled: toggle ? selected : null,
      inMutuallyExclusiveGroup: !toggle,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: MotionPress(
        child: Opacity(
          opacity: enabled ? 1 : .5,
          child: InkWell(
            borderRadius: AppRadius.mdAll,
            onTap: enabled
                ? () {
                    AppHaptics.selection(context);
                    onTap!();
                  }
                : null,
            child: AnimatedContainer(
              duration: AppMotion.duration(context, AppMotion.short),
              curve: AppMotion.standard,
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md, vertical: AppSpace.sm),
              decoration: BoxDecoration(
                color: selected ? accent.accentContainerColor : palette.surface,
                borderRadius: AppRadius.mdAll,
                border: Border.all(
                  color:
                      selected ? accent.accentForegroundColor : palette.border,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon,
                        size: 18,
                        color: selected
                            ? accent.accentForegroundColor
                            : palette.textMuted),
                    const SizedBox(width: AppSpace.sm),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: AppFontSize.bodySmall,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        color: palette.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// لون دائري قابل للاختيار.
class ColorSwatchButton extends StatelessWidget {
  const ColorSwatchButton({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  /// null = بلا لون محدد بعد.
  final Color? color;
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final fill = color;
    final mark = selected ? Icons.check_rounded : icon;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: MotionPress(
          child: InkResponse(
            radius: 28,
            onTap: onTap == null
                ? null
                : () {
                    AppHaptics.selection(context);
                    onTap!();
                  },
            child: SizedBox.square(
              dimension: 52,
              child: Center(
                child: AnimatedContainer(
                  duration: AppMotion.duration(context, AppMotion.short),
                  curve: AppMotion.standard,
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? palette.onPrimary : palette.border,
                      width: selected ? 2.5 : 1,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: fill ?? palette.surface,
                    ),
                    child: mark == null
                        ? const SizedBox.expand()
                        : Icon(mark,
                            size: 19,
                            color: fill == null
                                ? palette.onPrimary
                                : ThemeColorMath.onColor(fill)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// صف ألوان: الأصلي، ثم ألوان جاهزة، ثم «لون آخر» بمنتقي الألوان.
class GarageColorRow extends StatelessWidget {
  const GarageColorRow({
    super.key,
    required this.value,
    required this.colors,
    required this.otherLabel,
    required this.doneLabel,
    required this.onPick,
    this.original,
    this.originalLabel,
    this.onOriginal,
    this.enabled = true,
  });

  /// null = الأصلي مختار.
  final Color? value;
  final List<(Color, String)> colors;
  final Color? original;
  final String? originalLabel;
  final VoidCallback? onOriginal;
  final String otherLabel;
  final String doneLabel;

  /// [dragging]: صحيح أثناء سحب المنتقي (خطوة تراجع واحدة).
  final void Function(Color color, {bool dragging}) onPick;
  final bool enabled;

  static List<(Color, String)> paints(bool en) => [
        for (final paint in VehiclePaint.values)
          (paint.color, en ? paint.nameEn : paint.nameAr),
      ];

  @override
  Widget build(BuildContext context) {
    final known = value == null || colors.any((c) => c.$1 == value);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (onOriginal != null)
            ColorSwatchButton(
              key: const ValueKey('color-original'),
              color: original,
              icon: Icons.directions_car_rounded,
              label: originalLabel!,
              selected: value == null,
              onTap: enabled ? onOriginal : null,
            ),
          for (final (color, label) in colors)
            ColorSwatchButton(
              key: ValueKey('color-${ThemeColorMath.toHex(color)}'),
              color: color,
              label: label,
              selected: color == value,
              onTap: enabled ? () => onPick(color) : null,
            ),
          ColorSwatchButton(
            key: const ValueKey('color-other'),
            color: known ? null : value,
            icon: Icons.colorize_rounded,
            label: otherLabel,
            selected: !known,
            onTap: enabled ? () => unawaited(_pickOther(context)) : null,
          ),
        ],
      ),
    );
  }

  Future<void> _pickOther(BuildContext context) async {
    final labels = AppearanceStrings.of(context);
    var current = value ?? original ?? VehiclePaint.fallback.color;
    var first = true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      // السيارة تبقى ظاهرة خلف الورقة أثناء اختيار اللون.
      barrierColor: Colors.transparent,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg,
              AppSpace.lg + MediaQuery.viewInsetsOf(context).bottom),
          child: StatefulBuilder(
            builder: (context, setSheetState) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppColorPicker(
                  color: current,
                  onChanged: (value) {
                    setSheetState(() => current = value);
                    onPick(value, dragging: !first);
                    first = false;
                  },
                  hueLabel: labels.hue,
                  shadeLabel: labels.shade,
                  hexLabel: labels.hex,
                  hexError: labels.hexError,
                ),
                const SizedBox(height: AppSpace.lg),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(doneLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
