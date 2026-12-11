import 'package:flutter/material.dart';

export 'app_tokens.dart';

/// لوحة ألوان الهوية البصرية ومشتقاتها.
///
/// تُستخدم كأساس قابل للتخصيص: كل الألوان مركزية هنا
/// وترجع الإصدار المناسب حسب وضع العرض (فاتح/داكن).
class AppColors {
  AppColors._();

  // ---- الأساسي (أزرق أردوازي) ----
  static const Color primary = Color(0xFF526D82);
  static const Color secondary = Color(0xFF9DB2BF);

  /// لون إبراز ثانوي للعناصر التفاعلية المميزة (المساعد الذكي، المفضلة).
  static const Color accent = Color(0xFF3E8E9E);

  // Legacy names remain aliases so existing components share the new palette.
  static const Color olive = primary;
  static const Color oliveDark = Color(0xFF27374D);
  static const Color oliveLight = secondary;

  // ---- الوضع الفاتح ----
  static const Color lightBackground = Color(0xFFF5F7FA);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightText = Color(0xFF27374D);
  static const Color lightBorder = Color(0xFFDDE6ED);
  static const Color lightSurface = Color(0xFFF5F7FA);
  static const Color lightTextMuted = Color(0xFF526D82);

  // ---- الوضع الداكن ----
  static const Color darkBackground = Color(0xFF172432);
  static const Color darkCard = Color(0xFF27374D);
  static const Color darkText = Color(0xFFF5F7FA);
  static const Color darkBorder = Color(0xFF526D82);
  static const Color darkSurface = Color(0xFF344C60);
  static const Color darkTextMuted = Color(0xFFCCD9E1);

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
  static const Color accentOnDark = Color(0xFF7FCAD6);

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
/// الاختيار: #FE7743 من لوحة Color Hunt
/// (colorhunt.co/palette/fe7743273f4f447d9bd7d7d7) التي تطابق محايداتها
/// لوحة التطبيق (#273F4F≈#27374D، #447D9B≈#526D82). تدرّجه 17° بعيد عن
/// التحذير (36°) ومتميز عن الخطأ الطوبي الداكن. التباين موثّق في
/// TEST_REPORT.md (الجزء 12).
@immutable
class AppAccentColor {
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
  static const Color base = Color(0xFFFE7743);

  /// تعبئة الإجراء الأساسي. النص فوقها [onAccentColor] (4.56:1).
  final Color accentColor;

  /// أثناء الضغط فقط (حالة عابرة).
  final Color accentPressedColor;

  /// خلفية العنصر المختار (مؤشر التنقل، الشريحة المختارة).
  final Color accentContainerColor;

  /// النص/الأيقونة فوق [accentColor]: كحلي الهوية لا الأبيض (الأبيض 2.65:1).
  final Color onAccentColor;

  /// اللون كنص/أيقونة فوق خلفيات الصفحة: أغمق في الفاتح (5.34:1 على
  /// الأبيض)، والأساس نفسه في الداكن (5.94:1 على الخلفية).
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
    accentPressedColor: Color(0xFFF06A38),
    accentContainerColor: Color(0xFFFFECE5),
    onAccentColor: AppColors.oliveDark,
    accentForegroundColor: Color(0xFFB8461A),
    accentDisabledColor: Color(0xFFE6EAEF),
    onAccentDisabledColor: AppColors.lightTextMuted,
    accentBorderColor: Color(0x99B8461A),
    accentControlColor: Color(0xFFB8461A),
    onAccentControlColor: Colors.white,
  );

  static const AppAccentColor dark = AppAccentColor._(
    accentColor: base,
    accentPressedColor: Color(0xFFF06A38),
    accentContainerColor: Color(0xFF5B464B),
    onAccentColor: AppColors.oliveDark,
    accentForegroundColor: base,
    accentDisabledColor: Color(0xFF34465A),
    onAccentDisabledColor: AppColors.darkTextMuted,
    accentBorderColor: Color(0x99FE7743),
    accentControlColor: base,
    onAccentControlColor: AppColors.oliveDark,
  );

  static AppAccentColor forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static AppAccentColor of(BuildContext context) =>
      forBrightness(Theme.of(context).brightness);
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
class Palette {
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

  /// خلفية خفيفة لأي لون دلالي (شارات، لافتات).
  Color tint(Color color, [double alpha = 0.10]) =>
      color.withValues(alpha: isDark ? alpha + 0.04 : alpha);

  /// النسخة المقروءة من لون دلالي في هذا الوضع.
  Color readable(Color color) => AppColors.readable(color, isDark: isDark);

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

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
