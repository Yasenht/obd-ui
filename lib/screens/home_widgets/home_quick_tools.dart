import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/common.dart';
import '../main_shell.dart' show openToolsTab;
import 'vehicle_overview.dart' show AppToolEntry, AppToolIds, appTools;

// ============================================================
// HomeQuickToolsSection — أدوات الرئيسية المختارة (3) + «عرض المزيد»
// ============================================================
//
// الفحص الشامل ← مركز الصيانة ← الرحلات، من قائمة الأدوات الموحدة
// [appTools] نفسها (نفس الشاشات والمسارات). «عرض المزيد» يفتح تبويب
// «الأدوات» (AllToolsScreen) — شاشة واحدة لكل الأدوات الاثنتي عشرة.

class _Strings {
  const _Strings._(this.en);
  final bool en;

  static _Strings of(BuildContext context) =>
      _Strings._(Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String get title => en ? 'Tools' : 'الأدوات';
  String get subtitle => en
      ? 'Most used — all 12 tools in Tools'
      : 'الأكثر استخداماً — وكل الأدوات في «الأدوات»';
  String get viewMore => en ? 'View More' : 'عرض المزيد';
}

/// HomeQuickToolsSection — قسم الأدوات في الرئيسية.
class HomeQuickToolsSection extends StatelessWidget {
  const HomeQuickToolsSection({super.key});

  /// ترتيب الأدوات المعروضة في الرئيسية.
  static const List<String> featuredToolIds = <String>[
    AppToolIds.comprehensiveScan,
    AppToolIds.maintenanceCenter,
    AppToolIds.trips,
  ];

  @override
  Widget build(BuildContext context) {
    final s = _Strings.of(context);
    final byId = {for (final tool in appTools(context)) tool.id: tool};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
            title: s.title, subtitle: s.subtitle, icon: Icons.apps_rounded),
        const SizedBox(height: AppSpace.sm + 2),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                  child: ComprehensiveScanToolCard(
                      tool: byId[AppToolIds.comprehensiveScan]!)),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                  child: MaintenanceCenterToolCard(
                      tool: byId[AppToolIds.maintenanceCenter]!)),
              const SizedBox(width: AppSpace.sm),
              Expanded(child: TripsToolCard(tool: byId[AppToolIds.trips]!)),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm + 2),
        ViewAllToolsButton(onPressed: () => openToolsTab(context)),
      ],
    );
  }
}

/// ComprehensiveScanToolCard — الفحص الشامل.
class ComprehensiveScanToolCard extends StatelessWidget {
  const ComprehensiveScanToolCard({super.key, required this.tool});
  final AppToolEntry tool;
  @override
  Widget build(BuildContext context) => QuickToolCard(tool: tool);
}

/// MaintenanceCenterToolCard — مركز الصيانة.
class MaintenanceCenterToolCard extends StatelessWidget {
  const MaintenanceCenterToolCard({super.key, required this.tool});
  final AppToolEntry tool;
  @override
  Widget build(BuildContext context) => QuickToolCard(tool: tool);
}

/// TripsToolCard — الرحلات.
class TripsToolCard extends StatelessWidget {
  const TripsToolCard({super.key, required this.tool});
  final AppToolEntry tool;
  @override
  Widget build(BuildContext context) => QuickToolCard(tool: tool);
}

/// QuickToolCard — بطاقة أداة مميزة: أيقونة بلون الإبراز داخل حاوية الإبراز،
/// العنوان والوصف، وتصغير خفيف عند الضغط. نفس المقاس للبطاقات الثلاث.
class QuickToolCard extends StatelessWidget {
  const QuickToolCard({super.key, required this.tool});

  final AppToolEntry tool;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final title = tool.title(context);
    final subtitle = tool.subtitle(context);
    return Semantics(
      button: true,
      label: '$title، $subtitle',
      excludeSemantics: true,
      child: MotionPress(
        scale: .96,
        child: Material(
          key: ValueKey('quick-tool:${tool.id}'),
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.lgAll,
            side: BorderSide(color: palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              AppHaptics.selection(context);
              tool.open(context);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.sm, AppSpace.md, AppSpace.sm, AppSpace.md),
              child: Column(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.accentContainerColor,
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Icon(tool.icon,
                        size: AppSizes.iconLg,
                        color: accent.accentForegroundColor),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      fontWeight: FontWeight.w800,
                      height: 1.3,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xxs),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.micro,
                      height: 1.35,
                      color: palette.textMuted,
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

/// ViewAllToolsButton — «عرض المزيد»: ينتقل إلى تبويب الأدوات (AllToolsScreen).
/// مبرز بلون الإبراز (حدّ ونص) مع تصغير خفيف عند الضغط.
class ViewAllToolsButton extends StatelessWidget {
  const ViewAllToolsButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final s = _Strings.of(context);
    final accent = AppAccentColor.of(context);
    return MotionPress(
      child: OutlinedButton(
        key: const ValueKey('view-all-tools-button'),
        style: OutlinedButton.styleFrom(
          foregroundColor: accent.accentForegroundColor,
          side: BorderSide(color: accent.accentBorderColor, width: 1.2),
          minimumSize: const Size.fromHeight(44),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        ),
        onPressed: () {
          AppHaptics.selection(context);
          onPressed();
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(s.viewMore),
            const SizedBox(width: AppSpace.xs),
            Icon(
              Directionality.of(context) == TextDirection.rtl
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded,
              size: AppSizes.iconMd,
            ),
          ],
        ),
      ),
    );
  }
}
