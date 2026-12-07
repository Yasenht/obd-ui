import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/app_scope.dart';
import '../../models.dart';
import '../../models/maintenance_plan.dart' show formatMaintenanceKm;
import '../../models/odometer.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/common.dart';
import '../../widgets/vehicle_brand_logo.dart';
import '../../widgets/vehicle_image_card.dart';
import '../vehicle_diagnostic_history_screen.dart';
import '../vehicle_image_editor.dart';
import '../vehicle_health_record_screen.dart';
import 'vehicle_overview.dart' show openMaintenanceCenter;
import 'vehicle_specs_editor.dart';

/// بطاقة المركبة النشطة في الرئيسية.
///
/// الترتيب: ترويسة (الشعار + الشركة المصنّعة + الموديل) ← صورة المركبة ←
/// المعلومات (سنة الصنع، عداد المسافة، رقم الهيكل) ← اختصارات السجلات.
/// كل القيم من بيانات فعلية؛ الغائب يظهر «—» ولا يُختلق.
class HomeVehicleCard extends StatelessWidget {
  const HomeVehicleCard({super.key, required this.onSelectVehicle});

  /// يفتح ورقة اختيار/إضافة مركبة.
  final VoidCallback onSelectVehicle;

  @override
  Widget build(BuildContext context) {
    final vehicle = context.controller.vehicleDetails;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        // تبديل المركبة بتلاشٍ خفيف (يُعطَّل تلقائياً عند تقليل الحركة).
        // لا AnimatedSize هنا: بمدة صفرية (تقليل الحركة) يرمي خطأ تخطيط
        // عند تغيّر الارتفاع أثناء تحميل الصورة.
        child: MotionSwitcher(
          child: vehicle == null
              ? _EmptyVehicle(
                  key: const ValueKey('no-vehicle'),
                  onSelectVehicle: onSelectVehicle)
              : _VehicleContent(
                  key: ValueKey('vehicle:${vehicle.id}'),
                  vehicle: vehicle,
                  onSelectVehicle: onSelectVehicle),
        ),
      ),
    );
  }
}

/// نصوص البطاقة بالعربية والإنجليزية (تتبع لغة التطبيق).
class _Strings {
  const _Strings._(this.en);

  final bool en;

  static _Strings of(BuildContext context) =>
      _Strings._(Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  // يبقى تلميح زر الاختيار بالعربية دائماً كما كان (تعتمد عليه الاختبارات).
  String get selectVehicle => 'اختيار مركبة';
  String get changeVehicle => _t('تغيير المركبة', 'Change vehicle');
  String get noVehicle => _t('لم يتم اختيار مركبة', 'No vehicle selected');
  String get noVehicleHint => _t(
      'حدّد مركبة مسجّلة أو أضف جديدة لعرض بياناتها هنا.',
      'Pick a registered vehicle or add a new one to see its details.');
  String get selectOrAdd =>
      _t('اختيار أو إضافة مركبة', 'Select or add vehicle');
  String get year => _t('سنة الصنع', 'Year');
  String get odometer => _t('عداد المسافة', 'Odometer');
  String get km => _t('كم', 'km');
  String get unavailable => _t('غير متوفر', 'Not available');
  String get addReading => _t('أضف قراءة', 'Add reading');
  String get vin => _t('رقم الهيكل (VIN)', 'VIN');
  String get copyVin => _t('نسخ رقم الهيكل', 'Copy VIN');
  String get vinCopied => _t('تم نسخ رقم الهيكل', 'VIN copied');
  String get vinFromDevice => _t('مقروء من الجهاز', 'Read from device');
  String get vinMismatch => _t('لا يطابق السيارة المتصلة', 'Differs from car');
  String get healthRecord => _t('سجل الصحة', 'Health record');
  String get diagnosticHistory => _t('سجل التشخيص', 'Diagnostic history');
  String get specs => _t('المواصفات', 'Specifications');
  String get addSpecs => _t('أضف المحرك والوقود وناقل الحركة',
      'Add engine, fuel and transmission');
  String get editSpecs => _t('تعديل المواصفات', 'Edit specifications');

  String sourceShort(OdometerSource source) => switch (source) {
        OdometerSource.ecu => 'ECU',
        OdometerSource.manual => _t('يدوي', 'Manual'),
        OdometerSource.estimated => _t('تقديري', 'Estimated'),
      };

  String sourceLong(OdometerSource source) => en
      ? switch (source) {
          OdometerSource.ecu => 'Reported by the ECU',
          OdometerSource.manual => 'Entered manually',
          OdometerSource.estimated => 'Estimated by the app',
        }
      : source.label;
}

// ============================================================
// الحالة الفارغة
// ============================================================

class _EmptyVehicle extends StatelessWidget {
  const _EmptyVehicle({super.key, required this.onSelectVehicle});

  final VoidCallback onSelectVehicle;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = _Strings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const VehicleBrandLogo(make: null),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.noVehicle,
                      style: TextStyle(
                          fontSize: AppFontSize.title,
                          fontWeight: FontWeight.w800,
                          color: palette.text)),
                  const SizedBox(height: AppSpace.xxs),
                  Text(s.noVehicleHint,
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          height: 1.4,
                          color: palette.textMuted)),
                ],
              ),
            ),
            _SwapButton(tooltip: s.selectVehicle, onPressed: onSelectVehicle),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        MotionPress(
          child: FilledButton.tonalIcon(
            onPressed: onSelectVehicle,
            icon: const Icon(Icons.add_rounded, size: AppSizes.iconMd),
            label: Text(s.selectOrAdd),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// محتوى المركبة
// ============================================================

class _VehicleContent extends StatelessWidget {
  const _VehicleContent({
    super.key,
    required this.vehicle,
    required this.onSelectVehicle,
  });

  final VehicleDetailsRecord vehicle;
  final VoidCallback onSelectVehicle;

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final s = _Strings.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final wide = width >= 520;
      final imageHeight = (width * 0.42).clamp(130.0, 190.0);

      final year = _SpecTile(
        icon: Icons.event_available_rounded,
        label: s.year,
        value:
            Text(vehicle.year?.toString() ?? '—', style: _valueStyle(context)),
      );
      final odometer = _OdometerTile(vehicleId: vehicle.id);
      final specsSummary = vehicle.specs?.summary(english: s.en) ?? '';
      final vin = _VinTile(
        vin: vehicle.vin,
        fromDevice: vehicle.vinSource == 'device',
        mismatch: controller.vinMismatch,
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            vehicle: vehicle,
            swap: _SwapButton(
                tooltip: s.changeVehicle, onPressed: onSelectVehicle),
          ),
          const SizedBox(height: AppSpace.md),
          VehicleImageCard(
            vehicleId: vehicle.id,
            make: vehicle.make,
            model: vehicle.model,
            year: vehicle.year,
            generation: vehicle.specs?.generation,
            height: imageHeight,
            onEdit: () => showVehicleImageOptions(
              context,
              vehicleKey: 'vehicle:${vehicle.id.trim()}',
              vehicleName: vehicle.name,
            ),
          ),
          const SizedBox(height: AppSpace.md),
          if (wide)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 2, child: year),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(flex: 3, child: odometer),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(flex: 5, child: vin),
                ],
              ),
            )
          else ...[
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 2, child: year),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(flex: 3, child: odometer),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            vin,
          ],
          const SizedBox(height: AppSpace.sm),
          _SpecTile(
            key: const ValueKey('vehicle-specs-tile'),
            icon: Icons.tune_rounded,
            label: s.specs,
            semanticsLabel: s.editSpecs,
            value: Text(
              specsSummary.isEmpty ? s.addSpecs : specsSummary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: specsSummary.isEmpty
                  ? TextStyle(
                      fontSize: AppFontSize.caption,
                      color: Palette.of(context).textMuted)
                  : _valueStyle(context)
                      .copyWith(fontSize: AppFontSize.bodySmall),
            ),
            trailing: Icon(Icons.edit_outlined,
                size: AppSizes.iconSm, color: Palette.of(context).textMuted),
            onTap: () => showVehicleSpecsEditor(context),
          ),
          const SizedBox(height: AppSpace.md),
          Row(
            children: [
              Expanded(
                child: _RecordButton(
                  icon: Icons.health_and_safety_outlined,
                  label: s.healthRecord,
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => VehicleHealthRecordScreen(
                              vehicle: vehicle,
                              repository: controller.remoteHealthRepository))),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: _RecordButton(
                  icon: Icons.history_rounded,
                  label: s.diagnosticHistory,
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => VehicleDiagnosticHistoryScreen(
                              vehicle: vehicle,
                              repository: controller.remoteHealthRepository))),
                ),
              ),
            ],
          ),
        ],
      );
    });
  }
}

String? _clean(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

TextStyle _valueStyle(BuildContext context) => TextStyle(
      fontSize: AppFontSize.body,
      fontWeight: FontWeight.w800,
      color: Palette.of(context).text,
    );

/// الترويسة: الشعار + الشركة المصنّعة (سطر صغير) + الموديل (عنوان بارز).
class _Header extends StatelessWidget {
  const _Header({required this.vehicle, required this.swap});

  final VehicleDetailsRecord vehicle;
  final Widget swap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final make = _clean(vehicle.make);
    final model = _clean(vehicle.model);
    final title = model ?? vehicle.name;
    // الاسم المخصص (مثل «سيارة العائلة») يظهر فقط إن أضاف معلومة.
    final nickname = vehicle.name.trim().toLowerCase();
    final showNickname = model != null &&
        nickname.isNotEmpty &&
        nickname != model.toLowerCase() &&
        nickname != '${make ?? ''} $model'.trim().toLowerCase();

    return Row(
      children: [
        VehicleBrandLogo(make: make),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (make != null)
                Text(
                  make.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontSize.micro,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: palette.textMuted,
                  ),
                ),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppFontSize.titleLarge,
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                  color: palette.text,
                ),
              ),
              if (showNickname)
                Text(
                  vehicle.name.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    color: palette.textMuted,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        swap,
      ],
    );
  }
}

class _SwapButton extends StatelessWidget {
  const _SwapButton({required this.tooltip, required this.onPressed});

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => MotionPress(
        child: IconButton.filledTonal(
          tooltip: tooltip,
          onPressed: () {
            AppHaptics.selection(context);
            onPressed();
          },
          // لون الأيقونة من الثيم (onSecondaryContainer): مقروء في الوضعين،
          // بخلاف onPrimary الذي يطابق خلفية الزر في الوضع الداكن.
          icon: const Icon(Icons.swap_horiz_rounded),
        ),
      );
}

/// خانة معلومة واحدة: أيقونة + تسمية، ثم القيمة، ثم سطر اختياري.
class _SpecTile extends StatelessWidget {
  const _SpecTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.footer,
    this.trailing,
    this.onTap,
    this.semanticsLabel,
  });

  final IconData icon;
  final String label;
  final Widget value;
  final Widget? footer;
  final Widget? trailing;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final content = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpace.sm + 2, AppSpace.sm, AppSpace.xs, AppSpace.sm),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(icon, size: AppSizes.iconXs, color: palette.textMuted),
                    const SizedBox(width: AppSpace.xs + 2),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: AppFontSize.micro,
                          fontWeight: FontWeight.w600,
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                value,
                if (footer != null) ...[
                  const SizedBox(height: AppSpace.xs),
                  footer!,
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
    void handleTap() {
      AppHaptics.selection(context);
      onTap!();
    }

    final tile = Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdAll,
        side: BorderSide(
            color: palette.border.withValues(alpha: palette.isDark ? .5 : 1)),
      ),
      clipBehavior: Clip.antiAlias,
      child:
          onTap == null ? content : InkWell(onTap: handleTap, child: content),
    );
    if (semanticsLabel == null) return tile;
    // وصف واحد مقروء بدل قراءة الأجزاء متفرقة.
    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticsLabel,
      onTap: onTap == null ? null : handleTap,
      excludeSemantics: true,
      child: tile,
    );
  }
}

/// عداد المسافة لهذه المركبة مع مصدره الصريح (ECU/يدوي/تقديري).
///
/// يُقرأ من مركز الصيانة فقط إن كان محمّلاً لنفس المركبة؛ وإلا «—».
class _OdometerTile extends StatelessWidget {
  const _OdometerTile({required this.vehicleId});

  final String vehicleId;

  @override
  Widget build(BuildContext context) {
    final maintenance = context.controller.maintenanceCenter;
    return ListenableBuilder(
      listenable: maintenance,
      builder: (context, _) {
        final palette = Palette.of(context);
        final s = _Strings.of(context);
        final reading = maintenance.vehicleId == 'vehicle:${vehicleId.trim()}'
            ? maintenance.currentOdometer
            : null;

        String format(num km) => '${reading?.isEstimated == true ? '≈ ' : ''}'
            '${formatMaintenanceKm(km.toDouble())} ${s.km}';

        return _SpecTile(
          icon: Icons.speed_rounded,
          label: s.odometer,
          onTap: () => openMaintenanceCenter(context),
          semanticsLabel: reading == null
              ? '${s.odometer}: ${s.unavailable}'
              : '${s.odometer}: ${format(reading.km)}، '
                  '${s.sourceLong(reading.source)}',
          value: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: AnimatedNumber(
              value: reading?.km,
              format: format,
              style: _valueStyle(context),
            ),
          ),
          footer: reading == null
              ? Text(
                  '${s.unavailable} • ${s.addReading}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted),
                )
              : _SourceChip(
                  source: reading.source,
                  label: s.sourceShort(reading.source),
                  tooltip: '${s.sourceLong(reading.source)} • '
                      '${formatRecordTime(reading.recordedAt.toLocal())}',
                ),
        );
      },
    );
  }
}

class _SourceChip extends StatelessWidget {
  const _SourceChip({
    required this.source,
    required this.label,
    required this.tooltip,
  });

  final OdometerSource source;
  final String label;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final (IconData icon, Color color) = switch (source) {
      OdometerSource.ecu => (Icons.memory_rounded, palette.success),
      OdometerSource.manual => (Icons.edit_note_rounded, palette.onPrimary),
      OdometerSource.estimated => (Icons.calculate_outlined, palette.warning),
    };
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.xs + 2, vertical: AppSpace.xxs),
        decoration: BoxDecoration(
          color: palette.tint(color, 0.12),
          borderRadius: AppRadius.pillAll,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: AppSpace.xs),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppFontSize.tick,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// رقم الهيكل: خط ثابت العرض باتجاه LTR دائماً، مع النسخ ومؤشر المصدر.
class _VinTile extends StatelessWidget {
  const _VinTile({
    required this.vin,
    required this.fromDevice,
    required this.mismatch,
  });

  final String vin;
  final bool fromDevice;
  final bool mismatch;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = _Strings.of(context);
    final value = vin.trim();
    final hasVin = value.isNotEmpty;

    Widget badge(IconData icon, String text, Color color) => Row(
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: AppSpace.xs),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: AppFontSize.tick,
                      fontWeight: FontWeight.w700,
                      color: color)),
            ),
          ],
        );

    return _SpecTile(
      icon: Icons.pin_rounded,
      label: s.vin,
      value: Semantics(
        // يُقرأ حرفاً حرفاً بدل كلمة واحدة غير مفهومة.
        label: hasVin ? value.split('').join(' ') : '—',
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            hasVin ? value : '—',
            textDirection: TextDirection.ltr,
            style: _valueStyle(context).copyWith(
              fontFamily: 'monospace',
              letterSpacing: 1.1,
            ),
          ),
        ),
      ),
      footer: mismatch
          ? badge(Icons.warning_amber_rounded, s.vinMismatch, palette.warning)
          : fromDevice
              ? badge(Icons.verified_rounded, s.vinFromDevice, palette.success)
              : null,
      trailing: hasVin
          ? IconButton(
              tooltip: s.copyVin,
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.copy_rounded,
                  size: AppSizes.iconSm, color: palette.textMuted),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: value));
                if (context.mounted) showFeedback(context, s.vinCopied);
              },
            )
          : null,
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => MotionPress(
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
          ),
          onPressed: onPressed,
          icon: Icon(icon, size: AppSizes.iconSm + 2),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
}
