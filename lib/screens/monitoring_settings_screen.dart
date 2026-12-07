import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/monitoring.dart';
import '../models/vehicle_notification.dart';
import '../services/local_alert_rules.dart';
import '../theme/app_colors.dart';
import '../widgets/common.dart';
import 'notifications_screen.dart';

/// إعدادات المراقبة التلقائية والتنبيهات الذكية.
///
/// كل ما هنا يُحفظ محلياً فوراً ويُزامَن مع الخادم عبر صندوق الإرسال
/// المؤجل حين تتوفر واجهاته.
class MonitoringSettingsScreen extends StatelessWidget {
  const MonitoringSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final prefs = controller.monitoringSettings.preferences;
    final status = controller.monitoringStatus;
    final monitor = controller.monitor;

    Future<void> update(MonitoringPreferences next) =>
        controller.updateMonitoringPreferences(next);

    return Scaffold(
      appBar: AppBar(title: const Text('المراقبة والتنبيهات')),
      body: ListView(
        padding: kScreenPadding,
        children: [
          MonitoringStatusStrip(status: status),
          const SizedBox(height: AppSpace.sm),
          _MonitorFacts(controller: controller),
          const SizedBox(height: AppSpace.xl),
          const SectionHeader(
            title: 'المراقبة التلقائية',
            subtitle: 'تعمل أثناء الاتصال بجهاز OBD والمركبة تستجيب',
            icon: Icons.radar_rounded,
          ),
          const SizedBox(height: AppSpace.sm),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  value: prefs.autoDtcScan,
                  onChanged: (v) =>
                      unawaited(update(prefs.copyWith(autoDtcScan: v))),
                  secondary: const Icon(Icons.manage_search_rounded),
                  title: const Text('فحص الأعطال كل 60 ثانية'),
                  subtitle: const Text(
                      'يقرأ الأكواد المؤكدة والمعلّقة والدائمة (قراءة فقط) '
                      'ويحفظ سجلاً جديداً فقط عند تغيّرها.'),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  value: prefs.sensorMonitoring,
                  onChanged: (v) =>
                      unawaited(update(prefs.copyWith(sensorMonitoring: v))),
                  secondary: const Icon(Icons.sensors_rounded),
                  title: const Text('جمع البيانات الحية تلقائياً'),
                  subtitle: const Text(
                      'يبدأ فور التواصل مع المركبة دون فتح أي شاشة: كل '
                      'الحساسات التي تدعمها مركبتك (الحرجة في كل دورة) مع '
                      'كشف القراءات والتذبذبات غير الطبيعية — مستقل عن فحص '
                      'الأعطال.'),
                ),
                const Divider(height: 1),
                _BackgroundTile(controller: controller, prefs: prefs),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xl),
          const SectionHeader(
            title: 'طريقة التنبيه',
            subtitle: 'إشعارات الجهاز والصوت والاهتزاز والتذكير',
            icon: Icons.notifications_active_rounded,
          ),
          const SizedBox(height: AppSpace.sm),
          Card(
            child: Column(
              children: [
                _SystemNotificationsTile(controller: controller, prefs: prefs),
                const Divider(height: 1),
                SwitchListTile(
                  value: prefs.sound,
                  onChanged: prefs.systemNotifications
                      ? (v) => unawaited(update(prefs.copyWith(sound: v)))
                      : null,
                  secondary: const Icon(Icons.volume_up_rounded),
                  title: const Text('الصوت'),
                  subtitle: const Text(
                      'صوت إنذار مميز للحرج وصوت تحذير مختلف لما دونه.'),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  value: prefs.vibration,
                  onChanged: prefs.systemNotifications
                      ? (v) => unawaited(update(prefs.copyWith(vibration: v)))
                      : null,
                  secondary: const Icon(Icons.vibration_rounded),
                  title: const Text('الاهتزاز'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.filter_list_rounded),
                  title: const Text('أدنى خطورة لإشعار الجهاز'),
                  subtitle: const Text('ما دونها يظهر داخل التطبيق فقط.'),
                  trailing: DropdownButton<NotificationSeverity>(
                    value: prefs.minSystemSeverity,
                    underline: const SizedBox.shrink(),
                    onChanged: !prefs.systemNotifications
                        ? null
                        : (v) => v == null
                            ? null
                            : unawaited(
                                update(prefs.copyWith(minSystemSeverity: v))),
                    items: [
                      for (final s in NotificationSeverity.values)
                        DropdownMenuItem(value: s, child: Text(s.label)),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.alarm_rounded),
                  title: const Text('تذكير بالتنبيهات المرتفعة والحرجة'),
                  subtitle: const Text(
                      'يُعاد التنبيه (3 مرات كحد أقصى) ما دامت الحالة قائمة '
                      'ولم تُقرّ بها.'),
                  trailing: DropdownButton<int>(
                    value: prefs.reminderInterval?.inMinutes ?? 0,
                    underline: const SizedBox.shrink(),
                    onChanged: (v) => unawaited(update(v == null || v == 0
                        ? prefs.copyWith(clearReminder: true)
                        : prefs.copyWith(
                            reminderInterval: Duration(minutes: v)))),
                    items: [
                      for (final option in kReminderOptions)
                        DropdownMenuItem(
                          value: option?.inMinutes ?? 0,
                          child: Text(option == null
                              ? 'معطّل'
                              : 'كل ${option.inMinutes} د'),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.tune_rounded),
                  title: const Text('أنواع التنبيهات'),
                  subtitle: const Text('فعّل أو عطّل كل نوع على حدة'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => showNotificationPreferencesSheet(
                    context,
                    center: controller.notificationCenter,
                    thresholds: controller.activeVehicleThresholds.$1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xl),
          const SectionHeader(
            title: 'حدود التنبيه لمركبتك',
            subtitle: 'تُستخدم بدل الحدود العامة لهذه المركبة فقط',
            icon: Icons.straighten_rounded,
          ),
          const SizedBox(height: AppSpace.sm),
          controller.activeVehicleKey == null
              ? const EmptyState(
                  icon: Icons.directions_car_outlined,
                  title: 'لا مركبة مختارة',
                  message: 'اختر مركبة مسجّلة لضبط حدودها.',
                  compact: true,
                )
              : _ThresholdsEditor(
                  key: ValueKey(controller.activeVehicleKey),
                  controller: controller,
                ),
          const SizedBox(height: AppSpace.lg),
          const _UnsupportedNote(),
          if (monitor.lastScanError != null) ...[
            const SizedBox(height: AppSpace.md),
            ErrorBanner(message: 'آخر فحص تلقائي: ${monitor.lastScanError}'),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _MonitorFacts extends StatelessWidget {
  const _MonitorFacts({required this.controller});

  final AppController controller;

  String _time(DateTime? at) =>
      at == null ? '—' : kTimeFormatter.format(at.toLocal());

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final monitor = controller.monitor;
    final rows = <(String, String)>[
      ('آخر فحص تلقائي للأعطال', _time(monitor.lastDtcScanAt)),
      (
        'الفحص التالي',
        monitor.dtcScanInProgress ? 'جارٍ الآن' : _time(monitor.nextDtcScanAt)
      ),
      ('فحوصات منذ الاتصال', '${monitor.scansCompleted}'),
      ('آخر تغيّر في الأعطال', _time(monitor.lastChangeAt)),
      ('آخر قراءة حساسات', _time(monitor.lastSensorAt)),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(row.$1,
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted)),
                  ),
                  Text(row.$2,
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          fontWeight: FontWeight.w700,
                          color: palette.text)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BackgroundTile extends StatelessWidget {
  const _BackgroundTile({required this.controller, required this.prefs});

  final AppController controller;
  final MonitoringPreferences prefs;

  @override
  Widget build(BuildContext context) {
    final host = controller.backgroundHost;
    final isIos = !kIsWeb && Platform.isIOS;
    final subtitle = host.supported
        ? (host.running
            ? 'تعمل الآن مع إشعار دائم. تتوقف إن أُغلق التطبيق من قائمة '
                'التطبيقات الأخيرة أو انقطع الجهاز أكثر من 10 دقائق.'
            : 'خدمة أمامية بإشعار دائم تُبقي المراقبة أثناء قفل الشاشة '
                'أو استخدام تطبيقات أخرى.')
        : isIos
            ? 'iOS يعلّق التطبيق في الخلفية؛ تعمل المراقبة والتطبيق مفتوح '
                'وتُستأنف فور العودة إليه.'
            : 'غير مدعومة على هذه المنصة.';
    return Column(
      children: [
        SwitchListTile(
          value: prefs.backgroundMonitoring && host.supported,
          onChanged: host.supported
              ? (v) => unawaited(controller.updateMonitoringPreferences(
                  prefs.copyWith(backgroundMonitoring: v)))
              : null,
          secondary: const Icon(Icons.screen_lock_portrait_rounded),
          title: const Text('المراقبة في الخلفية'),
          subtitle: Text(subtitle),
        ),
        if (host.supported)
          FutureBuilder<bool?>(
            future: host.isIgnoringBatteryOptimizations(),
            builder: (context, snapshot) {
              if (snapshot.data != false) return const SizedBox.shrink();
              return ListTile(
                leading: const Icon(Icons.battery_alert_rounded),
                title: const Text('تحسين البطارية مفعّل للتطبيق'),
                subtitle: const Text(
                    'قد يوقف النظام المراقبة في الخلفية. يمكنك استثناء '
                    'التطبيق من الإعدادات (اختياري).'),
                trailing: TextButton(
                  onPressed: () =>
                      unawaited(host.openBatteryOptimizationSettings()),
                  child: const Text('الإعدادات'),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _SystemNotificationsTile extends StatefulWidget {
  const _SystemNotificationsTile(
      {required this.controller, required this.prefs});

  final AppController controller;
  final MonitoringPreferences prefs;

  @override
  State<_SystemNotificationsTile> createState() =>
      _SystemNotificationsTileState();
}

class _SystemNotificationsTileState extends State<_SystemNotificationsTile> {
  late Future<bool?> _granted =
      widget.controller.notificationPermissionGranted();

  Future<void> _request() async {
    await widget.controller.requestNotificationPermission();
    if (!mounted) return;
    setState(
        () => _granted = widget.controller.notificationPermissionGranted());
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.prefs;
    return FutureBuilder<bool?>(
      future: _granted,
      builder: (context, snapshot) {
        final denied = snapshot.data == false;
        return Column(
          children: [
            SwitchListTile(
              value: prefs.systemNotifications,
              onChanged: (v) => unawaited(widget.controller
                  .updateMonitoringPreferences(
                      prefs.copyWith(systemNotifications: v))
                  .then((_) {
                if (mounted) {
                  setState(() => _granted =
                      widget.controller.notificationPermissionGranted());
                }
              })),
              secondary: const Icon(Icons.notifications_rounded),
              title: const Text('إشعارات الجهاز'),
              subtitle: const Text(
                  'تظهر خارج التطبيق وعلى شاشة القفل. التنبيهات الحرجة تبقى '
                  'حتى تُحل أو تُقرّ بها.'),
            ),
            if (prefs.systemNotifications && denied)
              ListTile(
                leading:
                    const Icon(Icons.block_rounded, color: AppColors.error),
                title: const Text('إذن الإشعارات غير ممنوح'),
                subtitle: const Text(
                    'لن تظهر إشعارات الجهاز حتى تمنح الإذن؛ التنبيهات تبقى '
                    'داخل التطبيق.'),
                trailing: TextButton(
                  onPressed: () => unawaited(_request()),
                  child: const Text('منح الإذن'),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// محرر حدود المركبة النشطة: قيم ضمن نطاقات آمنة فقط.
class _ThresholdsEditor extends StatefulWidget {
  const _ThresholdsEditor({super.key, required this.controller});

  final AppController controller;

  @override
  State<_ThresholdsEditor> createState() => _ThresholdsEditorState();
}

class _ThresholdField {
  const _ThresholdField(this.key, this.label, this.unit, this.step, this.read);
  final String key;
  final String label;
  final String unit;
  final double step;
  final double Function(AlertThresholds t) read;
}

class _ThresholdsEditorState extends State<_ThresholdsEditor> {
  static final List<_ThresholdField> _fields = <_ThresholdField>[
    _ThresholdField('lowFuelPct', 'الوقود منخفض', '٪', 1, (t) => t.lowFuelPct),
    _ThresholdField(
        'criticalFuelPct', 'الوقود حرج', '٪', 1, (t) => t.criticalFuelPct),
    _ThresholdField('coolantWarnC', 'حرارة المحرك فوق المعتاد', '°م', 1,
        (t) => t.coolantWarnC),
    _ThresholdField(
        'coolantHighC', 'حرارة المحرك مرتفعة', '°م', 1, (t) => t.coolantHighC),
    _ThresholdField('coolantCriticalC', 'حرارة المحرك حرجة', '°م', 1,
        (t) => t.coolantCriticalC),
    _ThresholdField(
        'oilTempHighC', 'حرارة الزيت مرتفعة', '°م', 1, (t) => t.oilTempHighC),
    _ThresholdField('oilTempCriticalC', 'حرارة الزيت حرجة', '°م', 1,
        (t) => t.oilTempCriticalC),
    _ThresholdField('lowBatteryRestingV', 'جهد السكون منخفض', 'V', 0.1,
        (t) => t.lowBatteryRestingV),
    _ThresholdField(
        'highVoltageV', 'جهد الشحن مرتفع', 'V', 0.1, (t) => t.highVoltageV),
    _ThresholdField(
        'overRevRpm', 'دورات مرتفعة جداً', 'د/د', 100, (t) => t.overRevRpm),
  ];

  late Map<String, double> _values = _read();
  String? _error;

  Map<String, double> _read() {
    final t = widget.controller.activeVehicleThresholds.$1;
    return <String, double>{for (final f in _fields) f.key: f.read(t)};
  }

  void _change(_ThresholdField field, double delta) {
    final range = AlertThresholds.ranges[field.key]!;
    final next = (_values[field.key]! + delta).clamp(range.$1, range.$2);
    setState(() {
      _values = <String, double>{..._values, field.key: next.toDouble()};
      _error = null;
    });
  }

  Future<void> _save() async {
    final candidate = AlertThresholds.fromJson(_values);
    // fromJson يرفض الترتيب المتناقض بالعودة للافتراضي: نكشفه للمستخدم.
    final mismatch = _fields
        .where((f) => (f.read(candidate) - _values[f.key]!).abs() > 0.001)
        .map((f) => f.label)
        .toList();
    if (mismatch.isNotEmpty) {
      setState(() => _error = 'قيم متناقضة (مثل حرج أقل من مرتفع): '
          '${mismatch.join('، ')}.');
      return;
    }
    await widget.controller.setActiveVehicleThresholds(candidate);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text('حُفظت حدود هذه المركبة')));
  }

  Future<void> _reset() async {
    await widget.controller.setActiveVehicleThresholds(null);
    if (!mounted) return;
    setState(() {
      _values = _read();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final source = widget.controller.activeVehicleThresholds.$2;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('المصدر الحالي: ${source.label}',
                style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.textMuted)),
            const SizedBox(height: 4),
            Text(
              'اعتمد على دليل مركبتك إن توفر. الحدود العامة محافظة وتصلح '
              'لمعظم المركبات؛ إن وفّر الخادم مواصفات الشركة المصنّعة '
              'لمركبتك تُستخدم تلقائياً ما لم تضبط قيمك هنا.',
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  height: 1.5,
                  color: palette.textMuted),
            ),
            const SizedBox(height: AppSpace.sm),
            for (final field in _fields)
              _StepperRow(
                label: field.label,
                value: _values[field.key]!,
                unit: field.unit,
                decimals: field.step < 1 ? 1 : 0,
                onMinus: () => _change(field, -field.step),
                onPlus: () => _change(field, field.step),
              ),
            if (_error != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(_error!,
                  style: const TextStyle(
                      color: AppColors.error, fontSize: AppFontSize.caption)),
            ],
            const SizedBox(height: AppSpace.sm),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => unawaited(_save()),
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('حفظ الحدود'),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                TextButton(
                  onPressed: source == ThresholdSource.user
                      ? () => unawaited(_reset())
                      : null,
                  child: const Text('إعادة الافتراضي'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.unit,
    required this.decimals,
    required this.onMinus,
    required this.onPlus,
  });

  final String label;
  final double value;
  final String unit;
  final int decimals;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final text = '${value.toStringAsFixed(decimals)} $unit';
    return Semantics(
      label: '$label: $text',
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: AppFontSize.bodySmall, color: palette.text)),
          ),
          IconButton(
            tooltip: 'إنقاص $label',
            onPressed: onMinus,
            icon: const Icon(Icons.remove_circle_outline_rounded),
          ),
          SizedBox(
            width: 76,
            child: Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    fontWeight: FontWeight.w800,
                    color: palette.text)),
          ),
          IconButton(
            tooltip: 'زيادة $label',
            onPressed: onPlus,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _UnsupportedNote extends StatelessWidget {
  const _UnsupportedNote();

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Text(
        'ضغط زيت المحرك وحرارة ناقل الحركة وضغط الإطارات ليست ضمن قراءات '
        'OBD-II القياسية، لذا لا تُراقَب كقراءات مباشرة. تُغطّى بأكواد '
        'الأعطال المرتبطة بها (مثل P0524 ضغط الزيت وP0218 حرارة ناقل '
        'الحركة) حين تبلغ عنها المركبة. كل قراءة أخرى تُراقب فقط إن '
        'أعلنت مركبتك دعمها.',
        style: TextStyle(
            fontSize: AppFontSize.caption,
            height: 1.55,
            color: palette.textMuted),
      ),
    );
  }
}
