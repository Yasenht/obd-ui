import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../models/vehicle_image.dart';
import '../services/vehicle_image_repository.dart';
import '../services/vehicle_image_service.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';

/// صورة المركبة — تُستخدم في بطاقة المركبة بالرئيسية ورأس شاشة المساعد.
///
/// الأولوية: الصورة المخصصة التي اختارها المستخدم ← الصورة الافتراضية من
/// Wikimedia Commons (مع مصدرها وترخيصها) ← رمز بديل. تحديث الصورة
/// الافتراضية لا يمس المخصصة أبداً.
class VehicleImageCard extends StatefulWidget {
  const VehicleImageCard({
    super.key,
    this.vehicleId,
    this.make,
    this.model,
    this.year,
    this.generation,
    this.height = 180,
    this.onEdit,
    this.repository,
    this.borderRadius,
    this.defaultImageFit = BoxFit.contain,
    this.foreground,
    this.badgesOnTop = false,
    this.compact = false,
  });

  /// معرّف المركبة (بصيغة الخادم `id` أو `vehicle:<id>`).
  final String? vehicleId;
  final String? make;
  final String? model;
  final int? year;

  /// الجيل المسجّل (يحسّن مطابقة الصورة الافتراضية للطراز).
  final String? generation;
  final double height;

  /// عند تمريره يظهر زر "تعديل صورة المركبة".
  final VoidCallback? onEdit;

  /// مستودع الصور؛ null = من `AppScope` إن وُجد (وإلا الافتراضية فقط).
  final VehicleImageRepository? repository;

  /// زوايا الإطار؛ null = [AppRadius.lg] من كل الجهات. البطاقة البطل في
  /// الرئيسية تمرّر [BorderRadius.zero] لأن البطاقة نفسها تقص الزوايا.
  final BorderRadius? borderRadius;

  /// ملاءمة الصورة الافتراضية (Wikimedia). الافتراضي [BoxFit.contain] يُظهر
  /// السيارة كاملة؛ الصورة البطل تستخدم [BoxFit.cover] (قص دون تمطيط).
  final BoxFit defaultImageFit;

  /// طبقة فوق الصورة (تدرّج، هوية المركبة، أزرار) — أسفل الشارات.
  final Widget? foreground;

  /// شارات «صورة مخصصة/توضيحية» في الأعلى بدل الأسفل (لترك الأسفل لهوية
  /// المركبة في الصورة البطل).
  final bool badgesOnTop;

  /// صورة مصغّرة في قائمة: بلا شارات المصدر، فلا تتسع لها.
  final bool compact;

  @override
  State<VehicleImageCard> createState() => _VehicleImageCardState();
}

class _VehicleImageCardState extends State<VehicleImageCard> {
  VehicleImageRepository? _repository;
  VehicleImageService? _ownService;
  Future<VehicleImage?>? _image;
  String? _customFile;
  Future<Uint8List?>? _custom;

  String? get _vehicleKey {
    final id = widget.vehicleId?.trim();
    if (id == null || id.isEmpty) return null;
    return id.startsWith('vehicle:') ? id : 'vehicle:$id';
  }

  VehicleImageService get _service =>
      _repository?.defaultImages ?? (_ownService ??= VehicleImageService());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // بلا تسجيل اعتماد: لا يُعاد البناء مع كل تغيّر في حالة التطبيق.
    final repository = widget.repository ??
        context
            .getInheritedWidgetOfExactType<AppScope>()
            ?.controller
            .vehicleImages;
    if (!identical(repository, _repository)) {
      _repository = repository;
      _load();
    } else {
      _image ??= _lookup();
    }
  }

  @override
  void didUpdateWidget(covariant VehicleImageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.repository != null &&
        !identical(widget.repository, _repository)) {
      _repository = widget.repository;
    }
    if (oldWidget.vehicleId != widget.vehicleId ||
        oldWidget.make != widget.make ||
        oldWidget.model != widget.model ||
        oldWidget.year != widget.year ||
        oldWidget.generation != widget.generation) {
      _load();
    }
  }

  void _load() {
    _image = _lookup();
    _customFile = null;
    _custom = null;
  }

  Future<VehicleImage?>? _lookup() {
    final make = widget.make;
    final model = widget.model;
    final year = widget.year;
    return widget.vehicleId == null ||
            make == null ||
            model == null ||
            year == null
        ? null
        : _service.find(
            make: make,
            model: model,
            year: year,
            generation: widget.generation);
  }

  @override
  void dispose() {
    _ownService?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = _repository;
    if (repository == null) return _frame(context, null);
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final key = _vehicleKey;
        return _frame(context, key == null ? null : repository.customMeta(key));
      },
    );
  }

  Widget _frame(BuildContext context, CustomVehicleImageMeta? custom) {
    final palette = Palette.of(context);
    final placeholder =
        Icon(Icons.directions_car_rounded, size: 42, color: palette.onPrimary);
    final Widget content;
    if (custom != null) {
      content = _customImage(context, custom, placeholder);
    } else if (_image == null) {
      content = placeholder;
    } else {
      content = _defaultImage(context, placeholder);
    }
    final s = _ImageStrings.of(context);
    return Container(
      width: double.infinity,
      height: widget.height,
      decoration: BoxDecoration(
          color: palette.onPrimary.withValues(alpha: 0.1),
          borderRadius:
              widget.borderRadius ?? BorderRadius.circular(AppRadius.lg)),
      clipBehavior: Clip.antiAlias,
      child: Stack(fit: StackFit.expand, children: [
        MotionSwitcher(
            child: KeyedSubtree(
                key: ValueKey(custom?.fileName ?? 'default'), child: content)),
        if (widget.foreground != null) widget.foreground!,
        if (custom != null && !widget.compact)
          PositionedDirectional(
            start: 8,
            bottom: widget.badgesOnTop ? null : 8,
            top: widget.badgesOnTop ? 8 : null,
            child: VehicleImageBadge(
              icon: custom.syncState == VehicleImageSyncState.synced
                  ? Icons.cloud_done_outlined
                  : Icons.photo_outlined,
              label: s.custom,
            ),
          ),
        if (widget.onEdit != null)
          PositionedDirectional(
            start: 4,
            top: 4,
            child: IconButton.filledTonal(
              tooltip: 'تعديل صورة المركبة',
              icon: const Icon(Icons.edit_outlined),
              onPressed: widget.onEdit,
            ),
          ),
      ]),
    );
  }

  Widget _customImage(
      BuildContext context, CustomVehicleImageMeta custom, Widget placeholder) {
    final repository = _repository!;
    final key = custom.vehicleKey;
    final cached = repository.cachedCustomBytes(key);
    if (_customFile != custom.fileName) {
      _customFile = custom.fileName;
      _custom = cached == null ? repository.customBytes(key) : null;
    }
    final width = MediaQuery.maybeSizeOf(context)?.width ?? 400;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
    Widget image(Uint8List bytes) => Image.memory(
          bytes,
          fit: BoxFit.cover,
          width: double.infinity,
          height: widget.height,
          gaplessPlayback: true,
          // فك ترميز بحجم العرض فقط (ذاكرة أقل).
          cacheWidth: (width * dpr).round().clamp(320, 1280),
          errorBuilder: (_, __, ___) => placeholder,
        );
    if (cached != null) return image(cached);
    return FutureBuilder<Uint8List?>(
      future: _custom,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return MotionSkeleton(height: widget.height);
        }
        final bytes = snapshot.data;
        return bytes == null ? placeholder : image(bytes);
      },
    );
  }

  Widget _defaultImage(BuildContext context, Widget placeholder) {
    return FutureBuilder<VehicleImage?>(
      key: ValueKey('${widget.vehicleId}|${widget.make}|${widget.model}|'
          '${widget.year}|${widget.generation}'),
      future: _image,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return MotionSkeleton(height: widget.height);
        }
        final image = snapshot.data;
        if (image == null) return placeholder;
        final s = _ImageStrings.of(context);
        return Stack(fit: StackFit.expand, children: [
          Image.network(image.thumbnail.toString(),
              fit: widget.defaultImageFit,
              width: double.infinity,
              height: widget.height,
              frameBuilder: (context, child, frame, synchronous) {
                if (synchronous) return child;
                if (frame == null) {
                  return MotionSkeleton(height: widget.height);
                }
                return MotionEntrance(child: child);
              },
              errorBuilder: (_, __, ___) => placeholder),
          // الصورة تطابق الشركة والموديل؛ بلا تأكيد للسنة/الجيل تُعلَّم
          // «توضيحية» حتى لا تُعرض كأنها صورة هذا الإصدار بالضبط.
          if (!image.exactMatch)
            if (!widget.compact)
              PositionedDirectional(
                start: 8,
                bottom: widget.badgesOnTop ? null : 8,
                top: widget.badgesOnTop ? 8 : null,
                child: VehicleImageBadge(
                  icon: Icons.image_search_rounded,
                  label: s.illustrative,
                ),
              ),
          if (!widget.compact)
            PositionedDirectional(
                end: 4,
                bottom: 4,
                child: IconButton.filledTonal(
                  tooltip: s.source,
                  icon: const Icon(Icons.info_outline),
                  onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                            title: const Text('مصدر الصورة وترخيصها'),
                            content: SingleChildScrollView(
                                child: SelectableText(
                                    '${image.exactMatch ? '' : 'صورة توضيحية للطراز — قد تختلف عن سنة/جيل مركبتك.\n\n'}'
                                    '${image.title}\n${image.author}\n${image.license}\n${image.licenseUrl}\n${image.descriptionPage}')),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('إغلاق'))
                            ],
                          )),
                )),
        ]);
      },
    );
  }
}

/// نصوص الصورة بالعربية والإنجليزية (تتبع لغة التطبيق). نص حوار الترخيص
/// باقٍ كما هو (بيانات المصدر نفسها).
class _ImageStrings {
  const _ImageStrings._(this.en);

  final bool en;

  static _ImageStrings of(BuildContext context) => _ImageStrings._(
      Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String get custom => en ? 'Custom photo' : 'صورة مخصصة';
  String get illustrative =>
      en ? 'Illustrative model photo' : 'صورة توضيحية للطراز';
  String get source => en ? 'Photo source and license' : 'مصدر الصورة وترخيصها';
}

/// شارة صغيرة داكنة فوق صورة المركبة أو مجسّمها.
class VehicleImageBadge extends StatelessWidget {
  const VehicleImageBadge({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(
                  fontSize: AppFontSize.micro,
                  fontWeight: FontWeight.w700,
                  color: Colors.white)),
        ],
      ),
    );
  }
}
