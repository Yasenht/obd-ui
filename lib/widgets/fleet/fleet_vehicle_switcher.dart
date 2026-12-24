import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/fleet_controller.dart';
import '../../models/account.dart';
import '../../models/fleet.dart';
import '../../screens/fleet/fleet_vehicles_screen.dart' show openFleetVehicle;
import '../../theme/app_colors.dart';
import '../app_motion.dart';
import '../common.dart';
import 'fleet_strings.dart';
import 'fleet_widgets.dart';

/// تبديل سريع بين سيارات الأسطول المسموحة، من أي مكان تُختار فيه المركبة.
///
/// يعيد true إن طلب المستخدم الاختيار من المركبات الأخرى (حساب شخصي فقط).
Future<bool> showFleetVehicleSwitcher(
    BuildContext context, AppController app, FleetController fleet) async {
  final other = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    builder: (_) => FleetVehicleSwitcher(app: app, fleet: fleet),
  );
  return other ?? false;
}

class FleetVehicleSwitcher extends StatefulWidget {
  const FleetVehicleSwitcher(
      {super.key, required this.app, required this.fleet});

  final AppController app;
  final FleetController fleet;

  @override
  State<FleetVehicleSwitcher> createState() => _FleetVehicleSwitcherState();
}

class _FleetVehicleSwitcherState extends State<FleetVehicleSwitcher> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.fleet.loadVehicles());
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final fleet = widget.fleet;
    final personal = widget.app.auth?.account?.type == AccountType.personal;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .72,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
            child: SectionHeader(
                title: fleet.membership?.fleetName ?? s.vehicles,
                icon: Icons.garage_rounded),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: FleetSearchField(
                hint: s.searchVehicles,
                onSearch: (text) => fleet.setQuery(search: text)),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: fleet,
              builder: (context, _) => FleetLoadView<FleetList<FleetVehicle>>(
                value: fleet.vehicles,
                now: fleet.now,
                onRetry: () => unawaited(fleet.loadVehicles()),
                isEmpty: (list) => list.items.isEmpty,
                empty: EmptyState.kind(StateKind.empty,
                    title: s.noVehicles, message: s.noAssigned),
                builder: (context, list) {
                  final now = fleet.now();
                  return ListView(
                    children: [
                      for (final vehicle in list.items)
                        ListTile(
                          key: ValueKey('switch-${vehicle.id}'),
                          selected:
                              widget.app.vehicleDetails?.id == vehicle.id,
                          leading: Icon(fleetStateIcon(vehicle.state(now)),
                              color: fleetStateTone(vehicle.state(now))
                                  .color(Palette.of(context))),
                          title: Text(vehicle.vehicle.vehicleName),
                          subtitle: Text([
                            vehicle.plate,
                            s.state(vehicle.state(now)),
                            s.freshness(vehicle.freshness(now)),
                          ].nonNulls.join(' • ')),
                          trailing: widget.app.vehicleDetails?.id == vehicle.id
                              ? const Icon(Icons.check_rounded)
                              : null,
                          onTap: () =>
                              openFleetVehicle(context, widget.app, vehicle),
                        ),
                      if (list.more)
                        TextButton(
                          onPressed: () =>
                              unawaited(fleet.loadVehicles(more: true)),
                          child: Text(s.more),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (personal)
            SafeArea(
              top: false,
              child: TextButton.icon(
                key: const ValueKey('switch-other-vehicle'),
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.search_rounded, size: 18),
                label: Text(s.otherVehicle),
              ),
            ),
        ],
      ),
    );
  }
}
