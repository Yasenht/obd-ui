// صف مركبة في ورقة الاختيار، وتأكيد حذفها النهائي (TASK-009).
import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../models/vehicle_management.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';

/// صف مركبة: الضغط يختارها، وزر الخيارات (إن وُجد [onDelete]) يحذفها.
class VehicleRow extends StatelessWidget {
  const VehicleRow({
    super.key,
    required this.vehicle,
    required this.onTap,
    this.current = false,
    this.onDelete,
  });

  final Vehicle vehicle;
  final VoidCallback onTap;

  /// المركبة المفتوحة الآن.
  final bool current;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final onDelete = this.onDelete;
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: AppSpace.lg),
      title: Text(vehicle.vehicleName),
      subtitle: Text([
        if (current) 'المفتوحة الآن',
        vehicle.make,
        vehicle.model,
        vehicle.year?.toString(),
        vehicle.vin,
      ].whereType<String>().join(' • ')),
      onTap: onTap,
      trailing: onDelete == null
          ? null
          : PopupMenuButton<void>(
              key: ValueKey('vehicle-menu:${vehicle.id}'),
              tooltip: 'خيارات ${vehicle.vehicleName}',
              icon: const Icon(Icons.more_vert_rounded),
              itemBuilder: (_) => [
                PopupMenuItem<void>(
                  onTap: onDelete,
                  child: Row(children: [
                    Icon(Icons.delete_outline_rounded, color: palette.error),
                    const SizedBox(width: AppSpace.sm),
                    Flexible(
                      child: Text('حذف السيارة',
                          style: TextStyle(color: palette.error)),
                    ),
                  ]),
                ),
              ],
            ),
    );
  }
}

/// يسأل ثم يحذف. true = حُذفت المركبة فعلاً.
Future<bool> confirmVehicleDeletion(
        BuildContext context, AppController app, Vehicle vehicle) async =>
    await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.sheetStyle(context),
      builder: (_) => _DeleteVehicleDialog(app: app, vehicle: vehicle),
    ) ??
    false;

/// تبقى مفتوحة عند الفشل وتشرح ما العمل.
class _DeleteVehicleDialog extends StatefulWidget {
  const _DeleteVehicleDialog({required this.app, required this.vehicle});

  final AppController app;
  final Vehicle vehicle;

  @override
  State<_DeleteVehicleDialog> createState() => _DeleteVehicleDialogState();
}

class _DeleteVehicleDialogState extends State<_DeleteVehicleDialog> {
  static const _erased = [
    'الفحوصات والأعطال',
    'الرحلات ومساراتها',
    'سجل الصيانة والعداد',
    'الصور والتقارير ومحادثات المساعد',
  ];

  bool _busy = false;
  String? _failure;

  Future<void> _delete() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    final outcome = await widget.app.deleteVehicle(widget.vehicle.id);
    if (!mounted) return;
    if (outcome == VehicleDeletion.deleted) return Navigator.pop(context, true);
    setState(() {
      _busy = false;
      _failure = _explain(outcome);
    });
  }

  static String _explain(VehicleDeletion outcome) => switch (outcome) {
        VehicleDeletion.tripInProgress =>
          'تُسجَّل رحلة لهذه السيارة الآن. أنهِ الرحلة ثم احذفها.',
        VehicleDeletion.inFleet =>
          'هذه السيارة في أسطول. أخرجها من الأسطول أولاً، ثم احذفها.',
        VehicleDeletion.notOwner => 'لا يحذف السيارة إلا مالكها.',
        VehicleDeletion.unavailable =>
          'حذف السيارات غير متاح على الخادم بعد. لم يُحذف شيء.',
        VehicleDeletion.failed ||
        VehicleDeletion.deleted =>
          'لم يكتمل الحذف. تحقق من الإنترنت وأعد المحاولة.',
      };

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final failure = _failure;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        icon:
            Icon(Icons.delete_forever_rounded, color: palette.error, size: 28),
        title: Text('حذف ${widget.vehicle.vehicleName}؟'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('يُحذف نهائياً من حسابك ومن هذا الهاتف:'),
            const SizedBox(height: AppSpace.sm),
            for (final item in _erased)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.xs),
                child:
                    Text('• $item', style: TextStyle(color: palette.textMuted)),
              ),
            const SizedBox(height: AppSpace.sm),
            Text('لا يمكن التراجع عن الحذف.',
                style: TextStyle(color: palette.error)),
            if (failure != null) ...[
              const SizedBox(height: AppSpace.md),
              Semantics(
                liveRegion: true,
                child: Text(failure,
                    key: const ValueKey('vehicle-delete-failure'),
                    style: TextStyle(
                        color: palette.error, fontWeight: FontWeight.w700)),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const ValueKey('vehicle-delete-confirm'),
            style: FilledButton.styleFrom(
                backgroundColor: palette.error,
                foregroundColor: palette.onError),
            onPressed: _busy ? null : () => unawaited(_delete()),
            child: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, semanticsLabel: 'جارٍ الحذف'))
                : const Text('حذف نهائياً'),
          ),
        ],
      ),
    );
  }
}
