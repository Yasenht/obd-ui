import 'package:flutter/material.dart';

import '../../ble_obd_service.dart';
import '../../controllers/app_controller.dart';
import '../../controllers/app_controller_assistant.dart';
import '../../controllers/app_scope.dart';
import '../../models/monitoring.dart';
import '../../models/backend_analysis.dart' show AssistantAttachment;
import '../../models/baseline.dart';
import '../../models/diagnostic_scan.dart';
import '../../models/vehicle_health.dart';
import '../../models/vehicle_notification.dart';
import '../../theme/app_colors.dart';
import '../../widgets/assistant_components.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/common.dart';
import '../ai_analysis_screen.dart';
import '../baseline_screen.dart';
import '../device_management_screen.dart';
import '../diagnostic_scanner_screen.dart';
import '../fault_details_screen.dart';
import '../live_data_screen.dart';
import '../maintenance_center_screen.dart';
import '../main_shell.dart';
import '../monitoring_settings_screen.dart';
import '../notifications_screen.dart';
import '../reports_center_screen.dart';
import '../sync_status_screen.dart';
import '../trips_screen.dart';
import '../vehicle_assistant_screen.dart';
import '../vehicle_systems_screen.dart';
import '../../models/protocol_detection.dart';

/// ملخص حالة المركبة في لوحة التحكم (§16.1): اتصال البلوتوث والتواصل مع
/// المركبة، الأعطال الحالية، الصحة، الصيانة القادمة، التنبيهات، آخر فحص
/// وحالة خط الأساس — كلها من بيانات فعلية، و"—" عند عدم توفرها.
class VehicleOverviewCard extends StatelessWidget {
  const VehicleOverviewCard({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final monitoring = controller.monitoringStatus;
    final palette = Palette.of(context);
    final assessment = controller.healthAssessment;
    final scan = controller.lastScanResult;
    final pending = controller.scannedDtcs
        .where((item) => item.state == DtcState.pending)
        .map((item) => item.code)
        .toSet()
        .length;
    final confirmed = controller.dtcCodes.length - pending;
    final dueSoon = controller.maintenanceCenter.dueSoon;
    final overdue = dueSoon.where((item) => item.overdue).length;
    final vehicleId = controller.healthVehicleId;
    final unread = vehicleId == null
        ? controller.notificationCenter.unreadCount
        : controller.notificationCenter.unreadFor(vehicleId);
    final lastScan =
        controller.lastScanCompletedAt ?? controller.lastDtcScanTime;
    final baselineCompleteness = controller.baseline.completeness;
    final baselineStatus = baselineCompleteness == null
        ? null
        : '${baselineCompleteness.localStatus.label} • ${(baselineCompleteness.overall * 100).round()}%';

    Widget row(IconData icon, String label, String value, {Color? color}) {
      final tone = color == null ? null : palette.readable(color);
      return Semantics(
        label: '$label: $value',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.xs + 1),
          child: Row(children: [
            Icon(icon, size: 18, color: tone ?? palette.textMuted),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      color: palette.textMuted,
                      fontSize: AppFontSize.bodySmall)),
            ),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                    color: tone ?? palette.text,
                    fontWeight: FontWeight.w700,
                    fontSize: AppFontSize.bodySmall),
              ),
            ),
          ]),
        ),
      );
    }

    final linkColor = switch (controller.vehicleLink) {
      VehicleLinkState.active => AppColors.success,
      VehicleLinkState.noResponse => AppColors.warning,
      VehicleLinkState.standby => AppColors.warning,
      VehicleLinkState.unknown => palette.textMuted,
    };

    // ---- الملخص البارز: أهم أربع معلومات أولاً (تسلسل بصري واضح) ----
    final score = assessment?.overallScore;
    final StatusTone scoreTone = score == null
        ? StatusTone.neutral
        : score >= 80
            ? StatusTone.healthy
            : score >= 60
                ? StatusTone.warning
                : StatusTone.critical;
    final faultsTone = !controller.hasReadDtc
        ? StatusTone.neutral
        : controller.dtcCodes.isEmpty
            ? StatusTone.healthy
            : StatusTone.critical;
    final maintenanceTone = overdue > 0
        ? StatusTone.critical
        : dueSoon.isNotEmpty
            ? StatusTone.warning
            : controller.maintenanceCenter.items.isEmpty
                ? StatusTone.neutral
                : StatusTone.healthy;

    final summary = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        InkWell(
          borderRadius: AppRadius.lgAll,
          onTap: () => openHealthTab(context),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.xs),
            child: ScoreRing(
              score: score,
              color: scoreTone.color(palette),
              size: 92,
              caption: score == null ? 'غير كافٍ' : 'من 100',
              semanticsLabel: 'تقييم الصحة المحلي',
            ),
          ),
        ),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _OverviewStat(
                icon: Icons.error_outline_rounded,
                label: 'الأعطال',
                value: controller.hasReadDtc
                    ? (controller.dtcCodes.isEmpty
                        ? 'لا أكواد'
                        : '$confirmed مخزّنة${pending > 0 ? ' • $pending معلّقة' : ''}')
                    : 'لم تُقرأ بعد',
                tone: faultsTone,
                onTap: () => openFaultsTab(context),
              ),
              const SizedBox(height: AppSpace.xs + 2),
              _OverviewStat(
                icon: Icons.build_circle_outlined,
                label: 'الصيانة',
                value: dueSoon.isEmpty
                    ? (controller.maintenanceCenter.items.isEmpty
                        ? 'لا خطة بعد'
                        : 'لا مستحقات قريبة')
                    : '${dueSoon.length} قريبة${overdue > 0 ? ' • $overdue متأخرة' : ''}',
                tone: maintenanceTone,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => _MaintenanceRoute(controller: controller))),
              ),
              const SizedBox(height: AppSpace.xs + 2),
              _OverviewStat(
                icon: Icons.notifications_none_rounded,
                label: 'التنبيهات',
                value: unread == 0 ? 'لا جديد' : '$unread غير مقروءة',
                tone: unread > 0 ? StatusTone.warning : StatusTone.neutral,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => buildNotificationsScreen(controller))),
              ),
              const SizedBox(height: AppSpace.xs + 2),
              _OverviewStat(
                icon: Icons.radar_rounded,
                label: 'المراقبة',
                value: monitoring.status.label,
                tone: switch (monitoring.status) {
                  MonitoringStatus.active => StatusTone.healthy,
                  MonitoringStatus.paused ||
                  MonitoringStatus.vehicleDisconnected =>
                    StatusTone.warning,
                  MonitoringStatus.bluetoothDisconnected ||
                  MonitoringStatus.backgroundUnavailable =>
                    StatusTone.neutral,
                },
                onTap: () => openMonitoringSettings(context),
              ),
            ],
          ),
        ),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHeader(
            title: 'حالة المركبة',
            subtitle: 'ملخص من آخر بيانات فعلية',
            icon: Icons.directions_car_filled_rounded,
          ),
          const SizedBox(height: AppSpace.md),
          summary,
          const SizedBox(height: AppSpace.sm),
          Divider(color: palette.border),
          // الإفصاح التدريجي: التفاصيل التقنية متاحة عند الطلب.
          MotionExpandable(
            title: 'تفاصيل الاتصال والفحص',
            subtitle: controller.connected
                ? controller.connectionPhase.label
                : controller.statusLabel,
            icon: Icons.tune_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                row(Icons.bluetooth_rounded, 'اتصال البلوتوث بالجهاز',
                    controller.statusLabel,
                    color: StatusPill.colorOf(controller.status, context)),
                row(
                    Icons.settings_input_component_rounded,
                    'التواصل مع المركبة',
                    controller.connected
                        ? controller.connectionPhase.label
                        : '—',
                    color: controller.connected ? linkColor : null),
                row(
                    Icons.memory_rounded,
                    'الفيرموير',
                    controller.firmwareLabel ??
                        (controller.connected ? 'جارٍ التعرف…' : '—')),
                row(
                  Icons.monitor_heart_outlined,
                  'تقييم الصحة (محلي)',
                  assessment?.overallScore == null
                      ? 'بيانات غير كافية'
                      : '${assessment!.overallScore!.round()}/100 • ثقة ${(assessment.overallConfidence * 100).round()}%',
                ),
                row(Icons.history_rounded, 'آخر فحص',
                    lastScan == null ? 'لا يوجد' : formatRecordTime(lastScan)),
                if (scan != null)
                  row(Icons.fact_check_outlined, 'تغطية آخر فحص شامل',
                      '${scan.scannedSystems.length}/${scan.systems.length} نظاماً • ${scan.completeness.label}'),
                row(Icons.show_chart_rounded, 'خط الأساس',
                    baselineStatus ?? '—'),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// سطر ملخص قابل للضغط: أيقونة النبرة + التسمية + القيمة (لا لون وحده).
class _OverviewStat extends StatelessWidget {
  const _OverviewStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.tone,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final StatusTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = tone.color(palette);
    return Semantics(
      button: true,
      label: '$label: $value، ${tone.label}',
      excludeSemantics: true,
      child: Material(
        color: palette.tint(color, 0.07),
        borderRadius: AppRadius.mdAll,
        child: InkWell(
          borderRadius: AppRadius.mdAll,
          onTap: () {
            AppHaptics.selection(context);
            onTap();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm + 2, vertical: AppSpace.xs + 2),
              child: Row(
                children: [
                  Icon(tone == StatusTone.neutral ? icon : tone.icon,
                      size: 18, color: color),
                  const SizedBox(width: AppSpace.sm),
                  Text(label,
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: palette.textMuted,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: MotionSwitcher(
                      duration: AppMotion.short,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        value,
                        key: ValueKey(value),
                        textAlign: TextAlign.end,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: AppFontSize.bodySmall,
                            fontWeight: FontWeight.w800,
                            color: tone == StatusTone.neutral
                                ? palette.text
                                : color),
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      size: 18, color: palette.textMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// أدوات الوصول السريع إلى الميزات (§16.1 "Quick Access").
///
/// الأدوات الأكثر استخداماً تظهر أولاً، والبقية خلف «المزيد من الأدوات»
/// حتى لا تزدحم الرئيسية. البلاطات بارتفاع يتبع المحتوى (لا قصّ للنص).
class ToolsHub extends StatelessWidget {
  const ToolsHub({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final vehicleId = controller.healthVehicleId;
    final unread = vehicleId == null
        ? controller.notificationCenter.unreadCount
        : controller.notificationCenter.unreadFor(vehicleId);
    final primary = <(IconData, String, String, Widget Function())>[
      (
        Icons.manage_search_rounded,
        'الفحص الشامل',
        'كل الأنظمة والأكواد',
        () => const DiagnosticScannerScreen()
      ),
      (
        Icons.speed_rounded,
        'البيانات الحية',
        'قراءات ومقاييس مباشرة',
        () => const LiveDataScreen()
      ),
      (
        Icons.forum_rounded,
        'المساعد الذكي للمركبة',
        'اسأل عن حالة مركبتك',
        () => const VehicleAssistantScreen(source: 'vehicle_dashboard')
      ),
      (
        Icons.build_rounded,
        'مركز الصيانة',
        'المستحق والقادم',
        () => _MaintenanceRoute(controller: controller)
      ),
      (
        Icons.picture_as_pdf_rounded,
        'مركز التقارير',
        'PDF للمشاركة',
        () => const ReportsCenterScreen()
      ),
      (
        Icons.developer_board_rounded,
        'إدارة الجهاز',
        'Bluetooth والبروتوكول',
        () => const DeviceManagementScreen()
      ),
    ];
    final more = <(IconData, String, String, Widget Function())>[
      (
        Icons.account_tree_outlined,
        'أنظمة المركبة',
        'حالة كل نظام',
        () => const VehicleSystemsScreen()
      ),
      (
        Icons.route_rounded,
        'الرحلات',
        'سجل القيادة',
        () => TripsScreen(
            controller: controller.tripLog,
            vehicleLabel: controller.vehicleDetails?.name)
      ),
      (
        Icons.timeline_rounded,
        'خط الأساس',
        'المرجع الصحي',
        () => BaselineScreen(
            controller: controller.baseline,
            vehicleLabel: controller.vehicleDetails?.name)
      ),
      (
        Icons.notifications_rounded,
        'التنبيهات',
        unread == 0 ? 'لا جديد' : '$unread غير مقروءة',
        () => buildNotificationsScreen(controller)
      ),
      (
        Icons.psychology_alt_rounded,
        'التحليل الذكي للجلسات',
        'مقارنة وتحليل',
        () => const AiAnalysisScreen()
      ),
      (
        Icons.cloud_sync_rounded,
        'المزامنة مع الخادم',
        'ما ينتظر الإرسال',
        () => const SyncStatusScreen()
      ),
    ];
    Widget grid(List<(IconData, String, String, Widget Function())> tools) =>
        AdaptiveTileGrid(
          minTileWidth: 104,
          maxColumns: 6,
          children: [
            for (final tool in tools)
              ActionTile(
                icon: tool.$1,
                title: tool.$2,
                subtitle: tool.$3,
                centered: true,
                badge: tool.$2 == 'التنبيهات' ? unread : null,
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => tool.$4())),
              ),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        grid(primary),
        const SizedBox(height: AppSpace.xs),
        MotionExpandable(
          title: 'المزيد من الأدوات',
          subtitle: 'الأنظمة، الرحلات، خط الأساس، التنبيهات، التحليل، المزامنة',
          icon: Icons.apps_rounded,
          child: grid(more),
        ),
      ],
    );
  }
}

/// فتح مركز الصيانة للمركبة النشطة (ومنه تحديث عداد المسافة يدوياً).
void openMaintenanceCenter(BuildContext context) {
  final controller = context.controller;
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _MaintenanceRoute(controller: controller)));
}

/// شاشة الصيانة تعيد البناء مع AppController حتى يظهر السجل الجديد فوراً.
class _MaintenanceRoute extends StatelessWidget {
  const _MaintenanceRoute({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final vehicleId = controller.maintenanceCenter.vehicleId;
        return MaintenanceCenterScreen(
          controller: controller.maintenanceCenter,
          history: controller.healthMaintenance
              .where((record) => record.vehicleId == vehicleId)
              .toList(),
          vehicleLabel: controller.vehicleDetails?.name,
          // §11: مركز الصيانة ← المساعد الذكي (بند محدد أو الخطة كاملة).
          onAskAssistant: (itemId) {
            final s = AssistantStrings.of(context);
            final language = s.language;
            openVehicleAssistant(
              context,
              source: 'maintenance_center',
              attachments: itemId == null
                  ? <AssistantAttachment?>[
                      ...controller
                          .assistantMaintenanceItemAttachments(language),
                      ...controller
                          .assistantMaintenanceAttachments(language)
                          .take(5),
                    ]
                  : <AssistantAttachment?>[
                      controller.assistantMaintenanceItemAttachment(
                          itemId, language),
                    ],
              prompt: itemId == null
                  ? (s.en
                      ? 'What maintenance do you recommend for my vehicle, and what is overdue?'
                      : 'ما الصيانة التي تنصح بها لمركبتي، وما المتأخر منها؟')
                  : (s.en
                      ? 'Why is this maintenance important for my specific vehicle?'
                      : 'لماذا هذه الصيانة مهمة لمركبتي تحديداً؟'),
            );
          },
        );
      },
    );
  }
}

/// يفتح إعدادات المراقبة التلقائية والتنبيهات.
void openMonitoringSettings(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const MonitoringSettingsScreen()));
}

Widget buildNotificationsScreen(AppController controller) {
  // يُعاد البناء مع تغيّر حالة المراقبة/أسماء المركبات (الحالة الداخلية
  // للشاشة — عوامل التصفية — تبقى).
  return ListenableBuilder(
    listenable: controller,
    builder: (context, _) => NotificationsScreen(
      center: controller.notificationCenter,
      vehicleId: controller.healthVehicleId,
      thresholds: controller.activeVehicleThresholds.$1,
      vehicleLabels: controller.vehicleLabels,
      monitoringStatus: controller.monitoringStatus,
      onOpenMonitoringSettings: () => openMonitoringSettings(context),
      onOpenLink: (link) => openNotificationLink(context, link),
      // §11: التنبيه ← المساعد الذكي (فقط لتنبيهات المركبة النشطة).
      onAskAssistant: controller.assistantVehicleId == null
          ? null
          : (notification) {
              final s = AssistantStrings.of(context);
              openVehicleAssistant(
                context,
                source: 'notifications',
                attachments: [
                  controller.assistantNotificationAttachment(
                      notification.id, s.language),
                ],
                prompt: s.en
                    ? 'What does this alert mean for my vehicle, and what should I do?'
                    : 'ماذا يعني هذا التنبيه لمركبتي، وماذا أفعل؟',
              );
            },
    ),
  );
}

/// التنقل المباشر من التنبيه إلى تفاصيل المشكلة (§13).
void openNotificationLink(BuildContext context, NotificationLink link) {
  final controller = context.controller;
  final navigator = Navigator.of(context);
  Widget? target;
  switch (link.kind) {
    case NotificationLinkKind.fault:
      target = FaultDetailsScreen(code: link.ref);
      break;
    case NotificationLinkKind.maintenance:
      target = _MaintenanceRoute(controller: controller);
      break;
    case NotificationLinkKind.baseline:
      target = BaselineScreen(
          controller: controller.baseline,
          vehicleLabel: controller.vehicleDetails?.name);
      break;
    case NotificationLinkKind.device:
      target = const DeviceManagementScreen();
      break;
    case NotificationLinkKind.session:
      target = const DiagnosticScannerScreen();
      break;
    case NotificationLinkKind.sensor:
      target = const LiveDataScreen();
      break;
    case NotificationLinkKind.healthScore:
      navigator.popUntil((route) => route.isFirst);
      MainShell.maybeOf(context)?.selectTab(2);
      return;
  }
  navigator.push(MaterialPageRoute<void>(builder: (_) => target!));
}

/// زر الجرس في شريط التطبيق مع عدد غير المقروء.
class HomeNotificationBell extends StatelessWidget {
  const HomeNotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    return NotificationBellButton(
      center: controller.notificationCenter,
      vehicleId: controller.healthVehicleId,
      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => buildNotificationsScreen(controller))),
    );
  }
}
