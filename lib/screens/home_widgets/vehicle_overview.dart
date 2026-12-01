import 'package:flutter/material.dart';

import '../../ble_obd_service.dart';
import '../../controllers/app_controller.dart';
import '../../controllers/app_scope.dart';
import '../../models/baseline.dart';
import '../../models/diagnostic_scan.dart';
import '../../models/vehicle_health.dart';
import '../../models/vehicle_notification.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';
import '../ai_analysis_screen.dart';
import '../baseline_screen.dart';
import '../device_management_screen.dart';
import '../diagnostic_scanner_screen.dart';
import '../fault_details_screen.dart';
import '../live_data_screen.dart';
import '../maintenance_center_screen.dart';
import '../main_shell.dart';
import '../notifications_screen.dart';
import '../reports_center_screen.dart';
import '../sync_status_screen.dart';
import '../trips_screen.dart';
import '../vehicle_systems_screen.dart';

/// ملخص حالة المركبة في لوحة التحكم (§16.1): اتصال البلوتوث والتواصل مع
/// المركبة، الأعطال الحالية، الصحة، الصيانة القادمة، التنبيهات، آخر فحص
/// وحالة خط الأساس — كلها من بيانات فعلية، و"—" عند عدم توفرها.
class VehicleOverviewCard extends StatelessWidget {
  const VehicleOverviewCard({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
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
    final lastScan = controller.lastScanCompletedAt ?? controller.lastDtcScanTime;
    final baselineCompleteness = controller.baseline.completeness;
    final baselineStatus = baselineCompleteness == null
        ? null
        : '${baselineCompleteness.localStatus.label} • ${(baselineCompleteness.overall * 100).round()}%';

    Widget row(IconData icon, String label, String value, {Color? color}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Icon(icon, size: 18, color: color ?? palette.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label,
                style: TextStyle(color: palette.textMuted, fontSize: 12.5)),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                  color: color ?? palette.text,
                  fontWeight: FontWeight.w700,
                  fontSize: 13),
            ),
          ),
        ]),
      );
    }

    final linkColor = switch (controller.vehicleLink) {
      VehicleLinkState.active => AppColors.success,
      VehicleLinkState.noResponse => AppColors.warning,
      VehicleLinkState.standby => AppColors.warning,
      VehicleLinkState.unknown => palette.textMuted,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHeader(
            title: 'حالة المركبة',
            subtitle: 'ملخص من آخر بيانات فعلية',
            icon: Icons.directions_car_filled_rounded,
          ),
          const SizedBox(height: 8),
          row(Icons.bluetooth_rounded, 'اتصال البلوتوث بالجهاز',
              controller.statusLabel,
              color: StatusPill.colorOf(controller.status, context)),
          row(Icons.settings_input_component_rounded, 'التواصل مع المركبة',
              controller.connected ? controller.vehicleLink.label : '—',
              color: controller.connected ? linkColor : null),
          row(Icons.memory_rounded, 'الفيرموير',
              controller.firmwareLabel ?? (controller.connected ? 'جارٍ التعرف…' : '—')),
          row(
            Icons.error_outline_rounded,
            'الأعطال الحالية',
            controller.hasReadDtc
                ? '$confirmed مؤكدة/مخزّنة${pending > 0 ? '، $pending معلّقة' : ''}'
                : 'لم يُقرأ بعد',
            color: controller.hasReadDtc && controller.dtcCodes.isNotEmpty
                ? AppColors.error
                : null,
          ),
          row(
            Icons.monitor_heart_outlined,
            'تقييم الصحة (محلي)',
            assessment?.overallScore == null
                ? 'بيانات غير كافية'
                : '${assessment!.overallScore!.round()}/100 • ثقة ${(assessment.overallConfidence * 100).round()}%',
          ),
          row(Icons.build_circle_outlined, 'الصيانة',
              dueSoon.isEmpty
                  ? (controller.maintenanceCenter.items.isEmpty
                      ? 'لا خطة صيانة بعد'
                      : 'لا مستحقات قريبة')
                  : '${dueSoon.length} قريبة${overdue > 0 ? ' ($overdue متأخرة)' : ''}',
              color: overdue > 0 ? AppColors.error : null),
          row(Icons.notifications_none_rounded, 'تنبيهات غير مقروءة',
              '$unread',
              color: unread > 0 ? AppColors.warning : null),
          row(Icons.history_rounded, 'آخر فحص',
              lastScan == null ? 'لا يوجد' : formatRecordTime(lastScan)),
          if (scan != null)
            row(Icons.fact_check_outlined, 'تغطية آخر فحص شامل',
                '${scan.scannedSystems.length}/${scan.systems.length} نظاماً • ${scan.completeness.label}'),
          row(Icons.show_chart_rounded, 'خط الأساس', baselineStatus ?? '—'),
        ]),
      ),
    );
  }
}

/// أدوات الوصول السريع إلى الميزات (§16.1 "Quick Access").
class ToolsHub extends StatelessWidget {
  const ToolsHub({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final tools = <(IconData, String, Widget Function())>[
      (Icons.manage_search_rounded, 'الفحص الشامل',
          () => const DiagnosticScannerScreen()),
      (Icons.account_tree_outlined, 'أنظمة المركبة',
          () => const VehicleSystemsScreen()),
      (Icons.speed_rounded, 'البيانات الحية', () => const LiveDataScreen()),
      (
        Icons.build_rounded,
        'مركز الصيانة',
        () => _MaintenanceRoute(controller: controller)
      ),
      (
        Icons.route_rounded,
        'الرحلات',
        () => TripsScreen(
            controller: controller.tripLog,
            vehicleLabel: controller.vehicleDetails?.name)
      ),
      (
        Icons.timeline_rounded,
        'خط الأساس',
        () => BaselineScreen(
            controller: controller.baseline,
            vehicleLabel: controller.vehicleDetails?.name)
      ),
      (
        Icons.notifications_rounded,
        'التنبيهات',
        () => buildNotificationsScreen(controller)
      ),
      (Icons.psychology_alt_rounded, 'التحليل الذكي للجلسات',
          () => const AiAnalysisScreen()),
      (Icons.picture_as_pdf_rounded, 'مركز التقارير',
          () => const ReportsCenterScreen()),
      (Icons.developer_board_rounded, 'إدارة الجهاز',
          () => const DeviceManagementScreen()),
      (Icons.cloud_sync_rounded, 'المزامنة مع الخادم',
          () => const SyncStatusScreen()),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 520 ? 4 : 3;
      return GridView.count(
        crossAxisCount: columns,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.05,
        children: [
          for (final tool in tools)
            Material(
              color: palette.surface,
              borderRadius: BorderRadius.circular(kRadiusSmall),
              child: InkWell(
                borderRadius: BorderRadius.circular(kRadiusSmall),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => tool.$3())),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(tool.$1, color: palette.onPrimary, size: 26),
                      const SizedBox(height: 6),
                      Text(
                        tool.$2,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: palette.text),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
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
        );
      },
    );
  }
}

Widget buildNotificationsScreen(AppController controller) {
  return Builder(
    builder: (context) => NotificationsScreen(
      center: controller.notificationCenter,
      vehicleId: controller.healthVehicleId,
      onOpenLink: (link) => openNotificationLink(context, link),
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
