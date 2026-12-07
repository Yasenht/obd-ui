import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/vehicle_catalog.dart';
import '../services/vehicle_logo_service.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';

/// شعار الشركة المصنّعة داخل شارة مربعة.
///
/// يعرض أيقونة بديلة أثناء التحميل أو عند عدم توفر الشعار، ثم يظهر الشعار
/// بتلاشٍ خفيف. خلفية الشعار فاتحة في الوضعين حتى تبقى الشعارات الداكنة
/// مقروءة في الوضع الداكن.
class VehicleBrandLogo extends StatefulWidget {
  const VehicleBrandLogo({
    super.key,
    required this.make,
    this.size = 48,
    this.service,
    this.slug,
  });

  final String? make;
  final double size;

  /// معرّف الشعار من الكتالوج إن عُرف (وإلا يُستنتج من [make]).
  final String? slug;

  /// للاختبارات؛ الافتراضي [VehicleLogoService.shared].
  final VehicleLogoService? service;

  @override
  State<VehicleBrandLogo> createState() => _VehicleBrandLogoState();
}

class _VehicleBrandLogoState extends State<VehicleBrandLogo> {
  Uint8List? _bytes;
  int _generation = 0;

  VehicleLogoService get _service =>
      widget.service ?? VehicleLogoService.shared;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant VehicleBrandLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.make != widget.make ||
        oldWidget.slug != widget.slug ||
        oldWidget.service != widget.service) {
      _load();
    }
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  /// الشعار: معرّف الكتالوج (أسماء بديلة وعلامات فرعية) ثم الاستنتاج من
  /// الاسم كما كان سابقاً.
  String? get _slug =>
      widget.slug ??
      VehicleCatalog.shared.logoSlugFor(widget.make) ??
      VehicleLogoService.slugFor(widget.make);

  void _load() {
    final generation = ++_generation;
    final slug = _slug;
    // متاح في ذاكرة الجلسة: يظهر فوراً بلا وميض الأيقونة البديلة.
    _bytes = _service.cachedSlug(slug);
    if (_bytes != null || slug == null) {
      return;
    }
    _service.logoForSlug(slug).then((bytes) {
      if (!mounted || generation != _generation || bytes == null) return;
      setState(() => _bytes = bytes);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final bytes = _bytes;
    final size = widget.size;
    final fallback = Icon(
      Icons.directions_car_filled_rounded,
      key: const ValueKey('fallback'),
      size: size * 0.5,
      color: palette.onPrimary,
    );
    final make = widget.make?.trim();
    return Semantics(
      image: true,
      label: make == null || make.isEmpty ? null : 'شعار $make',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: AppMotion.duration(context, AppMotion.card),
        curve: AppMotion.standard,
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.14),
        decoration: BoxDecoration(
          color: bytes == null
              ? palette.tint(palette.onPrimary, 0.10)
              : Colors.white.withValues(alpha: palette.isDark ? 0.94 : 1),
          borderRadius: AppRadius.mdAll,
          border: Border.all(
            color: palette.border.withValues(alpha: palette.isDark ? 0.5 : 1),
          ),
        ),
        child: MotionSwitcher(
          alignment: Alignment.center,
          child: bytes == null
              ? fallback
              : Image.memory(
                  bytes,
                  key: ValueKey('logo:${widget.make}'),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => fallback,
                ),
        ),
      ),
    );
  }
}
