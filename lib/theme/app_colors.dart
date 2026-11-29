import 'package:flutter/material.dart';

/// لوحة ألوان الهوية البصرية (الزيتوني + الأبيض) ومشتقاتها.
///
/// تُستخدم كأساس قابل للتخصيص: كل الألوان مركزية هنا
/// وترجع الإصدار المناسب حسب وضع العرض (فاتح/داكن).
class AppColors {
  AppColors._();

  // ---- الزيتوني ----
  static const Color primary = Color(0xFF526D82);
  static const Color secondary = Color(0xFF9DB2BF);
  static const Color success = Color(0xFF438A68);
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

  // ---- ألوان دلالية ----
  static const Color warning = Color(0xFFC58A32);
  static const Color error = Color(0xFFC75555);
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
  });

  final bool isDark;
  final Color background;
  final Color card;
  final Color text;
  final Color textMuted;
  final Color border;
  final Color surface;

  /// لون الزيتوني الواضح فوق خلفيات الوضع الحالي (أفتح قليلاً في الوضع الداكن).
  final Color onPrimary;

  static const Palette light = Palette._(
    isDark: false,
    background: AppColors.lightBackground,
    card: AppColors.lightCard,
    text: AppColors.lightText,
    textMuted: AppColors.lightTextMuted,
    border: AppColors.lightBorder,
    surface: AppColors.lightSurface,
    onPrimary: AppColors.olive,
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
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
