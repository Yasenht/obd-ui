import 'package:flutter/material.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/app_scope.dart';
import '../../models/maintenance_plan.dart' show formatMaintenanceKm;
import '../../models/odometer.dart';
import '../../services/user_last_active_tracker.dart';
import '../../services/welcome_back_message_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import 'vehicle_overview.dart' show openMaintenanceCenter;
import 'vehicle_specs_editor.dart';

// ============================================================
// SmartWelcomeBackCard — رسالة العودة بعد 48 ساعة من الغياب
// ============================================================
//
// تظهر مرة واحدة لكل غياب مؤهل (UserLastActiveTracker)، بنص من
// WelcomeBackMessageService. تتنحى للتحذيرات الحرجة وأثناء القيادة والفحص.

class _Strings {
  const _Strings._(this.en);
  final bool en;

  static _Strings of(BuildContext context) =>
      _Strings._(Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  String get updateOdometer => _t('تحديث العداد', 'Update odometer');
  String get updateVehicle => _t('بيانات السيارة', 'Vehicle details');
  String get later => _t('لاحقاً', 'Later');

  String odometerLine(OdometerReading reading, DateTime now) {
    final value = '${reading.isEstimated ? '≈ ' : ''}'
        '${formatMaintenanceKm(reading.km)} ${_t('كم', 'km')}';
    final days = now.difference(reading.recordedAt).inDays;
    final age = days <= 0
        ? _t('اليوم', 'today')
        : days == 1
            ? _t('أمس', 'yesterday')
            : days == 2
                ? _t('قبل يومين', '2 days ago')
                : _t(days <= 10 ? 'قبل $days أيام' : 'قبل $days يوماً',
                    '$days days ago');
    final estimated =
        reading.isEstimated ? ' • ${_t('تقديري', 'estimated')}' : '';
    return '${_t('آخر قراءة للعداد', 'Last odometer')}: $value • $age'
        '$estimated';
  }
}

/// SmartWelcomeBackCard — بطاقة العودة. لا تأخذ أي مساحة حين لا رسالة.
class SmartWelcomeBackCard extends StatefulWidget {
  const SmartWelcomeBackCard({super.key, this.gap = AppSpace.md});

  /// المسافة أسفل البطاقة (تُطوى معها).
  final double gap;

  @override
  State<SmartWelcomeBackCard> createState() => _SmartWelcomeBackCardState();
}

class _SmartWelcomeBackCardState extends State<SmartWelcomeBackCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _visible = AnimationController(
    vsync: this,
    duration: AppMotion.card,
    reverseDuration: AppMotion.short,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
      parent: _visible,
      curve: AppMotion.standard,
      reverseCurve: AppMotion.standard);

  UserLastActiveTracker? _tracker;
  Listenable? _sources;
  WelcomeBackReturn? _shownReturn;
  WelcomeBackMessage? _message;
  bool _english = false;
  bool _dismissing = false;
  bool _animatedIn = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // AppScope يعيد هذا الاستدعاء عند كل إشعار من المتحكم (تنبيه حرج،
    // قيادة، فحص)، فتتنحى البطاقة أو تعود دون مستمعات إضافية.
    final controller = context.controller;
    if (!identical(controller.userActivity, _tracker)) {
      _sources?.removeListener(_onTracker);
      _tracker = controller.userActivity;
      _sources = Listenable.merge([_tracker, controller.odometerSync])
        ..addListener(_onTracker);
    }
    _sync();
  }

  @override
  void dispose() {
    _sources?.removeListener(_onTracker);
    _curve.dispose();
    _visible.dispose();
    super.dispose();
  }

  void _sync() {
    if (!mounted || _dismissing) return;
    final controller = context.controller;
    final pending = _tracker?.pendingReturn;
    final show = pending != null && controller.canShowWelcomeBack;
    if (show) {
      final english =
          Localizations.maybeLocaleOf(context)?.languageCode == 'en';
      if (!identical(pending, _shownReturn) || english != _english) {
        // النص ثابت طوال ظهور البطاقة (لا يتبدل مع كل تحديث بيانات).
        _shownReturn = pending;
        _english = english;
        _message = const WelcomeBackMessageService()
            .compose(controller.welcomeBackContext(pending), english: english);
      }
      // بطاقة ظهرت سابقاً وأُعيد بناؤها (تمرير القائمة) لا تعيد حركتها.
      final rebuilt = _tracker!.presented && !_animatedIn;
      _animatedIn = true;
      _tracker!.presented = true;
      if (rebuilt || AppMotion.reduced(context)) {
        if (_visible.value < 1) _visible.value = 1;
      } else {
        _visible.forward();
      }
    } else if (_visible.value > 0) {
      AppMotion.reduced(context) ? _visible.value = 0 : _visible.reverse();
    }
  }

  void _onTracker() {
    if (!mounted) return;
    setState(_sync);
  }

  Future<void> _dismiss() async {
    if (_dismissing) return;
    _dismissing = true;
    if (AppMotion.reduced(context)) {
      _visible.value = 0;
    } else {
      await _visible.reverse().orCancel.catchError((Object _) {});
    }
    _dismissing = false;
    _tracker?.dismissReturn();
  }

  void _later() {
    AppHaptics.selection(context);
    _dismiss();
  }

  void _updateOdometer() {
    AppHaptics.selection(context);
    openMaintenanceCenter(context, updateOdometer: true);
    _dismiss();
  }

  void _updateVehicle() {
    AppHaptics.selection(context);
    showVehicleSpecsEditor(context);
    _dismiss();
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    return AnimatedBuilder(
      animation: _visible,
      builder: (context, _) {
        if (message == null || _visible.value == 0) {
          return const SizedBox.shrink();
        }
        return ClipRect(
          clipBehavior: _visible.isAnimating ? Clip.hardEdge : Clip.none,
          child: Align(
            alignment: AlignmentDirectional.topCenter,
            heightFactor: _curve.value.clamp(0.0, 1.0),
            child: Opacity(
              opacity: _curve.value.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: .98 + .02 * _curve.value,
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: EdgeInsets.only(bottom: widget.gap),
                  child: _card(context, message),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _card(BuildContext context, WelcomeBackMessage message) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final s = _Strings.of(context);
    final hasVehicle = controller.vehicleDetails != null;
    final reading = hasVehicle ? controller.activeOdometer : null;
    final odometerButton = UpdateOdometerButton(
      label: s.updateOdometer,
      prominent: message.asksForOdometer,
      onPressed: _updateOdometer,
    );
    final vehicleButton = UpdateVehicleDetailsButton(
      label: s.updateVehicle,
      onPressed: _updateVehicle,
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Container(
        key: const ValueKey('smart-welcome-back-card'),
        padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpace.lg, AppSpace.md, AppSpace.sm, AppSpace.md),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: AppRadius.lgAll,
          border: Border.all(color: palette.border),
          boxShadow: AppElevation.level1(palette.isDark),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: AppSizes.iconBadge,
                    height: AppSizes.iconBadge,
                    decoration: BoxDecoration(
                      color: accent.accentContainerColor,
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Icon(Icons.waving_hand_rounded,
                        size: AppSizes.iconMd,
                        color: accent.accentForegroundColor),
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      message.title,
                      style: TextStyle(
                        fontSize: AppFontSize.title,
                        fontWeight: FontWeight.w800,
                        height: 1.3,
                        color: palette.text,
                      ),
                    ),
                  ),
                ),
                DismissWelcomeBackButton(label: s.later, onPressed: _later),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(
                  end: AppSpace.sm, top: AppSpace.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    message.body,
                    style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      height: AppTypeScale.arabicHeight,
                      color: palette.text,
                    ),
                  ),
                  if (reading != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      s.odometerLine(reading, DateTime.now()),
                      style: TextStyle(
                        fontSize: AppFontSize.caption,
                        height: AppTypeScale.arabicHeight,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                  if (hasVehicle) ...[
                    const SizedBox(height: AppSpace.md),
                    LayoutBuilder(builder: (context, constraints) {
                      final scale =
                          MediaQuery.textScalerOf(context).scale(10) / 10;
                      if (constraints.maxWidth < 280 * scale) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            odometerButton,
                            const SizedBox(height: AppSpace.sm),
                            vehicleButton,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: odometerButton),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(child: vehicleButton),
                        ],
                      );
                    }),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// UpdateOdometerButton — يفتح حوار العداد الموجود في مركز الصيانة.
class UpdateOdometerButton extends StatelessWidget {
  const UpdateOdometerButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.prominent = true,
  });

  final String label;
  final VoidCallback onPressed;

  /// بارز حين تطلب الرسالة تحديث العداد؛ وإلا إجراء ثانوي.
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final icon = const Icon(Icons.speed_rounded, size: AppSizes.iconMd);
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    final style = ButtonStyle(
        padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: AppSpace.sm)));
    return MotionPress(
      child: prominent
          ? FilledButton.icon(
              key: const ValueKey('welcome-back-odometer'),
              style: style,
              onPressed: onPressed,
              icon: icon,
              label: text)
          : OutlinedButton.icon(
              key: const ValueKey('welcome-back-odometer'),
              style: style,
              onPressed: onPressed,
              icon: icon,
              label: text),
    );
  }
}

/// UpdateVehicleDetailsButton — يفتح محرر مواصفات المركبة الموجود.
class UpdateVehicleDetailsButton extends StatelessWidget {
  const UpdateVehicleDetailsButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => MotionPress(
        child: OutlinedButton.icon(
          key: const ValueKey('welcome-back-vehicle'),
          style: ButtonStyle(
              padding: WidgetStateProperty.all(
                  const EdgeInsets.symmetric(horizontal: AppSpace.sm))),
          onPressed: onPressed,
          icon: const Icon(Icons.edit_note_rounded, size: AppSizes.iconMd),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
}

/// DismissWelcomeBackButton — «لاحقاً».
class DismissWelcomeBackButton extends StatelessWidget {
  const DismissWelcomeBackButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => MotionPress(
        child: TextButton(
          key: const ValueKey('welcome-back-later'),
          onPressed: onPressed,
          child: Text(label),
        ),
      );
}
