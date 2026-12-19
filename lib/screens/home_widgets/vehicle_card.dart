import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/app_scope.dart';
import '../../models.dart';
import '../../models/maintenance_plan.dart' show formatMaintenanceKm;
import '../../models/odometer.dart';
import '../../models/vehicle_specs.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/common.dart';
import '../../widgets/odometer_sync_widgets.dart';
import '../../widgets/vehicle_brand_logo.dart';
import '../../widgets/vehicle_image_card.dart';
import '../vehicle_diagnostic_history_screen.dart';
import '../vehicle_image_editor.dart';
import '../vehicle_health_record_screen.dart';
import 'vehicle_overview.dart' show openMaintenanceCenter;
import 'vehicle_specs_editor.dart';

/// بطاقة المركبة النشطة في الرئيسية (Full-Bleed Hero Image Card).
///
/// الترتيب: صورة المركبة من حافة البطاقة إلى حافتها (مع الاسم المخصص
/// والشركة/الموديل فوق تدرّج داكن، وزرّي تبديل المركبة وتعديل الصورة) ←
/// عداد المسافة ← «عرض المزيد» (مطوي افتراضياً): سنة الصنع ← رقم الهيكل ←
/// المواصفات ← اختصارات السجلات.
/// كل القيم من بيانات فعلية؛ الغائب يظهر «—» ولا يُختلق.
class HomeVehicleCard extends StatelessWidget {
  const HomeVehicleCard({super.key, required this.onSelectVehicle});

  /// يفتح ورقة اختيار/إضافة مركبة.
  final VoidCallback onSelectVehicle;

  @override
  Widget build(BuildContext context) {
    final vehicle = context.controller.vehicleDetails;
    // البطاقة تقص زواياها (clipBehavior من الثيم)، فالصورة البطل تملأ
    // العرض كاملاً بزوايا علوية مطابقة لنظام التصميم.
    return Card(
      // تبديل المركبة بتلاشٍ خفيف (يُعطَّل تلقائياً عند تقليل الحركة).
      // لا AnimatedSize هنا: بمدة صفرية (تقليل الحركة) يرمي خطأ تخطيط
      // عند تغيّر الارتفاع أثناء تحميل الصورة.
      child: MotionSwitcher(
        child: vehicle == null
            ? Padding(
                key: const ValueKey('no-vehicle'),
                padding: const EdgeInsets.all(AppSpace.lg),
                child: _EmptyVehicle(onSelectVehicle: onSelectVehicle))
            : _VehicleContent(
                key: ValueKey('vehicle:${vehicle.id}'),
                vehicle: vehicle,
                onSelectVehicle: onSelectVehicle),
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
  String get editImage => _t('تعديل صورة المركبة', 'Edit vehicle photo');
  String get copyVin => _t('نسخ رقم الهيكل', 'Copy VIN');
  String get vinCopied => _t('تم نسخ رقم الهيكل', 'VIN copied');
  String get vinFromDevice => _t('مقروء من الجهاز', 'Read from device');
  String get vinMismatch => _t('لا يطابق السيارة المتصلة', 'Differs from car');
  String get healthRecord => _t('سجل الصحة', 'Health record');
  String get diagnosticHistory => _t('سجل التشخيص', 'Diagnostic history');
  String get specs => _t('المواصفات', 'Specifications');
  String get showMore => _t('عرض المزيد', 'Show more');
  String get showLess => _t('عرض أقل', 'Show less');
  String get addSpecs => _t(
      'أضف المحرك والوقود وناقل الحركة', 'Add engine, fuel and transmission');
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
  const _EmptyVehicle({required this.onSelectVehicle});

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
      final year = _SpecTile(
        icon: Icons.event_available_rounded,
        label: s.year,
        semanticsLabel: '${s.year}: ${vehicle.year?.toString() ?? '—'}',
        value: Text(vehicle.year?.toString() ?? '—',
            style: _heroValueStyle(context)),
      );
      final specParts = _specParts(vehicle.specs, s);
      final vin = _VinTile(
        vin: vehicle.vin,
        fromDevice: vehicle.vinSource == 'device',
        mismatch: controller.vinMismatch,
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VehicleHeroImage(vehicle: vehicle, onSelectVehicle: onSelectVehicle),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _OdometerTile(vehicleId: vehicle.id),
                const SizedBox(height: AppSpace.xs),
                MotionExpandable(
                  key: const ValueKey('vehicle-card-more'),
                  title: s.showMore,
                  expandedTitle: s.showLess,
                  // التحذير لا يختفي مع رقم الهيكل المطوي.
                  icon: controller.vinMismatch
                      ? Icons.warning_amber_rounded
                      : null,
                  subtitle: controller.vinMismatch
                      ? '${s.vin}: ${s.vinMismatch}'
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      year,
                      const SizedBox(height: AppSpace.sm),
                      vin,
                      const SizedBox(height: AppSpace.sm),
                      _SpecTile(
                        key: const ValueKey('vehicle-specs-tile'),
                        icon: Icons.tune_rounded,
                        label: s.specs,
                        semanticsLabel: specParts.isEmpty
                            ? s.editSpecs
                            : '${s.specs}: ${specParts.join('، ')}. ${s.editSpecs}',
                        value: specParts.isEmpty
                            ? Text(s.addSpecs,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: AppFontSize.caption,
                                    color: Palette.of(context).textMuted))
                            : _SpecLine(parts: specParts),
                        trailing: Padding(
                          padding: const EdgeInsetsDirectional.only(
                              end: AppSpace.xs),
                          child: Icon(Icons.edit_outlined,
                              size: AppSizes.iconSm,
                              color: Palette.of(context).textMuted),
                        ),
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
                                          repository: controller
                                              .remoteHealthRepository))),
                            ),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: _RecordButton(
                              icon: Icons.history_rounded,
                              label: s.diagnosticHistory,
                              onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          VehicleDiagnosticHistoryScreen(
                                              vehicle: vehicle,
                                              repository: controller
                                                  .remoteHealthRepository))),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }
}

/// VehicleHeroImage — واجهة المركبة البطل: [VehicleImageCard] (صورة المستخدم
/// ← صورة الموديل من API ← بديل) والهوية والأزرار فوقها. السيارة ثلاثية
/// الأبعاد في تبويب «وضع القيادة» (قرار المالك، 2026-12-16).
class VehicleHeroImage extends StatelessWidget {
  const VehicleHeroImage({
    super.key,
    required this.vehicle,
    required this.onSelectVehicle,
  });

  final VehicleDetailsRecord vehicle;
  final VoidCallback onSelectVehicle;

  @override
  Widget build(BuildContext context) {
    final s = _Strings.of(context);
    return VehicleHeroImageContainer(
      builder: (context, height) => SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            VehicleImageCard(
              vehicleId: vehicle.id,
              make: vehicle.make,
              model: vehicle.model,
              year: vehicle.year,
              generation: vehicle.specs?.generation,
              height: height,
              borderRadius: BorderRadius.zero,
              defaultImageFit: BoxFit.cover,
              badgesOnTop: true,
            ),
            _HeroForeground(
              identity: _Header(vehicle: vehicle),
              actions: [
                _HeroAction(
                  key: const ValueKey('hero-switch-vehicle'),
                  icon: Icons.swap_horiz_rounded,
                  tooltip: s.changeVehicle,
                  onPressed: onSelectVehicle,
                ),
                _HeroAction(
                  key: const ValueKey('hero-edit-image'),
                  icon: Icons.edit_outlined,
                  tooltip: s.editImage,
                  onPressed: () => showVehicleImageOptions(
                    context,
                    vehicleKey: 'vehicle:${vehicle.id.trim()}',
                    vehicleName: vehicle.name,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// VehicleHeroImageContainer — ارتفاع الصورة من العرض الفعلي والشاشة بدل
/// ارتفاع ثابت: نسبة 3:2 (أكبر من 16:9 السابقة، وتقص 16:9 بنحو 8% من كل
/// جانب فقط — هيكل السيارة يبقى ظاهراً)، بحد أدنى 200 وأقصى 40% من ارتفاع
/// الشاشة (380 على اللوحي) حتى لا تطغى على المحتوى. تغيّر المساحة (تدوير،
/// نافذة) ينتقل بنعومة، وفوراً عند تقليل الحركة.
class VehicleHeroImageContainer extends StatelessWidget {
  const VehicleHeroImageContainer({super.key, required this.builder});

  final Widget Function(BuildContext context, double height) builder;

  static const double aspectRatio = 3 / 2;
  static const double minHeight = 200;
  static const double maxHeight = 380;
  static const double maxScreenFraction = .40;

  /// الارتفاع المعتمد لعرض [width] وارتفاع شاشة [screenHeight].
  static double heightFor(double width, double screenHeight) {
    final cap = math.min(maxHeight, screenHeight * maxScreenFraction);
    return (width / aspectRatio).clamp(minHeight, math.max(minHeight, cap));
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    return LayoutBuilder(builder: (context, constraints) {
      final target = heightFor(constraints.maxWidth, screenHeight);
      return TweenAnimationBuilder<double>(
        tween: Tween<double>(end: target),
        duration: AppMotion.duration(context, AppMotion.card),
        curve: AppMotion.standard,
        builder: (context, height, _) => builder(context, height),
      );
    });
  }
}

/// أجزاء سطر المواصفات بالترتيب المطلوب: السلندرات · السعة (· رمز المحرك
/// إن سُجّل) · الوقود · ناقل الحركة · الدفع. إن غابت كلها يُستخدم الملخص الكامل (الجيل/الفئة...)
/// حتى لا تُعرض «أضف المواصفات» لمركبة لها بيانات.
List<String> _specParts(VehicleSpecs? specs, _Strings s) {
  if (specs == null) return const [];
  final parts = <String>[
    // «4 cyl» لاتيني في اللغتين كما في engineLabel (لا تبعثر bidi).
    if (specs.cylinders != null) '${specs.cylinders} cyl',
    if (specs.displacementL != null)
      '${specs.displacementL!.toStringAsFixed(1)}L',
    if (specs.engineCode != null) specs.engineCode!,
    if (specs.fuelType != null) specs.fuelType!.label(english: s.en),
    if (specs.transmission != null) specs.transmission!.label(english: s.en),
    if (specs.driveType != null) specs.driveType!.code,
  ];
  if (parts.isNotEmpty) return parts;
  final summary = specs.summary(english: s.en);
  return summary.isEmpty ? const [] : summary.split(' · ');
}

final _latin = RegExp(r'^[\x20-\x7E]+$');

/// سطر مواصفات مدمج يلتف عند الحاجة (كل جزء وحدة bidi مستقلة).
class _SpecLine extends StatelessWidget {
  const _SpecLine({required this.parts});

  final List<String> parts;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final style =
        _valueStyle(context).copyWith(fontSize: AppFontSize.bodySmall);
    return Wrap(
      spacing: AppSpace.xs + 2,
      runSpacing: AppSpace.xxs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0)
            Text('·',
                style: style.copyWith(
                    color: palette.textMuted, fontWeight: FontWeight.w400)),
          // الأجزاء اللاتينية (4 cyl، 2.0L، FWD) باتجاه LTR دائماً حتى لا
          // تنقلب إلى «cyl 4» داخل سطر عربي.
          Text(parts[i],
              style: style,
              textDirection:
                  _latin.hasMatch(parts[i]) ? TextDirection.ltr : null),
        ],
      ],
    );
  }
}

/// الطبقة فوق الصورة البطل: تدرّج للقراءة + هوية المركبة (أسفل البداية)
/// + أزرار الصورة (أعلى النهاية). المواضع اتجاهية فتنعكس تلقائياً بين
/// العربية (هوية يمين، أزرار يسار) والإنجليزية.
class _HeroForeground extends StatelessWidget {
  const _HeroForeground({
    required this.identity,
    required this.actions,
  });

  final Widget identity;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // تدرّج شفاف يزداد نحو الأسفل (قراءة النص الأبيض فوق الصور الفاتحة)،
        // وظل خفيف أعلى الصورة لوضوح الأزرار. لا يلتقط اللمس.
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x33000000),
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0x52000000),
                  Color(0xB3000000),
                ],
                stops: [0, .28, .42, .7, 1],
              ),
            ),
          ),
        ),
        PositionedDirectional(
          start: AppSpace.lg,
          // مساحة لزر «مصدر الصورة» في الزاوية المقابلة إن ظهر.
          end: AppSpace.huge + AppSpace.lg,
          bottom: AppSpace.md + 2,
          child: IgnorePointer(child: identity),
        ),
        PositionedDirectional(
          top: AppSpace.xxs,
          end: AppSpace.xxs,
          child: Row(mainAxisSize: MainAxisSize.min, children: actions),
        ),
      ],
    );
  }
}

/// زر مربع مدمج فوق الصورة: خلفية داكنة شفافة، أيقونة بيضاء، 40 مرئي
/// ومساحة لمس 48 مستقلة لكل زر، وتصغير خفيف عند الضغط.
class _HeroAction extends StatelessWidget {
  const _HeroAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => MotionPress(
        scale: .92,
        child: IconButton(
          tooltip: tooltip,
          onPressed: () {
            AppHaptics.selection(context);
            onPressed();
          },
          style: IconButton.styleFrom(
            fixedSize: const Size.square(40),
            minimumSize: const Size.square(40),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.padded,
            backgroundColor: Colors.black.withValues(alpha: .42),
            foregroundColor: Colors.white,
            overlayColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.mdAll,
              side: BorderSide(color: Colors.white.withValues(alpha: .16)),
            ),
          ),
          icon: Icon(icon, size: AppSizes.iconMd),
        ),
      );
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

/// قيمة بارزة في خانتي السنة والعداد (أقوى بوضوح من التسمية).
TextStyle _heroValueStyle(BuildContext context) => TextStyle(
      fontSize: AppFontSize.headline,
      fontWeight: FontWeight.w800,
      height: 1.2,
      color: Palette.of(context).text,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// هوية المركبة فوق الصورة البطل: الاسم المخصص بخط أبيض عريض بارز،
/// وتحته الشركة والموديل بخط أصغر. القيم من بيانات المركبة الفعلية.
class _Header extends StatelessWidget {
  const _Header({required this.vehicle});

  final VehicleDetailsRecord vehicle;

  static const _shadow = [
    Shadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 1)),
  ];

  @override
  Widget build(BuildContext context) {
    final make = _clean(vehicle.make);
    final model = _clean(vehicle.model);
    final makeModel = [make, model].whereType<String>().join(' ');
    final title = _clean(vehicle.name) ?? model ?? make ?? '—';
    final showSubtitle =
        makeModel.isNotEmpty && makeModel.toLowerCase() != title.toLowerCase();

    return Semantics(
      container: true,
      header: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: AppFontSize.display,
              fontWeight: FontWeight.w800,
              height: 1.2,
              color: Colors.white,
              shadows: _shadow,
            ),
          ),
          if (showSubtitle)
            Text(
              makeModel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontSize.bodySmall,
                fontWeight: FontWeight.w600,
                height: 1.3,
                letterSpacing: .2,
                color: Colors.white.withValues(alpha: .88),
                shadows: _shadow,
              ),
            ),
        ],
      ),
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
            // محاذاة علوية: تسميات وقيم الخانات المتجاورة على خط واحد.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
              style: _heroValueStyle(context),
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
              : Row(
                  children: [
                    Flexible(
                      child: _SourceChip(
                        source: reading.source,
                        label: s.sourceShort(reading.source),
                        tooltip: '${s.sourceLong(reading.source)} • '
                            '${formatRecordTime(reading.recordedAt.toLocal())}',
                      ),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    OdometerSyncStatusIndicator(
                        vehicleId: maintenance.vehicleId, compact: true),
                  ],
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
      trailing: hasVin ? _CopyVinButton(vin: value) : null,
    );
  }
}

/// زر نسخ رقم الهيكل: ينسخ، يؤكد برسالة مقروءة، وتتحول الأيقونة إلى علامة
/// صح لثوانٍ (تأكيد بصري في مكان الضغط نفسه).
class _CopyVinButton extends StatefulWidget {
  const _CopyVinButton({required this.vin});

  final String vin;

  @override
  State<_CopyVinButton> createState() => _CopyVinButtonState();
}

class _CopyVinButtonState extends State<_CopyVinButton> {
  bool _copied = false;
  int _generation = 0;

  Future<void> _copy() async {
    final s = _Strings.of(context);
    AppHaptics.selection(context);
    await Clipboard.setData(ClipboardData(text: widget.vin));
    if (!mounted) return;
    final generation = ++_generation;
    setState(() => _copied = true);
    showFeedback(context, s.vinCopied);
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (mounted && generation == _generation) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = _Strings.of(context);
    return MotionPress(
      scale: .9,
      child: IconButton(
        tooltip: _copied ? s.vinCopied : s.copyVin,
        onPressed: _copy,
        icon: MotionSwitcher(
          duration: AppMotion.short,
          alignment: Alignment.center,
          child: Icon(
            _copied ? Icons.check_rounded : Icons.copy_rounded,
            key: ValueKey(_copied),
            size: AppSizes.iconMd,
            color: _copied ? palette.success : palette.textMuted,
          ),
        ),
      ),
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
