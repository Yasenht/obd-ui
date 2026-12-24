/// مسجّل رحلة واحدة من اللقطات الحية (منطق صِرف بلا إدخال/إخراج).
///
/// القواعد (المواصفة §14):
/// - المسافة = تكامل شبه منحرف للسرعة (كم/س) بين قراءتين متتاليتين فقط
///   عندما لا تتجاوز الفجوة [TripRecorder.maxGap]، أو الحد الأكبر الذي
///   يمرّره المستدعي حين تكون القراءة نفسها أبطأ. الفجوات الأكبر تزيد
///   `gapCount` ولا تُكامَل: قصيرها يُقدَّر من السرعتين حوله منفصلاً عن
///   المقاس، والباقي يُحفظ في `distanceGaps` (انظر [TripGapEstimator]).
/// - الوقود المستهلك من تكامل معدل الوقود (PID 015E) فقط. إن لم يُبلِّغ
///   ECU عن معدل الوقود إطلاقاً، يُحسب تقدير منخفض الثقة من MAF بافتراض
///   بنزين متكافئ (14.7:1، كثافة 0.745 كغ/ل) ويُعلَّم كتقدير.
/// - تُنسب كل فترة بين لقطتين إلى حالة اللقطة الأولى (قاعدة النقطة اليسرى):
///   خمول = rpm>0 وسرعة ≤ 0.5، حركة = سرعة > 0.5، تشغيل = rpm>0.
/// - ظرف التشغيل من [OperatingConditionClassifier] (المصدر الوحيد للتصنيف).
library;

import 'dart:math' as math;

import '../models/live_sample.dart';
import '../models/odometer.dart';
import '../models/trip.dart';
import '../models/vehicle_health.dart';
import 'operating_condition.dart';
import 'trip_gap_estimator.dart';

class TripRecorder {
  TripRecorder({
    this.maxGap = const Duration(seconds: 10),
    this.classifier = const OperatingConditionClassifier(),
    this.minSamples = 3,
    this.minDuration = const Duration(seconds: 30),
    this.minCoverage = 0.9,
  });

  /// أقصى فارق زمني بين لقطتين يُعدّ فترة مغطاة (يُكامَل عليها).
  final Duration maxGap;
  final OperatingConditionClassifier classifier;
  final int minSamples;
  final Duration minDuration;
  final double minCoverage;

  static const double movingSpeedKph = 0.5;
  static const int maxDtcCodes = 100;
  static const int maxAbnormalReadings = 50;
  static const int maxDistanceGaps = 100;
  static const int snapshotVersion = 1;

  _TripState? _state;

  /// حالة محفوظة عند أول لقطة "محرك متوقف" ضمن سلسلة توقف متصلة — تُستعاد
  /// عند الإنهاء بسبب توقف المحرك حتى لا تُحتسب فترة التوقف ضمن الرحلة.
  _TripState? _offCheckpoint;
  int? _engineOffSinceMs;
  bool _finished = false;

  bool get isActive => _state != null && !_finished;
  bool get isFinished => _finished;
  String? get tripId => _state?.id;
  String? get vehicleId => _state?.vehicleId;

  DateTime? get startedAt => _state == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(_state!.startedAtMs, isUtc: true);

  DateTime? get lastSampleAt => _state?.lastSample?.at;
  int get sampleCount => _state?.sampleCount ?? 0;

  /// بداية سلسلة "المحرك متوقف" الحالية (rpm == 0)، أو `null`.
  DateTime? get engineOffSince => _engineOffSinceMs == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(_engineOffSinceMs!, isUtc: true);

  int get _maxGapMs => maxGap.inMilliseconds;

  // ------------------------------------------------------------------
  // دورة الحياة
  // ------------------------------------------------------------------

  void start(
    String vehicleId,
    DateTime at, {
    OdometerReading? odometer,
    String? fuelType,
    String? id,
  }) {
    if (isActive) {
      throw StateError('TripRecorder: رحلة قيد التسجيل بالفعل.');
    }
    final startMs = at.millisecondsSinceEpoch;
    _state = _TripState(
      id: id ?? _newId(startMs),
      vehicleId: vehicleId,
      startedAtMs: startMs,
    )
      ..odoStartKm = odometer?.km
      ..odoStartSource = odometer?.source.name
      ..fuelType = fuelType;
    _offCheckpoint = null;
    _engineOffSinceMs = null;
    _finished = false;
  }

  /// يضيف لقطة حية. يعيد `false` إن تُجوهلت (لا رحلة نشطة، أو قبل بداية
  /// الرحلة، أو خارج الترتيب الزمني/مكررة).
  ///
  /// [allowedGap]: الفجوة المقبولة لهذه اللقطة إن زادت على [maxGap].
  bool addSample(LiveSample sample, {Duration? allowedGap}) {
    final gapMs = math.max(_maxGapMs, allowedGap?.inMilliseconds ?? 0);
    final state = _state;
    if (state == null || _finished) return false;
    final atMs = sample.at.millisecondsSinceEpoch;
    if (atMs < state.startedAtMs) return false;
    final prev = state.lastSample;
    if (prev != null && atMs <= prev.at.millisecondsSinceEpoch) return false;

    state.sampleCount++;
    if (prev != null) {
      final dt = atMs - prev.at.millisecondsSinceEpoch;
      if (dt <= gapMs) {
        state.coveredMs += dt;
        final pRpm = _rpm(prev);
        final pSpeed = _speed(prev);
        if (pRpm != null && pRpm > 0) state.engineRunMs += dt;
        if (pSpeed != null && pSpeed > movingSpeedKph) {
          state.movingMs += dt;
        } else if (pSpeed != null && pRpm != null && pRpm > 0) {
          state.idleMs += dt;
        }
        final condition = state.lastCondition;
        if (condition != null) {
          state.conditionMs[condition] =
              (state.conditionMs[condition] ?? 0) + dt;
        }
      } else {
        state.gapCount++;
      }
    }

    final speed = _speed(sample);
    if (speed != null) {
      state.bridge(atMs, speed, gapMs);
      state.speed.add(atMs, speed, gapMs);
      state.maxSpeed =
          state.maxSpeed == null ? speed : math.max(state.maxSpeed!, speed);
    }
    final fuelRate = _bounded(sample[HealthSensorKeys.fuelRate], 0, 3300);
    if (fuelRate != null) state.fuelRate.add(atMs, fuelRate, gapMs);
    final maf = _bounded(sample[HealthSensorKeys.maf], 0, 700);
    if (maf != null) state.maf.add(atMs, maf, gapMs);
    final fuelLevel = _bounded(sample[HealthSensorKeys.fuelLevel], 0, 100);
    if (fuelLevel != null) state.addFuelLevel(fuelLevel);
    final coolant = _bounded(sample[HealthSensorKeys.coolant], -60, 250);
    if (coolant != null) {
      state.coolantMax = state.coolantMax == null
          ? coolant
          : math.max(state.coolantMax!, coolant);
      state.coolantSum += coolant;
      state.coolantCount++;
    }
    final odometer = _bounded(sample[HealthSensorKeys.odometer], 0, 1e7);
    if (odometer != null) {
      state.odoSampleFirstKm ??= odometer;
      state.odoSampleFirstAtMs ??= atMs;
      state.odoSampleLastKm = odometer;
      state.odoSampleLastAtMs = atMs;
    }

    state.lastCondition =
        classifier.classify(sample, previous: prev).condition.name;
    state.lastSample = sample;

    final rpm = _rpm(sample);
    if (rpm != null) {
      if (rpm <= 0) {
        if (_engineOffSinceMs == null) {
          _engineOffSinceMs = atMs;
          _offCheckpoint = state.copy();
        }
      } else {
        _engineOffSinceMs = null;
        _offCheckpoint = null;
      }
    }
    return true;
  }

  void addDtcCodes(List<String> codes) {
    if (!isActive) return;
    for (final target in _mutableStates) {
      for (final raw in codes) {
        final code = raw.trim().toUpperCase();
        if (code.isEmpty || target.dtcCodes.contains(code)) continue;
        if (target.dtcCodes.length >= maxDtcCodes) break;
        target.dtcCodes.add(code);
      }
    }
  }

  void addAbnormalReading(String text) {
    if (!isActive) return;
    final value = text.trim();
    if (value.isEmpty) return;
    for (final target in _mutableStates) {
      if (target.abnormal.contains(value) ||
          target.abnormal.length >= maxAbnormalReadings) {
        continue;
      }
      target.abnormal.add(value);
    }
  }

  Iterable<_TripState> get _mutableStates sync* {
    if (_state != null) yield _state!;
    if (_offCheckpoint != null) yield _offCheckpoint!;
  }

  /// `true` عندما تُبلغ [sample] عن rpm == 0 وقد استمر توقف المحرك
  /// (دون أي قراءة rpm > 0) مدة [engineOffFor] على الأقل.
  /// تُستدعى بعد [addSample] للقطة نفسها.
  bool shouldAutoEnd(
    LiveSample sample, {
    Duration engineOffFor = const Duration(seconds: 60),
  }) {
    final since = _engineOffSinceMs;
    if (!isActive || since == null) return false;
    final rpm = _rpm(sample);
    if (rpm == null || rpm > 0) return false;
    return sample.at.millisecondsSinceEpoch - since >=
        engineOffFor.inMilliseconds;
  }

  /// ملخص حي للرحلة النشطة حتى [now] (`endedAt == null`).
  TripSummary preview(DateTime now) {
    final state = _state;
    if (state == null) {
      throw StateError('TripRecorder: لا توجد رحلة.');
    }
    final lastMs = state.lastSample?.at.millisecondsSinceEpoch;
    var endMs = math.max(now.millisecondsSinceEpoch, state.startedAtMs);
    if (lastMs != null) endMs = math.max(endMs, lastMs);
    return _summarize(state, endMs, reason: null);
  }

  /// ينهي الرحلة ويعيد ملخصها النهائي.
  ///
  /// عند [TripEndReason.engineOff] مع سلسلة توقف مرصودة، تنتهي الرحلة عند
  /// أول لقطة rpm == 0 ولا تُحتسب فترة الانتظار اللاحقة.
  TripSummary stop(
    DateTime at,
    TripEndReason reason, {
    OdometerReading? odometer,
  }) {
    var state = _state;
    if (state == null || _finished) {
      throw StateError('TripRecorder: لا توجد رحلة نشطة لإنهائها.');
    }
    int endMs;
    if (reason == TripEndReason.engineOff &&
        _offCheckpoint != null &&
        _engineOffSinceMs != null) {
      state = _offCheckpoint!;
      endMs = _engineOffSinceMs!;
    } else {
      endMs = math.max(at.millisecondsSinceEpoch, state.startedAtMs);
      final lastMs = state.lastSample?.at.millisecondsSinceEpoch;
      if (lastMs != null) endMs = math.max(endMs, lastMs);
    }
    _state = state;
    _finished = true;
    _offCheckpoint = null;
    _engineOffSinceMs = null;
    return _summarize(state, endMs, reason: reason, endOdometer: odometer);
  }

  // ------------------------------------------------------------------
  // التلخيص
  // ------------------------------------------------------------------

  TripSummary _summarize(
    _TripState state,
    int endMs, {
    required TripEndReason? reason,
    OdometerReading? endOdometer,
  }) {
    final durationMs = math.max(0, endMs - state.startedAtMs);
    double ratio(int covered) =>
        durationMs <= 0 ? 0 : (covered / durationMs).clamp(0.0, 1.0);

    final speed = state.speed;
    final distanceKm = speed.coveredMs > 0 || state.estimatedKm > 0
        ? speed.integral / Duration.millisecondsPerHour + state.estimatedKm
        : null;
    final averageSpeed =
        speed.coveredMs > 0 ? speed.integral / speed.coveredMs : null;

    double? fuelUsed;
    double? fuelEstimate;
    String? fuelEstimateMethod;
    double? fuelCoverage;
    if (state.fuelRate.readings > 0) {
      // ECU يُبلغ عن معدل الوقود: لا تقدير من MAF إطلاقاً.
      if (state.fuelRate.coveredMs > 0) {
        fuelUsed = state.fuelRate.integral / Duration.millisecondsPerHour;
        fuelCoverage = ratio(state.fuelRate.coveredMs);
      }
    } else if (state.maf.readings > 0 && state.maf.coveredMs > 0) {
      final airGrams = state.maf.integral / 1000.0;
      fuelEstimate = airGrams /
          TripMethods.gasolineAfr /
          (TripMethods.gasolineDensityKgPerL * 1000.0);
      fuelEstimateMethod = TripMethods.mafStoichGasoline;
      fuelCoverage = ratio(state.maf.coveredMs);
    }

    // العداد: القيمة الصريحة أولاً، ثم قراءة ECU ضمن اللقطات إن قُرئت قرب
    // البداية/النهاية (ضمن الفجوة القصوى) — وإلا تبقى null.
    var odoStartKm = state.odoStartKm;
    var odoStartSource = state.odoStartSource;
    // قراءة ECU عند البداية أوثق من قيمة محفوظة يدوية أو تقديرية.
    if (odoStartSource != OdometerSource.ecu.name &&
        state.odoSampleFirstKm != null &&
        state.odoSampleFirstAtMs! - state.startedAtMs <= _maxGapMs) {
      odoStartKm = state.odoSampleFirstKm;
      odoStartSource = OdometerSource.ecu.name;
    }
    double? odoEndKm;
    String? odoEndSource;
    if (reason != null) {
      if (endOdometer != null) {
        odoEndKm = endOdometer.km;
        odoEndSource = endOdometer.source.name;
      } else if (state.odoSampleLastKm != null &&
          (endMs - state.odoSampleLastAtMs!).abs() <= _maxGapMs) {
        odoEndKm = state.odoSampleLastKm;
        odoEndSource = OdometerSource.ecu.name;
      } else if (odoStartKm != null && distanceKm != null) {
        // عداد البداية + مسافة الرحلة.
        odoEndKm = odoStartKm + distanceKm;
        odoEndSource = OdometerSource.estimated.name;
      }
    }

    final coverage = ratio(state.coveredMs);
    final distanceCoverage = ratio(speed.coveredMs);
    final assessment = assessCompleteness(
      sampleCount: state.sampleCount,
      durationMs: durationMs,
      gapCount: state.gapCount,
      coverageRatio: coverage,
      speedReadings: speed.readings,
      distanceCoverageRatio: distanceCoverage,
      endReason: reason,
      estimatedKm: state.estimatedKm,
      openGaps: state.gaps.length,
      stoppedBeforeEnd: (speed.lastValue ?? double.infinity) <= movingSpeedKph,
    );

    return TripSummary(
      id: state.id,
      vehicleId: state.vehicleId,
      startedAt:
          DateTime.fromMillisecondsSinceEpoch(state.startedAtMs, isUtc: true),
      endedAt: reason == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(endMs, isUtc: true),
      endReason: reason ?? TripEndReason.unknown,
      durationSeconds: (durationMs / 1000).round(),
      distanceKm: distanceKm,
      distanceMethod: TripMethods.speedIntegration,
      estimatedDistanceKm: state.estimatedKm,
      distanceGaps: List<TripGap>.unmodifiable(state.gaps),
      distanceCoverageRatio: distanceCoverage,
      averageSpeedKph: averageSpeed,
      maxSpeedKph: state.maxSpeed,
      movingSeconds: (state.movingMs / 1000).round(),
      idleSeconds: (state.idleMs / 1000).round(),
      engineRunSeconds: (state.engineRunMs / 1000).round(),
      coolantMaxC: state.coolantMax,
      coolantAvgC: state.coolantCount == 0
          ? null
          : state.coolantSum / state.coolantCount,
      fuelUsedL: fuelUsed,
      fuelEstimateL: fuelEstimate,
      fuelEstimateMethod: fuelEstimateMethod,
      fuelCoverageRatio: fuelCoverage,
      fuelType: state.fuelType,
      fuelStartPct: _TripState.median(state.fuelFirst),
      fuelEndPct: _TripState.median(state.fuelLast),
      refuelDetected: state.refuel,
      sampleCount: state.sampleCount,
      gapCount: state.gapCount,
      coverageRatio: coverage,
      dtcCodes: List<String>.unmodifiable(state.dtcCodes),
      abnormalReadings: List<String>.unmodifiable(state.abnormal),
      conditionSeconds: Map<String, int>.unmodifiable(<String, int>{
        for (final entry in state.conditionMs.entries)
          if ((entry.value / 1000).round() > 0)
            entry.key: (entry.value / 1000).round(),
      }),
      odometerStartKm: odoStartKm,
      odometerStartSource: odoStartSource,
      odometerEndKm: odoEndKm,
      odometerEndSource: odoEndSource,
      completeness: assessment.completeness,
      completenessReasons: List<String>.unmodifiable(assessment.reasons),
      gpsAvailable: false,
      gpsNote: TripMethods.gpsNotRecordedNote,
    );
  }

  /// قواعد الاكتمال:
  /// - غير كافية: أقل من [minSamples] لقطات أو مدة أقل من [minDuration].
  /// - مكتملة: غير ذلك، حتى لو انتهت بانقطاع الاتصال أو إغلاق التطبيق.
  ///   الفجوات، والتغطية < [minCoverage]، والانتهاء بانقطاع تبقى ملاحظات
  ///   في الأسباب. [endReason] == null يعني رحلة جارية (معاينة).
  TripCompletenessAssessment assessCompleteness({
    required int sampleCount,
    required int durationMs,
    required int gapCount,
    required double coverageRatio,
    required int speedReadings,
    required double distanceCoverageRatio,
    required TripEndReason? endReason,
    bool stoppedBeforeEnd = false,
    double estimatedKm = 0,
    int openGaps = 0,
  }) {
    final insufficient = <String>[
      if (sampleCount < minSamples)
        'عدد القراءات ($sampleCount) أقل من الحد الأدنى ($minSamples).',
      if (durationMs < minDuration.inMilliseconds)
        'مدة التسجيل أقل من ${minDuration.inSeconds} ثانية.',
    ];
    if (insufficient.isNotEmpty) {
      return TripCompletenessAssessment(
          TripCompleteness.insufficient, insufficient);
    }
    String pct(double value) => '${(value * 100).round()}%';
    final notes = <String>[
      if (gapCount > 0)
        TripSummary.gapNote(gapCount,
            estimatedKm: estimatedKm, open: openGaps),
      if (coverageRatio < minCoverage)
        'القراءات تغطي ${pct(coverageRatio)} فقط من مدة الرحلة.',
      if (speedReadings == 0)
        'لم تُستلم قراءات سرعة — تعذّر حساب المسافة.'
      else if (distanceCoverageRatio < minCoverage)
        'قراءات السرعة تغطي ${pct(distanceCoverageRatio)} فقط من مدة '
            'الرحلة — المسافة الفعلية قد تكون أكبر.',
      // صمت المركبة وهي متوقفة = أُطفئ المفتاح؛ وهي تتحرك = جزء مفقود.
      if (endReason != null &&
          (endReason.impliesPartial ||
              (endReason == TripEndReason.ecuConnectionLost &&
                  !stoppedBeforeEnd)))
        'انتهى التسجيل: ${endReason.label}.',
    ];
    return TripCompletenessAssessment(TripCompleteness.complete, notes);
  }

  // ------------------------------------------------------------------
  // اللقطة (Snapshot) للاستعادة بعد الإغلاق المفاجئ
  // ------------------------------------------------------------------

  Map<String, dynamic> toSnapshot() {
    final state = _state;
    if (state == null) {
      throw StateError('TripRecorder: لا توجد رحلة لأخذ لقطة منها.');
    }
    return <String, dynamic>{
      'v': snapshotVersion,
      'kind': 'trip_recorder',
      'finished': _finished,
      'maxGapMs': _maxGapMs,
      'engineOffSinceMs': _engineOffSinceMs,
      'state': state.toJson(),
      'checkpoint': _offCheckpoint?.toJson(),
    };
  }

  /// يعيد `null` إن كانت اللقطة تالفة أو بإصدار غير معروف.
  static TripRecorder? fromSnapshot(
    Object? raw, {
    Duration? maxGap,
    OperatingConditionClassifier classifier =
        const OperatingConditionClassifier(),
  }) {
    if (raw is! Map) return null;
    if (raw['v'] != snapshotVersion || raw['kind'] != 'trip_recorder') {
      return null;
    }
    final state = _TripState.fromJson(raw['state']);
    if (state == null) return null;
    final storedGap = raw['maxGapMs'];
    final recorder = TripRecorder(
      maxGap: maxGap ??
          (storedGap is int && storedGap > 0
              ? Duration(milliseconds: storedGap)
              : const Duration(seconds: 10)),
      classifier: classifier,
    );
    recorder._state = state;
    recorder._finished = raw['finished'] == true;
    final offSince = raw['engineOffSinceMs'];
    final checkpoint = _TripState.fromJson(raw['checkpoint']);
    if (offSince is int && checkpoint != null) {
      recorder._engineOffSinceMs = offSince;
      recorder._offCheckpoint = checkpoint;
    }
    return recorder;
  }

  // ------------------------------------------------------------------

  static final math.Random _random = math.Random();

  static String _newId(int startMs) {
    final suffix = _random.nextInt(1 << 30).toRadixString(36).padLeft(6, '0');
    return 'trip-${startMs.toRadixString(36)}-$suffix';
  }

  static double? _rpm(LiveSample sample) =>
      _bounded(sample[HealthSensorKeys.rpm], 0, 20000);

  static double? _speed(LiveSample sample) =>
      _bounded(sample[HealthSensorKeys.speed], 0, 300);

  /// قيمة صالحة ضمن المدى، وإلا `null` (تُعامل كقراءة غير موجودة).
  static double? _bounded(num? value, double min, double max) {
    if (value == null) return null;
    final result = value.toDouble();
    if (!result.isFinite || result < min || result > max) return null;
    return result;
  }
}

class TripCompletenessAssessment {
  const TripCompletenessAssessment(this.completeness, this.reasons);
  final TripCompleteness completeness;
  final List<String> reasons;
}

/// مُكامِل شبه منحرف لقيمة واحدة (الوحدة × مللي ثانية).
class _Integrator {
  int? lastAtMs;
  double? lastValue;
  double integral = 0;
  int coveredMs = 0;
  int readings = 0;

  void add(int atMs, double value, int maxGapMs) {
    readings++;
    final previousAt = lastAtMs;
    final previousValue = lastValue;
    if (previousAt != null && previousValue != null && atMs > previousAt) {
      final dt = atMs - previousAt;
      if (dt <= maxGapMs) {
        integral += (previousValue + value) / 2 * dt;
        coveredMs += dt;
      }
    }
    lastAtMs = atMs;
    lastValue = value;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'lastAtMs': lastAtMs,
        'lastValue': lastValue,
        'integral': integral,
        'coveredMs': coveredMs,
        'readings': readings,
      };

  static _Integrator? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final integral = raw['integral'];
    final covered = raw['coveredMs'];
    final readings = raw['readings'];
    if (integral is! num || !integral.isFinite || integral < 0) return null;
    if (covered is! int || covered < 0) return null;
    if (readings is! int || readings < 0) return null;
    final lastAt = raw['lastAtMs'];
    final lastValue = raw['lastValue'];
    return _Integrator()
      ..integral = integral.toDouble()
      ..coveredMs = covered
      ..readings = readings
      ..lastAtMs = lastAt is int ? lastAt : null
      ..lastValue =
          lastValue is num && lastValue.isFinite ? lastValue.toDouble() : null;
  }
}

/// الحالة التراكمية القابلة للتسلسل لرحلة واحدة.
class _TripState {
  _TripState({
    required this.id,
    required this.vehicleId,
    required this.startedAtMs,
  });

  final String id;
  final String vehicleId;
  final int startedAtMs;

  double? odoStartKm;
  String? odoStartSource;
  double? odoSampleFirstKm;
  int? odoSampleFirstAtMs;
  double? odoSampleLastKm;
  int? odoSampleLastAtMs;

  LiveSample? lastSample;
  String? lastCondition;
  int sampleCount = 0;
  int gapCount = 0;
  int coveredMs = 0;

  _Integrator speed = _Integrator();
  _Integrator fuelRate = _Integrator();
  _Integrator maf = _Integrator();
  double? maxSpeed;

  /// مسافة مقدَّرة لانقطاعات قصيرة، وانقطاعات بقيت بلا تقدير.
  double estimatedKm = 0;
  List<TripGap> gaps = <TripGap>[];

  /// قبل إضافة قراءة سرعة: ما بينها وبين سابقتها إن كان انقطاعاً.
  void bridge(int atMs, double kph, int gapMs) {
    final from = speed.lastAtMs, fromKph = speed.lastValue;
    if (from == null || fromKph == null || atMs - from <= gapMs) return;
    final gap = TripGap(
        startMs: from, endMs: atMs, startKph: fromKph, endKph: kph);
    final km = TripGapEstimator.fromSpeeds(gap);
    if (km != null) {
      estimatedKm += km;
    } else if (gaps.length < TripRecorder.maxDistanceGaps) {
      gaps.add(gap);
    }
  }

  int movingMs = 0;
  int idleMs = 0;
  int engineRunMs = 0;

  String? fuelType;

  /// أول وآخر قراءات مستوى الخزان: الوسيط يتجاوز اهتزاز الوقود.
  static const int _fuelWindow = 5;

  /// ارتفاع بهذا القدر فوق أدنى مستوى = تزوّد بالوقود لا اهتزاز.
  static const double _refuelRise = 8;
  List<double> fuelFirst = <double>[];
  List<double> fuelLast = <double>[];
  double? fuelMin;
  bool refuel = false;

  void addFuelLevel(double value) {
    if (fuelFirst.length < _fuelWindow) fuelFirst.add(value);
    fuelLast.add(value);
    if (fuelLast.length > _fuelWindow) fuelLast.removeAt(0);
    if (fuelLast.length < _fuelWindow) return;
    final level = median(fuelLast)!;
    final low = fuelMin;
    if (low == null || level < low) {
      fuelMin = level;
    } else if (level - low >= _refuelRise) {
      refuel = true;
    }
  }

  static double? median(List<double> values) {
    if (values.isEmpty) return null;
    final sorted = [...values]..sort();
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }

  double? coolantMax;
  double coolantSum = 0;
  int coolantCount = 0;

  Map<String, int> conditionMs = <String, int>{};
  List<String> dtcCodes = <String>[];
  List<String> abnormal = <String>[];

  _TripState copy() => _TripState.fromJson(toJson())!;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'vehicleId': vehicleId,
        'startedAtMs': startedAtMs,
        'odoStartKm': odoStartKm,
        'odoStartSource': odoStartSource,
        'odoSampleFirstKm': odoSampleFirstKm,
        'odoSampleFirstAtMs': odoSampleFirstAtMs,
        'odoSampleLastKm': odoSampleLastKm,
        'odoSampleLastAtMs': odoSampleLastAtMs,
        'lastSample': lastSample?.toJson(),
        'lastCondition': lastCondition,
        'sampleCount': sampleCount,
        'gapCount': gapCount,
        'coveredMs': coveredMs,
        'speed': speed.toJson(),
        'fuelRate': fuelRate.toJson(),
        'maf': maf.toJson(),
        'maxSpeed': maxSpeed,
        if (estimatedKm > 0) 'estimatedKm': estimatedKm,
        if (gaps.isNotEmpty) 'gaps': [for (final gap in gaps) gap.toRow()],
        if (fuelType != null) 'fuelType': fuelType,
        if (fuelFirst.isNotEmpty) 'fuelFirst': fuelFirst,
        if (fuelLast.isNotEmpty) 'fuelLast': fuelLast,
        if (fuelMin != null) 'fuelMin': fuelMin,
        if (refuel) 'refuel': true,
        'movingMs': movingMs,
        'idleMs': idleMs,
        'engineRunMs': engineRunMs,
        'coolantMax': coolantMax,
        'coolantSum': coolantSum,
        'coolantCount': coolantCount,
        'conditionMs': conditionMs,
        'dtcCodes': dtcCodes,
        'abnormal': abnormal,
      };

  static _TripState? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final vehicleId = raw['vehicleId'];
    final startedAtMs = raw['startedAtMs'];
    if (id is! String || id.isEmpty) return null;
    if (vehicleId is! String || vehicleId.isEmpty) return null;
    if (startedAtMs is! int) return null;
    final speed = _Integrator.fromJson(raw['speed']);
    final fuelRate = _Integrator.fromJson(raw['fuelRate']);
    final maf = _Integrator.fromJson(raw['maf']);
    final sampleCount = _nonNegativeInt(raw['sampleCount']);
    final gapCount = _nonNegativeInt(raw['gapCount']);
    final coveredMs = _nonNegativeInt(raw['coveredMs']);
    if (speed == null ||
        fuelRate == null ||
        maf == null ||
        sampleCount == null ||
        gapCount == null ||
        coveredMs == null) {
      return null;
    }
    final lastSampleRaw = raw['lastSample'];
    final lastSample =
        lastSampleRaw == null ? null : LiveSample.fromJson(lastSampleRaw);
    if (lastSampleRaw != null && lastSample == null) return null;
    final conditionRaw = raw['conditionMs'];
    return _TripState(id: id, vehicleId: vehicleId, startedAtMs: startedAtMs)
      ..odoStartKm = _finite(raw['odoStartKm'])
      ..odoStartSource = raw['odoStartSource'] is String
          ? raw['odoStartSource'] as String
          : null
      ..odoSampleFirstKm = _finite(raw['odoSampleFirstKm'])
      ..odoSampleFirstAtMs = raw['odoSampleFirstAtMs'] is int
          ? raw['odoSampleFirstAtMs'] as int
          : null
      ..odoSampleLastKm = _finite(raw['odoSampleLastKm'])
      ..odoSampleLastAtMs = raw['odoSampleLastAtMs'] is int
          ? raw['odoSampleLastAtMs'] as int
          : null
      ..lastSample = lastSample
      ..lastCondition =
          raw['lastCondition'] is String ? raw['lastCondition'] as String : null
      ..sampleCount = sampleCount
      ..gapCount = gapCount
      ..coveredMs = coveredMs
      ..speed = speed
      ..fuelRate = fuelRate
      ..maf = maf
      ..maxSpeed = _finite(raw['maxSpeed'])
      ..estimatedKm = math.max(0, _finite(raw['estimatedKm']) ?? 0)
      ..gaps = TripGap.listFrom(raw['gaps'])
      ..fuelType = raw['fuelType'] is String ? raw['fuelType'] as String : null
      ..fuelFirst = _finiteList(raw['fuelFirst'])
      ..fuelLast = _finiteList(raw['fuelLast'])
      ..fuelMin = _finite(raw['fuelMin'])
      ..refuel = raw['refuel'] == true
      ..movingMs = _nonNegativeInt(raw['movingMs']) ?? 0
      ..idleMs = _nonNegativeInt(raw['idleMs']) ?? 0
      ..engineRunMs = _nonNegativeInt(raw['engineRunMs']) ?? 0
      ..coolantMax = _finite(raw['coolantMax'])
      ..coolantSum = _finite(raw['coolantSum']) ?? 0
      ..coolantCount = _nonNegativeInt(raw['coolantCount']) ?? 0
      ..conditionMs = <String, int>{
        if (conditionRaw is Map)
          for (final entry in conditionRaw.entries)
            if (_nonNegativeInt(entry.value) != null)
              '${entry.key}': _nonNegativeInt(entry.value)!,
      }
      ..dtcCodes = <String>[
        if (raw['dtcCodes'] is List)
          ...(raw['dtcCodes'] as List).whereType<String>(),
      ]
      ..abnormal = <String>[
        if (raw['abnormal'] is List)
          ...(raw['abnormal'] as List).whereType<String>(),
      ];
  }

  static int? _nonNegativeInt(Object? value) =>
      value is int && value >= 0 ? value : null;

  static double? _finite(Object? value) =>
      value is num && value.isFinite ? value.toDouble() : null;

  static List<double> _finiteList(Object? value) => <double>[
        if (value is List)
          for (final item in value)
            if (_finite(item) case final double number) number,
      ];
}
