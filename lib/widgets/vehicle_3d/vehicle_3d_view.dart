import 'package:flutter/material.dart';

import '../../models/vehicle_catalog_data.dart';
import 'vehicle_3d_painter.dart';
import 'vehicle_mesh.dart';

class Vehicle3DStrings {
  const Vehicle3DStrings._(this.en);

  final bool en;

  static Vehicle3DStrings of(BuildContext context) => Vehicle3DStrings._(
      Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  String get hint =>
      _t('اسحب للتدوير، وباعد إصبعيك للتقريب', 'Drag to rotate, pinch to zoom');

  /// المجسّم يمثل نوع الهيكل لا الموديل نفسه: يُقال ذلك دائماً.
  String shape(VehicleBodyType? type) => type == null
      ? _t('شكل عام، نوع الهيكل غير محدد', 'Generic shape, body type not set')
      : _t('${type.labelAr}، شكل تقريبي', '${type.labelEn}, approximate shape');

  String semantics(VehicleBodyType? type) =>
      _t('مجسّم ثلاثي الأبعاد: ', '3D model: ') + shape(type);
}

/// ألوان الطلاء الشائعة.
enum VehiclePaint {
  silver('فضي', 'Silver', Color(0xFFB8BDC3)),
  white('أبيض', 'White', Color(0xFFF2F2F0)),
  black('أسود', 'Black', Color(0xFF15171A)),
  gray('رمادي', 'Gray', Color(0xFF5D646C)),
  blue('أزرق', 'Blue', Color(0xFF1F4E9E)),
  navy('كحلي', 'Navy', Color(0xFF1B2A49)),
  red('أحمر', 'Red', Color(0xFFB3202A)),
  maroon('عنابي', 'Maroon', Color(0xFF5E1A24)),
  beige('بيج', 'Beige', Color(0xFFCDBFA5)),
  brown('بني', 'Brown', Color(0xFF5A4232)),
  green('أخضر', 'Green', Color(0xFF2F6B4F)),
  orange('برتقالي', 'Orange', Color(0xFFD9701F));

  const VehiclePaint(this.nameAr, this.nameEn, this.color);

  final String nameAr;
  final String nameEn;
  final Color color;

  /// اللون المعروض حتى يختار المستخدم لون سيارته.
  static const VehiclePaint fallback = silver;
}

/// أرضية استوديو داكنة هادئة: يظهر عليها الأبيض والأسود معاً، ويبقى النص
/// الأبيض فوقها مقروءاً في الوضعين.
class VehicleStage extends StatelessWidget {
  const VehicleStage({super.key, this.child});

  final Widget? child;

  static const Color edge = Color(0xFF1E242B);

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF38414B), Color(0xFF606B77), edge],
            stops: [0, .56, 1],
          ),
        ),
        child: child,
      );
}

/// السيارة مرسومة بزاوية ولون محددين. لا تتحرك وحدها.
class Vehicle3DModel extends StatelessWidget {
  const Vehicle3DModel({
    super.key,
    required this.bodyType,
    required this.color,
    this.pose = const VehiclePose(),
    this.center = .56,
  });

  /// null = غير معروف: يُعرض شكل سيدان عام.
  final VehicleBodyType? bodyType;
  final Color color;
  final VehiclePose pose;
  final double center;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: Vehicle3DPainter(
            mesh: VehicleMesh.of(bodyType ?? VehicleBodyType.sedan),
            paintColor: color,
            pose: pose,
            center: center,
          ),
        ),
      );
}
