import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../controllers/fleet_controller.dart';
import '../../models/fleet.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/common.dart';
import '../../widgets/fleet/fleet_strings.dart';
import '../../widgets/fleet/fleet_widgets.dart';
import 'fleet_vehicles_screen.dart' show pickFleetVehicles;

/// من يقود ماذا: الإسناد الحالي وتاريخه.
class VehicleAssignmentScreen extends StatefulWidget {
  const VehicleAssignmentScreen({super.key, required this.fleet});

  final FleetController fleet;

  @override
  State<VehicleAssignmentScreen> createState() =>
      _VehicleAssignmentScreenState();
}

class _VehicleAssignmentScreenState extends State<VehicleAssignmentScreen> {
  bool _history = false;

  FleetController get _fleet => widget.fleet;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_fleet.loadMembers());
  }

  Future<void> _load({bool more = false}) =>
      _fleet.loadAssignments(history: _history, more: more);

  Future<void> _assign(FleetStrings s) async {
    final request = await showModalBottomSheet<_Assignment>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (_) => _AssignSheet(fleet: _fleet),
    );
    if (request == null || !mounted) return;
    setState(() => _history = false);
    await runFleetAction(
      context,
      () => _fleet.assign(
        vehicleId: request.vehicleId,
        memberId: request.memberId,
        startsAt: request.from,
        endsAt: request.until,
        requestId: request.requestId,
      ),
      success: s.assigned,
    );
  }

  Future<void> _end(VehicleAssignment assignment, FleetStrings s) async {
    final ok = await confirmAction(context,
        title: s.endAssignment,
        message: '${assignment.memberName} — '
            '${assignment.vehicleName ?? s.unknownVehicle}\n'
            '${s.endAssignmentNote}',
        confirmLabel: s.endAssignment,
        cancelLabel: s.cancel,
        destructive: true);
    if (!ok || !mounted) return;
    await runFleetAction(context, () => _fleet.endAssignment(assignment.id),
        success: s.ended);
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final date = DateFormat.yMMMd(s.en ? 'en' : 'ar');
    return Scaffold(
      appBar: AppBar(title: Text(s.assignments)),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('assign-vehicle'),
        onPressed: () => unawaited(_assign(s)),
        icon: const Icon(Icons.add_rounded),
        label: Text(s.assign),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(s.currentAssignments)),
                ButtonSegment(value: true, label: Text(s.history)),
              ],
              selected: {_history},
              onSelectionChanged: (value) {
                setState(() => _history = value.first);
                unawaited(_load());
              },
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: _fleet,
              builder: (context, _) =>
                  FleetLoadView<FleetList<VehicleAssignment>>(
                value: _fleet.assignments,
                now: _fleet.now,
                onRetry: () => unawaited(_load()),
                isEmpty: (list) => list.items.isEmpty,
                empty: EmptyState.kind(StateKind.empty,
                    title: s.noAssignments, message: s.noAssignmentsNote),
                builder: (context, list) => RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpace.lg, 0, AppSpace.lg, 96),
                    children: [
                      for (final a in list.items)
                        Card(
                          child: ListTile(
                            key: ValueKey('assignment-${a.id}'),
                            leading: const Icon(Icons.assignment_ind_rounded),
                            title: Text(a.vehicleName ?? s.unknownVehicle),
                            subtitle: Text([
                              a.memberName,
                              '${s.from} ${date.format(a.startsAt.toLocal())}',
                              switch (a.endedAt ?? a.endsAt) {
                                final end? =>
                                  '${s.until} ${date.format(end.toLocal())}',
                                null => s.openEnded,
                              },
                              if (a.upcomingAt(_fleet.now())) s.upcoming,
                            ].join(' • ')),
                            trailing: a.endedAt != null
                                ? null
                                : IconButton(
                                    key: ValueKey('end-${a.id}'),
                                    tooltip: s.endAssignment,
                                    onPressed: () => unawaited(_end(a, s)),
                                    icon: const Icon(Icons.link_off_rounded),
                                  ),
                          ),
                        ),
                      if (list.more)
                        TextButton(
                          onPressed: () => unawaited(_load(more: true)),
                          child: Text(s.more),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Assignment {
  const _Assignment(
      this.vehicleId, this.memberId, this.from, this.until, this.requestId);
  final String vehicleId;
  final String memberId;
  final DateTime from;
  final DateTime? until;
  final String requestId;
}

class _AssignSheet extends StatefulWidget {
  const _AssignSheet({required this.fleet});

  final FleetController fleet;

  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  String? _vehicleId;
  String? _memberId;
  bool _temporary = false;
  late DateTime _from = _day(widget.fleet.now());
  DateTime? _until;
  final String _requestId = FleetController.newRequestId('assign');

  static DateTime _day(DateTime at) => DateTime(at.year, at.month, at.day);

  Future<void> _pickDate({required bool end}) async {
    final today = _day(widget.fleet.now());
    final first = end ? _from : today;
    final picked = await showDatePicker(
      context: context,
      initialDate: end ? (_until ?? _from.add(const Duration(days: 1))) : _from,
      firstDate: first,
      lastDate: DateTime(today.year + 3),
    );
    if (picked == null) return;
    setState(() {
      if (end) {
        _until = picked;
      } else {
        _from = picked;
        if (_until != null && !_until!.isAfter(picked)) _until = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final date = DateFormat.yMMMd(s.en ? 'en' : 'ar');
    final vehicle = widget.fleet.vehicles.data?.items
        .where((v) => v.id == _vehicleId)
        .firstOrNull;
    final members = [
      ...?widget.fleet.members.data?.items.where((m) =>
          m.role == FleetRole.driver &&
          (m.status == FleetMemberStatus.active ||
              m.status == FleetMemberStatus.pendingActivation)),
    ];
    final today = _day(widget.fleet.now());
    return SafeArea(
      child: SingleChildScrollView(
        padding:
            const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(title: s.assign, icon: Icons.assignment_ind_rounded),
            const SizedBox(height: AppSpace.md),
            ListTile(
              key: const ValueKey('assign-pick-vehicle'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.directions_car_rounded),
              title: Text(vehicle?.vehicle.vehicleName ?? s.chooseVehicle),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () async {
                final picked = await pickFleetVehicles(context, widget.fleet,
                    single: true);
                if (picked != null) {
                  setState(() => _vehicleId = picked.first);
                }
              },
            ),
            DropdownButtonFormField<String>(
              key: const ValueKey('assign-pick-driver'),
              isExpanded: true,
              initialValue: _memberId,
              decoration: InputDecoration(labelText: s.chooseDriver),
              items: [
                for (final m in members)
                  DropdownMenuItem(value: m.id, child: Text(m.name)),
              ],
              onChanged: (v) => setState(() => _memberId = v),
            ),
            const SizedBox(height: AppSpace.md),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.temporary),
              value: _temporary,
              onChanged: (v) => setState(() => _temporary = v),
            ),
            if (_temporary)
              Wrap(
                spacing: AppSpace.sm,
                children: [
                  OutlinedButton(
                      onPressed: () => unawaited(_pickDate(end: false)),
                      child: Text('${s.from}: ${date.format(_from)}')),
                  OutlinedButton(
                      onPressed: () => unawaited(_pickDate(end: true)),
                      child: Text('${s.until}: '
                          '${_until == null ? '—' : date.format(_until!)}')),
                ],
              ),
            const SizedBox(height: AppSpace.lg),
            FilledButton(
              key: const ValueKey('assign-submit'),
              onPressed: _vehicleId == null ||
                      _memberId == null ||
                      (_temporary && _until == null)
                  ? null
                  : () => Navigator.pop(
                      context,
                      _Assignment(
                        _vehicleId!,
                        _memberId!,
                        // اليوم = الآن، لا منتصف الليل الماضي.
                        !_temporary || _from == today
                            ? widget.fleet.now()
                            : _from,
                        // يوم النهاية مشمول كاملاً.
                        _temporary
                            ? DateTime(
                                _until!.year, _until!.month, _until!.day + 1)
                            : null,
                        _requestId,
                      )),
              child: Text(s.assign),
            ),
          ],
        ),
      ),
    );
  }
}
