import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/app_scope.dart';
import '../../controllers/fleet_controller.dart';
import '../../models/fleet.dart';
import '../../services/health_backend_api.dart';
import '../../theme/app_colors.dart';
import '../app_motion.dart';
import '../common.dart';
import '../vehicle_image_card.dart';
import 'fleet_strings.dart';

StatusTone fleetStateTone(FleetVehicleState state) => switch (state) {
      FleetVehicleState.critical => StatusTone.critical,
      FleetVehicleState.warning => StatusTone.warning,
      FleetVehicleState.maintenance => StatusTone.maintenance,
      FleetVehicleState.healthy => StatusTone.healthy,
      _ => StatusTone.neutral,
    };

/// أيقونة مختلفة لكل حالة: المعنى لا يعتمد على اللون.
IconData fleetStateIcon(FleetVehicleState state) => switch (state) {
      FleetVehicleState.critical => Icons.error_rounded,
      FleetVehicleState.warning => Icons.warning_amber_rounded,
      FleetVehicleState.maintenance => Icons.build_rounded,
      FleetVehicleState.healthy => Icons.check_circle_rounded,
      FleetVehicleState.disconnected => Icons.link_off_rounded,
      FleetVehicleState.unavailable => Icons.help_outline_rounded,
    };

/// يعرض بيانات محمّلة من الخادم بكل حالاتها.
///
/// البيانات السابقة تبقى ظاهرة أثناء التحديث وبعد فشله، مع شريط يذكر السبب
/// ووقت النسخة. خدمة غير منشورة على الخادم تُقال كما هي.
class FleetLoadView<T> extends StatelessWidget {
  const FleetLoadView({
    super.key,
    required this.value,
    required this.onRetry,
    required this.builder,
    this.isEmpty,
    this.empty,
    this.now,
  });

  final Loadable<T> value;
  final VoidCallback onRetry;
  final Widget Function(BuildContext context, T data) builder;
  final bool Function(T data)? isEmpty;
  final Widget? empty;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final data = value.data, error = value.error;
    if (data == null) {
      if (error == null) return const SkeletonList();
      return Center(
        child: SingleChildScrollView(
          child: EmptyState.kind(
            value.unavailable && !error.isResourceNotFound
                ? StateKind.backendUnavailable
                : StateKind.error,
            key: const ValueKey('fleet-load-error'),
            title: value.unavailable && !error.isResourceNotFound
                ? s.unavailableTitle
                : s.title,
            message: s.error(error),
            onRetry: onRetry,
            retryLabel: s.retry,
          ),
        ),
      );
    }
    final body = isEmpty != null && empty != null && isEmpty!(data)
        ? Center(child: SingleChildScrollView(child: empty))
        : builder(context, data);
    if (error == null) return body;
    return Column(
      children: [
        FleetNotice(
          icon: Icons.cloud_off_rounded,
          text:
              '${s.offlineCopy} • ${s.ago(value.at, (now ?? DateTime.now)())}\n${s.error(error)}',
          action: TextButton(onPressed: onRetry, child: Text(s.retry)),
        ),
        Expanded(child: body),
      ],
    );
  }
}

class FleetNotice extends StatelessWidget {
  const FleetNotice({
    super.key,
    required this.icon,
    required this.text,
    this.title,
    this.action,
    this.tone = StatusTone.warning,
  });

  final IconData icon;
  final String? title;
  final String text;
  final Widget? action;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = tone.color(palette);
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        color: palette.tint(color, .10),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg, vertical: AppSpace.sm),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(title!,
                        style: TextStyle(
                            fontSize: AppFontSize.bodySmall,
                            fontWeight: FontWeight.w800,
                            color: palette.text)),
                  Text(text,
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          height: 1.5,
                          color: palette.text)),
                  if (action != null) action!,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// المركبة معروضة من الأسطول والجهاز غير مؤكد فيها.
class ViewOnlyNotice extends StatelessWidget {
  const ViewOnlyNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    if (!controller.viewOnly) return const SizedBox.shrink();
    final s = FleetStrings.of(context);
    return FleetNotice(
      key: const ValueKey('view-only-notice'),
      icon: Icons.visibility_rounded,
      tone: StatusTone.info,
      title: controller.deviceMayHaveMoved ? s.whichCarTitle : s.viewOnlyTitle,
      text: controller.deviceMayHaveMoved ? s.whichCar : s.viewOnly,
      action: TextButton(
        key: const ValueKey('confirm-device-here'),
        onPressed: () => unawaited(controller.confirmDeviceInVehicle()),
        child: Text(s.deviceIsHere),
      ),
    );
  }
}

/// يعرض [child] لمن يملك [permission] على المركبة الحالية، أو سبب المنع.
///
/// للعرض فقط: المتحكم والخادم يرفضان العملية نفسها أيضاً.
class PermissionGate extends StatelessWidget {
  const PermissionGate(
      {super.key, required this.permission, required this.child});

  final FleetPermission permission;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AppController controller = context.controller;
    if (controller.can(permission)) return child;
    final s = FleetStrings.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: SingleChildScrollView(
          child: EmptyState.kind(
            StateKind.permissionRequired,
            key: const ValueKey('permission-locked'),
            title: s.lockedTitle,
            message: s.locked(permission),
          ),
        ),
      ),
    );
  }
}

class FleetStateBadge extends StatelessWidget {
  const FleetStateBadge(this.state, {super.key});

  final FleetVehicleState state;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = fleetStateTone(state).color(palette);
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm + 2, vertical: AppSpace.xs),
      decoration: BoxDecoration(
        color: palette.tint(color, .12),
        borderRadius: AppRadius.pillAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(fleetStateIcon(state), size: 14, color: color),
          const SizedBox(width: AppSpace.xs + 2),
          Flexible(
            child: Text(
              FleetStrings.of(context).state(state),
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة سيارة في الأسطول. صورة ثابتة لا محرّك ثلاثي الأبعاد: قائمة من عشرات
/// البطاقات لا تحتمل محرّكاً لكل واحدة.
class FleetVehicleCard extends StatelessWidget {
  const FleetVehicleCard({
    super.key,
    required this.vehicle,
    required this.now,
    required this.onOpen,
    this.selected = false,
    this.onMore,
    this.showFuel = true,
  });

  final FleetVehicle vehicle;
  final DateTime now;
  final VoidCallback onOpen;
  final bool selected;
  final VoidCallback? onMore;
  final bool showFuel;

  static String number(num value, {int digits = 0}) {
    final text = value.toStringAsFixed(digits);
    final parts = text.split('.');
    final whole = parts.first
        .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
    return parts.length == 1 ? whole : '$whole.${parts[1]}';
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final v = vehicle.vehicle;
    final state = vehicle.state(now);
    final fresh = vehicle.freshness(now);
    final next = [
      vehicle.nextMaintenanceTitle,
      if (vehicle.nextMaintenanceKm != null)
        '${number(vehicle.nextMaintenanceKm!)} ${s.km}',
    ].nonNulls.join(' • ');
    final facts = <(IconData, String, String)>[
      (
        Icons.speed_rounded,
        s.odometer,
        vehicle.odometerKm == null
            ? s.noData
            : '${number(vehicle.odometerKm!)} ${s.km}'
      ),
      (
        Icons.monitor_heart_outlined,
        s.health,
        vehicle.healthScore == null ? s.noData : '${vehicle.healthScore}'
      ),
      (
        Icons.report_gmailerrorred_rounded,
        s.faults,
        vehicle.activeFaults == null ? s.noData : '${vehicle.activeFaults}'
      ),
      if (showFuel && vehicle.fuelPercent != null)
        (
          Icons.local_gas_station_rounded,
          s.fuel,
          '${vehicle.fuelPercent!.round()}%'
        ),
      if (next.isNotEmpty) (Icons.event_rounded, s.nextService, next),
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: selected
          ? RoundedRectangleBorder(
              borderRadius: AppRadius.lgAll,
              side: BorderSide(color: accent.accentForegroundColor, width: 1.6))
          : null,
      child: InkWell(
        key: ValueKey('fleet-vehicle-${vehicle.id}'),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: AppRadius.mdAll,
                    child: SizedBox(
                      width: 92,
                      height: 66,
                      child: VehicleImageCard(
                        vehicleId: v.id,
                        make: v.make,
                        model: v.model,
                        year: v.year,
                        height: 66,
                        compact: true,
                        borderRadius: AppRadius.mdAll,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(v.vehicleName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: AppFontSize.title,
                                fontWeight: FontWeight.w800,
                                color: palette.text)),
                        if (vehicle.description.isNotEmpty)
                          Text(vehicle.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: AppFontSize.caption,
                                  color: palette.textMuted)),
                        const SizedBox(height: AppSpace.xs + 2),
                        Wrap(
                          spacing: AppSpace.sm,
                          runSpacing: AppSpace.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FleetStateBadge(state),
                            if (vehicle.plate != null) _Plate(vehicle.plate!),
                            if (!vehicle.operational)
                              Text(s.outOfService,
                                  style: TextStyle(
                                      fontSize: AppFontSize.caption,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textMuted)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (onMore != null)
                    IconButton(
                      key: ValueKey('fleet-vehicle-more-${vehicle.id}'),
                      tooltip: s.editVehicle,
                      onPressed: onMore,
                      icon: const Icon(Icons.more_vert_rounded),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.lg,
                runSpacing: AppSpace.sm,
                children: [
                  for (final (icon, label, value) in facts)
                    _Fact(icon: icon, label: label, value: value),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Divider(height: 1, color: palette.border),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Icon(Icons.person_outline_rounded,
                      size: 16, color: palette.textMuted),
                  const SizedBox(width: AppSpace.xs + 2),
                  Expanded(
                    child: Text(
                      vehicle.drivers.isEmpty
                          ? s.noDriver
                          : vehicle.drivers.map((d) => d.name).join('، '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppFontSize.caption, color: palette.text),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Flexible(
                    child: Text(
                      selected
                          ? s.current
                          : [
                              if (vehicle.motionNow(now) != FleetMotion.unknown)
                                s.motion(vehicle.motionNow(now)),
                              s.freshness(fresh),
                              if (fresh != DataFreshness.unavailable &&
                                  fresh != DataFreshness.live)
                                s.ago(vehicle.lastDataAt, now),
                            ].join(' • '),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? accent.accentForegroundColor
                              : fresh == DataFreshness.live
                                  ? palette.success
                                  : palette.textMuted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// رقم اللوحة كما يُكتب عليها: إطار، ومن اليسار في اللغتين.
class _Plate extends StatelessWidget {
  const _Plate(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: palette.textMuted),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(text,
          textDirection: TextDirection.ltr,
          style: TextStyle(
              fontSize: AppFontSize.caption,
              fontWeight: FontWeight.w700,
              color: palette.text)),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: palette.textMuted),
          const SizedBox(width: AppSpace.xs + 2),
          Flexible(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: '$label  ',
                    style: TextStyle(color: palette.textMuted)),
                TextSpan(
                    text: value,
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: palette.text)),
              ]),
              style: const TextStyle(fontSize: AppFontSize.caption),
            ),
          ),
        ],
      ),
    );
  }
}

/// حقل بحث بتأخير قصير: لا طلب لكل حرف.
class FleetSearchField extends StatefulWidget {
  const FleetSearchField(
      {super.key, required this.hint, required this.onSearch, this.initial});

  final String hint;
  final String? initial;
  final ValueChanged<String> onSearch;

  @override
  State<FleetSearchField> createState() => _FleetSearchFieldState();
}

class _FleetSearchFieldState extends State<FleetSearchField> {
  late final _controller = TextEditingController(text: widget.initial);
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        key: const ValueKey('fleet-search'),
        controller: _controller,
        textInputAction: TextInputAction.search,
        onChanged: (value) {
          _debounce?.cancel();
          _debounce = Timer(
              const Duration(milliseconds: 400), () => widget.onSearch(value));
        },
        decoration: InputDecoration(
          hintText: widget.hint,
          isDense: true,
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
        ),
      );
}

/// تنفيذ عملية على الخادم: مؤشر أثناءها، ورسالة نجاح بعد تأكيد الخادم فقط.
Future<bool> runFleetAction(
  BuildContext context,
  Future<void> Function() action, {
  required String success,
}) async {
  final s = FleetStrings.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
        canPop: false, child: Center(child: CircularProgressIndicator())),
  ));
  HealthApiException? failure;
  try {
    await action();
  } on HealthApiException catch (error) {
    failure = error;
  }
  if (!navigator.mounted) return failure == null;
  navigator.pop();
  if (context.mounted) {
    failure == null
        ? showFeedback(context, success)
        : showFeedback(context, s.error(failure), tone: StatusTone.critical);
  }
  return failure == null;
}
