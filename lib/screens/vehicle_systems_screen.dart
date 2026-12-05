import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../models/diagnostic_scan.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'diagnostic_common.dart';
import 'diagnostic_scanner_screen.dart';

/// شاشة أنظمة المركبة (§16.7): حالة كل نظام كما خرجت من آخر فحص شامل.
///
/// النظام غير المدعوم أو الذي فشل الاتصال به أو لم يُفحص لا يُعرض أبداً
/// بلون/وصف السلامة — فقط [SystemScanState.noFaults] يأخذ اللون الأخضر.
class VehicleSystemsScreen extends StatelessWidget {
  const VehicleSystemsScreen({super.key});

  static void _openScanner(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DiagnosticScannerScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final result = controller.lastScanResult;

    final systems = result?.systems.isNotEmpty == true
        ? result!.systems
        : <SystemScanStatus>[
            for (final system in VehicleSystemId.values)
              SystemScanStatus(
                system: system,
                state: SystemScanState.notScanned,
                reason: 'لم يُجرَ فحص شامل في هذه الجلسة.',
              ),
          ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('أنظمة المركبة'),
        actions: [
          IconButton(
            tooltip: 'فتح الفحص الشامل',
            onPressed: () => _openScanner(context),
            icon: const Icon(Icons.manage_search_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: kScreenPadding,
        children: [
          if (controller.comprehensiveScanning) ...[
            _ScanningStrip(
              label: controller.scanProgress?.label,
              fraction: controller.scanProgress?.fraction,
            ),
            const SizedBox(height: 12),
          ],
          if (result == null)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: EmptyState(
                icon: Icons.fact_check_outlined,
                title: 'لم يُجرَ فحص شامل بعد',
                message: 'كل الأنظمة أدناه بحالة «لم يُفحص». لا تُعرض حالة أي '
                    'نظام قبل قراءتها فعلاً من وحدات التحكم.',
                compact: true,
                action: SizedBox(
                  height: 44,
                  child: ElevatedButton.icon(
                    onPressed: () => _openScanner(context),
                    icon: const Icon(Icons.manage_search_rounded, size: 19),
                    label: const Text('فتح الفحص الشامل'),
                  ),
                ),
              ),
            )
          else
            _ResultSummary(result: result),
          SectionHeader(
            title: 'حالة الأنظمة',
            subtitle: result == null
                ? 'بانتظار أول فحص شامل'
                : 'من فحص ${formatRecordTime(result.completedAt.toLocal())}',
            icon: Icons.account_tree_rounded,
          ),
          const SizedBox(height: 10),
          VehicleSystemsList(systems: systems),
          const SizedBox(height: 8),
          Text(
            'الأنظمة خارج نطاق OBD-II العام (ABS وSRS وغيرها) تظهر «غير '
            'مدعوم» ما لم تستجب وحدتها فعلاً — وهذا لا يعني أنها سليمة.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
        ],
      ),
    );
  }
}

class _ResultSummary extends StatelessWidget {
  const _ResultSummary({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final counts = <SystemScanState, int>{};
    for (final item in result.systems) {
      counts[item.state] = (counts[item.state] ?? 0) + 1;
    }
    final completenessColor = switch (result.completeness) {
      ScanCompleteness.complete => Palette.of(context).onPrimary,
      ScanCompleteness.partial => AppColors.warning,
      ScanCompleteness.failed => AppColors.error,
    };
    return DiagCard(
      title: result.completeness.label,
      subtitle: formatRecordTime(result.completedAt.toLocal()),
      icon: Icons.fact_check_rounded,
      iconColor: completenessColor,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final state in SystemScanState.values)
            if ((counts[state] ?? 0) > 0)
              DiagTag(
                label: '${state.label}: ${counts[state]}',
                color: VehicleSystemsList.stateColor(state, context),
                icon: VehicleSystemsList.stateIcon(state),
              ),
        ],
      ),
    );
  }
}

class _ScanningStrip extends StatelessWidget {
  const _ScanningStrip({this.label, this.fraction});

  final String? label;
  final double? fraction;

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label == null
                ? 'جارٍ الفحص الشامل...'
                : 'النظام الجاري فحصه: $label',
            style:
                TextStyle(fontSize: AppFontSize.caption, color: palette.text),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xs),
            child: LinearProgressIndicator(value: fraction, minHeight: 4),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// قائمة الأنظمة القابلة لإعادة الاستخدام
// ============================================================

/// قائمة حالات الأنظمة. تُستخدم في [VehicleSystemsScreen] وفي شاشة الفحص
/// الشامل. لا تقرّر الحالة بنفسها — تعرض [SystemScanStatus] كما وردت.
class VehicleSystemsList extends StatelessWidget {
  const VehicleSystemsList({super.key, required this.systems});

  final List<SystemScanStatus> systems;

  /// اللون حسب الحالة: الأخضر لـ [SystemScanState.noFaults] فقط.
  static Color stateColor(SystemScanState state, BuildContext context) {
    final palette = Palette.of(context);
    switch (state) {
      case SystemScanState.noFaults:
        return palette.success;
      case SystemScanState.faultDetected:
        return palette.error;
      case SystemScanState.inspectionRequired:
        return palette.warning;
      case SystemScanState.unsupported:
      case SystemScanState.communicationFailed:
      case SystemScanState.notScanned:
        return palette.textMuted;
    }
  }

  static IconData stateIcon(SystemScanState state) {
    switch (state) {
      case SystemScanState.noFaults:
        return Icons.check_circle_outline_rounded;
      case SystemScanState.faultDetected:
        return Icons.error_rounded;
      case SystemScanState.inspectionRequired:
        return Icons.report_problem_rounded;
      case SystemScanState.unsupported:
        return Icons.block_rounded;
      case SystemScanState.communicationFailed:
        return Icons.link_off_rounded;
      case SystemScanState.notScanned:
        return Icons.radio_button_unchecked_rounded;
    }
  }

  static IconData systemIcon(VehicleSystemId system) {
    switch (system) {
      case VehicleSystemId.engine:
        return Icons.settings_suggest_rounded;
      case VehicleSystemId.fuel:
        return Icons.local_gas_station_rounded;
      case VehicleSystemId.ignition:
        return Icons.flash_on_rounded;
      case VehicleSystemId.emissions:
        return Icons.air_rounded;
      case VehicleSystemId.cooling:
        return Icons.thermostat_rounded;
      case VehicleSystemId.transmission:
        return Icons.settings_rounded;
      case VehicleSystemId.electrical:
        return Icons.battery_charging_full_rounded;
      case VehicleSystemId.abs:
        return Icons.album_rounded;
      case VehicleSystemId.srs:
        return Icons.airline_seat_recline_normal_rounded;
      case VehicleSystemId.stability:
        return Icons.alt_route_rounded;
      case VehicleSystemId.steering:
        return Icons.explore_rounded;
      case VehicleSystemId.tpms:
        return Icons.tire_repair_rounded;
      case VehicleSystemId.body:
        return Icons.directions_car_rounded;
      case VehicleSystemId.network:
        return Icons.hub_rounded;
      case VehicleSystemId.hybrid:
        return Icons.electric_car_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < systems.length; i++)
          MotionEntrance(
            key: ValueKey('system-${systems[i].system.name}'),
            index: i,
            child: _SystemTile(status: systems[i]),
          ),
      ],
    );
  }
}

class _SystemTile extends StatelessWidget {
  const _SystemTile({required this.status});

  final SystemScanStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = VehicleSystemsList.stateColor(status.state, context);
    final muted = color == palette.textMuted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        label: '${status.system.label}: ${status.state.label}',
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(kRadiusSmall),
            border: Border.all(
              color: muted ? palette.border : color.withValues(alpha: 0.40),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      VehicleSystemsList.systemIcon(status.system),
                      size: 18,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          status.system.label,
                          style: TextStyle(
                            fontSize: AppFontSize.bodySmall,
                            fontWeight: FontWeight.w700,
                            color: palette.text,
                          ),
                        ),
                        const SizedBox(height: 5),
                        DiagTag(
                          key: ValueKey('system-state-${status.system.name}'),
                          label: status.state.label,
                          color: color,
                          icon: VehicleSystemsList.stateIcon(status.state),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (status.codes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final code in status.codes)
                      DtcCodeBadge(code: code, compact: true),
                  ],
                ),
              ],
              if (status.reason.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  status.reason,
                  style: TextStyle(
                    fontSize: AppFontSize.micro,
                    color: palette.textMuted,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
