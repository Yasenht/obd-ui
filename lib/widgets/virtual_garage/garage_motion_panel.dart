import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/garage_controller.dart';
import '../../data/garage_store.dart';
import '../../models/garage_model.dart';
import '../../models/vehicle_health.dart' show HealthSensorKeys;
import '../../screens/body_signals_screen.dart';
import '../../services/vehicle_motion_tracker.dart';
import '../../theme/app_colors.dart';
import '../app_motion.dart';
import '../common.dart';
import '../live_gauge.dart';
import 'garage_controls.dart';
import 'garage_strings.dart';

IconData motionModeIcon(MotionMode mode) => switch (mode) {
      MotionMode.driving => Icons.speed_rounded,
      MotionMode.idle => Icons.local_fire_department_rounded,
      MotionMode.parked => Icons.local_parking_rounded,
      MotionMode.speedUnavailable => Icons.help_outline_rounded,
      MotionMode.disconnected => Icons.link_off_rounded,
    };

/// حالة الحركة الحية في رأس المرآب. الضغط يفتح الإعدادات وما يصل من السيارة.
class GarageMotionChip extends StatelessWidget {
  const GarageMotionChip(
      {super.key, required this.motion, required this.onTap});

  final VehicleMotion motion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final mode = motion.mode;
    final color = switch (mode) {
      MotionMode.driving || MotionMode.idle => AppColors.successOnDark,
      MotionMode.parked => Colors.white,
      MotionMode.speedUnavailable => AppColors.warningOnDark,
      MotionMode.disconnected => Colors.white70,
    };
    return Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('garage-motion'),
        onTap: onTap,
        borderRadius: AppRadius.pillAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md, vertical: AppSpace.xs + 2),
              decoration: BoxDecoration(
                color: const Color(0xFF0F1216).withValues(alpha: .72),
                borderRadius: AppRadius.pillAll,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(motionModeIcon(mode), size: 16, color: color),
                  const SizedBox(width: AppSpace.xs + 2),
                  Flexible(
                    child: Text(
                      s.motionMode(mode),
                      style: const TextStyle(
                        fontSize: AppFontSize.caption,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// لوحة القيادة («شريط العدادات»): السرعة والدوران كما وصلا من السيارة،
/// وقراءات مختصرة، وحالة الاتصال، وزر الكاميرات.
///
/// كل رقم هو القراءة نفسها لا سرعة المجسّم المستوفاة. لا يرسل أي طلب: يقرأ
/// ما جمعته خدمة البيانات الحية أصلاً.
class GarageDriveCluster extends StatelessWidget {
  const GarageDriveCluster(
      {super.key, required this.garage, this.onFullscreen});

  final GarageController garage;

  /// ملء الشاشة أثناء القيادة؛ null يخفي الزر.
  final VoidCallback? onFullscreen;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final sample = garage.sample;
    final now = DateTime.now();
    bool stale(DateTime? at) =>
        !sample.connected ||
        at == null ||
        now.difference(at) > VehicleMotionTracker.staleAfter(sample.refresh);
    Widget gauge(
        double? value, DateTime? at, String label, double max, String unit) {
      return Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LiveGauge(
              value: value,
              min: 0,
              max: max,
              valueText: value == null ? '—' : '${value.round()}',
              unit: unit,
              stale: stale(at),
              height: 84,
              semanticsLabel: label,
            ),
            ExcludeSemantics(
              child: Text(label,
                  style: TextStyle(
                      fontSize: AppFontSize.body, color: palette.textMuted)),
            ),
          ],
        ),
      );
    }

    final notes = [
      garage.demo ? s.demoNote : s.simulationNote,
      if (garage.substituting)
        s.substituteNote
      else if (garage.shownModel?.rigid ?? false)
        s.rigidNote,
    ];

    return GarageGlass(
      // شاشة قصيرة (أفقي، أو خط كبير): اللوح يُمرَّر ولا يتجاوز.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.md, AppSpace.md, AppSpace.md, AppSpace.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GarageSpeed(
                          speed: sample.speedKmh, stale: stale(sample.speedAt)),
                      ExcludeSemantics(
                        child: Text(s.speed,
                            style: TextStyle(
                                fontSize: AppFontSize.body,
                                color: palette.textMuted)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                gauge(sample.rpm, sample.rpmAt, s.engineSpeed, 8000, 'rpm'),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            GarageReadouts(garage: garage),
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                Expanded(child: GarageLinkState(sample: sample, now: now)),
                if (garage.animated && garage.cameraLocked)
                  Flexible(
                    child: TextButton.icon(
                      key: const ValueKey('garage-passenger'),
                      onPressed: () => garage.setPassenger(true),
                      icon: const Icon(
                          Icons.airline_seat_recline_normal_rounded,
                          size: 18),
                      label: Text(s.passengerShort,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  )
                else if (garage.animated)
                  Flexible(
                    child: TextButton.icon(
                      key: const ValueKey('drive-cameras'),
                      onPressed: () =>
                          unawaited(showGarageCameraSheet(context, garage)),
                      icon: const Icon(Icons.videocam_rounded, size: 18),
                      label: Text(
                          garage.motionSettings.cinematic
                              ? s.cinematic
                              : s.driveCamera(garage.motionSettings.camera),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ),
                  ),
                if (onFullscreen case final open?)
                  IconButton(
                    key: const ValueKey('drive-fullscreen'),
                    tooltip: s.fullscreen,
                    onPressed: open,
                    icon: const Icon(Icons.fullscreen_rounded, size: 20),
                  ),
              ],
            ),
            if (garage.animated)
              Text(
                notes.join(' '),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: AppFontSize.caption,
                    height: 1.35,
                    color: palette.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

/// قراءات شريط القيادة: الحرارة والبطارية والوقود، والمسافة والمدة من
/// الرحلة الجارية. القراءة الغائبة «—»، والقديمة باهتة بعلامة ساعة، والتي
/// بلغت حد التنبيه بلون التنبيه نفسه المستعمل في بقية التطبيق.
class GarageReadouts extends StatelessWidget {
  const GarageReadouts({super.key, required this.garage});

  final GarageController garage;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final app = garage.app;
    final now = DateTime.now();
    final (limits, _) = app.activeVehicleThresholds;
    final trip = app.tripLog.activeTrip;

    GarageReadout live(String key, IconData icon, String label,
        {String unit = '',
        int decimals = 0,
        bool Function(num)? warn,
        bool Function(num)? alarm}) {
      final value = app.liveValue(key);
      if (value == null || !app.connected) {
        return GarageReadout(icon: icon, label: label, value: null);
      }
      final v = value.value;
      return GarageReadout(
        icon: icon,
        label: label,
        value: v.toStringAsFixed(decimals),
        unit: unit.isEmpty ? value.unit : unit,
        stale: value.isStaleAt(now, AppController.liveStaleAfter),
        level: alarm?.call(v) ?? false
            ? GarageReadoutLevel.alarm
            : warn?.call(v) ?? false
                ? GarageReadoutLevel.warn
                : GarageReadoutLevel.normal,
      );
    }

    final minutes = trip == null ? null : trip.durationSeconds ~/ 60;
    final items = [
      live(HealthSensorKeys.coolant, Icons.thermostat_rounded, s.coolant,
          unit: '°C',
          warn: (v) => v >= limits.coolantWarnC,
          alarm: (v) => v >= limits.coolantCriticalC),
      live(HealthSensorKeys.battery, Icons.battery_charging_full_rounded,
          s.battery,
          unit: 'V',
          decimals: 1,
          warn: (v) => v < limits.lowBatteryRestingV || v > limits.highVoltageV,
          alarm: (v) => v < limits.criticalBatteryRestingV),
      live(HealthSensorKeys.fuelLevel, Icons.local_gas_station_rounded, s.fuel,
          unit: '%',
          warn: (v) => v <= limits.lowFuelPct,
          alarm: (v) => v <= limits.criticalFuelPct),
      GarageReadout(
        icon: Icons.route_rounded,
        label: s.tripDistance,
        value: trip?.distanceKm?.toStringAsFixed(1),
        unit: s.km,
      ),
      GarageReadout(
        icon: Icons.timer_outlined,
        label: s.tripTime,
        value: minutes == null
            ? null
            : minutes >= 60
                ? '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}'
                : '$minutes',
        unit: minutes != null && minutes >= 60 ? s.hours : s.minutes,
      ),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      // ثلاث في صف على الهاتف حتى تبقى الأرقام كبيرة، وخمس على العريضة.
      final columns = constraints.maxWidth >= 560 ? 5 : 3;
      final width =
          (constraints.maxWidth - AppSpace.xs * (columns - 1)) / columns;
      return Wrap(
        spacing: AppSpace.xs,
        runSpacing: AppSpace.xs,
        children: [
          for (final item in items) SizedBox(width: width, child: item),
        ],
      );
    });
  }
}

enum GarageReadoutLevel { normal, warn, alarm }

/// قراءة مختصرة: أيقونة ورقم ووحدة واسم.
class GarageReadout extends StatelessWidget {
  const GarageReadout({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.unit = '',
    this.stale = false,
    this.level = GarageReadoutLevel.normal,
  });

  final IconData icon;
  final String label;

  /// null = لا تصل هذه القراءة.
  final String? value;
  final String unit;
  final bool stale;
  final GarageReadoutLevel level;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = GarageStrings.of(context);
    final color = value == null || stale
        ? palette.textMuted
        : switch (level) {
            GarageReadoutLevel.alarm => palette.error,
            GarageReadoutLevel.warn => palette.warning,
            GarageReadoutLevel.normal => palette.text,
          };
    final state = value == null
        ? s.notReported
        : '$value $unit${stale ? ' (${s.stale})' : ''}'
            '${level == GarageReadoutLevel.normal ? '' : ' — ${s.attention}'}';
    return Semantics(
      label: '$label: $state',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.xs, vertical: AppSpace.xs + 1),
        decoration: BoxDecoration(
          color: level == GarageReadoutLevel.normal || value == null
              ? palette.border.withValues(alpha: .35)
              : color.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(stale ? Icons.history_rounded : icon, size: 18, color: color),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: value ?? '—',
                    style: const TextStyle(
                        fontSize: AppFontSize.display,
                        fontWeight: FontWeight.w800),
                  ),
                  if (value != null && unit.isNotEmpty)
                    TextSpan(
                        text: ' $unit',
                        style: const TextStyle(fontSize: AppFontSize.body)),
                ]),
                textDirection: TextDirection.ltr,
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: AppFontSize.bodySmall, color: palette.textMuted)),
          ],
        ),
      ),
    );
  }
}

/// نقطة حالة البيانات الحية: حية، أو قديمة، أو منقطعة.
class GarageLinkState extends StatelessWidget {
  const GarageLinkState({super.key, required this.sample, required this.now});

  final VehicleMotionSample sample;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final at = sample.speedAt ?? sample.rpmAt;
    final fresh = sample.connected &&
        at != null &&
        now.difference(at) <= VehicleMotionTracker.staleAfter(sample.refresh);
    final (color, text) = !sample.connected
        ? (palette.textMuted, s.linkLost)
        : fresh
            ? (palette.success, s.linkLive)
            : (palette.warning, s.linkStale);
    return Semantics(
      liveRegion: true,
      label: text,
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppSpace.xs + 2),
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.text)),
          ),
        ],
      ),
    );
  }
}

/// السرعة برقم يُقرأ بنظرة واحدة. القراءة القديمة باهتة بعلامة ساعة.
class GarageSpeed extends StatelessWidget {
  const GarageSpeed({super.key, required this.speed, required this.stale});

  final double? speed;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final value = speed;
    final old = value != null && stale;
    final color = value == null || old ? palette.textMuted : palette.text;
    return Semantics(
      label: value == null
          ? '${s.speed}: ${s.notReported}'
          : '${s.speed}: ${value.round()} ${s.kmh}${old ? ' (${s.stale})' : ''}',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            if (old) ...[
              Icon(Icons.history_rounded, size: 20, color: palette.textMuted),
              const SizedBox(width: AppSpace.xs),
            ],
            Text(
              value == null ? '—' : '${value.round()}',
              maxLines: 1,
              style: TextStyle(
                fontSize: AppFontSize.driveSpeed,
                height: 1.1,
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            Text(s.kmh,
                maxLines: 1,
                style: TextStyle(fontSize: AppFontSize.body, color: color)),
          ],
        ),
      ),
    );
  }
}

/// الأرقام الأساسية فوق المشهد في ملء الشاشة أثناء القيادة: السرعة، وحالة
/// البيانات. تبقى ظاهرة دائماً حتى لا يخفي ملء الشاشة تحذيراً.
class GarageDriveHud extends StatelessWidget {
  const GarageDriveHud({super.key, required this.garage});

  final GarageController garage;

  @override
  Widget build(BuildContext context) {
    final sample = garage.sample;
    final now = DateTime.now();
    final speed = sample.speedKmh;
    return GarageGlass(
      radius: AppRadius.xl,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.sm),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: GarageSpeed(
              speed: speed,
              stale: !sample.connected ||
                  sample.speedAt == null ||
                  now.difference(sample.speedAt!) >
                      VehicleMotionTracker.staleAfter(sample.refresh),
            ),
          ),
          const SizedBox(width: AppSpace.md),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: GarageLinkState(sample: sample, now: now),
          ),
        ],
      ),
    );
  }
}

/// اختيار كاميرا القيادة. ورقة بدل صف أزرار، فلا يغطي اللوح السيارة. تغيير
/// الكاميرا لا يعيد تحميل المجسّم.
Future<void> showGarageCameraSheet(
        BuildContext context, GarageController garage) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) => SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([garage, garage.store]),
          builder: (context, _) {
            final s = GarageStrings.of(context);
            final settings = garage.motionSettings;
            void choose(GarageMotionSettings next) {
              unawaited(garage.setMotionSettings(next));
              Navigator.pop(context);
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GarageLabel(s.cameras),
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: [
                      for (final camera in GarageDriveCamera.values)
                        GarageChoice(
                          key: ValueKey('drive-${camera.name}'),
                          label: s.driveCamera(camera),
                          selected:
                              !settings.cinematic && settings.camera == camera,
                          onTap: () => choose(settings.copyWith(
                              camera: camera, cinematic: false)),
                        ),
                      GarageChoice(
                        key: const ValueKey('drive-cinematic'),
                        label: s.cinematic,
                        icon: Icons.movie_rounded,
                        toggle: true,
                        selected: settings.cinematic,
                        onTap: () => choose(
                            settings.copyWith(cinematic: !settings.cinematic)),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(s.cameraNote,
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: Palette.of(context).textMuted)),
                ],
              ),
            );
          },
        ),
      ),
    );

/// إعدادات المرآب: الحركة الحية، وما يصل من السيارة، وجودة العرض.
Future<void> showGarageSettings(
        BuildContext context, GarageController garage) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .82),
          child: ListenableBuilder(
            listenable: Listenable.merge([garage, garage.store]),
            builder: (context, _) => SingleChildScrollView(
              child: _GarageSettings(garage: garage),
            ),
          ),
        ),
      ),
    );

class _GarageSettings extends StatelessWidget {
  const _GarageSettings({required this.garage});

  final GarageController garage;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final motion = garage.motionSettings;
    final on = motion.sync && motion.animated;
    void set(GarageMotionSettings value) =>
        unawaited(garage.setMotionSettings(value));
    Widget padded(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
        child: child);
    Widget wrap(List<Widget> children) => padded(Wrap(
        spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: children));
    final note =
        TextStyle(fontSize: AppFontSize.caption, color: palette.textMuted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        padded(SectionHeader(
            title: s.liveMotion,
            subtitle: s.liveMotionNote,
            icon: Icons.directions_car_filled_rounded)),
        SwitchListTile(
          key: const ValueKey('motion-sync'),
          title: Text(s.syncMotion),
          value: motion.sync,
          onChanged: (value) => set(motion.copyWith(sync: value)),
        ),
        if (motion.sync) ...[
          wrap([
            GarageChoice(
              key: const ValueKey('motion-animated'),
              label: s.animatedMode,
              icon: Icons.animation_rounded,
              selected: motion.animated,
              onTap: () => set(motion.copyWith(animated: true)),
            ),
            GarageChoice(
              key: const ValueKey('motion-still'),
              label: s.stillMode,
              icon: Icons.pause_circle_outline_rounded,
              selected: !motion.animated,
              onTap: () => set(motion.copyWith(animated: false)),
            ),
          ]),
          if (on && !garage.animated) ...[
            const SizedBox(height: AppSpace.sm),
            padded(Text(garage.basic ? s.motionNeedsQuality : s.motionReduced,
                style: note)),
          ],
          padded(GarageLabel(s.roadScene)),
          wrap([
            for (final road in garage.roads)
              GarageChoice(
                key: ValueKey('road-${road.id}'),
                label: s.scene(road.id),
                selected: garage.road?.id == road.id,
                onTap: on
                    ? () => set(motion.copyWith(environmentId: road.id))
                    : null,
              ),
          ]),
          const SizedBox(height: AppSpace.xs),
          padded(Text(s.roadSceneNote, style: note)),
          padded(GarageLabel(s.defaultCamera)),
          wrap([
            for (final camera in GarageDriveCamera.values)
              GarageChoice(
                key: ValueKey('camera-${camera.name}'),
                label: s.driveCamera(camera),
                selected: motion.camera == camera,
                onTap: on ? () => set(motion.copyWith(camera: camera)) : null,
              ),
          ]),
          SwitchListTile(
            key: const ValueKey('motion-cinematic'),
            title: Text(s.cinematic),
            subtitle: Text(s.cinematicNote),
            value: motion.cinematic,
            onChanged:
                on ? (value) => set(motion.copyWith(cinematic: value)) : null,
          ),
          SwitchListTile(
            key: const ValueKey('motion-effects'),
            title: Text(s.effects),
            subtitle: Text(s.effectsNote),
            value: motion.effects,
            onChanged:
                on ? (value) => set(motion.copyWith(effects: value)) : null,
          ),
          padded(GarageLabel(s.drivingModel)),
          wrap([
            for (final value in GarageDrivingModel.values)
              GarageChoice(
                key: ValueKey('driving-model-${value.name}'),
                label: s.drivingModelName(value),
                selected: motion.drivingModel == value,
                onTap:
                    on ? () => set(motion.copyWith(drivingModel: value)) : null,
              ),
          ]),
          const SizedBox(height: AppSpace.xs),
          padded(Text(s.drivingModelNote, style: note)),
          if (kDebugMode)
            SwitchListTile(
              key: const ValueKey('motion-demo'),
              title: Text(s.demo),
              subtitle: Text(s.demoNote),
              value: garage.demo,
              onChanged: on ? garage.setDemo : null,
            ),
          padded(GarageLabel(s.fromYourCar)),
          padded(Column(
            children: [
              for (final MapEntry(key: signal, value: state)
                  in garage.signals.entries)
                _SignalRow(signal: signal, state: state),
            ],
          )),
          ListTile(
            key: const ValueKey('settings-body-setup'),
            leading: const Icon(Icons.sensors_rounded),
            title: Text(s.bodyTitle),
            subtitle: Text(s.bodyNote),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => unawaited(BodySignalsScreen.open(context, garage.app)),
          ),
        ],
        const SizedBox(height: AppSpace.lg),
        padded(SectionHeader(title: s.quality, icon: Icons.tune_rounded)),
        RadioGroup<GarageQuality>(
          groupValue: garage.store.quality,
          onChanged: (value) {
            if (value == null) return;
            unawaited(garage.setQuality(value));
            Navigator.pop(context);
          },
          child: Column(
            children: [
              for (final value in GarageQuality.values)
                RadioListTile<GarageQuality>(
                  key: ValueKey('quality-${value.name}'),
                  value: value,
                  title: Text(s.qualityName(value)),
                  subtitle: Text(s.qualityNote(value)),
                ),
            ],
          ),
        ),
        padded(MotionExpandable(
          key: const ValueKey('garage-credits'),
          title: s.credits,
          icon: Icons.copyright_rounded,
          child: FutureBuilder<String>(
            future:
                rootBundle.loadString('assets/virtual_garage/ATTRIBUTION.md'),
            builder: (context, text) => SelectableText(
              (text.data ?? '').replaceAll(RegExp(r'[#*]+ ?'), '').trim(),
              textDirection: TextDirection.ltr,
              style: note.copyWith(height: 1.5),
            ),
          ),
        )),
      ],
    );
  }
}

class _SignalRow extends StatelessWidget {
  const _SignalRow({required this.signal, required this.state});

  final MotionSignal signal;
  final MotionSignalState state;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final (icon, color) = switch (state) {
      MotionSignalState.live => (Icons.check_circle_rounded, palette.success),
      MotionSignalState.calculated => (Icons.functions_rounded, palette.info),
      MotionSignalState.waiting => (
          Icons.hourglass_top_rounded,
          palette.textMuted
        ),
      MotionSignalState.unavailable => (
          Icons.remove_circle_outline_rounded,
          palette.textMuted
        ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs + 2),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(s.signal(signal),
                style: TextStyle(
                    fontSize: AppFontSize.bodySmall, color: palette.text)),
          ),
          const SizedBox(width: AppSpace.sm),
          Flexible(
            child: Text(s.signalState(state),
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
