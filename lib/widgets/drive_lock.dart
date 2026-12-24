import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/live_value.dart';
import '../models/vehicle_health.dart' show HealthSensorKeys;
import '../theme/app_colors.dart';

String _t(BuildContext context, String ar, String en) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'en' ? en : ar;

/// زر الراكب: يعيد كل شيء حتى نهاية الرحلة.
class PassengerButton extends StatelessWidget {
  const PassengerButton({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        key: const ValueKey('drive-lock-passenger'),
        onPressed: () => controller.setPassengerMode(true),
        icon: const Icon(Icons.airline_seat_recline_normal_rounded, size: 20),
        label: Text(_t(context, 'أنا راكب', 'I’m a passenger')),
      );
}

/// بديل شاشة تحتاج كتابة أو قراءة طويلة ما دامت السيارة تتحرك.
class DriveLockPanel extends StatelessWidget {
  const DriveLockPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.directions_car_filled_rounded,
                size: 48, color: palette.textMuted),
            const SizedBox(height: AppSpace.lg),
            Semantics(
              liveRegion: true,
              child: Text(
                _t(context, 'السيارة تتحرك', 'The car is moving'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: AppFontSize.display,
                    fontWeight: FontWeight.w800,
                    color: palette.text),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              _t(context, 'الكتابة متاحة عند التوقف',
                  'Typing is available once you stop'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppFontSize.title, color: palette.textMuted),
            ),
            const SizedBox(height: AppSpace.xxl),
            PassengerButton(controller: context.controller),
          ],
        ),
      ),
    );
  }
}

/// أربع قراءات كبيرة بدل قائمة البيانات الحية الطويلة أثناء الحركة.
class DriveLiveView extends StatelessWidget {
  const DriveLiveView({super.key, required this.now});

  final DateTime now;

  static const _items = [
    (HealthSensorKeys.speed, 'السرعة', 'Speed', 'km/h'),
    (HealthSensorKeys.rpm, 'الدوران', 'RPM', 'RPM'),
    (HealthSensorKeys.coolant, 'الحرارة', 'Coolant', '°C'),
    (HealthSensorKeys.battery, 'البطارية', 'Battery', 'V'),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final controller = context.controller;
    final (limits, _) = controller.activeVehicleThresholds;

    Color level(String key, num v) => switch (key) {
          HealthSensorKeys.coolant when v >= limits.coolantCriticalC =>
            palette.error,
          HealthSensorKeys.coolant when v >= limits.coolantWarnC =>
            palette.warning,
          HealthSensorKeys.battery when v < limits.criticalBatteryRestingV =>
            palette.error,
          HealthSensorKeys.battery
              when v < limits.lowBatteryRestingV || v > limits.highVoltageV =>
            palette.warning,
          _ => palette.text,
        };

    Widget tile((String, String, String, String) item) {
      final (key, ar, en, unit) = item;
      final LiveValue? value = controller.liveValue(key);
      final stale =
          value == null || value.isStaleAt(now, AppController.liveStaleAfter);
      final text = value == null
          ? '—'
          : value.value
              .toStringAsFixed(key == HealthSensorKeys.battery ? 1 : 0);
      final label = _t(context, ar, en);
      final old = value != null && stale;
      return Semantics(
        label: value == null
            ? '$label: ${_t(context, 'لم تُقرأ بعد', 'not read yet')}'
            : '$label: $text $unit'
                '${old ? ' (${_t(context, 'قديمة', 'stale')})' : ''}',
        excludeSemantics: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 132),
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: AppRadius.lgAll,
            border: Border.all(color: palette.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: AppFontSize.driveValue,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: stale ? palette.textMuted : level(key, value.value),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Text(unit,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: AppFontSize.body, color: palette.textMuted)),
              const SizedBox(height: AppSpace.xs),
              Text(old ? '$label (${_t(context, 'قديمة', 'stale')})' : label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: AppFontSize.title,
                      fontWeight: FontWeight.w700,
                      color: palette.text)),
            ],
          ),
        ),
      );
    }

    Widget row(int start) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: tile(_items[start])),
              const SizedBox(width: AppSpace.md),
              Expanded(child: tile(_items[start + 1])),
            ],
          ),
        );

    return ListView(
      padding: const EdgeInsets.all(AppSpace.lg),
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            _t(context, 'عرض مبسّط أثناء الحركة', 'Simplified while moving'),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppFontSize.title,
                fontWeight: FontWeight.w700,
                color: palette.text),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        row(0),
        const SizedBox(height: AppSpace.md),
        row(2),
        const SizedBox(height: AppSpace.lg),
        PassengerButton(controller: controller),
      ],
    );
  }
}

/// يوقف الكتابة في أي حقل من التطبيق (شاشة أو نافذة) ما دامت السيارة تتحرك.
///
/// مكان واحد بدل تعديل كل حقل: أي حقل جديد مشمول تلقائياً. النص المكتوب لا
/// يُمس، والحقل يعود للعمل عند التوقف.
class DriveTypingGuard extends StatefulWidget {
  const DriveTypingGuard(
      {super.key, required this.controller, required this.child});

  final AppController controller;
  final Widget child;

  static const Duration noticeDuration = Duration(seconds: 6);

  @override
  State<DriveTypingGuard> createState() => _DriveTypingGuardState();
}

class _DriveTypingGuardState extends State<DriveTypingGuard> {
  Timer? _hide;
  bool _notice = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_check);
    widget.controller.addListener(_check);
  }

  @override
  void didUpdateWidget(DriveTypingGuard old) {
    super.didUpdateWidget(old);
    if (old.controller == widget.controller) return;
    old.controller.removeListener(_check);
    widget.controller.addListener(_check);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_check);
    widget.controller.removeListener(_check);
    _hide?.cancel();
    super.dispose();
  }

  void _check() {
    if (!mounted) return;
    if (!widget.controller.driveLocked) {
      if (_notice) _dismiss();
      return;
    }
    final focus = FocusManager.instance.primaryFocus;
    final field = focus?.context?.findAncestorWidgetOfExactType<EditableText>();
    if (focus == null || field == null || field.readOnly) return;
    focus.unfocus();
    _hide?.cancel();
    _hide = Timer(DriveTypingGuard.noticeDuration, _dismiss);
    if (!_notice) setState(() => _notice = true);
  }

  void _dismiss() {
    _hide?.cancel();
    if (mounted) setState(() => _notice = false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (_notice)
          PositionedDirectional(
            start: AppSpace.lg,
            end: AppSpace.lg,
            bottom: MediaQuery.paddingOf(context).bottom + 88,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Material(
                  key: const ValueKey('drive-typing-notice'),
                  color: palette.card,
                  elevation: 6,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.lgAll,
                    side: BorderSide(color: palette.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _t(
                                context,
                                'السيارة تتحرك. الكتابة متاحة عند التوقف.',
                                'The car is moving. Typing is available once '
                                    'you stop.'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: AppFontSize.title,
                                fontWeight: FontWeight.w700,
                                color: palette.text),
                          ),
                        ),
                        const SizedBox(height: AppSpace.md),
                        PassengerButton(controller: widget.controller),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
