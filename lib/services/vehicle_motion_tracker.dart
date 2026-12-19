/// يحوّل القراءات الحية الموجودة إلى حالة حركة للمجسّم.
///
/// منطق صِرف بلا مؤقتات ولا واجهة ولا طلبات OBD: يقرأ ما جمعته خدمة البيانات
/// الحية أصلاً. القراءة تصل كل ثانيتين تقريباً، والمحرّك يرسم 60 مرة في
/// الثانية، فيخرج من هنا **هدف ومدة وصول** لا موضع: السلاسة في المحرّك،
/// والصدق هنا.
library;

import 'package:flutter/foundation.dart';

import '../controllers/app_controller.dart';
import '../models/body_signals.dart';
import '../models/vehicle_health.dart' show HealthSensorKeys;

/// ما قد يُزامَن مع السيارة.
enum MotionSignal {
  speed,
  rpm,
  acceleration,
  steering,
  gear,
  brake,
  lights,
}

enum MotionSignalState {
  /// قراءة حديثة من السيارة.
  live,

  /// محسوبة من قراءات فعلية (ليست حساساً).
  calculated,

  /// السيارة ترسلها عادة، لكن لا قراءة حديثة الآن.
  waiting,

  /// لا تصل إلى التطبيق من هذه السيارة أو هذا الجهاز.
  unavailable,
}

/// لقطة من البيانات الحية لحظة القراءة.
@immutable
class VehicleMotionSample {
  const VehicleMotionSample({
    required this.connected,
    this.speedKmh,
    this.speedAt,
    this.rpm,
    this.rpmAt,
    this.refresh = const Duration(seconds: 2),
    this.steering,
    this.body,
  });

  final bool connected;
  final double? speedKmh;
  final DateTime? speedAt;
  final double? rpm;
  final DateTime? rpmAt;

  /// فترة الجمع الحالية في خدمة البيانات الحية.
  final Duration refresh;

  /// زاوية العجلات من -1 (يمين) إلى 1 (يسار). null = لا تصل: لا يوجد لها
  /// PID قياسي، ولا يقرؤها التطبيق اليوم.
  final double? steering;

  /// الأبواب والأضواء المعروفة الآن ([BodySignalService]). null = لا يصل منها
  /// شيء، والإشارة الغائبة غير معروفة وليست «مغلقة».
  final Map<BodySignal, bool>? body;

  Map<String, bool>? get lamps => bodyLamps(body);

  static VehicleMotionSample of(AppController app) {
    final speed = app.liveValue(HealthSensorKeys.speed);
    final rpm = app.liveValue(HealthSensorKeys.rpm);
    final body = app.bodySignals.states;
    return VehicleMotionSample(
      // بيانات سيارة أخرى لا تحرّك هذه المركبة.
      connected: app.connected && !app.vinMismatch,
      speedKmh: speed?.value.toDouble(),
      speedAt: speed?.updatedAt,
      rpm: rpm?.value.toDouble(),
      rpmAt: rpm?.updatedAt,
      refresh: app.liveRefreshInterval,
      body: body.isEmpty || !app.connected || app.vinMismatch ? null : body,
    );
  }
}

/// أسماء الأضواء في المجسّم. null إن لم يُعرف أي ضوء.
Map<String, bool>? bodyLamps(Map<BodySignal, bool>? body) {
  if (body == null) return null;
  final low = body[BodySignal.headlights], high = body[BodySignal.highBeam];
  final left = body[BodySignal.leftIndicator];
  final right = body[BodySignal.rightIndicator];
  final lamps = {
    if (low != null || high != null) 'head': (low ?? false) || (high ?? false),
    if (left != null) 'left': left,
    if (right != null) 'right': right,
    if (body[BodySignal.brakeLight] case final brake?) 'brake': brake,
  };
  return lamps.isEmpty ? null : lamps;
}

enum MotionMode {
  /// لا اتصال، أو لا قراءة حديثة.
  disconnected,

  /// المحرك يعمل لكن السيارة لا ترسل السرعة: لا يُدّعى أنها واقفة.
  speedUnavailable,
  parked,
  idle,
  driving,
}

@immutable
class VehicleMotion {
  const VehicleMotion({
    required this.mode,
    this.speedKmh = 0,
    this.ramp = Duration.zero,
    this.rpm,
    this.acceleration,
    this.onRoad = false,
    this.steering,
    this.body,
  });

  static const VehicleMotion none =
      VehicleMotion(mode: MotionMode.disconnected);

  final MotionMode mode;

  /// السرعة التي يتجه إليها المجسّم، ومدة الوصول إليها.
  final double speedKmh;
  final Duration ramp;
  final double? rpm;

  /// م/ث² بين آخر قراءتي سرعة (محسوب)، أو null.
  final double? acceleration;

  /// مشهد الطريق ظاهر. يبقى أثناء التوقف القصير (إشارة مرور) وبعد انقطاع
  /// مفاجئ، حتى لا يقفز المشهد ذهاباً وإياباً.
  final bool onRoad;
  final double? steering;
  final Map<BodySignal, bool>? body;

  Map<String, bool>? get lamps => bodyLamps(body);

  bool get engineRunning => mode == MotionMode.idle || (rpm ?? 0) > 0;
  bool get moving => mode == MotionMode.driving && speedKmh > 0;

  @override
  bool operator ==(Object other) =>
      other is VehicleMotion &&
      other.mode == mode &&
      other.speedKmh == speedKmh &&
      other.ramp == ramp &&
      other.rpm == rpm &&
      other.acceleration == acceleration &&
      other.onRoad == onRoad &&
      other.steering == steering &&
      mapEquals(other.body, body);

  @override
  int get hashCode => Object.hash(
      mode, speedKmh, ramp, rpm, acceleration, onRoad, steering, body?.length);
}

class VehicleMotionTracker {
  /// بدء القيادة والتوقف بحدّين مختلفين: قراءة متذبذبة حول 1 لا تبدّل المشهد.
  static const double startSpeed = 2;
  static const double stopSpeed = 1;

  static const double engineOnRpm = 400;
  static const double engineOffRpm = 200;

  /// الانتظار عند التوقف قبل العودة إلى المرآب.
  static const Duration trafficHold = Duration(seconds: 25);
  static const Duration engineOffHold = Duration(seconds: 4);
  static const Duration lostHold = Duration(seconds: 20);

  static const Duration maxRamp = Duration(milliseconds: 3200);
  static const Duration minRamp = Duration(milliseconds: 600);

  /// السيارة توقفت: المجسّم يلحق بها بسرعة ولا يكمل الدوران.
  static const Duration stopRamp = Duration(milliseconds: 900);
  static const Duration lostRamp = Duration(milliseconds: 1800);

  bool _onRoad = false;
  bool _engineOn = false;
  DateTime? _quietSince;
  double? _speed;
  DateTime? _speedAt;
  Duration _gap = const Duration(seconds: 2);
  double? _acceleration;

  void reset() {
    _onRoad = _engineOn = false;
    _quietSince = _speedAt = null;
    _speed = _acceleration = null;
    _gap = const Duration(seconds: 2);
  }

  /// بعدها تُعدّ القراءة غير صالحة لتحريك المجسّم. أقصر من حد «قديمة» العام
  /// (12 ث): سيارة توقفت فجأة لا يصح أن تبقى تجري على الشاشة.
  static Duration staleAfter(Duration refresh) {
    final limit = refresh * 2.5;
    if (limit < const Duration(seconds: 5)) return const Duration(seconds: 5);
    return limit > AppController.liveStaleAfter
        ? AppController.liveStaleAfter
        : limit;
  }

  VehicleMotion update(VehicleMotionSample sample, DateTime now) {
    bool fresh(DateTime? at) =>
        sample.connected &&
        at != null &&
        now.difference(at) <= staleAfter(sample.refresh);
    final speed = fresh(sample.speedAt) ? sample.speedKmh : null;
    final rpm = fresh(sample.rpmAt) ? sample.rpm : null;

    if (rpm == null) {
      _engineOn = false;
    } else if (rpm >= engineOnRpm) {
      _engineOn = true;
    } else if (rpm < engineOffRpm) {
      _engineOn = false;
    }

    if (speed == null) {
      _speed = _speedAt = null;
      _acceleration = null;
      return VehicleMotion(
        mode: _engineOn ? MotionMode.speedUnavailable : MotionMode.disconnected,
        ramp: lostRamp,
        rpm: rpm,
        onRoad: _hold(now, lostHold),
        steering: sample.steering,
        body: sample.body,
      );
    }

    final at = sample.speedAt!;
    if (_speedAt == null || at.isAfter(_speedAt!)) {
      final before = _speed, beforeAt = _speedAt;
      if (before != null && beforeAt != null) {
        _gap = at.difference(beforeAt);
        final seconds = _gap.inMilliseconds / 1000;
        _acceleration = seconds >= .4 && seconds <= 8
            ? (speed - before) / 3.6 / seconds
            : null;
      }
      _speed = speed;
      _speedAt = at;
    }

    final bool rolling;
    if (speed >= startSpeed || (_onRoad && speed >= stopSpeed)) {
      _onRoad = true;
      _quietSince = null;
      rolling = true;
    } else {
      rolling = false;
      _hold(now, rpm != null && !_engineOn ? engineOffHold : trafficHold);
    }

    return VehicleMotion(
      mode: rolling
          ? MotionMode.driving
          : _engineOn
              ? MotionMode.idle
              : MotionMode.parked,
      speedKmh: rolling ? speed : 0,
      ramp: rolling ? _clampRamp(_gap) : stopRamp,
      rpm: rpm,
      acceleration: rolling ? _acceleration : null,
      onRoad: _onRoad,
      steering: sample.steering,
      body: sample.body,
    );
  }

  /// يبقي مشهد الطريق حتى تنقضي [limit] منذ آخر حركة.
  bool _hold(DateTime now, Duration limit) {
    if (!_onRoad) return false;
    final since = _quietSince ??= now;
    if (now.difference(since) >= limit) {
      _onRoad = false;
      _quietSince = null;
    }
    return _onRoad;
  }

  static Duration _clampRamp(Duration value) => value < minRamp
      ? minRamp
      : value > maxRamp
          ? maxRamp
          : value;

  /// ما يصل فعلاً الآن، لعرضه على المستخدم كما هو.
  static Map<MotionSignal, MotionSignalState> signals(
    VehicleMotionSample sample,
    DateTime now, {
    required Set<int> supportedPids,
  }) {
    MotionSignalState reading(DateTime? at, int pid) {
      if (sample.connected &&
          at != null &&
          now.difference(at) <= staleAfter(sample.refresh)) {
        return MotionSignalState.live;
      }
      // قبل الاتصال لا يُعرف الدعم: «بانتظار» لا «غير مدعوم».
      return supportedPids.isEmpty || supportedPids.contains(pid)
          ? MotionSignalState.waiting
          : MotionSignalState.unavailable;
    }

    final speed = reading(sample.speedAt, 0x0D);
    return {
      MotionSignal.speed: speed,
      MotionSignal.rpm: reading(sample.rpmAt, 0x0C),
      MotionSignal.acceleration: speed == MotionSignalState.live
          ? MotionSignalState.calculated
          : speed,
      MotionSignal.steering: sample.steering == null
          ? MotionSignalState.unavailable
          : MotionSignalState.live,
      MotionSignal.gear: MotionSignalState.unavailable,
      MotionSignal.brake: sample.lamps?.containsKey('brake') ?? false
          ? MotionSignalState.live
          : MotionSignalState.unavailable,
      MotionSignal.lights: sample.lamps == null
          ? MotionSignalState.unavailable
          : MotionSignalState.live,
    };
  }
}
