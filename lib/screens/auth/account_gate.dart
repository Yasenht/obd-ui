import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/account_host.dart';
import '../../controllers/app_controller.dart';
import '../../controllers/app_scope.dart';
import '../../controllers/auth_controller.dart';
import '../../data/account_storage.dart';
import '../../models/account.dart';
import '../../services/vehicle_claim_service.dart';
import '../../widgets/auth/auth_strings.dart';
import '../../widgets/common.dart';
import '../../theme/app_colors.dart';
import 'auth_flow_screen.dart';
import 'welcome_screen.dart';

/// يقرر ما يُفتح: التطبيق، أو الدخول. قبلهما الترحيب ([WelcomeGate]).
///
/// - كلمة مرور مؤقتة: لا شيء قبل تغييرها.
/// - [required]: لا تطبيق بلا حساب ([kAuthRequired]).
class AccountGate extends StatelessWidget {
  const AccountGate(
      {super.key, required this.child, this.required = kAuthRequired});

  final Widget child;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final auth = context.controller.auth;
    if (auth == null) return child;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => auth.stage == AuthStage.changingPassword ||
              (required && !auth.signedIn)
          ? WelcomeGate(auth: auth, child: AuthFlowScreen(auth: auth))
          : child,
    );
  }

  /// بعد فتح التطبيق: سبب الخروج غير المقصود، ثم سؤال بيانات الهاتف مرة واحدة.
  static Future<void> afterOpen(
      BuildContext context, AppController controller) async {
    final auth = controller.auth;
    if (auth == null) return;
    final s = AuthStrings.of(context);
    if (auth.signOutReason case final reason?) {
      showFeedback(
        context,
        s.signedOut(reason),
        tone: StatusTone.warning,
        action: SnackBarAction(
          label: s.login,
          onPressed: () => unawaited(AuthFlowScreen.open(context, auth)),
        ),
      );
    }
    // حساب يديره أسطول: سيارة شخصية تُربط به تصير لمالك الأسطول. تبقى بيانات
    // الهاتف كما هي لصاحبها.
    if (auth.account?.type == AccountType.fleetManaged) return;
    if (!await controller.storage.shouldOfferDeviceData()) return;
    final cars = await VehicleClaimService.candidates(
        const AccountStorage.device().prefs);
    if (!context.mounted) return;
    final chosen = await showDialog<_DeviceDataChoice>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _DeviceDataDialog(cars: cars),
    );
    if (!context.mounted || chosen == null) return;
    if (!chosen.move) return controller.storage.declineDeviceData();
    final host = AccountHost.maybeOf(context);
    // الاختيار أولاً: إغلاق التطبيق بين الخطوتين لا يترك سيارة بلا ربط.
    await controller.vehicleClaims.add(chosen.cars);
    await controller.storage.claimDeviceData();
    await host?.reload();
  }
}

typedef _DeviceDataChoice = ({bool move, List<VehicleClaim> cars});

/// «هل بيانات هذا الهاتف لك؟» مع اختيار السيارات بالاسم.
class _DeviceDataDialog extends StatefulWidget {
  const _DeviceDataDialog({required this.cars});

  final List<VehicleClaim> cars;

  @override
  State<_DeviceDataDialog> createState() => _DeviceDataDialogState();
}

class _DeviceDataDialogState extends State<_DeviceDataDialog> {
  late final Set<String> _chosen = {
    for (final car in widget.cars)
      if (car.likelyMine) car.id,
  };

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    return AlertDialog(
      icon: const Icon(Icons.phone_iphone_rounded, size: 28),
      title: Text(s.deviceDataTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.deviceDataMessage),
          if (widget.cars.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            Text(s.deviceCars,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
          for (final car in widget.cars)
            CheckboxListTile(
              key: ValueKey('device-car-${car.id}'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _chosen.contains(car.id),
              onChanged: (on) => setState(
                  () => on! ? _chosen.add(car.id) : _chosen.remove(car.id)),
              title: Text(car.name),
              subtitle:
                  Text('\u2066…${car.vin.substring(car.vin.length - 6)}\u2069'),
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('device-data-keep'),
          onPressed: () => Navigator.pop<_DeviceDataChoice>(
              context, (move: false, cars: const [])),
          child: Text(s.deviceDataKeep),
        ),
        FilledButton(
          key: const ValueKey('device-data-move'),
          onPressed: widget.cars.isNotEmpty && _chosen.isEmpty
              ? null
              : () => Navigator.pop<_DeviceDataChoice>(context, (
                    move: true,
                    cars: [
                      for (final car in widget.cars)
                        if (_chosen.contains(car.id)) car
                    ]
                  )),
          child: Text(s.deviceDataMove),
        ),
      ],
    );
  }
}
