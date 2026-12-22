import 'package:flutter/material.dart';

import 'app_theme_settings.dart';

export 'app_theme_settings.dart';
export 'app_tokens.dart';

/// لوحة ألوان الهوية البصرية ومشتقاتها.
///
/// تُستخدم كأساس قابل للتخصيص: كل الألوان مركزية هنا
/// وترجع الإصدار المناسب حسب وضع العرض (فاتح/داكن).
class AppColors {
  AppColors._();

  // ---- الأساسي (محايد داكن؛ التمييز بالأصفر #FFD369 في AppAccentColor) ----
  static const Color primary = Color(0xFF222831);
  static const Color secondary = Color(0xFF9CA3AF);

  /// لون إبراز ثانوي للعناصر التفاعلية المميزة (المساعد الذكي، المفضلة):
  /// ذهبي داكن من عائلة #FFD369 حتى يُقرأ على الأبيض (6.38:1).
  static const Color accent = Color(0xFF7A5A00);

  // Legacy names remain aliases so existing components share the new palette.
  static const Color olive = primary;
  static const Color oliveDark = Color(0xFF222831);
  static const Color oliveLight = secondary;

  // ---- الوضع الفاتح ----
  static const Color lightBackground = Color(0xFFF5F5F5);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightText = Color(0xFF222831);
  static const Color lightBorder = Color(0xFFE0E2E5);
  static const Color lightSurface = Color(0xFFEEEEEE);
  static const Color lightTextMuted = Color(0xFF626975);

  // ---- الوضع الداكن ----
  static const Color darkBackground = Color(0xFF0D1117);
  static const Color darkCard = Color(0xFF161B22);
  static const Color darkText = Color(0xFFEEEEEE);
  static const Color darkBorder = Color(0xFF30363D);
  static const Color darkSurface = Color(0xFF222831);
  static const Color darkTextMuted = Color(0xFF9CA3AF);

  // ---- ألوان دلالية (الوضع الفاتح: تباين ≥ 4.5:1 على الأبيض) ----
  static const Color success = Color(0xFF3A7D5C);
  static const Color warning = Color(0xFF9A6414);
  static const Color error = Color(0xFFB84A4A);
  static const Color info = Color(0xFF2F6F9F);
  static const Color maintenance = Color(0xFF6B5CA5);

  // ---- ألوان دلالية للوضع الداكن (تباين ≥ 4.5:1 على البطاقة الداكنة) ----
  static const Color successOnDark = Color(0xFF7CC9A0);
  static const Color warningOnDark = Color(0xFFE8B464);
  static const Color errorOnDark = Color(0xFFF08A8A);
  static const Color infoOnDark = Color(0xFF8CC4EC);
  static const Color maintenanceOnDark = Color(0xFFB9ADEB);
  static const Color accentOnDark = Color(0xFFFFD369);

  /// يحوّل لوناً دلالياً إلى نسخته المقروءة في الوضع الحالي.
  ///
  /// المكوّنات المشتركة (الوسوم، اللافتات، الشرائح) تستدعيها على أي لون
  /// تستقبله، فتبقى النصوص الملونة مقروءة في الوضع الداكن دون أن تعرف
  /// كل شاشة بذلك. الألوان غير الدلالية تُعاد كما هي.
  static Color readable(Color color, {required bool isDark}) {
    if (!isDark) return color;
    if (color == success) return successOnDark;
    if (color == warning) return warningOnDark;
    if (color == error) return errorOnDark;
    if (color == info) return infoOnDark;
    if (color == maintenance) return maintenanceOnDark;
    if (color == accent) return accentOnDark;
    if (color == primary) return secondary;
    return color;
  }
}

/// نبرة دلالية موحدة لكل الحالات في التطبيق.
///
/// كل نبرة لها لون وأيقونة ووصف نصي، حتى لا يُعتمد على اللون وحده
/// لإيصال المعنى (فحص الوصولية).
/// AppAccentColor — لون الإبراز المركزي للإجراءات والعناصر المختارة.
///
/// مصدر واحد قابل للتهيئة: أزرار الإجراء الأساسية، «عرض المزيد»، مؤشرات
/// التنقل والعناصر المختارة والمفاتيح الفعّالة. لا يستبدل اللون الأساسي ولا
/// ألوان الحالات الدلالية (حرج/تحذير/سليم) ولا خلفيات الوضع الداكن.
///
/// [light] و[dark] هما الأصل. ألوان المستخدم تُشتق في [resolve] وتصل إلى كل
/// الشاشات عبر [of] (امتداد `ThemeData`)، فلا تستخدم [base] داخل شاشة.
///
/// الاختيار: #FFD369 (أصفر دافئ) من لوحة المالك. النص فوقه #222831
/// (10.43:1)، ومشتقاته من عائلة الأصفر نفسها. التباين موثّق في
/// TEST_REPORT.md (الجزء 19).
@immutable
class AppAccentColor extends ThemeExtension<AppAccentColor> {
  const AppAccentColor._({
    required this.accentColor,
    required this.accentPressedColor,
    required this.accentContainerColor,
    required this.onAccentColor,
    required this.accentForegroundColor,
    required this.accentDisabledColor,
    required this.onAccentDisabledColor,
    required this.accentBorderColor,
    required this.accentControlColor,
    required this.onAccentControlColor,
  });

  /// اللون الأساس (تعبئة الأزرار في الوضعين).
  static const Color base = Color(0xFFFFD369);

  /// تعبئة الإجراء الأساسي. النص فوقها [onAccentColor] (10.43:1).
  final Color accentColor;

  /// أثناء الضغط فقط (حالة عابرة).
  final Color accentPressedColor;

  /// خلفية العنصر المختار (مؤشر التنقل، الشريحة المختارة).
  final Color accentContainerColor;

  /// النص/الأيقونة فوق [accentColor]: داكن لا الأبيض (الأبيض 1.42:1).
  final Color onAccentColor;

  /// اللون كنص/أيقونة فوق خلفيات الصفحة: ذهبي داكن في الفاتح (6.38:1 على
  /// الأبيض)، والأساس نفسه في الداكن (13.31:1 على الخلفية).
  final Color accentForegroundColor;

  /// تعبئة الإجراء المعطّل ونصه.
  final Color accentDisabledColor;
  final Color onAccentDisabledColor;

  /// حدود العناصر المبرزة (أزرار «عرض المزيد» المحددة).
  final Color accentBorderColor;

  /// عناصر التحكم المختارة (مسار المفتاح، مربع الاختيار): ≥ 3:1 مقابل
  /// السطح في الوضعين، ورمزها [onAccentControlColor] (≥ 4.5:1).
  final Color accentControlColor;
  final Color onAccentControlColor;

  static const AppAccentColor light = AppAccentColor._(
    accentColor: base,
    accentPressedColor: Color(0xFFF5C451),
    accentContainerColor: Color(0xFFFFF4D6),
    onAccentColor: AppColors.oliveDark,
    accentForegroundColor: Color(0xFF7A5A00),
    accentDisabledColor: Color(0xFFEEEEEE),
    onAccentDisabledColor: AppColors.lightTextMuted,
    accentBorderColor: Color(0x997A5A00),
    accentControlColor: Color(0xFF7A5A00),
    onAccentControlColor: Colors.white,
  );

  static const AppAccentColor dark = AppAccentColor._(
    accentColor: base,
    accentPressedColor: Color(0xFFF5C451),
    accentContainerColor: Color(0xFF3D3522),
    onAccentColor: AppColors.oliveDark,
    accentForegroundColor: base,
    accentDisabledColor: Color(0xFF222831),
    onAccentDisabledColor: AppColors.darkTextMuted,
    accentBorderColor: Color(0x99FFD369),
    accentControlColor: base,
    onAccentControlColor: AppColors.oliveDark,
  );

  static AppAccentColor forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static AppAccentColor of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppAccentColor>() ?? forBrightness(theme.brightness);
  }

  /// مشتقات لون الإبراز الذي اختاره المستخدم، بتباين مضمون فوق [palette].
  static AppAccentColor resolve(AppThemeColors colors, Palette palette) {
    if (colors.isOriginal) return palette.isDark ? dark : light;
    final isDark = palette.isDark;
    // التعبئة تتميّز عن البطاقة (لا زر أبيض على أبيض، ولا أسود على أسود).
    final fill = ThemeColorMath.keepApart(
        colors.accent,
        palette.error,
        (color) => ThemeColorMath.ensureContrast(
            color, [(palette.card, isDark ? 1.8 : 1.4)]));
    final hsl = HSLColor.fromColor(fill);
    final pressed = hsl
        .withLightness((hsl.lightness + (hsl.lightness > 0.2 ? -0.07 : 0.07))
            .clamp(0.0, 1.0))
        .toColor();
    final container = Color.lerp(palette.card, fill, isDark ? 0.24 : 0.16)!;
    final foreground = ThemeColorMath.keepApart(
        colors.accent,
        palette.error,
        (color) => ThemeColorMath.ensureContrast(color, [
              (palette.card, ThemeColorMath.textContrast),
              (palette.background, ThemeColorMath.textContrast),
              (palette.surface, ThemeColorMath.textContrast),
              (container, ThemeColorMath.controlContrast),
            ]));
    final control = isDark
        ? ThemeColorMath.ensureContrast(
            fill, [(palette.card, ThemeColorMath.controlContrast)])
        : foreground;
    return AppAccentColor._(
      accentColor: fill,
      accentPressedColor: pressed,
      accentContainerColor: container,
      onAccentColor: ThemeColorMath.onColor(fill),
      accentForegroundColor: foreground,
      accentDisabledColor: palette.surface,
      onAccentDisabledColor: palette.textMuted,
      accentBorderColor: foreground.withValues(alpha: 0.6),
      accentControlColor: control,
      onAccentControlColor: ThemeColorMath.onColor(control),
    );
  }

  @override
  AppAccentColor copyWith() => this;

  @override
  AppAccentColor lerp(covariant AppAccentColor? other, double t) {
    if (other == null || identical(this, other)) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppAccentColor._(
      accentColor: mix(accentColor, other.accentColor),
      accentPressedColor: mix(accentPressedColor, other.accentPressedColor),
      accentContainerColor:
          mix(accentContainerColor, other.accentContainerColor),
      onAccentColor: mix(onAccentColor, other.onAccentColor),
      accentForegroundColor:
          mix(accentForegroundColor, other.accentForegroundColor),
      accentDisabledColor: mix(accentDisabledColor, other.accentDisabledColor),
      onAccentDisabledColor:
          mix(onAccentDisabledColor, other.onAccentDisabledColor),
      accentBorderColor: mix(accentBorderColor, other.accentBorderColor),
      accentControlColor: mix(accentControlColor, other.accentControlColor),
      onAccentControlColor:
          mix(onAccentControlColor, other.onAccentControlColor),
    );
  }
}

enum StatusTone {
  /// عطل حرج / فشل.
  critical,

  /// تحذير / يحتاج انتباهاً.
  warning,

  /// سليم / نجاح.
  healthy,

  /// معلومة محايدة.
  info,

  /// صيانة.
  maintenance,

  /// غير متاح / معطّل / غير معروف.
  neutral,
}

extension StatusToneX on StatusTone {
  Color color(Palette palette) => switch (this) {
        StatusTone.critical => palette.error,
        StatusTone.warning => palette.warning,
        StatusTone.healthy => palette.success,
        StatusTone.info => palette.info,
        StatusTone.maintenance => palette.maintenance,
        StatusTone.neutral => palette.textMuted,
      };

  IconData get icon => switch (this) {
        StatusTone.critical => Icons.error_rounded,
        StatusTone.warning => Icons.warning_amber_rounded,
        StatusTone.healthy => Icons.check_circle_rounded,
        StatusTone.info => Icons.info_rounded,
        StatusTone.maintenance => Icons.build_circle_rounded,
        StatusTone.neutral => Icons.remove_circle_outline_rounded,
      };

  /// وصف نصي قصير يرافق اللون (لقارئ الشاشة وللمستخدم).
  String get label => switch (this) {
        StatusTone.critical => 'حرج',
        StatusTone.warning => 'تحذير',
        StatusTone.healthy => 'سليم',
        StatusTone.info => 'معلومة',
        StatusTone.maintenance => 'صيانة',
        StatusTone.neutral => 'غير متاح',
      };
}

/// ألوان "حسب الموضع": تغلّف ألوان الوضع الحالي في كائن واحد
/// حتى لا تُستدعى `Theme.of(context).brightness` في كل سطر.
///
/// [light] و[dark] هما الأصل. تخصيص المستخدم يغيّر الأساسي والخلفيات والإبراز
/// فقط ([resolve])؛ ألوان الحالات ثابتة في كل الأطقم.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette._({
    required this.isDark,
    required this.background,
    required this.card,
    required this.text,
    required this.textMuted,
    required this.border,
    required this.surface,
    required this.onPrimary,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.maintenance,
    required this.accent,
  });

  final bool isDark;
  final Color background;
  final Color card;
  final Color text;
  final Color textMuted;
  final Color border;
  final Color surface;

  /// اللون الأساسي الواضح فوق خلفيات الوضع الحالي (أفتح قليلاً في الوضع الداكن).
  final Color onPrimary;

  // ---- ألوان دلالية مقروءة في الوضع الحالي ----
  final Color success;
  final Color warning;
  final Color error;
  final Color info;
  final Color maintenance;
  final Color accent;

  /// لون العناصر المعطّلة (نص/أيقونة).
  Color get disabled => textMuted.withValues(alpha: 0.55);

  /// «متصل / سليم» في شارات الاتصال ومصادر القراءة: أخضر في الفاتح، ورمادي
  /// هادئ في الداكن (اختيار التصميم الأصلي). لا يتبع تخصيص المستخدم.
  Color get healthy => isDark ? AppColors.oliveLight : success;

  /// النص فوق زر أو شارة بلون [error] (الحذف والإيقاف).
  Color get onError => isDark ? AppColors.oliveDark : Colors.white;

  /// خلفية خفيفة لأي لون دلالي (شارات، لافتات).
  Color tint(Color color, [double alpha = 0.10]) =>
      color.withValues(alpha: isDark ? alpha + 0.04 : alpha);

  /// النسخة المقروءة من لون دلالي في هذا الوضع.
  ///
  /// ألوان الهوية الثابتة ([AppColors.primary] و[AppColors.accent]) تتحول إلى
  /// ما اختاره المستخدم.
  Color readable(Color color) {
    if (color == AppColors.primary) return onPrimary;
    if (color == AppColors.accent) return accent;
    return AppColors.readable(color, isDark: isDark);
  }

  static const Palette light = Palette._(
    isDark: false,
    background: AppColors.lightBackground,
    card: AppColors.lightCard,
    text: AppColors.lightText,
    textMuted: AppColors.lightTextMuted,
    border: AppColors.lightBorder,
    surface: AppColors.lightSurface,
    onPrimary: AppColors.olive,
    success: AppColors.success,
    warning: AppColors.warning,
    error: AppColors.error,
    info: AppColors.info,
    maintenance: AppColors.maintenance,
    accent: AppColors.accent,
  );

  static const Palette dark = Palette._(
    isDark: true,
    background: AppColors.darkBackground,
    card: AppColors.darkCard,
    text: AppColors.darkText,
    textMuted: AppColors.darkTextMuted,
    border: AppColors.darkBorder,
    surface: AppColors.darkSurface,
    onPrimary: AppColors.oliveLight,
    success: AppColors.successOnDark,
    warning: AppColors.warningOnDark,
    error: AppColors.errorOnDark,
    info: AppColors.infoOnDark,
    maintenance: AppColors.maintenanceOnDark,
    accent: AppColors.accentOnDark,
  );

  static Palette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<Palette>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  /// لوحة الوضع المطلوب بألوان المستخدم.
  ///
  /// الخلفيات تُصبغ بإضاءتها الأصلية نفسها، فتبقى النصوص وألوان الحالات
  /// مقروءة فوقها مهما اختار المستخدم.
  static Palette resolve(AppThemeColors colors, Brightness brightness) {
    final base = brightness == Brightness.dark ? dark : light;
    if (colors.isOriginal) return base;
    Color tint(Color neutral) => ThemeColorMath.tint(
        neutral, colors.secondary, base.isDark ? 0.75 : 0.6);
    final background = tint(base.background);
    final card = base.isDark ? tint(base.card) : base.card;
    final surface = tint(base.surface);
    final tinted = Palette._(
      isDark: base.isDark,
      background: background,
      card: card,
      text: base.text,
      textMuted: tint(base.textMuted),
      border: tint(base.border),
      surface: surface,
      onPrimary: ThemeColorMath.keepApart(
          colors.primary,
          base.error,
          (color) => ThemeColorMath.ensureContrast(color, [
                (card, ThemeColorMath.textContrast),
                (background, ThemeColorMath.textContrast),
                (surface, ThemeColorMath.textContrast),
              ])),
      success: base.success,
      warning: base.warning,
      error: base.error,
      info: base.info,
      maintenance: base.maintenance,
      accent: base.accent,
    );
    return tinted._withAccent(
        AppAccentColor.resolve(colors, tinted).accentForegroundColor);
  }

  Palette _withAccent(Color accent) => Palette._(
        isDark: isDark,
        background: background,
        card: card,
        text: text,
        textMuted: textMuted,
        border: border,
        surface: surface,
        onPrimary: onPrimary,
        success: success,
        warning: warning,
        error: error,
        info: info,
        maintenance: maintenance,
        accent: accent,
      );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(covariant Palette? other, double t) {
    if (other == null || identical(this, other)) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette._(
      isDark: t < 0.5 ? isDark : other.isDark,
      background: mix(background, other.background),
      card: mix(card, other.card),
      text: mix(text, other.text),
      textMuted: mix(textMuted, other.textMuted),
      border: mix(border, other.border),
      surface: mix(surface, other.surface),
      onPrimary: mix(onPrimary, other.onPrimary),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      error: mix(error, other.error),
      info: mix(info, other.info),
      maintenance: mix(maintenance, other.maintenance),
      accent: mix(accent, other.accent),
    );
  }
}
