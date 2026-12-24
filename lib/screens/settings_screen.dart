import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/monitoring.dart';
import '../obd_protocol.dart';
import '../theme/app_colors.dart';
import '../widgets/app_color_picker.dart';
import '../widgets/app_motion.dart';
import '../widgets/auth/auth_strings.dart';
import '../widgets/common.dart';
import 'appearance_screen.dart';
import 'auth/account_screen.dart';
import 'monitoring_settings_screen.dart';

/// شاشة الإعدادات: المظهر، أدوات الاتصال الفنية (المنفذ اليدوي
/// وسجل BLE)، وأدوات الصيانة.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _manualCommandController =
      TextEditingController();

  @override
  void dispose() {
    _manualCommandController.dispose();
    super.dispose();
  }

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
              title: 'أدوات فنية',
              subtitle: 'المنفذ اليدوي وسجل BLE — للمتقنين والتشخيص المتقدم',
              icon: Icons.terminal_rounded,
            ),
            const SizedBox(height: AppSpace.xs),
            MotionExpandable(
              title: 'عرض الأدوات المتقدمة',
              subtitle: 'غير مطلوبة للاستخدام اليومي',
              icon: Icons.build_circle_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildManualTerminal(context, controller, palette),
                  const SizedBox(height: AppSpace.md),
                  ListenableBuilder(
                    listenable: controller.debugLogChanges,
                    builder: (context, _) =>
                        _buildDebugLogCard(context, controller, palette),
                  ),
                ],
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

  // ============================================================
  // المنفذ اليدوي (أوامر ELM327 مخصصة)
  // ============================================================

  Widget _buildManualTerminal(
    BuildContext context,
    AppController controller,
    Palette palette,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.terminal_rounded,
                    size: 18, color: palette.onPrimary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'المنفذ اليدوي (ELM327)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: AppFontSize.bodySmall,
                      color: palette.text,
                    ),
                  ),
                ),
                if (controller.connected)
                  StatusPill(status: controller.status, compact: true)
                else
                  Text(
                    'يتطلب اتصالاً',
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.textMuted),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _manualCommandController,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(fontFamily: 'monospace'),
                    decoration: const InputDecoration(
                      labelText: 'الأمر',
                      hintText: 'مثال: 010C أو BATT',
                      isDense: true,
                    ),
                    onSubmitted: (_) => _sendManual(controller),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: controller.busy || !controller.connected
                      ? null
                      : () => _sendManual(controller),
                  child: const Text('إرسال'),
                ),
              ],
            ),
            if (!controller.connected) ...[
              const SizedBox(height: AppSpace.sm - 2),
              Text(
                'اتصل بجهاز التشخيص من «إدارة الجهاز» لإرسال الأوامر.',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _sendManual(AppController controller) async {
    final typed = _manualCommandController.text;
    final response = await controller.sendManualCommand(typed);
    _manualCommandController.clear();
    if (!mounted) return;
    if (response != null) {
      // النتيجة تُشرح بمعناها ووحدتها (مثل "حرارة سائل التبريد: 76 °C")
      // بدل عرض الكود أو الرقم فقط.
      final reading = controller.lastPidReading;
      final summary = reading != null
          ? '${reading.label}: ${reading.displayValue}'
          : ObdParser.describeCommandResult(typed, response);
      // رد "ERROR"/"NO DATA" وصل فعلاً لكنه ليس نجاحاً — تُعرض الورقة
      // بحالة فشل بدل الإيحاء بأن الأمر نُفّذ بنجاح.
      final failed = ObdParser.isError(response);
      showResultSheet(
        context,
        title: failed ? 'الرد الواصل (خطأ)' : 'الرد الواصل',
        success: !failed,
        summary: summary,
        raw: response,
      );
    } else {
      showResultSheet(
        context,
        title: 'لم يصل رد',
        success: false,
        summary: controller.error,
      );
    }
  }

  // ============================================================
  // سجل BLE الفني
  // ============================================================

  Widget _buildDebugLogCard(
    BuildContext context,
    AppController controller,
    Palette palette,
  ) {
    final logs = controller.debugLogs.reversed.take(60).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'سجل BLE الفني (BLE Debug Log)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: AppFontSize.bodySmall,
                      color: palette.text,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'مسح السجل',
                  onPressed: logs.isEmpty
                      ? null
                      : () async {
                          final ok = await confirmAction(
                            context,
                            title: 'مسح سجل BLE؟',
                            message: 'ستُحذف رسائل السجل الفني المعروضة. '
                                'لا يؤثر ذلك على الاتصال أو بيانات المركبة.',
                            confirmLabel: 'مسح السجل',
                            destructive: true,
                            icon: Icons.delete_outline_rounded,
                          );
                          if (ok) controller.clearDebugLogs();
                        },
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(kRadiusSmall),
                border: Border.all(color: palette.border),
              ),
              child: logs.isEmpty
                  ? Text(
                      'لم تصل رسائل بعد. ابحث عن جهاز وقم بالاتصال.',
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: AppFontSize.caption,
                      ),
                    )
                  : SingleChildScrollView(
                      child: SelectableText(
                        logs.join('\n\n'),
                        style: TextStyle(
                          color: palette.onPrimary,
                          fontSize: AppFontSize.micro,
                          fontFamily: 'monospace',
                          height: 1.35,
                        ),
                        textDirection: TextDirection.ltr,
                      ),
                    ),
            ),
          ],
        ),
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
