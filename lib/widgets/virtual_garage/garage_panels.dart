import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/garage_controller.dart';
import '../../models/garage_model.dart';
import '../../screens/body_signals_screen.dart';
import '../../theme/app_colors.dart';
import '../app_motion.dart';
import '../common.dart';
import 'garage_controls.dart';
import 'garage_strings.dart';

/// الزوايا والكاميرا.
class GarageViewsPanel extends StatelessWidget {
  const GarageViewsPanel({
    super.key,
    required this.controller,
    required this.onView,
  });

  final GarageController controller;
  final ValueChanged<GarageView> onView;

  static IconData icon(GarageView view) => switch (view) {
        GarageView.frontThreeQuarter => Icons.view_in_ar_rounded,
        GarageView.front => Icons.directions_car_rounded,
        GarageView.right => Icons.arrow_forward_rounded,
        GarageView.left => Icons.arrow_back_rounded,
        GarageView.rear => Icons.directions_car_filled_outlined,
        GarageView.rearThreeQuarter => Icons.threed_rotation_rounded,
        GarageView.top => Icons.vertical_align_top_rounded,
        GarageView.interior => Icons.airline_seat_recline_normal_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final c = controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final view in GarageView.values)
              if (view != GarageView.interior ||
                  (!c.basic && c.capabilities.interiorView))
                GarageChoice(
                  key: ValueKey('view-${view.name}'),
                  label: s.view(view),
                  icon: icon(view),
                  selected: c.view == view,
                  onTap: () => onView(view),
                ),
          ],
        ),
        if (!c.basic) ...[
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              GarageChoice(
                label: s.autoRotate,
                icon: Icons.autorenew_rounded,
                toggle: true,
                selected: c.autoRotate,
                onTap: c.locked || AppMotion.reduced(context)
                    ? null
                    : c.toggleAutoRotate,
              ),
              GarageChoice(
                label: s.freeOrbit,
                icon: Icons.open_with_rounded,
                toggle: true,
                selected: c.freeOrbit,
                onTap: c.toggleFreeOrbit,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

enum _Studio { paint, wheels, glass, interior }

/// استوديو التخصيص. كل تبويب مشروط بما يدعمه النموذج.
class GarageCustomizePanel extends StatefulWidget {
  const GarageCustomizePanel({super.key, required this.controller});

  final GarageController controller;

  @override
  State<GarageCustomizePanel> createState() => _GarageCustomizePanelState();
}

class _GarageCustomizePanelState extends State<GarageCustomizePanel> {
  _Studio _tab = _Studio.paint;

  GarageController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final caps = c.capabilities;
    // العرض المبسّط يغيّر لون الطلاء فقط.
    final tabs = {
      if (c.basic || caps.paint) _Studio.paint: s.paint,
      if (!c.basic && (caps.rimColor || caps.rimDesigns > 1))
        _Studio.wheels: s.wheels,
      if (!c.basic && caps.glass) _Studio.glass: s.glass,
      if (!c.basic && (caps.interiorColor || caps.seat))
        _Studio.interior: s.interior,
    };
    if (tabs.isEmpty) return const SizedBox.shrink();
    final tab = tabs.containsKey(_tab) ? _tab : tabs.keys.first;
    final enabled = !c.locked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tabs.length > 1)
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final MapEntry(:key, :value) in tabs.entries)
                GarageChoice(
                  key: ValueKey('studio-${key.name}'),
                  label: value,
                  selected: key == tab,
                  onTap: () => setState(() => _tab = key),
                ),
            ],
          ),
        AbsorbPointer(
          absorbing: !enabled,
          child: Opacity(
            opacity: enabled ? 1 : .5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: switch (tab) {
                _Studio.paint => _paint(s),
                _Studio.wheels => _wheels(s),
                _Studio.glass => _glass(s),
                _Studio.interior => _interior(s),
              },
            ),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Text(
          s.visualOnly,
          style: TextStyle(
              fontSize: AppFontSize.caption,
              height: 1.5,
              color: palette.textMuted),
        ),
        const SizedBox(height: AppSpace.md),
        Row(
          children: [
            IconButton(
              key: const ValueKey('garage-undo'),
              tooltip: s.undo,
              onPressed: enabled && c.canUndo ? c.undo : null,
              icon: const Icon(Icons.undo_rounded),
            ),
            IconButton(
              key: const ValueKey('garage-compare'),
              tooltip: s.compare,
              isSelected: c.comparing,
              onPressed: c.look == GarageLook.original
                  ? null
                  : () => c.compare(!c.comparing),
              icon: const Icon(Icons.compare_rounded),
            ),
            IconButton(
              key: const ValueKey('garage-restore'),
              tooltip: s.restore,
              onPressed: enabled && c.look != GarageLook.original
                  ? c.restoreOriginal
                  : null,
              icon: const Icon(Icons.restart_alt_rounded),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: FilledButton(
                key: const ValueKey('garage-save'),
                onPressed: c.dirty
                    ? () {
                        unawaited(c.save());
                        showFeedback(context, s.saved);
                      }
                    : null,
                child: Text(s.save, textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _options<T>(List<T> values, T selected, String Function(T) label,
          ValueChanged<T> onPick) =>
      Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          for (final value in values)
            GarageChoice(
              key: ValueKey('option-$value'),
              label: label(value),
              selected: value == selected,
              onTap: () => onPick(value),
            ),
        ],
      );

  /// إعادة لون واحد إلى الأصلي دون بقية المظهر.
  GarageLook _without(
      {bool paint = false,
      bool rim = false,
      bool interior = false,
      bool seat = false}) {
    final l = c.look;
    return GarageLook(
      paint: paint ? null : l.paint,
      paintFinish: l.paintFinish,
      rim: rim ? null : l.rim,
      rimFinish: l.rimFinish,
      rimDesign: l.rimDesign,
      wheelInches: l.wheelInches,
      glassOpacity: l.glassOpacity,
      interior: interior ? null : l.interior,
      seat: seat ? null : l.seat,
      seatMaterial: l.seatMaterial,
    );
  }

  List<Widget> _paint(GarageStrings s) => [
        GarageLabel(
          s.paint,
          trailing: TextButton(
            key: const ValueKey('garage-actual'),
            onPressed: () => unawaited(showActualAppearance(context, c)),
            child: Text(s.actual),
          ),
        ),
        GarageColorRow(
          value: c.look.paint,
          colors: GarageColorRow.paints(s.en),
          original: c.actualPaint,
          originalLabel: s.original,
          onOriginal: () => c.change(_without(paint: true)),
          otherLabel: s.otherColor,
          doneLabel: s.done,
          onPick: (color, {dragging = false}) =>
              c.change(c.look.copyWith(paint: color), coalesce: dragging),
        ),
        if (!c.basic) ...[
          GarageLabel(s.finish),
          _options(GaragePaintFinish.values, c.look.paintFinish, s.paintFinish,
              (value) => c.change(c.look.copyWith(paintFinish: value))),
        ],
      ];

  static const List<(Color, String, String)> _rimColors = [
    (Color(0xFF15171A), 'أسود', 'Black'),
    (Color(0xFF4A4E54), 'رمادي داكن', 'Dark gray'),
    (Color(0xFFF0F0EE), 'أبيض', 'White'),
    (Color(0xFFB58A3C), 'ذهبي', 'Gold'),
    (Color(0xFF7A4A2B), 'برونزي', 'Bronze'),
    (Color(0xFFA8232C), 'أحمر', 'Red'),
  ];

  List<Widget> _wheels(GarageStrings s) {
    final caps = c.capabilities;
    return [
      if (caps.rimDesigns > 1) ...[
        GarageLabel(s.design),
        _options(
            [for (var i = 1; i <= caps.rimDesigns; i++) i],
            c.look.rimDesign,
            s.designName,
            (value) => c.change(c.look.copyWith(rimDesign: value))),
      ],
      if (caps.rimColor) ...[
        GarageLabel(s.wheels),
        GarageColorRow(
          value: c.look.rim,
          colors: [
            for (final (color, ar, en) in _rimColors) (color, s.en ? en : ar),
          ],
          original: GarageLook.defaultRim,
          originalLabel: s.original,
          onOriginal: () => c.change(_without(rim: true)),
          otherLabel: s.otherColor,
          doneLabel: s.done,
          onPick: (color, {dragging = false}) =>
              c.change(c.look.copyWith(rim: color), coalesce: dragging),
        ),
        GarageLabel(s.finish),
        _options(GarageRimFinish.values, c.look.rimFinish, s.rimFinish,
            (value) => c.change(c.look.copyWith(rimFinish: value))),
      ],
      if (caps.wheelSize) ...[
        GarageLabel(s.wheelSize),
        _options(
          [
            for (var i = GarageLook.minWheelInches;
                i <= GarageLook.maxWheelInches;
                i++)
              i,
          ],
          c.look.wheelInches ?? c.actualWheelInches,
          s.inches,
          (value) => c.change(c.look.copyWith(wheelInches: value)),
        ),
      ],
    ];
  }

  List<Widget> _glass(GarageStrings s) => [
        GarageLabel(s.tint),
        Slider(
          key: const ValueKey('garage-tint'),
          value: c.look.glassOpacity,
          min: GarageLook.minGlassOpacity,
          max: GarageLook.maxGlassOpacity,
          label: '${(c.look.glassOpacity * 100).round()}%',
          semanticFormatterCallback: (value) =>
              '${s.tint} ${(value * 100).round()}%',
          onChangeStart: (_) => c.beginChange(),
          onChanged: (value) =>
              c.change(c.look.copyWith(glassOpacity: value), coalesce: true),
        ),
      ];

  static const List<(Color, String, String)> _cabinColors = [
    (Color(0xFF101113), 'أسود', 'Black'),
    (Color(0xFF6F665A), 'رمادي دافئ', 'Warm gray'),
    (Color(0xFFC9B79C), 'بيج', 'Beige'),
    (Color(0xFF6B3F25), 'بني', 'Brown'),
    (Color(0xFF6E1A20), 'أحمر', 'Red'),
    (Color(0xFFE7E3DC), 'كريمي', 'Cream'),
  ];

  List<Widget> _interior(GarageStrings s) {
    final colors = [
      for (final (color, ar, en) in _cabinColors) (color, s.en ? en : ar),
    ];
    return [
      if (c.capabilities.seat) ...[
        GarageLabel(s.seats),
        GarageColorRow(
          value: c.look.seat,
          colors: colors,
          original: GarageLook.defaultSeat,
          originalLabel: s.original,
          onOriginal: () => c.change(_without(seat: true)),
          otherLabel: s.otherColor,
          doneLabel: s.done,
          onPick: (color, {dragging = false}) =>
              c.change(c.look.copyWith(seat: color), coalesce: dragging),
        ),
        const SizedBox(height: AppSpace.sm),
        _options(GarageSeatMaterial.values, c.look.seatMaterial, s.seatMaterial,
            (value) => c.change(c.look.copyWith(seatMaterial: value))),
      ],
      if (c.capabilities.interiorColor) ...[
        GarageLabel(s.cabinColor),
        GarageColorRow(
          value: c.look.interior,
          colors: colors,
          original: c.actualInterior,
          originalLabel: s.original,
          onOriginal: () => c.change(_without(interior: true)),
          otherLabel: s.otherColor,
          doneLabel: s.done,
          onPick: (color, {dragging = false}) =>
              c.change(c.look.copyWith(interior: color), coalesce: dragging),
        ),
      ],
    ];
  }
}

/// بيئات العرض: كل بطاقة مرسومة بألوان البيئة نفسها.
class GarageEnvironmentPanel extends StatelessWidget {
  const GarageEnvironmentPanel({super.key, required this.controller});

  final GarageController controller;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final current = controller.environment?.id;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpace.sm;
        final columns =
            (constraints.maxWidth / 112).floor().clamp(2, 6).toInt();
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final scene in controller.environments)
              SizedBox(
                width: width,
                child: Semantics(
                  button: true,
                  selected: scene.id == current,
                  inMutuallyExclusiveGroup: true,
                  label: s.scene(scene.id),
                  excludeSemantics: true,
                  child: MotionPress(
                    child: InkWell(
                      key: ValueKey('scene-${scene.id}'),
                      borderRadius: AppRadius.mdAll,
                      onTap: controller.locked
                          ? null
                          : () {
                              AppHaptics.selection(context);
                              unawaited(controller.setEnvironment(scene.id));
                            },
                      child: AnimatedContainer(
                        duration: AppMotion.duration(context, AppMotion.short),
                        curve: AppMotion.standard,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: AppRadius.mdAll,
                          border: Border.all(
                            color: scene.id == current
                                ? palette.onPrimary
                                : palette.border,
                            width: scene.id == current ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          children: [
                            SizedBox(
                              height: 62,
                              width: double.infinity,
                              child: switch (scene.thumbnail) {
                                final image? =>
                                  Image.asset(image, fit: BoxFit.cover),
                                null => Column(
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [
                                                scene.sky,
                                                scene.horizon
                                              ],
                                            ),
                                          ),
                                          child: const SizedBox.expand(),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 2,
                                        child: ColoredBox(
                                            color: scene.floor,
                                            child: const SizedBox.expand()),
                                      ),
                                    ],
                                  ),
                              },
                            ),
                            Padding(
                              padding: const EdgeInsets.all(AppSpace.sm),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      s.scene(scene.id),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: AppFontSize.caption,
                                        fontWeight: scene.id == current
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: palette.text,
                                      ),
                                    ),
                                  ),
                                  if (scene.id == current)
                                    Icon(Icons.check_circle_rounded,
                                        size: 16, color: palette.onPrimary),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// الأبواب والأضواء والعجلات: داخل المجسّم فقط.
class GarageInteractPanel extends StatelessWidget {
  const GarageInteractPanel({super.key, required this.controller});

  final GarageController controller;

  static IconData _partIcon(GaragePart part) => switch (part) {
        GaragePart.hood => Icons.settings_suggest_rounded,
        GaragePart.trunk || GaragePart.tailgate => Icons.luggage_rounded,
        GaragePart.sunroof => Icons.wb_sunny_rounded,
        _ => Icons.sensor_door_rounded,
      };

  static IconData _lampIcon(String name) => switch (name) {
        'head' => Icons.highlight_rounded,
        'tail' => Icons.fiber_manual_record_rounded,
        'left' => Icons.arrow_back_rounded,
        'right' => Icons.arrow_forward_rounded,
        _ => Icons.warning_amber_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final c = controller;
    final caps = c.capabilities;
    final enabled = !c.locked;
    final lamps = [
      if (caps.headlights) 'head',
      if (caps.taillights) 'tail',
      if (caps.turnSignals) ...['left', 'right', 'hazard'],
    ];
    Widget group(List<Widget> children) =>
        Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: children);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (caps.parts.isNotEmpty) ...[
          GarageLabel(s.opening),
          group([
            for (final part in GaragePart.values)
              if (caps.parts.contains(part))
                GarageChoice(
                  key: ValueKey('part-${part.name}'),
                  label: s.part(part),
                  icon: _partIcon(part),
                  toggle: true,
                  selected: c.isOpen(part),
                  onTap: enabled ? () => c.togglePart(part) : null,
                ),
          ]),
        ],
        if (lamps.isNotEmpty) ...[
          GarageLabel(s.lights),
          group([
            for (final lamp in lamps)
              GarageChoice(
                key: ValueKey('lamp-$lamp'),
                label: s.lamp(lamp),
                icon: _lampIcon(lamp),
                toggle: true,
                selected: c.lamps[lamp] ?? false,
                onTap: enabled ? () => c.toggleLamp(lamp) : null,
              ),
          ]),
        ],
        if (caps.wheelSpin || caps.steering) ...[
          GarageLabel(s.motion),
          if (caps.wheelSpin)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: GarageChoice(
                key: const ValueKey('garage-spin'),
                label: s.spin,
                icon: Icons.motion_photos_on_rounded,
                toggle: true,
                selected: c.spinning,
                onTap: enabled && !AppMotion.reduced(context)
                    ? c.toggleSpin
                    : null,
              ),
            ),
          if (caps.steering)
            Row(
              children: [
                Text(s.steering,
                    style: TextStyle(
                        fontSize: AppFontSize.bodySmall, color: palette.text)),
                Expanded(
                  // يسار ويمين حقيقيان: لا ينعكسان مع اللغة.
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Slider(
                      key: const ValueKey('garage-steer'),
                      value: -c.steering,
                      min: -1,
                      semanticFormatterCallback: (value) =>
                          '${s.steering} ${(value * 100).round()}%',
                      onChanged: enabled ? (value) => c.steer(-value) : null,
                    ),
                  ),
                ),
              ],
            ),
        ],
        const SizedBox(height: AppSpace.sm),
        Text(
          s.virtualOnly,
          style: TextStyle(
              fontSize: AppFontSize.caption, color: palette.textMuted),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('garage-body-setup'),
            onPressed: () => unawaited(BodySignalsScreen.open(context, c.app)),
            icon: const Icon(Icons.sensors_rounded, size: 18),
            label: Text(s.bodySetup),
          ),
        ),
      ],
    );
  }
}

/// ألوان السيارة الحقيقية: يدخلها المستخدم بنفسه، منفصلة عن المظهر.
Future<void> showActualAppearance(
    BuildContext context, GarageController controller) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    builder: (context) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final s = GarageStrings.of(context);
        final palette = Palette.of(context);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: s.actual,
                  subtitle: s.actualNote,
                  icon: Icons.directions_car_rounded,
                ),
                GarageLabel(s.exterior),
                GarageColorRow(
                  value: controller.actualPaint,
                  colors: GarageColorRow.paints(s.en),
                  otherLabel: s.otherColor,
                  doneLabel: s.done,
                  onPick: (color, {dragging = false}) =>
                      unawaited(controller.setActual(paint: color)),
                ),
                GarageLabel(s.cabinColor),
                GarageColorRow(
                  value: controller.actualInterior,
                  colors: [
                    for (final (color, ar, en)
                        in _GarageCustomizePanelState._cabinColors)
                      (color, s.en ? en : ar),
                  ],
                  otherLabel: s.otherColor,
                  doneLabel: s.done,
                  onPick: (color, {dragging = false}) =>
                      unawaited(controller.setActual(interior: color)),
                ),
                GarageLabel(s.wheelSize),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    for (var i = GarageLook.minWheelInches;
                        i <= GarageLook.maxWheelInches;
                        i++)
                      GarageChoice(
                        label: s.inches(i),
                        selected: controller.actualWheelInches == i,
                        onTap: () => unawaited(controller.setActual(inches: i)),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpace.lg),
                Text(
                  s.visualOnly,
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted),
                ),
                const SizedBox(height: AppSpace.lg),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(s.done),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
