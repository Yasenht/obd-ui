/// رموز التصميم المركزية (Design Tokens) لكل الشاشات.
///
/// هذه هي المرجعية الوحيدة للمسافات والزوايا وأحجام الخطوط والظلال
/// ونقاط التجاوب. الألوان في [AppColors]/[Palette] (app_colors.dart)،
/// والحركة في [AppMotion] (widgets/app_motion.dart). لا تكتب قيماً
/// رقمية جديدة داخل الشاشات: أضفها هنا أولاً إن لزم.
///
/// يُصدَّر هذا الملف من app_colors.dart، لذلك تصل الرموز لكل شاشة
/// تستورد لوحة الألوان دون استيراد إضافي.
library;

import 'package:flutter/material.dart';

/// سلّم المسافات (مضاعفات 4).
abstract final class AppSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 48;

  /// الحشوة الأفقية الموحدة لمحتوى الشاشات.
  static const double screen = 16;
}

/// سلّم الزوايا: خمس قيم فقط + الكبسولة.
abstract final class AppRadius {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double pill = 100;

  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));

  /// زوايا الأوراق السفلية (الأعلى فقط).
  static const BorderRadius sheet =
      BorderRadius.vertical(top: Radius.circular(xxl));
}

/// سلّم أحجام الخطوط. يتبع Material 3 مع حد أدنى مقروء للعربية.
///
/// كل الأحجام تتضخم تلقائياً مع حجم الخط في إعدادات النظام
/// (MediaQuery.textScaler)، حتى سقف [AppTypeScale.maxTextScale].
abstract final class AppFontSize {
  /// تسميات محاور الرسوم وعلامات المقاييس فقط (مساحة ضيقة).
  static const double tick = 10;

  /// شارات صغيرة ووسوم الحالة.
  static const double micro = 11;

  /// تعليقات وأسطر ثانوية.
  static const double caption = 12;

  /// نص أساسي مضغوط داخل البطاقات.
  static const double bodySmall = 13;

  /// النص الأساسي.
  static const double body = 14;

  /// عناوين البطاقات والأقسام.
  static const double title = 16;

  /// عناوين الشاشات الكبيرة.
  static const double titleLarge = 18;

  /// أرقام بارزة صغيرة.
  static const double headline = 20;

  /// قراءات وأرقام رئيسية.
  static const double display = 24;
  static const double displayLarge = 28;

  /// الرقم البطل (مؤشر الصحة).
  static const double hero = 34;

  /// أرقام تُقرأ بنظرة أثناء القيادة: قراءة، ثم السرعة.
  static const double driveValue = 40;
  static const double driveSpeed = 56;
}

/// إعدادات الطباعة العامة.
abstract final class AppTypeScale {
  /// ارتفاع السطر المريح للعربية.
  static const double arabicHeight = 1.45;

  /// سقف تكبير الخط: يحترم إعدادات الوصولية دون كسر التخطيطات الكثيفة.
  static const double maxTextScale = 1.6;
}

/// مقاسات ثابتة للمكوّنات.
abstract final class AppSizes {
  /// أدنى مساحة لمس (WCAG / Material).
  static const double minTouchTarget = 48;
  static const double iconXs = 14;
  static const double iconSm = 16;
  static const double iconMd = 20;
  static const double iconLg = 24;

  /// حاوية الأيقونة في ترويسات البطاقات.
  static const double iconBadge = 38;
}

/// الظلال: مستويان فقط. في الوضع الداكن تُستبدل الظلال بالحدود.
abstract final class AppElevation {
  static List<BoxShadow> level1(bool isDark) => isDark
      ? const <BoxShadow>[]
      : <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ];

  static List<BoxShadow> level2(bool isDark) => isDark
      ? <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ]
      : <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ];
}

/// نقاط التجاوب (Material 3 window size classes).
enum AppWindowSize { compact, medium, expanded }

abstract final class AppBreakpoints {
  static const double medium = 600;
  static const double expanded = 840;

  /// أقصى عرض لعمود التطبيق كاملاً (يُوسَّط بعده على الشاشات العريضة جداً).
  static const double appMaxWidth = 1100;

  /// أقصى عرض لعمود المحتوى على الأجهزة اللوحية حتى تبقى الأسطر مقروءة.
  static const double contentMaxWidth = 760;

  static AppWindowSize of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= expanded) return AppWindowSize.expanded;
    if (width >= medium) return AppWindowSize.medium;
    return AppWindowSize.compact;
  }

  /// عدد أعمدة الشبكات (بطاقات/مقاييس) حسب العرض المتاح فعلاً.
  static int gridColumns(double width,
      {double minTileWidth = 160, int max = 4}) {
    final columns = (width / minTileWidth).floor();
    return columns.clamp(1, max);
  }
}

/// يحصر عمود المحتوى في عرض مقروء ويوسّطه على الشاشات العريضة،
/// ولا يغيّر شيئاً على الهاتف.
class ContentConstraint extends StatelessWidget {
  const ContentConstraint({
    super.key,
    required this.child,
    this.maxWidth = AppBreakpoints.contentMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );
}
