import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'app_colors.dart';
import '../widgets/app_motion.dart';

/// بناء ثيمي التطبيق (فاتح/داكن) من لوحة الألوان ورموز التصميم.
///
/// كل عناصر الواجهة تستمد ألوانها ومقاساتها تلقائياً من [ColorScheme]
/// ورموز app_tokens.dart بحيث يتحول التطبيق كاملاً عند تغيير وضع العرض، ولا
/// تحتاج الشاشات لتكرار الأنماط.
class AppTheme {
  AppTheme._();

  static ThemeData light([AppThemeColors colors = AppThemeColors.original]) =>
      _of(colors, Brightness.light);

  static ThemeData dark([AppThemeColors colors = AppThemeColors.original]) =>
      _of(colors, Brightness.dark);

  /// الثيم لا يتغيّر إلا بتغيّر الألوان، بينما جذر التطبيق يُعاد بناؤه كثيراً
  /// أثناء القراءة الحية: يُبنى مرة ويُعاد استخدامه.
  static final Map<(AppThemeColors, Brightness), ThemeData> _cache =
      <(AppThemeColors, Brightness), ThemeData>{};
  static const int _cacheSize = 8;

  static ThemeData _of(AppThemeColors colors, Brightness brightness) {
    final key = (colors, brightness);
    // الأحدث استخداماً آخِراً: سحب منتقي الألوان لا يُخرج ثيم التطبيق الحالي.
    final cached = _cache.remove(key);
    if (cached != null) return _cache[key] = cached;
    if (_cache.length >= _cacheSize) _cache.remove(_cache.keys.first);
    return _cache[key] = _build(colors: colors, brightness: brightness);
  }

  /// سلّم الطباعة الموحد (أحجام من [AppFontSize]).
  static TextTheme _textTheme(Color text, Color muted) {
    TextStyle s(double size, FontWeight weight,
            {Color? color, double height = AppTypeScale.arabicHeight}) =>
        TextStyle(
          fontSize: size,
          fontWeight: weight,
          color: color ?? text,
          height: height,
        );
    return TextTheme(
      displayLarge: s(AppFontSize.hero, FontWeight.w900, height: 1.1),
      displayMedium: s(AppFontSize.displayLarge, FontWeight.w800, height: 1.15),
      displaySmall: s(AppFontSize.display, FontWeight.w800, height: 1.2),
      headlineLarge: s(AppFontSize.display, FontWeight.w800, height: 1.25),
      headlineMedium: s(AppFontSize.headline, FontWeight.w800, height: 1.3),
      headlineSmall: s(AppFontSize.titleLarge, FontWeight.w800, height: 1.3),
      titleLarge: s(AppFontSize.titleLarge, FontWeight.w700, height: 1.3),
      titleMedium: s(AppFontSize.title, FontWeight.w700, height: 1.35),
      titleSmall: s(AppFontSize.body, FontWeight.w700),
      bodyLarge: s(AppFontSize.title, FontWeight.w400),
      bodyMedium: s(AppFontSize.body, FontWeight.w400),
      bodySmall: s(AppFontSize.caption, FontWeight.w400, color: muted),
      labelLarge: s(AppFontSize.body, FontWeight.w700, height: 1.2),
      labelMedium: s(AppFontSize.caption, FontWeight.w600, height: 1.2),
      labelSmall: s(AppFontSize.micro, FontWeight.w600, height: 1.2),
    );
  }

  static ThemeData _build({
    required AppThemeColors colors,
    required Brightness brightness,
  }) {
    final bool isDark = brightness == Brightness.dark;
    final Palette palette = Palette.resolve(colors, brightness);

    final Color primary = palette.onPrimary;
    final Color background = palette.background;
    final Color card = palette.card;
    final Color text = palette.text;
    final Color textMuted = palette.textMuted;
    final Color border = palette.border;
    final Color surface = palette.surface;
    // AppAccentColor: الإبراز للإجراءات والعناصر المختارة فقط. اللون الأساسي
    // (primary) يبقى للنصوص والروابط والحقول والأزرار الثانوية.
    final AppAccentColor accent = AppAccentColor.resolve(colors, palette);
    WidgetStateProperty<Color?> accentFill() =>
        WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return accent.accentDisabledColor;
          }
          if (states.contains(WidgetState.pressed)) {
            return accent.accentPressedColor;
          }
          return accent.accentColor;
        });
    WidgetStateProperty<Color?> onAccentFill() =>
        WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled)
                ? accent.onAccentDisabledColor
                : accent.onAccentColor);

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: ThemeColorMath.onColor(primary),
      primaryContainer: primary.withValues(alpha: isDark ? 0.22 : 0.12),
      onPrimaryContainer: text,
      secondary: colors.secondary,
      onSecondary: ThemeColorMath.onColor(colors.secondary),
      tertiary: palette.accent,
      onTertiary: ThemeColorMath.onColor(palette.accent),
      error: palette.error,
      onError: isDark ? AppColors.oliveDark : Colors.white,
      errorContainer: palette.tint(palette.error),
      onErrorContainer: palette.error,
      surface: card,
      onSurface: text,
      surfaceContainerLowest: background,
      surfaceContainerLow: background,
      surfaceContainer: card,
      surfaceContainerHigh: surface,
      surfaceContainerHighest: surface,
      outline: border,
      outlineVariant: border.withValues(alpha: 0.6),
      onSurfaceVariant: textMuted,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    final textTheme = _textTheme(text, textMuted);
    const buttonShape = RoundedRectangleBorder(borderRadius: AppRadius.mdAll);
    const buttonText =
        TextStyle(fontSize: AppFontSize.body, fontWeight: FontWeight.w700);
    // أزرار بحد أدنى 48 للمس، ودون ارتفاع ثابت حتى لا تُقص التسميات
    // الطويلة مع تكبير الخط.
    const buttonMinSize = Size(64, AppSizes.minTouchTarget);
    const buttonPadding = EdgeInsets.symmetric(
        horizontal: AppSpace.lg + 2, vertical: AppSpace.md);

    return ThemeData(
      useMaterial3: true,
      extensions: <ThemeExtension<dynamic>>[palette, accent],
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: AppPageTransitions(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: AppPageTransitions(),
        TargetPlatform.linux: AppPageTransitions(),
      }),
      fontFamily: 'Inter',
      fontFamilyFallback: const ['Tajawal'],
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      textTheme: textTheme,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      cardTheme: CardThemeData(
        color: card,
        elevation: isDark ? 0 : 1,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0 : 0.06),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: BorderSide(color: border),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: AppFontSize.titleLarge,
          fontWeight: FontWeight.w800,
          color: text,
          fontFamily: 'Inter',
          fontFamilyFallback: const ['Tajawal'],
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: TextStyle(color: textMuted),
        labelStyle: TextStyle(color: textMuted),
        floatingLabelStyle:
            TextStyle(color: primary, fontWeight: FontWeight.w600),
        helperStyle: TextStyle(color: textMuted, fontSize: AppFontSize.caption),
        errorStyle: TextStyle(
            color: palette.error,
            fontSize: AppFontSize.caption,
            fontWeight: FontWeight.w600),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg, vertical: AppSpace.md + 2),
        border: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: palette.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: palette.error, width: 1.6),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: buttonMinSize,
          padding: buttonPadding,
          elevation: 0,
          shape: buttonShape,
          textStyle: buttonText,
        ).copyWith(
          backgroundColor: accentFill(),
          foregroundColor: onAccentFill(),
          iconColor: onAccentFill(),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      // FilledButton.tonal يأخذ ألوانه من secondaryContainer (لا يتأثر).
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonMinSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: buttonText,
          backgroundColor: accent.accentColor,
          foregroundColor: accent.onAccentColor,
          disabledBackgroundColor: accent.accentDisabledColor,
          disabledForegroundColor: accent.onAccentDisabledColor,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          disabledForegroundColor: textMuted.withValues(alpha: 0.7),
          side: BorderSide(color: primary.withValues(alpha: 0.5)),
          minimumSize: buttonMinSize,
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.lg, vertical: AppSpace.sm + 2),
          shape: buttonShape,
          textStyle: const TextStyle(
              fontSize: AppFontSize.bodySmall, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, AppSizes.minTouchTarget),
          shape: buttonShape,
          textStyle: const TextStyle(
              fontSize: AppFontSize.bodySmall, fontWeight: FontWeight.w700),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize:
              const Size(AppSizes.minTouchTarget, AppSizes.minTouchTarget),
          foregroundColor: text,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent.accentColor,
        foregroundColor: accent.onAccentColor,
        elevation: 2,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: accent.accentContainerColor,
          selectedForegroundColor: text,
          foregroundColor: textMuted,
          side: BorderSide(color: border),
          minimumSize: const Size(0, AppSizes.minTouchTarget),
          textStyle: const TextStyle(
              fontSize: AppFontSize.bodySmall, fontWeight: FontWeight.w700),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return textMuted;
          if (states.contains(WidgetState.selected)) return Colors.white;
          return isDark ? textMuted : Colors.grey.shade300;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return surface;
          }
          if (states.contains(WidgetState.selected)) {
            return accent.accentControlColor;
          }
          return border;
        }),
        // أيقونة داخل المقبض: الحالة لا تُفهم من اللون وحده.
        thumbIcon: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? Icon(Icons.check_rounded,
                    size: 14, color: accent.accentControlColor)
                : null),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.xs + 1))),
        side: BorderSide(color: textMuted, width: 1.6),
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? accent.accentControlColor
                : null),
        checkColor: WidgetStatePropertyAll(accent.onAccentControlColor),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? accent.accentForegroundColor
                : textMuted),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent.accentControlColor,
        inactiveTrackColor: border,
        thumbColor: accent.accentControlColor,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        indicatorColor: accent.accentContainerColor,
        indicatorShape: const StadiumBorder(),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? accent.accentForegroundColor
                  : textMuted,
              size: AppSizes.iconLg,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final bool selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: AppFontSize.micro + 0.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? accent.accentForegroundColor : textMuted,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: card,
        indicatorColor: accent.accentContainerColor,
        selectedIconTheme: IconThemeData(color: accent.accentForegroundColor),
        unselectedIconTheme: IconThemeData(color: textMuted),
        selectedLabelTextStyle: TextStyle(
            color: accent.accentForegroundColor,
            fontWeight: FontWeight.w800,
            fontSize: AppFontSize.caption),
        unselectedLabelTextStyle:
            TextStyle(color: textMuted, fontSize: AppFontSize.caption),
        labelType: NavigationRailLabelType.all,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: textMuted,
        indicatorColor: accent.accentForegroundColor,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: border,
        labelStyle: const TextStyle(
            fontSize: AppFontSize.bodySmall, fontWeight: FontWeight.w800),
        unselectedLabelStyle: const TextStyle(
            fontSize: AppFontSize.bodySmall, fontWeight: FontWeight.w600),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: accent.accentContainerColor,
        labelStyle: TextStyle(color: text, fontSize: AppFontSize.caption),
        side: BorderSide(color: border),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        checkmarkColor: accent.accentForegroundColor,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: palette.error,
        textColor: isDark ? AppColors.oliveDark : Colors.white,
        textStyle: const TextStyle(
            fontSize: AppFontSize.micro, fontWeight: FontWeight.w800),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        textStyle: TextStyle(
            color: isDark ? AppColors.oliveDark : Colors.white,
            fontSize: AppFontSize.caption),
        decoration: BoxDecoration(
          color: isDark ? AppColors.lightBorder : AppColors.oliveDark,
          borderRadius: AppRadius.smAll,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? surface : AppColors.oliveDark,
        contentTextStyle: const TextStyle(
            color: Colors.white, fontSize: AppFontSize.bodySmall, height: 1.4),
        // الشريط داكن في الوضعين: لون إجرائه من لوحة الوضع الداكن.
        actionTextColor: isDark
            ? palette.accent
            : colors.isOriginal
                ? AppColors.secondary
                : Palette.resolve(colors, Brightness.dark).accent,
        behavior: SnackBarBehavior.floating,
        elevation: 2,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.xl))),
        titleTextStyle: TextStyle(
          fontSize: AppFontSize.titleLarge,
          fontWeight: FontWeight.w800,
          color: text,
          height: 1.35,
          fontFamily: 'Inter',
          fontFamilyFallback: const ['Tajawal'],
        ),
        contentTextStyle: TextStyle(
          fontSize: AppFontSize.body,
          color: text,
          height: AppTypeScale.arabicHeight,
          fontFamily: 'Inter',
          fontFamilyFallback: const ['Tajawal'],
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: card,
        showDragHandle: true,
        dragHandleColor: border,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.mdAll,
          side: BorderSide(color: border),
        ),
        textStyle: TextStyle(color: text, fontSize: AppFontSize.body),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        iconColor: primary,
        collapsedIconColor: textMuted,
        textColor: text,
        collapsedTextColor: text,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        collapsedShape:
            const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        expansionAnimationStyle: const AnimationStyle(
          duration: AppMotion.card,
          curve: AppMotion.emphasized,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: border.withValues(alpha: 0.6),
        circularTrackColor: Colors.transparent,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: primary,
        dense: true,
        minVerticalPadding: AppSpace.sm,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(AppRadius.sm),
        thumbColor: WidgetStatePropertyAll(textMuted.withValues(alpha: 0.4)),
      ),
    );
  }
}
