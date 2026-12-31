import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/monitoring.dart';
import '../theme/app_colors.dart';
import '../widgets/app_color_picker.dart';
import '../widgets/app_motion.dart';
import '../widgets/auth/auth_strings.dart';
import '../widgets/common.dart';
import 'appearance_screen.dart';
import 'auth/account_screen.dart';
import 'monitoring_settings_screen.dart';

/// شاشة الإعدادات: الحساب، المظهر، الحركة، والمراقبة والتنبيهات.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        padding: kScreenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (controller.auth case final auth?) ...[
              SectionHeader(
                title: AuthStrings.of(context).account,
                icon: Icons.account_circle_rounded,
              ),
              const SizedBox(height: AppSpace.sm + 2),
              AccountEntryCard(auth: auth),
              const SizedBox(height: AppSpace.xl),
            ],
            SectionHeader(
              title: 'المظهر',
              subtitle: 'اختر وضع العرض — يُحفظ التحديد تلقائياً',
              icon: Icons.palette_rounded,
            ),
            const SizedBox(height: AppSpace.sm + 2),
            _buildThemeSelector(context, controller, palette),
            _buildAppearanceEntry(context, controller),
            const SizedBox(height: AppSpace.xl),
            SectionHeader(
              title: 'الحركة وسهولة الاستخدام',
              subtitle: 'تحكم في الحركات والاهتزاز — يُحفظ تلقائياً',
              icon: Icons.accessibility_new_rounded,
            ),
            const SizedBox(height: AppSpace.sm + 2),
            _buildMotionCard(context, controller, palette),
            const SizedBox(height: AppSpace.xl),
            SectionHeader(
              title: 'المراقبة والتنبيهات',
              subtitle: 'الفحص التلقائي كل 60 ثانية، الأصوات، والحدود',
              icon: Icons.radar_rounded,
            ),
            const SizedBox(height: AppSpace.sm + 2),
            Card(
              child: ListTile(
                leading: const Icon(Icons.notifications_active_rounded),
                title: const Text('إعدادات المراقبة والتنبيهات'),
                subtitle: Text(controller.monitoringStatus.status.label),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const MonitoringSettingsScreen())),
              ),
            ),
            const SizedBox(height: AppSpace.xl),
            SectionHeader(
              title: 'حول',
              subtitle: 'DriveScope — فحص المركبات عبر OBD-II',
              icon: Icons.info_rounded,
            ),
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: const Icon(Icons.bug_report_rounded),
                title: const Text('الإصدار'),
                subtitle: const Text('0.1.0+1'),
                dense: true,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  /// مدخل شاشة ألوان التطبيق، مع اسم الطقم الحالي وألوانه.
  Widget _buildAppearanceEntry(BuildContext context, AppController controller) {
    final s = AppearanceStrings.of(context);
    final settings = controller.themeSettings;
    final preset = settings.preset;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.format_paint_rounded),
        title: Text(s.title),
        subtitle: Text(preset == null ? s.custom : s.presetName(preset)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ColorDot(color: settings.colors.primary, size: 16),
            const SizedBox(width: AppSpace.xs),
            ColorDot(color: settings.colors.accent, size: 16),
            const SizedBox(width: AppSpace.sm),
            const Icon(Icons.chevron_left_rounded),
          ],
        ),
        onTap: () => AppearanceScreen.open(context),
      ),
    );
  }

  // ============================================================
  // اختيار وضع المظهر (فاتح / داكن / حسب النظام)
  // ============================================================

  Widget _buildThemeSelector(
    BuildContext context,
    AppController controller,
    Palette palette,
  ) {
    return Column(
      children: ThemeMode.values
          .map(
            (mode) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ThemeOptionTile(
                mode: mode,
                title: switch (mode) {
                  ThemeMode.light => 'الفاتح',
                  ThemeMode.dark => 'الداكن',
                  ThemeMode.system => 'حسب النظام',
                },
                subtitle: switch (mode) {
                  ThemeMode.light => 'خلفية فاتحة وتباين واضح في النهار',
                  ThemeMode.dark => 'خلفية داكنة مريحة للعين ليلاً',
                  ThemeMode.system => 'يتبع إعداد النظام على جهازك',
                },
                icon: switch (mode) {
                  ThemeMode.light => Icons.light_mode_rounded,
                  ThemeMode.dark => Icons.dark_mode_rounded,
                  ThemeMode.system => Icons.settings_suggest_rounded,
                },
                selected: controller.themeMode == mode,
                onTap: () => controller.setThemeMode(mode),
              ),
            ),
          )
          .toList(),
    );
  }

  // ============================================================
  // الحركة والاهتزاز
  // ============================================================

  Widget _buildMotionCard(
    BuildContext context,
    AppController controller,
    Palette palette,
  ) {
    // إعداد النظام الأصلي (قبل دمجه مع خيار التطبيق في main.dart).
    final systemReduced = WidgetsBinding
        .instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    final notes = <String>[
      if (systemReduced) 'مفعّل حالياً من إعدادات النظام في جهازك.',
      if (controller.vehicleInMotion)
        'المركبة تتحرك الآن: الحركات مقللة تلقائياً حتى لا تشتت السائق.',
    ];
    return Card(
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.motion_photos_off_rounded),
            title: const Text('تقليل الحركة'),
            subtitle: Text(
              'يوقف الحركات غير الضرورية ويُبقي مؤشرات الانشغال. '
              'تُقلَّل الحركة تلقائياً أثناء القيادة.'
              '${notes.isEmpty ? '' : '\n${notes.join('\n')}'}',
            ),
            value: controller.reduceMotion || systemReduced,
            onChanged: systemReduced
                ? null
                : (value) {
                    AppHaptics.selection(context);
                    controller.setReduceMotion(value);
                  },
          ),
          Divider(height: 1, color: palette.border),
          SwitchListTile(
            secondary: const Icon(Icons.vibration_rounded),
            title: const Text('الاهتزاز اللمسي'),
            subtitle: const Text(
                'اهتزاز خفيف عند تبديل التبويبات ونجاح الإجراءات أو فشلها.'),
            value: controller.hapticsEnabled,
            onChanged: (value) => controller.setHapticsEnabled(value),
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.mode,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final ThemeMode mode;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = selected ? palette.onPrimary : palette.textMuted;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: MotionPress(
        scale: .985,
        child: AnimatedContainer(
          duration: AppMotion.duration(context, AppMotion.short),
          curve: AppMotion.standard,
          decoration: BoxDecoration(
            color:
                selected ? palette.tint(palette.onPrimary, 0.06) : palette.card,
            borderRadius: AppRadius.lgAll,
            border: Border.all(
              color: selected ? palette.onPrimary : palette.border,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () {
                AppHaptics.selection(context);
                onTap();
              },
              borderRadius: AppRadius.lgAll,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(icon, color: accent, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: AppFontSize.body,
                              color: palette.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: AppFontSize.micro,
                              color: palette.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: AppMotion.duration(context, AppMotion.short),
                      transitionBuilder: (child, animation) =>
                          ScaleTransition(scale: animation, child: child),
                      child: Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        key: ValueKey(selected),
                        color: selected ? palette.onPrimary : palette.textMuted,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
