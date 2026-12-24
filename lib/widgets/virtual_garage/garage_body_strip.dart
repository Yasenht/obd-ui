import 'package:flutter/material.dart';

import '../../models/body_signals.dart';
import '../../theme/app_colors.dart';
import '../app_motion.dart';
import 'garage_strings.dart';

IconData bodySignalIcon(BodySignal signal) => switch (signal) {
      BodySignal.trunk => Icons.luggage_rounded,
      BodySignal.hood => Icons.settings_suggest_rounded,
      BodySignal.headlights => Icons.highlight_rounded,
      BodySignal.highBeam => Icons.wb_twilight_rounded,
      // الأسهم هنا يسار ويمين حقيقيان، لا ينعكسان مع اللغة.
      BodySignal.leftIndicator => Icons.arrow_circle_left_rounded,
      BodySignal.rightIndicator => Icons.arrow_circle_right_rounded,
      BodySignal.brakeLight => Icons.fiber_manual_record_rounded,
      BodySignal.parkingBrake => Icons.local_parking_rounded,
      BodySignal.driverBelt => Icons.airline_seat_recline_normal_rounded,
      _ => Icons.sensor_door_rounded,
    };

/// ما هو مفتوح أو مضاء في السيارة الآن، فوق مشهد القيادة.
///
/// يظهر الفعّال فقط. غياب الشارة لا يعني «مغلق»: قد تكون الإشارة غير معرّفة.
class GarageBodyStrip extends StatelessWidget {
  const GarageBodyStrip({super.key, required this.states});

  final Map<BodySignal, bool> states;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final active = [
      for (final signal in BodySignal.values)
        if (states[signal] == true) signal,
    ];
    return AnimatedSize(
      duration: AppMotion.sizeDuration(context, AppMotion.short),
      curve: AppMotion.standard,
      alignment: AlignmentDirectional.topStart,
      child: active.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg, AppSpace.xs, AppSpace.lg, 0),
              child: Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  for (final signal in active)
                    _Pill(
                      key: ValueKey('body-${signal.name}'),
                      icon: bodySignalIcon(signal),
                      text: s.bodyActive(signal),
                      warning: signal.group != BodySignalGroup.lights,
                    ),
                ],
              ),
            ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.icon,
    required this.text,
    required this.warning,
  });

  final IconData icon;
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final color = warning ? AppColors.warningOnDark : Colors.white;
    return Semantics(
      // الباب المفتوح يُقرأ فور ظهوره؛ الإشارة الوامضة لا تقاطع القارئ.
      liveRegion: warning,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: AppSpace.xs + 2),
        decoration: BoxDecoration(
          color: const Color(0xFF0F1216).withValues(alpha: .82),
          borderRadius: AppRadius.pillAll,
          border:
              warning ? Border.all(color: color.withValues(alpha: .7)) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: AppSpace.xs + 2),
            Flexible(
              child: Text(
                text,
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
    );
  }
}
