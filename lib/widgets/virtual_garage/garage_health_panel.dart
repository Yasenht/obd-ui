import 'package:flutter/material.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/app_controller_assistant.dart';
import '../../controllers/app_scope.dart';
import '../../models/live_value.dart';
import '../../models/maintenance_plan.dart';
import '../../models/vehicle_health.dart' show HealthSensorKeys;
import '../../screens/diagnostic_common.dart';
import '../../screens/diagnostic_scanner_screen.dart';
import '../../screens/fault_details_screen.dart';
import '../../screens/home_widgets/vehicle_overview.dart'
    show openMaintenanceCenter;
import '../../screens/maintenance_center_screen.dart'
    show maintenanceRemainingText, maintenanceStateColor, maintenanceStateIcon;
import '../../screens/vehicle_assistant_screen.dart' show AskAssistantButton;
import '../../services/garage_health_map.dart';
import '../../theme/app_colors.dart';
import '../app_motion.dart';
import '../common.dart';
import 'garage_strings.dart';

IconData garageSystemIcon(GarageSystem system) => switch (system) {
      GarageSystem.engine => Icons.settings_suggest_rounded,
      GarageSystem.cooling => Icons.thermostat_rounded,
      GarageSystem.battery => Icons.battery_charging_full_rounded,
      GarageSystem.brakes => Icons.album_rounded,
      GarageSystem.transmission => Icons.settings_rounded,
      GarageSystem.fuel => Icons.local_gas_station_rounded,
      GarageSystem.exhaust => Icons.air_rounded,
    };

Color garageStateColor(GarageSystemState state, Palette palette) =>
    switch (state) {
      GarageSystemState.fault => palette.error,
      GarageSystemState.pending ||
      GarageSystemState.maintenance =>
        palette.warning,
      GarageSystemState.clear => palette.success,
      GarageSystemState.outdated ||
      GarageSystemState.unavailable =>
        palette.textMuted,
    };

IconData garageStateIcon(GarageSystemState state) => switch (state) {
      GarageSystemState.fault => Icons.error_rounded,
      GarageSystemState.pending => Icons.hourglass_top_rounded,
      GarageSystemState.maintenance => Icons.build_circle_rounded,
      GarageSystemState.clear => Icons.check_circle_rounded,
      GarageSystemState.outdated => Icons.history_rounded,
      GarageSystemState.unavailable => Icons.remove_circle_outline_rounded,
    };

/// علامات المجسّم. اللون فاتح دائماً لأن خلفية العلامة داكنة، ومعه رمز.
List<Map<String, Object?>> garageHotspots(
  List<GarageSystemHealth> health,
  Set<String> supported,
  GarageStrings s,
) {
  String hex(Color color) => ThemeColorMath.toHex(color);
  return [
    for (final item in health)
      if (supported.contains(item.system.hotspot))
        {
          'id': item.system.hotspot,
          'label': '${s.system(item.system)}: ${s.state(item.state)}',
          'color': hex(garageStateColor(item.state, Palette.dark)),
          'symbol': switch (item.state) {
            GarageSystemState.fault => '${item.active.length}',
            GarageSystemState.pending => '…',
            GarageSystemState.maintenance => '!',
            GarageSystemState.clear => '✓',
            GarageSystemState.outdated || GarageSystemState.unavailable => '–',
          },
        },
  ];
}

class GarageHealthPanel extends StatelessWidget {
  const GarageHealthPanel({super.key, required this.health});

  final List<GarageSystemHealth> health;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final scannedAt = health.firstOrNull?.scannedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                scannedAt == null
                    ? s.neverScanned
                    : s.lastScan(formatRecordTime(scannedAt.toLocal())),
                style: TextStyle(
                    fontSize: AppFontSize.bodySmall, color: palette.textMuted),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => const DiagnosticScannerScreen())),
              child: Text(s.scan),
            ),
          ],
        ),
        for (final item in health)
          Semantics(
            button: true,
            label: '${s.system(item.system)}: ${s.state(item.state)}',
            excludeSemantics: true,
            onTap: () => showGarageSystem(context, item.system),
            child: InkWell(
              key: ValueKey('system-${item.system.name}'),
              borderRadius: AppRadius.mdAll,
              onTap: () {
                AppHaptics.selection(context);
                showGarageSystem(context, item.system);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(
                  children: [
                    Icon(garageSystemIcon(item.system),
                        size: 22, color: palette.onPrimary),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Text(s.system(item.system),
                          style: TextStyle(
                              fontSize: AppFontSize.body,
                              fontWeight: FontWeight.w700,
                              color: palette.text)),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Flexible(
                      child: Text(
                        s.state(item.state),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            fontWeight: FontWeight.w700,
                            color: garageStateColor(item.state, palette)),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Icon(garageStateIcon(item.state),
                        size: 20, color: garageStateColor(item.state, palette)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// تفاصيل نظام: أكواده وصيانته وقراءته، من البيانات الموجودة.
Future<void> showGarageSystem(BuildContext context, GarageSystem system) {
  final controller = context.controller;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    builder: (context) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
          child: _SystemDetails(
            health: GarageHealthMap.of(controller)
                .firstWhere((item) => item.system == system),
          ),
        ),
      ),
    ),
  );
}

class _SystemDetails extends StatelessWidget {
  const _SystemDetails({required this.health});

  final GarageSystemHealth health;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final color = garageStateColor(health.state, palette);
    final muted =
        TextStyle(fontSize: AppFontSize.bodySmall, color: palette.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: s.system(health.system),
          subtitle: health.scannedAt == null
              ? s.neverScanned
              : s.lastScan(formatRecordTime(health.scannedAt!.toLocal())),
          icon: garageSystemIcon(health.system),
        ),
        const SizedBox(height: AppSpace.md),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: DiagTag(
            label: s.state(health.state),
            color: color,
            icon: garageStateIcon(health.state),
          ),
        ),
        if (health.live case final live?) ...[
          const SizedBox(height: AppSpace.lg),
          _LiveLine(value: live),
        ],
        const SizedBox(height: AppSpace.lg),
        Text(s.faults, style: _title(palette)),
        const SizedBox(height: AppSpace.sm),
        if (health.faults.isEmpty)
          Text(
              health.state == GarageSystemState.unavailable
                  ? s.notScanned
                  : s.noFaults,
              style: muted)
        else ...[
          for (final fault in health.faults) _FaultTile(fault: fault),
          Text(s.codeCaveat, style: muted),
        ],
        if (health.maintenance.isNotEmpty) ...[
          const SizedBox(height: AppSpace.lg),
          Text(s.maintenance, style: _title(palette)),
          const SizedBox(height: AppSpace.sm),
          for (final status in health.maintenance)
            _MaintenanceLine(status: status),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => openMaintenanceCenter(context),
              icon: const Icon(Icons.build_rounded, size: 18),
              label: Text(s.maintenanceCenter),
            ),
          ),
        ],
        const SizedBox(height: AppSpace.lg),
        AskAssistantButton(
          source: 'virtual_garage',
          attachments: (AppController c, language) => [
            for (final fault in health.active)
              c.assistantDtcAttachment(fault.code, language),
            for (final status in health.maintenance)
              c.assistantMaintenanceItemAttachment(status.item.id, language),
          ],
          promptAr: s.en ? null : s.ask(health.system),
          promptEn: s.en ? s.ask(health.system) : null,
        ),
      ],
    );
  }

  static TextStyle _title(Palette palette) => TextStyle(
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w800,
      color: palette.text);
}

class _FaultTile extends StatelessWidget {
  const _FaultTile({required this.fault});

  final GarageFault fault;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final color = switch (fault.phase) {
      GarageFaultPhase.current => palette.error,
      GarageFaultPhase.pending => palette.warning,
      _ => palette.textMuted,
    };
    final text = fault.summary ?? fault.description;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Material(
        color: palette.surface,
        borderRadius: AppRadius.mdAll,
        child: InkWell(
          borderRadius: AppRadius.mdAll,
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => FaultDetailsScreen(
                  code: fault.code,
                  ecuId: fault.ecuId.isEmpty ? null : fault.ecuId))),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(fault.code,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                            fontSize: AppFontSize.body,
                            fontWeight: FontWeight.w800,
                            color: palette.text)),
                    const SizedBox(width: AppSpace.sm),
                    DiagTag(label: s.faultPhase(fault.phase), color: color),
                    const Spacer(),
                    Icon(Icons.chevron_right_rounded,
                        color: palette.textMuted,
                        semanticLabel: s.faultDetails),
                  ],
                ),
                if (text != null) ...[
                  const SizedBox(height: AppSpace.xs),
                  Text(text,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppFontSize.bodySmall,
                          height: 1.5,
                          color: palette.text)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MaintenanceLine extends StatelessWidget {
  const _MaintenanceLine({required this.status});

  final MaintenanceDueStatus status;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final color = maintenanceStateColor(status.state, palette);
    final remaining = maintenanceRemainingText(status, english: s.en);
    final custom = status.item.customTitle.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(maintenanceStateIcon(status.state), size: 18, color: color),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(custom.isEmpty ? status.item.category.label : custom,
                style: TextStyle(
                    fontSize: AppFontSize.bodySmall, color: palette.text)),
          ),
          const SizedBox(width: AppSpace.sm),
          Flexible(
            child: Text(remaining ?? status.state.label,
                textAlign: TextAlign.end,
                style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: color)),
          ),
        ],
      ),
    );
  }
}

class _LiveLine extends StatelessWidget {
  const _LiveLine({required this.value});

  final LiveValue value;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final stale = value.isStaleAt(DateTime.now(), AppController.liveStaleAfter);
    return Row(
      children: [
        Expanded(
          child: Text(value.label,
              style: TextStyle(
                  fontSize: AppFontSize.bodySmall, color: palette.textMuted)),
        ),
        Text('${value.formatted} ${value.unit}',
            textDirection: TextDirection.ltr,
            style: TextStyle(
                fontSize: AppFontSize.title,
                fontWeight: FontWeight.w800,
                color: stale ? palette.textMuted : palette.text)),
        if (stale) ...[
          const SizedBox(width: AppSpace.sm),
          Text('(${s.stale})',
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted)),
        ],
      ],
    );
  }
}

/// شريط قراءات حية صغير فوق المشهد. يقرأ ما وصل أصلاً إلى التطبيق؛ فتح
/// المرآب لا يرسل أي طلب إلى السيارة.
class GarageLiveStrip extends StatelessWidget {
  const GarageLiveStrip({super.key});

  static const List<(String, IconData)> _items = [
    (HealthSensorKeys.speed, Icons.speed_rounded),
    (HealthSensorKeys.rpm, Icons.av_timer_rounded),
    (HealthSensorKeys.coolant, Icons.thermostat_rounded),
    (HealthSensorKeys.battery, Icons.battery_charging_full_rounded),
    (HealthSensorKeys.fuelLevel, Icons.local_gas_station_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final app = context.controller;
    final s = GarageStrings.of(context);
    if (!app.connected) return const SizedBox.shrink();
    final now = DateTime.now();
    final values = [
      for (final (key, icon) in _items)
        if (app.liveValue(key) case final value?) (value, icon),
    ];
    if (values.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
      child: Row(
        children: [
          for (final (value, icon) in values)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpace.sm),
              child: () {
                final stale =
                    value.isStaleAt(now, AppController.liveStaleAfter);
                return Semantics(
                  label: '${value.label}: ${value.formatted} ${value.unit}'
                      '${stale ? ' (${s.stale})' : ''}',
                  excludeSemantics: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.md, vertical: AppSpace.sm - 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F1216).withValues(alpha: .72),
                      borderRadius: AppRadius.pillAll,
                    ),
                    child: Row(
                      children: [
                        Icon(stale ? Icons.history_rounded : icon,
                            size: 15,
                            color: stale ? Colors.white60 : Colors.white),
                        const SizedBox(width: AppSpace.xs + 2),
                        Text(
                          '${value.formatted} ${value.unit}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontSize: AppFontSize.caption,
                            fontWeight: FontWeight.w700,
                            color: stale ? Colors.white60 : Colors.white,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }(),
            ),
        ],
      ),
    );
  }
}
