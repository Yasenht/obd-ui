import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/fleet_controller.dart';
import '../../models/fleet.dart';
import '../../models/trip_location.dart';
import '../../services/street_tile_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';
import '../../widgets/fleet/fleet_strings.dart';
import '../../widgets/fleet/fleet_widgets.dart';
import '../trip_route_screen.dart';
import '../trip_street_layer.dart';
import 'fleet_vehicles_screen.dart' show openFleetVehicle;

/// خريطة الأسطول فوق خريطة الرحلات الموجودة: الإسقاط والشوارع والموافقة نفسها.
///
/// الموقع من هواتف السائقين عبر الخادم. البلوتوث وحده لا يتيح تتبعاً عن بعد.
class FleetMapScreen extends StatefulWidget {
  const FleetMapScreen({super.key, required this.app, required this.fleet});

  final AppController app;
  final FleetController fleet;

  @override
  State<FleetMapScreen> createState() => _FleetMapScreenState();
}

class _FleetMapScreenState extends State<FleetMapScreen> {
  final TransformationController _view = TransformationController();
  bool _visible = false;
  String? _selected;

  /// الإسقاط يثبت على أول مجموعة مواقع: سيارة تتحرك لا تهز الخريطة كلها.
  TripRoute? _frame;

  @override
  void initState() {
    super.initState();
    unawaited(widget.fleet.loadVehicles());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    visible ? widget.fleet.watch() : widget.fleet.unwatch();
  }

  @override
  void dispose() {
    if (_visible) widget.fleet.unwatch();
    _view.dispose();
    super.dispose();
  }

  static TripLocationPoint _point(FleetLocation l) =>
      TripLocationPoint(at: l.at, latitude: l.latitude, longitude: l.longitude);

  Future<void> _toggleStreets(FleetStrings s) async {
    final tiles = widget.app.streetTiles;
    if (tiles.enabled) return tiles.setEnabled(false);
    if (tiles.consent != true) {
      final ok = await confirmAction(context,
          title: s.streetsAsk,
          message: s.streetsNote,
          confirmLabel: s.show,
          cancelLabel: s.cancel,
          icon: Icons.map_rounded);
      if (!ok) return;
    }
    await tiles.setEnabled(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.map)),
      body: ListenableBuilder(
        listenable: Listenable.merge([widget.fleet, widget.app.streetTiles]),
        builder: (context, _) => FleetLoadView<FleetList<FleetVehicle>>(
          value: widget.fleet.vehicles,
          now: widget.fleet.now,
          onRetry: () => unawaited(widget.fleet.loadVehicles()),
          isEmpty: (list) => list.items.every((v) => v.location == null),
          empty: EmptyState.kind(StateKind.empty,
              title: s.noLocations, message: s.noLocationsNote),
          builder: (context, list) => _map(context, s, list.items),
        ),
      ),
    );
  }

  Widget _map(
      BuildContext context, FleetStrings s, List<FleetVehicle> vehicles) {
    final palette = Palette.of(context);
    final tiles = widget.app.streetTiles;
    final now = widget.fleet.now();
    final located = [
      for (final v in vehicles)
        if (v.location != null) v,
    ];
    final frame =
        _frame ??= TripRoute([for (final v in located) _point(v.location!)]);
    final selected = located.where((v) => v.id == _selected).firstOrNull;
    return Column(
      children: [
        Expanded(
          // الشرق يميناً في اللغتين.
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: LayoutBuilder(builder: (context, constraints) {
              final size = constraints.biggest;
              final projection = TripRouteProjection(frame, size);
              return ClipRect(
                child: ColoredBox(
                  color: palette.surface,
                  child: Stack(
                    children: [
                      if (tiles.enabled)
                        Positioned.fill(
                          child: TripStreetLayer(
                              tiles: tiles,
                              projection: projection,
                              view: _view),
                        ),
                      Positioned.fill(
                        child: InteractiveViewer(
                          transformationController: _view,
                          minScale: .2,
                          maxScale: 60,
                          boundaryMargin: const EdgeInsets.all(double.infinity),
                          child: SizedBox.fromSize(size: size),
                        ),
                      ),
                      Positioned.fill(
                        child: ListenableBuilder(
                          listenable: _view,
                          builder: (context, _) => Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (final v in located)
                                _marker(v, projection, now, s),
                            ],
                          ),
                        ),
                      ),
                      if (tiles.enabled)
                        Positioned(
                          left: AppSpace.sm,
                          bottom: AppSpace.xs,
                          child: ColoredBox(
                            color: palette.card.withValues(alpha: .85),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpace.xs),
                              child: Text(StreetMapConfig.attribution,
                                  style: TextStyle(
                                      fontSize: AppFontSize.tick,
                                      color: palette.text)),
                            ),
                          ),
                        ),
                      Positioned(
                        right: AppSpace.lg,
                        bottom: AppSpace.xxxl,
                        child: Row(
                          children: [
                            TripStreetToggle(
                              label: s.streets,
                              selected: tiles.enabled,
                              onPressed: () => unawaited(_toggleStreets(s)),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            FitTripRouteButton(
                              label: s.fitAll,
                              onPressed: () {
                                _view.value = Matrix4.identity();
                                setState(() => _frame = null);
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
        SafeArea(
          top: false,
          child: selected == null
              ? Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Text(
                    '${s.vehicles}: ${located.length}'
                    '${vehicles.length == located.length ? '' : ' • ${s.withoutLocation(vehicles.length - located.length)}'}',
                    style: TextStyle(color: palette.textMuted),
                  ),
                )
              : _details(context, s, selected, now),
        ),
      ],
    );
  }

  Widget _marker(FleetVehicle v, TripRouteProjection projection, DateTime now,
      FleetStrings s) {
    final palette = Palette.of(context);
    final location = v.location!;
    final at = MatrixUtils.transformPoint(
        _view.value, projection.project(_point(location)));
    final fresh = DataFreshness.of(location.at, now);
    final live = fresh == DataFreshness.live;
    final color = live ? palette.success : palette.textMuted;
    final moving = live && (location.speedKmh ?? 0) >= 3;
    return Positioned(
      left: at.dx - 24,
      top: at.dy - 24,
      width: 48,
      height: 48,
      child: Semantics(
        button: true,
        label: '${v.vehicle.vehicleName}، ${s.location(fresh)}',
        child: GestureDetector(
          key: ValueKey('map-${v.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _selected = v.id),
          child: Center(
            child: Container(
              width: _selected == v.id ? 40 : 32,
              height: _selected == v.id ? 40 : 32,
              decoration: BoxDecoration(
                color: palette.card,
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 3),
              ),
              // سهم للمتحركة باتجاهها، وأيقونة ثابتة لغيرها: ليس لوناً فقط.
              child: moving && location.heading != null
                  ? Transform.rotate(
                      angle: location.heading! * 3.1415926535 / 180,
                      child: Icon(Icons.navigation_rounded,
                          size: 18, color: color))
                  : Icon(
                      live
                          ? Icons.directions_car_rounded
                          : Icons.history_rounded,
                      size: 18,
                      color: color),
            ),
          ),
        ),
      ),
    );
  }

  Widget _details(
      BuildContext context, FleetStrings s, FleetVehicle v, DateTime now) {
    final location = v.location!;
    final fresh = DataFreshness.of(location.at, now);
    return ListTile(
      key: const ValueKey('map-details'),
      leading: Icon(fleetStateIcon(v.state(now)),
          color: fleetStateTone(v.state(now)).color(Palette.of(context))),
      title: Text(v.vehicle.vehicleName),
      subtitle: Text([
        '${s.location(fresh)} • ${s.ago(location.at, now)}',
        if (fresh == DataFreshness.live && location.speedKmh != null)
          '${location.speedKmh!.round()} ${s.en ? 'km/h' : 'كم/س'}',
        v.drivers.isEmpty ? s.noDriver : v.drivers.first.name,
      ].join('\n')),
      isThreeLine: true,
      trailing: TextButton(
        onPressed: () => openFleetVehicle(context, widget.app, v),
        child: Text(s.openVehicle),
      ),
    );
  }
}
