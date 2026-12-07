import 'dart:async';

import 'package:flutter/material.dart';

import '../../controllers/app_scope.dart';
import '../../models.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/vehicle_spec_form.dart';

/// تعديل مواصفات المركبة النشطة (الجيل، الفئة، المحرك، الوقود، ناقل الحركة،
/// الهيكل، الدفع) — يصلح أيضاً المركبات المسجّلة قبل توسيع الكتالوج.
///
/// الشركة/الموديل/السنة والاسم وVIN يملكها سجل الخادم فتُعرض فقط. الحفظ
/// محلي فوري ثم مزامنة مؤجلة؛ الصورة المخصصة لا تُمس.
Future<void> showVehicleSpecsEditor(BuildContext context) {
  final vehicle = context.controller.vehicleDetails;
  if (vehicle == null) return Future<void>.value();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    builder: (_) => _VehicleSpecsEditorSheet(vehicle: vehicle),
  );
}

class _VehicleSpecsEditorSheet extends StatefulWidget {
  const _VehicleSpecsEditorSheet({required this.vehicle});

  final VehicleDetailsRecord vehicle;

  @override
  State<_VehicleSpecsEditorSheet> createState() =>
      _VehicleSpecsEditorSheetState();
}

class _VehicleSpecsEditorSheetState extends State<_VehicleSpecsEditorSheet> {
  VehicleSpecDraft? _draftOrNull;
  VehicleSpecDraft get _draft => _draftOrNull!;
  bool _saving = false;

  bool get _en => Localizations.maybeLocaleOf(context)?.languageCode == 'en';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draftOrNull != null) return;
    final catalog = context.controller.vehicleCatalog;
    _draftOrNull = VehicleSpecDraft(catalog: catalog)
      ..loadFromRecord(widget.vehicle);
    // بعد تحميل الكتالوج الكامل تُحل المعرّفات (الجيل/المحرك) من جديد.
    if (!catalog.isLoaded) {
      unawaited(catalog.load().then((_) {
        if (mounted) _draft.loadFromRecord(widget.vehicle);
      }));
    }
  }

  @override
  void dispose() {
    _draftOrNull?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final controller = context.controller;
    final saved = await controller.updateVehicleSpecs(_draft.toSpecs());
    if (!mounted) return;
    setState(() => _saving = false);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(saved
              ? (_en ? 'Vehicle specs saved.' : 'حُفظت مواصفات المركبة.')
              : (_en
                  ? 'Saved for this session only — storage unavailable.'
                  : 'حُفظت لهذه الجلسة فقط — تعذّر التخزين الدائم.'))));
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _en ? 'Vehicle specifications' : 'مواصفات المركبة',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: _en ? 'Close' : 'إغلاق',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                _en
                    ? 'Used in reports and by the AI assistant. Supported '
                        'diagnostic systems are still detected from the car.'
                    : 'تُستخدم في التقارير والمساعد الذكي. الأنظمة المدعومة '
                        'في الفحص تُكتشف من السيارة عند الاتصال.',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted),
              ),
              const SizedBox(height: 12),
              VehicleSpecForm(draft: _draft, identityLocked: true),
              const SizedBox(height: 8),
              SizedBox(
                height: 44,
                child: FilledButton.icon(
                  key: const ValueKey('vehicle-specs-save'),
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_rounded, size: 20),
                  label: Text(_en ? 'Save specs' : 'حفظ المواصفات'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
