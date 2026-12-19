import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/fleet_controller.dart';
import '../../models/fleet.dart';
import '../../models/vehicle_management.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/auth/auth_form.dart';
import '../../widgets/common.dart';
import '../../widgets/fleet/fleet_strings.dart';
import '../../widgets/fleet/fleet_widgets.dart';
import '../home_screen.dart' show pickRegisteredVehicle;

/// يجعل سيارة من الأسطول المركبة المعروضة في كل شاشات التطبيق الموجودة.
///
/// «عرض فقط» حتى يثبت أن الجهاز المتصل موصول بها: قراءات سيارة لا تُنسب لأخرى.
void openFleetVehicle(
    BuildContext context, AppController app, FleetVehicle vehicle) {
  final s = FleetStrings.of(context);
  app.selectVehicle(vehicle.vehicle, viewOnly: true);
  if (app.vehicleDetails?.id != vehicle.id) {
    showFeedback(context, AppController.permissionDenied,
        tone: StatusTone.critical);
    return;
  }
  Navigator.of(context).popUntil((route) => route.isFirst);
  showFeedback(context, s.opened(vehicle.vehicle.vehicleName));
}

/// سيارات الأسطول: بحث وفلتر وصفحات، والضغط يفتح السيارة في التطبيق.
class FleetVehiclesScreen extends StatefulWidget {
  const FleetVehiclesScreen(
      {super.key, required this.app, required this.fleet});

  final AppController app;
  final FleetController fleet;

  @override
  State<FleetVehiclesScreen> createState() => _FleetVehiclesScreenState();
}

class _FleetVehiclesScreenState extends State<FleetVehiclesScreen> {
  FleetController get _fleet => widget.fleet;

  @override
  void initState() {
    super.initState();
    if (_fleet.vehicles.data == null) unawaited(_fleet.loadVehicles());
  }

  Future<void> _add(FleetStrings s) async {
    final vehicle = await pickRegisteredVehicle(context);
    if (vehicle == null || !mounted) return;
    final details = await showModalBottomSheet<_VehicleFields>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (_) => _VehicleFieldsSheet(title: vehicle.vehicleName),
    );
    if (details == null || !mounted) return;
    await runFleetAction(
      context,
      () => _fleet.addVehicle(vehicle.id,
          plate: details.plate, color: details.color, notes: details.notes),
      success: s.vehicleAdded,
    );
  }

  Future<void> _edit(FleetVehicle vehicle, FleetStrings s) async {
    final result = await showModalBottomSheet<_VehicleFields>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (_) => _VehicleFieldsSheet(
          title: vehicle.vehicle.vehicleName, vehicle: vehicle),
    );
    if (result == null || !mounted) return;
    if (result.remove) {
      final ok = await confirmAction(
        context,
        title: s.removeVehicle,
        message: s.removeVehicleNote,
        confirmLabel: s.removeVehicle,
        cancelLabel: s.cancel,
        destructive: true,
      );
      if (!ok || !mounted) return;
      await runFleetAction(context, () => _fleet.removeVehicle(vehicle.id),
          success: s.saved);
      return;
    }
    await runFleetAction(
      context,
      () => _fleet.updateVehicle(vehicle,
          plate: result.plate,
          color: result.color,
          notes: result.notes,
          operational: result.operational),
      success: s.saved,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final manages = _fleet.can(FleetPermission.manageVehicles);
    final filters = [null, ...FleetVehicleState.values];
    return Scaffold(
      appBar: AppBar(title: Text(s.vehicles)),
      floatingActionButton: manages
          ? FloatingActionButton.extended(
              key: const ValueKey('fleet-add-vehicle'),
              onPressed: () => unawaited(_add(s)),
              icon: const Icon(Icons.add_rounded),
              label: Text(s.addVehicle),
            )
          : null,
      body: ListenableBuilder(
        listenable: Listenable.merge([_fleet, widget.app]),
        builder: (context, _) {
          final searching = _fleet.search.isNotEmpty || _fleet.filter != null;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.sm),
                child: FleetSearchField(
                  hint: s.searchVehicles,
                  initial: _fleet.search,
                  onSearch: (text) => _fleet.setQuery(search: text),
                ),
              ),
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
                  itemCount: filters.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(width: AppSpace.sm),
                  itemBuilder: (context, i) {
                    final state = filters[i];
                    return ChoiceChip(
                      key: ValueKey('fleet-filter-${state?.name ?? 'all'}'),
                      label: Text(state == null ? s.all : s.state(state)),
                      avatar: state == null
                          ? null
                          : Icon(fleetStateIcon(state), size: 16),
                      showCheckmark: false,
                      selected: _fleet.filter == state,
                      onSelected: (_) =>
                          _fleet.setQuery(filter: state, all: state == null),
                    );
                  },
                ),
              ),
              Expanded(
                child: FleetLoadView<FleetList<FleetVehicle>>(
                  value: _fleet.vehicles,
                  now: _fleet.now,
                  onRetry: () => unawaited(_fleet.loadVehicles()),
                  isEmpty: (list) => list.items.isEmpty,
                  empty: EmptyState.kind(
                    StateKind.empty,
                    title: searching ? s.noMatch : s.noVehicles,
                    message: searching
                        ? s.noMatchNote
                        : manages
                            ? s.noVehiclesNote
                            : s.noAssigned,
                  ),
                  builder: (context, list) => RefreshIndicator(
                    onRefresh: _fleet.loadVehicles,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                          AppSpace.lg, AppSpace.sm, AppSpace.lg, 96),
                      itemCount: list.items.length + (list.more ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (i == list.items.length) {
                          return TextButton(
                            key: const ValueKey('fleet-vehicles-more'),
                            onPressed: _fleet.vehicles.loading
                                ? null
                                : () =>
                                    unawaited(_fleet.loadVehicles(more: true)),
                            child: Text(s.more),
                          );
                        }
                        final vehicle = list.items[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.md),
                          child: FleetVehicleCard(
                            vehicle: vehicle,
                            now: _fleet.now(),
                            showFuel: _fleet.can(FleetPermission.viewFuel),
                            selected:
                                widget.app.vehicleDetails?.id == vehicle.id,
                            onOpen: () =>
                                openFleetVehicle(context, widget.app, vehicle),
                            onMore: manages
                                ? () => unawaited(_edit(vehicle, s))
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VehicleFields {
  const _VehicleFields(this.plate, this.color, this.notes,
      {this.operational = true, this.remove = false});

  final String? plate;
  final String? color;
  final String? notes;
  final bool operational;
  final bool remove;
}

/// بيانات السيارة الخاصة بالأسطول. الشركة والموديل والمواصفات في مكانها
/// الموجود، ولا تُكرَّر هنا.
class _VehicleFieldsSheet extends StatefulWidget {
  const _VehicleFieldsSheet({required this.title, this.vehicle});

  final String title;
  final FleetVehicle? vehicle;

  @override
  State<_VehicleFieldsSheet> createState() => _VehicleFieldsSheetState();
}

class _VehicleFieldsSheetState extends State<_VehicleFieldsSheet> {
  late final _plate = TextEditingController(text: widget.vehicle?.plate);
  late final _color = TextEditingController(text: widget.vehicle?.color);
  late final _notes = TextEditingController(text: widget.vehicle?.notes);
  late bool _operational = widget.vehicle?.operational ?? true;

  @override
  void dispose() {
    _plate.dispose();
    _color.dispose();
    _notes.dispose();
    super.dispose();
  }

  static String? _text(TextEditingController c) {
    final text = c.text.trim();
    return text.isEmpty ? null : text;
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final editing = widget.vehicle != null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg,
            AppSpace.lg + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
                title: widget.title, icon: Icons.directions_car_rounded),
            const SizedBox(height: AppSpace.lg),
            CredentialField(
                key: const ValueKey('vehicle-plate'),
                controller: _plate,
                label: s.plate),
            CredentialField(controller: _color, label: s.color, latin: false),
            CredentialField(
                controller: _notes, label: s.notes, latin: false, maxLines: 3),
            if (editing)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_operational ? s.inService : s.outOfService),
                value: _operational,
                onChanged: (v) => setState(() => _operational = v),
              ),
            const SizedBox(height: AppSpace.sm),
            FilledButton(
              key: const ValueKey('vehicle-fields-save'),
              onPressed: () => Navigator.pop(
                  context,
                  _VehicleFields(_text(_plate), _text(_color), _text(_notes),
                      operational: _operational)),
              child: Text(editing ? s.save : s.addVehicle),
            ),
            if (editing)
              TextButton(
                onPressed: () => Navigator.pop(context,
                    const _VehicleFields(null, null, null, remove: true)),
                child: Text(s.removeVehicle,
                    style: TextStyle(color: Palette.of(context).error)),
              ),
          ],
        ),
      ),
    );
  }
}

/// اختيار سيارة أو أكثر من الأسطول (للإسناد والصلاحيات).
Future<Set<String>?> pickFleetVehicles(
  BuildContext context,
  FleetController fleet, {
  Set<String> selected = const {},
  bool single = false,
}) =>
    showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (_) =>
          _VehicleMultiPicker(fleet: fleet, selected: selected, single: single),
    );

class _VehicleMultiPicker extends StatefulWidget {
  const _VehicleMultiPicker(
      {required this.fleet, required this.selected, required this.single});

  final FleetController fleet;
  final Set<String> selected;
  final bool single;

  @override
  State<_VehicleMultiPicker> createState() => _VehicleMultiPickerState();
}

class _VehicleMultiPickerState extends State<_VehicleMultiPicker> {
  late final Set<String> _selected = {...widget.selected};

  @override
  void initState() {
    super.initState();
    unawaited(widget.fleet.loadVehicles());
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
            child: FleetSearchField(
                hint: s.searchVehicles,
                onSearch: (text) => widget.fleet.setQuery(search: text)),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.fleet,
              builder: (context, _) => FleetLoadView<FleetList<FleetVehicle>>(
                value: widget.fleet.vehicles,
                onRetry: () => unawaited(widget.fleet.loadVehicles()),
                isEmpty: (list) => list.items.isEmpty,
                empty: EmptyState.kind(StateKind.empty,
                    title: s.noMatch, message: s.noMatchNote),
                builder: (context, list) => ListView(
                  children: [
                    for (final vehicle in list.items)
                      widget.single
                          ? ListTile(
                              key: ValueKey('pick-${vehicle.id}'),
                              leading: const Icon(Icons.directions_car_rounded),
                              title: Text(vehicle.vehicle.vehicleName),
                              subtitle: Text(
                                  _subtitle(vehicle.vehicle, vehicle.plate)),
                              onTap: () => Navigator.pop(context, {vehicle.id}),
                            )
                          : CheckboxListTile(
                              key: ValueKey('pick-${vehicle.id}'),
                              value: _selected.contains(vehicle.id),
                              title: Text(vehicle.vehicle.vehicleName),
                              subtitle: Text(
                                  _subtitle(vehicle.vehicle, vehicle.plate)),
                              onChanged: (on) => setState(() => on!
                                  ? _selected.add(vehicle.id)
                                  : _selected.remove(vehicle.id)),
                            ),
                    if (list.more)
                      TextButton(
                        onPressed: () =>
                            unawaited(widget.fleet.loadVehicles(more: true)),
                        child: Text(s.more),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (!widget.single)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: SubmitButton(
                  key: const ValueKey('pick-vehicles-done'),
                  label: '${s.done} (${_selected.length})',
                  onPressed: () => Navigator.pop(context, _selected),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _subtitle(Vehicle v, String? plate) => [
        plate,
        v.make,
        v.model,
        v.year?.toString(),
      ].nonNulls.join(' • ');
}
