import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/fleet_controller.dart';
import '../../models/vehicle_notification.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';
import '../../widgets/fleet/fleet_strings.dart';
import '../../widgets/fleet/fleet_widgets.dart';
import '../notifications_screen.dart' show buildNotificationCard;
import 'fleet_vehicles_screen.dart' show openFleetVehicle;

/// تنبيهات كل سيارات الأسطول، ببطاقة التنبيه ونموذجه الموجودين.
class FleetAlertsScreen extends StatefulWidget {
  const FleetAlertsScreen({super.key, required this.app, required this.fleet});

  final AppController app;
  final FleetController fleet;

  @override
  State<FleetAlertsScreen> createState() => _FleetAlertsScreenState();
}

class _FleetAlertsScreenState extends State<FleetAlertsScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.fleet.loadAlerts());
    if (widget.fleet.vehicles.data == null) {
      unawaited(widget.fleet.loadVehicles());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final fleet = widget.fleet;
    return Scaffold(
      appBar: AppBar(title: Text(s.alerts)),
      body: ListenableBuilder(
        listenable: fleet,
        builder: (context, _) => FleetLoadView<List<VehicleNotification>>(
          value: fleet.alerts,
          now: fleet.now,
          onRetry: () => unawaited(fleet.loadAlerts()),
          isEmpty: (list) => list.isEmpty,
          empty: EmptyState.kind(StateKind.empty,
              title: s.noAlerts, message: s.noAlertsNote),
          builder: (context, list) => RefreshIndicator(
            onRefresh: fleet.loadAlerts,
            child: ListView.builder(
              padding: kScreenPadding,
              itemCount: list.length,
              itemBuilder: (context, i) {
                final alert = list[i];
                final vehicle = fleet.vehicleById(alert.vehicleId);
                final driver = vehicle?.drivers.firstOrNull?.name;
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.sm),
                  child: buildNotificationCard(
                    notification: alert,
                    vehicleName: [
                      vehicle?.vehicle.vehicleName ?? s.unknownVehicle,
                      if (driver != null) driver,
                    ].join(' • '),
                    onTap: () {
                      if (vehicle != null) {
                        openFleetVehicle(context, widget.app, vehicle);
                      }
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
