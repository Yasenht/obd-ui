import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/garage_controller.dart';
import '../../data/garage_store.dart';
import '../../models/garage_model.dart';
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

/// لوحة القيادة: السرعة والدوران كما وصلا من السيارة، وكاميرات للراكب.
///
/// المؤشران يعرضان القراءة نفسها لا سرعة المجسّم المستوفاة.
class GarageDriveCluster extends StatelessWidget {
  const GarageDriveCluster({super.key, required this.garage});

  final GarageController garage;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final sample = garage.sample;
    final settings = garage.motionSettings;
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
              stale: !sample.connected ||
                  at == null ||
                  DateTime.now().difference(at) >
                      VehicleMotionTracker.staleAfter(sample.refresh),
              height: 92,
              semanticsLabel: label,
            ),
            ExcludeSemantics(
              child: Text(label,
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted)),
            ),
          ],
        ),
      );
    }

    return GarageGlass(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              gauge(sample.speedKmh, sample.speedAt, s.speed, 220, s.kmh),
              const SizedBox(width: AppSpace.lg),
              gauge(sample.rpm, sample.rpmAt, s.engineSpeed, 8000, 'rpm'),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          if (garage.animated && garage.cameraLocked)
            OutlinedButton.icon(
              key: const ValueKey('garage-passenger'),
              onPressed: () => garage.setPassenger(true),
              icon: const Icon(Icons.airline_seat_recline_normal_rounded,
                  size: 18),
              label: Text(s.passenger),
            )
          else if (garage.animated)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final camera in GarageDriveCamera.values)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.only(end: AppSpace.sm),
                      child: GarageChoice(
                        key: ValueKey('drive-${camera.name}'),
                        label: s.driveCamera(camera),
                        selected:
                            !settings.cinematic && settings.camera == camera,
                        onTap: () => unawaited(garage.setMotionSettings(settings
                            .copyWith(camera: camera, cinematic: false))),
                      ),
                    ),
                  GarageChoice(
                    key: const ValueKey('drive-cinematic'),
                    label: s.cinematic,
                    icon: Icons.movie_rounded,
                    toggle: true,
                    selected: settings.cinematic,
                    onTap: () => unawaited(garage.setMotionSettings(
                        settings.copyWith(cinematic: !settings.cinematic))),
                  ),
                ],
              ),
            ),
          if (garage.animated) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              garage.demo ? s.demoNote : s.simulationNote,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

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
