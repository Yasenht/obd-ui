import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/app_scope.dart';
import '../../screens/auth/auth_flow_screen.dart';
import '../../services/vehicle_claim_service.dart';
import '../../theme/app_colors.dart';
import '../fleet/fleet_widgets.dart' show FleetNotice;
import 'auth_strings.dart';

/// حالة ربط السيارة المعروضة بالحساب: تنتظر، أو رُبطت وسجلاتها الأقدم على
/// الخادم قيد المراجعة، أو سُجّلت سيارة جديدة. تختفي حين يغلقها المستخدم.
class VehicleClaimNotice extends StatelessWidget {
  const VehicleClaimNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final claims = controller.vehicleClaims;
    return ListenableBuilder(
      listenable: claims,
      builder: (context, _) {
        final claim = claims.of(controller.vehicleDetails?.id);
        if (claim == null || claim.dismissed) return const SizedBox.shrink();
        final s = AuthStrings.of(context);
        final waiting = claim.state == VehicleClaimState.pending;
        return FleetNotice(
          key: const ValueKey('vehicle-claim-notice'),
          icon: waiting ? Icons.sync_rounded : Icons.directions_car_rounded,
          tone: switch (claim.state) {
            VehicleClaimState.pending ||
            VehicleClaimState.linked =>
              StatusTone.info,
            _ => StatusTone.warning,
          },
          text: s.claim(claim.state),
          action: waiting
              ? null
              : TextButton(
                  key: const ValueKey('vehicle-claim-dismiss'),
                  onPressed: () => unawaited(claims.dismiss(claim.id)),
                  child: Text(s.understood),
                ),
        );
      },
    );
  }
}

/// بلا حساب والخادم يتطلبه: لماذا توقفت المزامنة، وزر الدخول.
class SignInNotice extends StatelessWidget {
  const SignInNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.controller.auth;
    if (auth == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        if (!auth.signInRequired) return const SizedBox.shrink();
        final s = AuthStrings.of(context);
        return FleetNotice(
          key: const ValueKey('sign-in-notice'),
          icon: Icons.cloud_off_rounded,
          tone: StatusTone.info,
          text: s.signInToSync,
          action: TextButton(
            key: const ValueKey('sign-in-notice-open'),
            onPressed: () => unawaited(AuthFlowScreen.open(context, auth)),
            child: Text(s.login),
          ),
        );
      },
    );
  }
}
