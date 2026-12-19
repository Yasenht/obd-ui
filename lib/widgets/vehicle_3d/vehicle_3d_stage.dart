import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../models/garage_model.dart' show GarageView;
import '../../models/vehicle_catalog_data.dart';
import '../app_motion.dart';
import 'vehicle_3d_painter.dart';
import 'vehicle_3d_view.dart';

/// المجسّم المدمج بتدوير وتقريب: وضع «الأساسي» في المرآب، والبديل حين لا
/// يدعم الجهاز WebGL. يعمل على أي هاتف بلا معالج رسوميات خاص.
class Vehicle3DStage extends StatefulWidget {
  const Vehicle3DStage({
    super.key,
    required this.bodyType,
    required this.color,
    this.enabled = true,
  });

  final VehicleBodyType? bodyType;
  final Color color;
  final bool enabled;

  /// زاوية كل عرض جاهز. المقصورة غير مدعومة هنا.
  static VehiclePose? poseFor(GarageView view) => switch (view) {
        GarageView.frontThreeQuarter => const VehiclePose(),
        GarageView.front => const VehiclePose(yaw: -math.pi / 2, pitch: .1),
        GarageView.right => const VehiclePose(yaw: 0, pitch: .1),
        GarageView.left => const VehiclePose(yaw: math.pi, pitch: .1),
        GarageView.rear => const VehiclePose(yaw: math.pi / 2, pitch: .1),
        GarageView.rearThreeQuarter => const VehiclePose(yaw: .72),
        GarageView.top => const VehiclePose(pitch: VehiclePose.maxPitch),
        GarageView.interior => null,
      };

  @override
  State<Vehicle3DStage> createState() => Vehicle3DStageState();
}

class Vehicle3DStageState extends State<Vehicle3DStage>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<VehiclePose> _pose =
      ValueNotifier<VehiclePose>(const VehiclePose());
  late final AnimationController _motion;
  VoidCallback? _onMotion;
  double _startZoom = 1;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController.unbounded(vsync: this);
  }

  @override
  void dispose() {
    _motion.dispose();
    _pose.dispose();
    super.dispose();
  }

  void _stop() {
    _motion.stop();
    if (_onMotion case final listener?) _motion.removeListener(listener);
    _onMotion = null;
  }

  void _listen(VoidCallback listener) {
    _onMotion = listener;
    _motion.addListener(listener);
  }

  void _rotate(Offset delta) {
    final size = MediaQuery.sizeOf(context).shortestSide;
    final pose = _pose.value;
    // نصف دورة بعرض الشاشة تقريباً: الجهة القريبة تتبع الإصبع.
    _pose.value = pose.copyWith(
      yaw: pose.yaw + delta.dx / size * math.pi * 1.2,
      pitch: pose.pitch + delta.dy / size * 1.6,
    );
  }

  /// بعد رفع الإصبع تكمل الدوران وتهدأ، كطاولة عرض حقيقية.
  void _fling(double velocity) {
    if (AppMotion.reduced(context) || velocity.abs() < 80) return;
    final size = MediaQuery.sizeOf(context).shortestSide;
    _stop();
    _listen(() => _pose.value = _pose.value.copyWith(yaw: _motion.value));
    _motion.animateWith(FrictionSimulation(
        .06, _pose.value.yaw, velocity / size * math.pi * 1.2));
  }

  void moveTo(VehiclePose target) {
    _stop();
    final from = _pose.value;
    // أقصر طريق إلى الزاوية، لا دورات كاملة إلى الخلف.
    final turn = (target.yaw - from.yaw + math.pi) % (2 * math.pi) - math.pi;
    if (AppMotion.reduced(context)) {
      _pose.value = target;
      return;
    }
    _listen(() {
      final t = AppMotion.emphasized.transform(_motion.value.clamp(0.0, 1.0));
      _pose.value = VehiclePose(
        yaw: from.yaw + turn * t,
        pitch: from.pitch + (target.pitch - from.pitch) * t,
        zoom: from.zoom + (target.zoom - from.zoom) * t,
      );
    });
    _motion
      ..value = 0
      ..animateTo(1, duration: AppMotion.emphasis);
  }

  void _step(double direction) => moveTo(
      _pose.value.copyWith(yaw: _pose.value.yaw + direction * math.pi / 6));

  @override
  Widget build(BuildContext context) {
    final s = Vehicle3DStrings.of(context);
    final enabled = widget.enabled;
    return Semantics(
      label: s.semantics(widget.bodyType),
      hint: s.hint,
      slider: true,
      onIncrease: enabled ? () => _step(1) : null,
      onDecrease: enabled ? () => _step(-1) : null,
      child: GestureDetector(
        key: const ValueKey('vehicle-3d-stage'),
        behavior: HitTestBehavior.opaque,
        onScaleStart: !enabled
            ? null
            : (_) {
                _stop();
                _startZoom = _pose.value.zoom;
              },
        onScaleUpdate: !enabled
            ? null
            : (details) {
                if (details.pointerCount > 1) {
                  _pose.value =
                      _pose.value.copyWith(zoom: _startZoom * details.scale);
                }
                _rotate(details.focalPointDelta);
              },
        onScaleEnd: !enabled
            ? null
            : (details) {
                if (details.pointerCount == 0) {
                  _fling(details.velocity.pixelsPerSecond.dx);
                }
              },
        child: VehicleStage(
          child: ClipRect(
            child: ValueListenableBuilder<VehiclePose>(
              valueListenable: _pose,
              builder: (context, pose, _) => Vehicle3DModel(
                bodyType: widget.bodyType,
                color: widget.color,
                pose: pose,
                center: .5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
