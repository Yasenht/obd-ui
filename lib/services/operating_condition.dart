/// تصنيف ظروف التشغيل لكل لقطة حية.
///
/// خط الأساس (Baseline) والمقارنات يجب ألا تخلط قراءات من ظروف مختلفة
/// (تشغيل بارد مقابل سير ثابت مثلاً). هذا المصنّف هو المصدر الوحيد لهذا
/// التصنيف في التطبيق — تستخدمه سجلات الرحلات وجامع خط الأساس معاً.
///
/// العتبات هنا عتبات تصنيف للظرف (وليست حدوداً "طبيعية" لقيم الحساسات)،
/// وقابلة للضبط عبر [OperatingConditionThresholds].
library;

import '../models/live_sample.dart';
import '../models/vehicle_health.dart';

enum OperatingCondition {
  engineOff,
  coldStart,
  warmUp,
  idle,
  cruise,
  acceleration,
  deceleration,
  highLoad,
  unknown,
}

extension OperatingConditionX on OperatingCondition {
  String get label {
    switch (this) {
      case OperatingCondition.engineOff:
        return 'المحرك متوقف';
      case OperatingCondition.coldStart:
        return 'تشغيل بارد';
      case OperatingCondition.warmUp:
        return 'إحماء المحرك';
      case OperatingCondition.idle:
        return 'دوران خامل';
      case OperatingCondition.cruise:
        return 'سير بسرعة ثابتة';
      case OperatingCondition.acceleration:
        return 'تسارع';
      case OperatingCondition.deceleration:
        return 'تباطؤ';
      case OperatingCondition.highLoad:
        return 'حمل مرتفع';
      case OperatingCondition.unknown:
        return 'غير محدد';
    }
  }

  /// الظروف المستقرة التي تصلح مرجعاً لخط الأساس.
  bool get baselineEligible =>
      this == OperatingCondition.idle ||
      this == OperatingCondition.cruise ||
      this == OperatingCondition.warmUp ||
      this == OperatingCondition.coldStart ||
      this == OperatingCondition.highLoad;
}

/// نطاق حرارة الهواء الخارجي (بُعد ثانوي يُرفق بالتصنيف إن توفرت القراءة).
enum AmbientBand { cold, mild, hot, unknown }

extension AmbientBandX on AmbientBand {
  String get label {
    switch (this) {
      case AmbientBand.cold:
        return 'طقس بارد';
      case AmbientBand.mild:
        return 'طقس معتدل';
      case AmbientBand.hot:
        return 'طقس حار';
      case AmbientBand.unknown:
        return 'حرارة خارجية غير معروفة';
    }
  }
}

class OperatingConditionThresholds {
  const OperatingConditionThresholds({
    this.coldCoolantC = 40,
    this.warmCoolantC = 70,
    this.idleMaxRpm = 1200,
    this.cruiseMinKph = 20,
    this.accelMps2 = 1.0,
    this.highLoadPct = 70,
    this.highThrottlePct = 60,
    this.ambientColdC = 5,
    this.ambientHotC = 30,
    this.maxDeltaSeconds = 10,
  });

  final double coldCoolantC;
  final double warmCoolantC;
  final double idleMaxRpm;
  final double cruiseMinKph;
  final double accelMps2;
  final double highLoadPct;
  final double highThrottlePct;
  final double ambientColdC;
  final double ambientHotC;

  /// أقصى فارق زمني بين لقطتين يُسمح فيه بحساب التسارع.
  final double maxDeltaSeconds;
}

class OperatingConditionResult {
  const OperatingConditionResult(this.condition, this.ambient);
  final OperatingCondition condition;
  final AmbientBand ambient;
}

class OperatingConditionClassifier {
  const OperatingConditionClassifier([
    this.thresholds = const OperatingConditionThresholds(),
  ]);

  final OperatingConditionThresholds thresholds;

  OperatingConditionResult classify(LiveSample current, {LiveSample? previous}) {
    return OperatingConditionResult(
      _condition(current, previous),
      _ambient(current[HealthSensorKeys.ambientAir]),
    );
  }

  OperatingCondition _condition(LiveSample current, LiveSample? previous) {
    final t = thresholds;
    final rpm = current[HealthSensorKeys.rpm];
    final speed = current[HealthSensorKeys.speed];
    final coolant = current[HealthSensorKeys.coolant];
    final load = current[HealthSensorKeys.engineLoad];
    final throttle = current[HealthSensorKeys.throttle];

    if (rpm == null) return OperatingCondition.unknown;
    if (rpm <= 0) return OperatingCondition.engineOff;

    // حرارة المحرك أولاً: البارد/الإحماء ظرفان مستقلان عن السرعة.
    if (coolant != null && coolant < t.coldCoolantC) {
      return OperatingCondition.coldStart;
    }
    if (coolant != null && coolant < t.warmCoolantC) {
      return OperatingCondition.warmUp;
    }

    if ((load != null && load >= t.highLoadPct) ||
        (throttle != null && throttle >= t.highThrottlePct)) {
      return OperatingCondition.highLoad;
    }

    if (speed == null) {
      // بلا سرعة لا يمكن التمييز بين الخمول والسير.
      return OperatingCondition.unknown;
    }

    if (speed <= 0.5 && rpm <= t.idleMaxRpm) return OperatingCondition.idle;

    final accel = _acceleration(current, previous);
    if (accel != null) {
      if (accel >= t.accelMps2) return OperatingCondition.acceleration;
      if (accel <= -t.accelMps2) return OperatingCondition.deceleration;
    }
    if (speed >= t.cruiseMinKph && accel != null) {
      return OperatingCondition.cruise;
    }
    return OperatingCondition.unknown;
  }

  /// التسارع بوحدة م/ث² من فرق سرعتين متتاليتين، أو null إن لم يُحسب بثقة.
  double? _acceleration(LiveSample current, LiveSample? previous) {
    if (previous == null) return null;
    final v1 = current[HealthSensorKeys.speed];
    final v0 = previous[HealthSensorKeys.speed];
    if (v1 == null || v0 == null) return null;
    final dt = current.at.difference(previous.at).inMilliseconds / 1000.0;
    if (dt <= 0 || dt > thresholds.maxDeltaSeconds) return null;
    return ((v1 - v0) / 3.6) / dt;
  }

  AmbientBand _ambient(num? ambient) {
    if (ambient == null) return AmbientBand.unknown;
    if (ambient < thresholds.ambientColdC) return AmbientBand.cold;
    if (ambient > thresholds.ambientHotC) return AmbientBand.hot;
    return AmbientBand.mild;
  }
}
