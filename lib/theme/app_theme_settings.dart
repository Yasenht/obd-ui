/// تخصيص ألوان التطبيق: الألوان الثلاثة التي يختارها المستخدم، والأطقم
/// الجاهزة، وصيغة الحفظ، وحساب التباين.
///
/// هذا الملف منطق صِرف. من يستهلكه:
/// - `Palette.resolve` و`AppAccentColor.resolve` (app_colors.dart) يشتقّان منه
///   ألوان الوضعين.
/// - `AppTheme` (app_theme.dart) يبني منه `ThemeData`.
/// - `AppController.applyAppearance` يحفظه ويطبّقه.
///
/// ألوان الحالات (حرج، تحذير، سليم...) ليست هنا: لا يغيّرها المستخدم.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart';

/// الألوان الثلاثة التي يحددها الطقم أو المستخدم.
@immutable
class AppThemeColors {
  const AppThemeColors({
    required this.primary,
    required this.secondary,
    required this.accent,
  });

  /// الأيقونات والروابط والمقاييس والحدود المختارة.
  final Color primary;

  /// صبغة الخلفيات والبطاقات والنصوص الثانوية.
  final Color secondary;

  /// أزرار الإجراءات والتبويب المختار والمفاتيح.
  final Color accent;

  /// ألوان DriveScope الأصلية: تعيد اللوحتين الثابتتين كما هما.
  static const AppThemeColors original = AppThemeColors(
    primary: Color(0xFF222831),
    secondary: Color(0xFF9CA3AF),
    accent: Color(0xFFFFD369),
  );

  bool get isOriginal => this == original;

  AppThemeColors copyWith({Color? primary, Color? secondary, Color? accent}) =>
      AppThemeColors(
        primary: primary ?? this.primary,
        secondary: secondary ?? this.secondary,
        accent: accent ?? this.accent,
      );

  Map<String, String> toJson() => <String, String>{
        'primary': ThemeColorMath.toHex(primary),
        'secondary': ThemeColorMath.toHex(secondary),
        'accent': ThemeColorMath.toHex(accent),
      };

  /// null إن نقص لون أو كان تالفاً (لا يُخترع لون بديل).
  static AppThemeColors? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final primary = ThemeColorMath.tryParseHex(raw['primary']);
    final secondary = ThemeColorMath.tryParseHex(raw['secondary']);
    final accent = ThemeColorMath.tryParseHex(raw['accent']);
    if (primary == null || secondary == null || accent == null) return null;
    return AppThemeColors(
        primary: primary, secondary: secondary, accent: accent);
  }

  @override
  bool operator ==(Object other) =>
      other is AppThemeColors &&
      other.primary == primary &&
      other.secondary == secondary &&
      other.accent == accent;

  @override
  int get hashCode => Object.hash(primary, secondary, accent);
}

/// الأطقم الجاهزة. لإضافة طقم: سطر هنا يكفي؛ الشاشة والحفظ واختبارات التباين
/// تقرأ القائمة نفسها. لا تغيّر اسم قيمة منشورة (يُحفظ [name]).
enum AppThemePreset {
  original('DriveScope الأصلي', 'Original DriveScope', AppThemeColors.original),
  electricBlue(
    'أزرق كهربائي',
    'Electric Blue',
    AppThemeColors(
      primary: Color(0xFF1D5FD1),
      secondary: Color(0xFF4F6F9F),
      accent: Color(0xFF1F6FEB),
    ),
  ),
  emeraldGreen(
    'أخضر زمردي',
    'Emerald Green',
    AppThemeColors(
      primary: Color(0xFF0B7560),
      secondary: Color(0xFF4F8578),
      accent: Color(0xFF06806A),
    ),
  ),
  midnightPurple(
    'بنفسجي ليلي',
    'Midnight Purple',
    AppThemeColors(
      primary: Color(0xFF6542D8),
      secondary: Color(0xFF6A5F9E),
      accent: Color(0xFF7450EE),
    ),
  ),
  sunsetOrange(
    'برتقالي الغروب',
    'Sunset Orange',
    AppThemeColors(
      primary: Color(0xFFB6480C),
      secondary: Color(0xFFA07C68),
      accent: Color(0xFFFF8A3D),
    ),
  ),
  titaniumGray(
    'رمادي تيتانيوم',
    'Titanium Gray',
    AppThemeColors(
      primary: Color(0xFF4A5560),
      secondary: Color(0xFF87919B),
      accent: Color(0xFF5B6876),
    ),
  ),
  crimsonRed(
    'أحمر قرمزي',
    'Crimson Red',
    AppThemeColors(
      primary: Color(0xFFA80F4E),
      secondary: Color(0xFF93707F),
      accent: Color(0xFFC7175E),
    ),
  ),
  oceanTeal(
    'فيروزي بحري',
    'Ocean Teal',
    AppThemeColors(
      primary: Color(0xFF0B6E83),
      secondary: Color(0xFF5B8A94),
      accent: Color(0xFF0A7C92),
    ),
  );

  const AppThemePreset(this.nameAr, this.nameEn, this.colors);

  final String nameAr;
  final String nameEn;
  final AppThemeColors colors;

  static AppThemePreset? tryParse(Object? raw) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

/// اختيار المستخدم المحفوظ: طقم جاهز، أو ألوانه الخاصة.
///
/// الألوان الخاصة تبقى محفوظة حتى وهو يستخدم طقماً جاهزاً، فيعود إليها متى
/// شاء.
@immutable
class AppThemeSettings {
  const AppThemeSettings.preset(AppThemePreset this.preset, {this.custom});

  const AppThemeSettings.custom(AppThemeColors this.custom) : preset = null;

  static const AppThemeSettings original =
      AppThemeSettings.preset(AppThemePreset.original);

  static const String _customId = 'custom';

  /// null = ألوان المستخدم الخاصة ([custom]).
  final AppThemePreset? preset;
  final AppThemeColors? custom;

  bool get isCustom => preset == null;

  AppThemeColors get colors =>
      preset?.colors ?? custom ?? AppThemeColors.original;

  String encode() => jsonEncode(<String, dynamic>{
        'id': preset?.name ?? _customId,
        if (custom case final AppThemeColors colors) 'custom': colors.toJson(),
      });

  /// لا يرمي أبداً: النص الغائب أو التالف أو الطقم المجهول = الأصلي.
  static AppThemeSettings decode(Object? raw) {
    if (raw is! String || raw.isEmpty) return original;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return original;
      final custom = AppThemeColors.fromJson(map['custom']);
      if (map['id'] == _customId) {
        return custom == null ? original : AppThemeSettings.custom(custom);
      }
      return AppThemeSettings.preset(
          AppThemePreset.tryParse(map['id']) ?? AppThemePreset.original,
          custom: custom);
    } on FormatException {
      return original;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AppThemeSettings &&
      other.preset == preset &&
      other.custom == custom;

  @override
  int get hashCode => Object.hash(preset, custom);
}

/// حساب الألوان: التباين، والإضاءة الثابتة، والبعد عن ألوان الخطر.
abstract final class ThemeColorMath {
  static const double textContrast = 4.5;
  static const double controlContrast = 3;

  /// أقل فرق لوني (CIE76) بين لون المستخدم ولون الحالة الحرجة.
  static const double safetyDistance = 24;

  static const Color _ink = Color(0xFF222831);

  static double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
  }

  /// نص/أيقونة مقروءة فوق [background]: الأبيض أو الداكن، أيهما أوضح.
  static Color onColor(Color background) {
    const white = Color(0xFFFFFFFF);
    final best = contrast(white, background) >= contrast(_ink, background)
        ? white
        : _ink;
    if (contrast(best, background) >= textContrast) return best;
    // منتصف السلّم: الأسود الصرف أو الأبيض يضمن 4.5:1 دائماً.
    const black = Color(0xFF000000);
    return contrast(white, background) >= contrast(black, background)
        ? white
        : black;
  }

  /// يصبغ [neutral] بدرجة [hue] **دون تغيير إضاءته النسبية**، فيبقى تباين كل
  /// النصوص وألوان الحالات فوقه كما هو في اللوحة الأصلية.
  static Color tint(Color neutral, Color hue, double strength) {
    final source = HSLColor.fromColor(hue);
    final saturation = (source.saturation * strength).clamp(0.0, 1.0);
    if (saturation < 0.02) return neutral;
    final target = neutral.computeLuminance();
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 18; i++) {
      final middle = (low + high) / 2;
      final color =
          HSLColor.fromAHSL(1, source.hue, saturation, middle).toColor();
      if (color.computeLuminance() < target) {
        low = middle;
      } else {
        high = middle;
      }
    }
    // التقريب إلى الجانب الآمن: الفاتح لا يغمق، والداكن لا يفتح.
    return _opaque(
        HSLColor.fromAHSL(1, source.hue, saturation, target > 0.18 ? high : low)
            .toColor());
  }

  /// يغمّق [color] أو يفتّحه حتى يبلغ التباين المطلوب مع كل خلفية.
  static Color ensureContrast(Color color, List<(Color, double)> backgrounds) {
    bool passes(Color value) =>
        backgrounds.every((item) => contrast(value, item.$1) >= item.$2);
    if (passes(color)) return _opaque(color);
    final onDark = backgrounds.first.$1.computeLuminance() < 0.18;
    final hsl = HSLColor.fromColor(color);
    for (var step = 1; step <= 100; step++) {
      final lightness = hsl.lightness + (onDark ? step : -step) / 100;
      if (lightness <= 0 || lightness >= 1) break;
      final value = hsl.withLightness(lightness).toColor();
      if (passes(value)) return _opaque(value);
    }
    return onDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
  }

  /// [build] للون المستخدم، مع إزاحة درجته بعيداً عن لون الخطر [critical] إن
  /// التبسا: أحمر الواجهة لا يُشبه «عطل حرج».
  static Color keepApart(
      Color color, Color critical, Color Function(Color color) build) {
    var result = build(color);
    if (distance(result, critical) >= safetyDistance) return result;
    final hsl = HSLColor.fromColor(color);
    final gap = (hsl.hue - HSLColor.fromColor(critical).hue + 540) % 360 - 180;
    // نحو الوردي افتراضياً: الاتجاه الآخر يقترب من لون التحذير.
    final direction = gap > 4 ? 1 : -1;
    for (var step = 1; step <= 24; step++) {
      result = build(
          hsl.withHue((hsl.hue + direction * step * 4 + 360) % 360).toColor());
      if (distance(result, critical) >= safetyDistance) return result;
    }
    return result;
  }

  /// فرق لوني CIE76 (نحو 2 = بالكاد يُلاحظ، 20 فأكثر = لونان مختلفان).
  static double distance(Color a, Color b) {
    final x = _lab(a), y = _lab(b);
    return math.sqrt(math.pow(x.$1 - y.$1, 2) +
        math.pow(x.$2 - y.$2, 2) +
        math.pow(x.$3 - y.$3, 2));
  }

  static (double, double, double) _lab(Color color) {
    double linear(double v) => v <= 0.04045
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    final r = linear(color.r), g = linear(color.g), b = linear(color.b);
    double f(double t) =>
        t > 0.008856 ? math.pow(t, 1 / 3).toDouble() : 7.787 * t + 16 / 116;
    final x = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047);
    final y = f(0.2126 * r + 0.7152 * g + 0.0722 * b);
    final z = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883);
    return (116 * y - 16, 500 * (x - y), 200 * (y - z));
  }

  /// لون 8 بت معتم: المحفوظ والمعروض والمقارَن قيمة واحدة.
  static Color _opaque(Color color) => Color(0xFF000000 | color.toARGB32());

  static String toHex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  /// `#RRGGBB` أو `RRGGBB`؛ null لأي صيغة أخرى.
  static Color? tryParseHex(Object? raw) {
    if (raw is! String) return null;
    final match = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(raw.trim());
    return match == null
        ? null
        : Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
  }
}
