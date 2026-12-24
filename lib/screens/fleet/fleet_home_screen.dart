import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/app_scope.dart';
import '../../controllers/fleet_controller.dart';
import '../../models/fleet.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/auth/auth_strings.dart';
import '../../widgets/common.dart';
import '../../widgets/fleet/fleet_strings.dart';
import '../../widgets/fleet/fleet_widgets.dart';
import '../auth/auth_flow_screen.dart';
import '../vehicle_assistant_screen.dart';
import 'fleet_alerts_screen.dart';
import 'fleet_form_screen.dart';
import 'fleet_map_screen.dart';
import 'fleet_members_screen.dart';
import 'fleet_reports_screen.dart';
import 'fleet_settings_screen.dart';
import 'fleet_vehicles_screen.dart';
import 'vehicle_assignment_screen.dart';

/// مدخل «إدارة الأسطول»: الدخول، أو إنشاء أسطول، أو لوحة الأسطول.
class FleetHomeScreen extends StatelessWidget {
  const FleetHomeScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const FleetHomeScreen()));

  @override
  Widget build(BuildContext context) {
    final app = context.controller;
    final s = FleetStrings.of(context);
    final auth = app.auth, fleet = app.fleet;
    Widget message(StateKind kind, String title, String text,
            {String? action, VoidCallback? onAction}) =>
        Scaffold(
          appBar: AppBar(title: Text(s.title)),
          body: Center(
            child: SingleChildScrollView(
              child: EmptyState.kind(
                kind,
                title: title,
                message: text,
                action: action == null
                    ? null
                    : FilledButton(
                        key: const ValueKey('fleet-home-action'),
                        onPressed: onAction,
                        child: Text(action)),
              ),
            ),
          ),
        );
    if (auth == null || fleet == null || !auth.signedIn) {
      return message(
        StateKind.permissionRequired,
        s.signInTitle,
        s.signInMessage,
        action: auth == null ? null : AuthStrings.of(context).login,
        onAction: auth == null
            ? null
            : () => unawaited(AuthFlowScreen.open(context, auth)),
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([auth, fleet]),
      builder: (context, _) => fleet.membership == null
          ? message(
              StateKind.empty,
              s.noFleetTitle,
              fleet.canCreate ? s.noFleetOwner : s.noFleetMember,
              action: fleet.canCreate ? s.createFleet : null,
              onAction: () => unawaited(FleetFormScreen.open(context, fleet)),
            )
          : FleetDashboardScreen(app: app, fleet: fleet),
    );
  }
}

/// لوحة الأسطول: الصحة والحالات، وما يحتاج انتباهاً، ثم أقسام الإدارة.
class FleetDashboardScreen extends StatefulWidget {
  const FleetDashboardScreen(
      {super.key, required this.app, required this.fleet});

  final AppController app;
  final FleetController fleet;

  @override
  State<FleetDashboardScreen> createState() => _FleetDashboardScreenState();
}

class _FleetDashboardScreenState extends State<FleetDashboardScreen> {
  bool _visible = false;

  FleetController get _fleet => widget.fleet;

  @override
  void initState() {
    super.initState();
    unawaited(_fleet.refresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // لا تحديث دوري تحت شاشة أخرى.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    visible ? _fleet.watch() : _fleet.unwatch();
  }

  @override
  void dispose() {
    if (_visible) _fleet.unwatch();
    super.dispose();
  }

  void _push(Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _switchFleet(FleetStrings s) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SectionHeader(title: s.switchFleet, icon: Icons.swap_horiz_rounded),
            for (final m in _fleet.memberships)
              ListTile(
                leading: const Icon(Icons.garage_rounded),
                title: Text(m.fleetName),
                subtitle: Text(s.role(m.role)),
                trailing: m.fleetId == _fleet.fleetId
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(context, m.fleetId),
              ),
          ],
        ),
      ),
    );
    if (picked != null) await _fleet.select(picked);
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final membership = _fleet.membership;
    if (membership == null) return const SizedBox.shrink();
    final can = _fleet.can;
    final sections = <(String, IconData, String, Widget Function())>[
      (
        'vehicles',
        Icons.directions_car_rounded,
        membership.role == FleetRole.driver ? s.myVehicles : s.vehicles,
        () => FleetVehiclesScreen(app: widget.app, fleet: _fleet)
      ),
      if (can(FleetPermission.viewRoutes))
        (
          'map',
          Icons.map_rounded,
          s.map,
          () => FleetMapScreen(app: widget.app, fleet: _fleet)
        ),
      if (can(FleetPermission.viewHealthHistory))
        (
          'alerts',
          Icons.notifications_active_rounded,
          s.alerts,
          () => FleetAlertsScreen(app: widget.app, fleet: _fleet)
        ),
      if (can(FleetPermission.manageUsers))
        (
          'members',
          Icons.groups_rounded,
          s.members,
          () => FleetMembersScreen(fleet: _fleet)
        ),
      if (can(FleetPermission.manageAssignments))
        (
          'assignments',
          Icons.assignment_ind_rounded,
          s.assignments,
          () => VehicleAssignmentScreen(fleet: _fleet)
        ),
      if (can(FleetPermission.viewStatistics))
        (
          'reports',
          Icons.bar_chart_rounded,
          s.reports,
          () => FleetReportsScreen(fleet: _fleet)
        ),
      if (can(FleetPermission.useAssistant) &&
          can(FleetPermission.viewStatistics))
        (
          'assistant',
          Icons.auto_awesome_rounded,
          s.assistant,
          () => VehicleAssistantScreen(
              source: 'fleet_dashboard',
              fleetId: membership.fleetId,
              fleetName: membership.fleetName)
        ),
      (
        'settings',
        Icons.settings_rounded,
        s.settings,
        () => FleetSettingsScreen(app: widget.app, fleet: _fleet)
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(membership.fleetName,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(s.role(membership.role),
                style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w400,
                    color: Palette.of(context).textMuted)),
          ],
        ),
        actions: [
          if (_fleet.memberships.length > 1)
            IconButton(
              tooltip: s.switchFleet,
              onPressed: () => unawaited(_switchFleet(s)),
              icon: const Icon(Icons.swap_horiz_rounded),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fleet.refresh,
        child: ListView(
          padding: kScreenPadding,
          children: [
            if (can(FleetPermission.viewStatistics)) ...[
              _overview(context, s),
              const SizedBox(height: AppSpace.xl),
            ],
            _attention(context, s),
            const SizedBox(height: AppSpace.xl),
            SectionHeader(title: s.sections, icon: Icons.apps_rounded),
            const SizedBox(height: AppSpace.sm),
            AdaptiveTileGrid(
              minTileWidth: 150,
              maxColumns: 4,
              children: [
                for (final (id, icon, title, build) in sections)
                  ActionTile(
                    key: ValueKey('fleet-section-$id'),
                    icon: icon,
                    title: title,
                    onTap: () => _push(build()),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _overview(BuildContext context, FleetStrings s) {
    final value = _fleet.overview;
    if (value.data == null) {
      if (value.error == null) return const MotionSkeleton(height: 220);
      return Card(
        child: EmptyState.kind(
          value.unavailable ? StateKind.backendUnavailable : StateKind.error,
          key: const ValueKey('fleet-overview-error'),
          title: value.unavailable ? s.unavailableTitle : s.title,
          message: s.error(value.error!),
          onRetry: () => unawaited(_fleet.refresh()),
          retryLabel: s.retry,
          compact: true,
        ),
      );
    }
    return FleetOverviewCard(
      overview: value.data!,
      receivedAt: value.at,
      now: _fleet.now(),
      stale: value.error != null,
      onState: (state) {
        _fleet.setQuery(filter: state);
        _push(FleetVehiclesScreen(app: widget.app, fleet: _fleet));
      },
    );
  }

  /// أول السيارات الأخطر مما حُمّل. لا تظهر «لا مشكلة» قبل وصول البيانات.
  Widget _attention(BuildContext context, FleetStrings s) {
    final vehicles = _fleet.vehicles;
    final now = _fleet.now();
    final items = vehicles.data?.items;
    if (items == null) {
      // الخطأ نفسه معروض في بطاقة الملخص؛ لا يتكرر إلا لمن لا يراها.
      return vehicles.error == null ||
              _fleet.can(FleetPermission.viewStatistics)
          ? const SizedBox.shrink()
          : FleetNotice(
              icon: Icons.cloud_off_rounded, text: s.error(vehicles.error!));
    }
    final urgent = items
        .where((v) => const {
              FleetVehicleState.critical,
              FleetVehicleState.warning,
              FleetVehicleState.maintenance
            }.contains(v.state(now)))
        .toList()
      ..sort((a, b) => a.state(now).index.compareTo(b.state(now).index));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: s.attention, icon: Icons.priority_high_rounded),
        const SizedBox(height: AppSpace.sm),
        if (items.isEmpty)
          Text(s.noVehiclesNote,
              style: TextStyle(color: Palette.of(context).textMuted))
        else if (urgent.isEmpty)
          Text(s.nothingUrgent,
              style:
                  TextStyle(height: 1.6, color: Palette.of(context).textMuted))
        else
          Card(
            child: Column(
              children: [
                for (final vehicle in urgent.take(4))
                  ListTile(
                    key: ValueKey('fleet-attention-${vehicle.id}'),
                    leading: Icon(fleetStateIcon(vehicle.state(now)),
                        color: fleetStateTone(vehicle.state(now))
                            .color(Palette.of(context))),
                    title: Text(vehicle.vehicle.vehicleName),
                    subtitle: Text([
                      s.state(vehicle.state(now)),
                      if (vehicle.drivers.isNotEmpty)
                        vehicle.drivers.first.name,
                    ].join(' • ')),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => openFleetVehicle(context, widget.app, vehicle),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// ملخص الأسطول: شريط واحد يبيّن نسبة كل حالة، وكل حالة زر يفتح سياراتها.
class FleetOverviewCard extends StatelessWidget {
  const FleetOverviewCard({
    super.key,
    required this.overview,
    required this.now,
    required this.onState,
    this.receivedAt,
    this.stale = false,
  });

  final FleetOverview overview;
  final DateTime now;
  final DateTime? receivedAt;

  /// آخر تحديث فشل: هذه نسخة سابقة.
  final bool stale;
  final ValueChanged<FleetVehicleState> onState;

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final palette = Palette.of(context);
    int? count(FleetMetric metric) => overview[metric]?.round();
    final total = count(FleetMetric.totalVehicles) ?? 0;
    final critical = count(FleetMetric.criticalVehicles);
    final overdue = count(FleetMetric.maintenanceOverdueVehicles);
    final due = count(FleetMetric.maintenanceDueVehicles);
    final none = count(FleetMetric.unavailableVehicles);
    final score = overview[FleetMetric.averageHealthScore];
    final scored = overview.scoredVehicles ?? 0;
    final states = <(FleetVehicleState, String, int?)>[
      (
        FleetVehicleState.critical,
        s.metric(FleetMetric.criticalVehicles),
        critical
      ),
      (
        FleetVehicleState.maintenance,
        s.metric(FleetMetric.maintenanceOverdueVehicles),
        overdue
      ),
      (
        FleetVehicleState.maintenance,
        s.metric(FleetMetric.maintenanceDueVehicles),
        due
      ),
      (
        FleetVehicleState.unavailable,
        s.metric(FleetMetric.unavailableVehicles),
        none
      ),
    ];
    final at = overview.generatedAt ?? receivedAt;
    final fresh = DataFreshness.of(at, now);
    Widget small(FleetMetric metric, {String unit = ''}) {
      final value = overview[metric];
      return _Total(
        label: s.metric(metric),
        value: value == null
            ? s.noData
            : '${FleetVehicleCard.number(value)}${unit.isEmpty ? '' : ' $unit'}',
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ScoreRing(
                  score: score,
                  size: 88,
                  color: score == null
                      ? palette.textMuted
                      : score >= 80
                          ? palette.success
                          : score >= 60
                              ? palette.warning
                              : palette.error,
                  semanticsLabel: s.healthScore,
                ),
                const SizedBox(width: AppSpace.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.healthScore,
                          style: TextStyle(
                              fontSize: AppFontSize.title,
                              fontWeight: FontWeight.w800,
                              color: palette.text)),
                      const SizedBox(height: AppSpace.xxs),
                      Text(
                        score == null ? s.noScore : s.scoredFrom(scored, total),
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            height: 1.5,
                            color: palette.textMuted),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        stale
                            ? '${s.offlineCopy} • ${s.ago(at, now)}'
                            : '${s.freshness(fresh)} • ${s.ago(at, now)}',
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            fontWeight: FontWeight.w700,
                            color: !stale && fresh == DataFreshness.live
                                ? palette.success
                                : palette.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            _MotionBar(overview: overview),
            const SizedBox(height: AppSpace.lg),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final (state, label, value) in states)
                  if (value != null)
                    ActionChip(
                      avatar: Icon(fleetStateIcon(state),
                          size: 16,
                          color: value == 0
                              ? palette.textMuted
                              : fleetStateTone(state).color(palette)),
                      label: Text('$label: $value'),
                      onPressed: value == 0 ? null : () => onState(state),
                    ),
              ],
            ),
            Divider(height: AppSpace.xxxl, color: palette.border),
            Wrap(
              spacing: AppSpace.xxl,
              runSpacing: AppSpace.md,
              children: [
                small(FleetMetric.totalVehicles),
                small(FleetMetric.totalDrivers),
                small(FleetMetric.totalTrips),
                small(FleetMetric.totalDistanceKm, unit: s.km),
                small(FleetMetric.totalFuelLiters, unit: s.liters),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// أين سيارات الأسطول الآن: تتحرك، واقفة، بلا بيانات. الطول نسبة حقيقية.
class _MotionBar extends StatelessWidget {
  const _MotionBar({required this.overview});

  final FleetOverview overview;

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final palette = Palette.of(context);
    final parts = [
      (FleetMetric.movingVehicles, palette.success),
      (FleetMetric.stationaryVehicles, palette.info),
      (FleetMetric.unavailableVehicles, palette.border),
    ];
    final known = parts
        .where((part) => (overview[part.$1] ?? 0) > 0)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (known.isNotEmpty)
          ClipRRect(
            borderRadius: AppRadius.pillAll,
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (final (metric, color) in known) ...[
                    if (metric != known.first.$1) const SizedBox(width: 2),
                    Expanded(
                      flex: overview[metric]!.round(),
                      child: ColoredBox(color: color),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.lg,
          runSpacing: AppSpace.xs,
          children: [
            for (final (metric, color) in parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: AppSpace.xs + 2),
                  Flexible(
                    child: Text(
                      '${s.metric(metric)}: ${overview[metric]?.round() ?? '—'}',
                      style: TextStyle(
                          fontSize: AppFontSize.caption, color: palette.text),
                    ),
                  ),
                ],
              ),
            Text(
              '${s.metric(FleetMetric.connectedVehicles)}: '
              '${overview[FleetMetric.connectedVehicles]?.round() ?? '—'}',
              style:
                  TextStyle(fontSize: AppFontSize.caption, color: palette.text),
            ),
          ],
        ),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: AppFontSize.title,
                  fontWeight: FontWeight.w800,
                  color: palette.text)),
          Text(label,
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted)),
        ],
      ),
    );
  }
}
