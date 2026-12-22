/// نموذج ملخص الرحلة (المواصفة §14).
///
/// كل حقل غير معروف يبقى `null` — لا تُملأ قيمة مفترضة. كل رحلة انتهت
/// ببيانات كافية مكتملة ([TripSummary.completeness]) مهما كان سبب
/// انتهائها، وما نقص من قراءاتها في [TripSummary.completenessReasons].
library;

import 'dart:math' as math;

import 'trip_location.dart';

/// مدى اكتمال تسجيل الرحلة.
enum TripCompleteness { complete, partial, insufficient }

extension TripCompletenessX on TripCompleteness {
  String get label {
    switch (this) {
      case TripCompleteness.complete:
        return 'رحلة مكتملة';
      case TripCompleteness.partial:
        return 'رحلة جزئية';
      case TripCompleteness.insufficient:
        return 'بيانات غير كافية';
    }
  }

  String get explanation {
    switch (this) {
      case TripCompleteness.complete:
        return 'انتهت الرحلة وحُفظت. تُحسب القيم من القراءات المسجّلة '
            'فقط.';
      case TripCompleteness.partial:
        return 'سُجّل جزء من الرحلة فقط (فجوات في القراءات أو انقطاع اتصال '
            'أو إغلاق التطبيق) — القيم المحسوبة تخص الجزء المسجّل وقد تنقص '
            'عن الحقيقة.';
      case TripCompleteness.insufficient:
        return 'عدد القراءات أو مدة التسجيل أقل من الحد الأدنى (3 قراءات '
            'و30 ثانية) — لا تصلح لاستنتاجات عن الرحلة.';
    }
  }
}

/// سبب انتهاء تسجيل الرحلة.
enum TripEndReason {
  userStopped,
  engineOff,
  connectionLost,
  appClosed,
  unknown,

  /// فصل المستخدم الجهاز من التطبيق.
  deviceDisconnected,

  /// الجهاز متصل لكن المركبة توقفت عن الرد (المفتاح مطفأ غالباً).
  ecuConnectionLost,
}

extension TripEndReasonX on TripEndReason {
  String get label {
    switch (this) {
      case TripEndReason.userStopped:
        return 'أوقفها المستخدم';
      case TripEndReason.engineOff:
        return 'توقف المحرك';
      case TripEndReason.connectionLost:
        return 'انقطع الاتصال بالجهاز';
      case TripEndReason.appClosed:
        return 'أُغلق التطبيق أثناء التسجيل';
      case TripEndReason.unknown:
        return 'سبب غير معروف';
      case TripEndReason.deviceDisconnected:
        return 'فُصل الجهاز';
      case TripEndReason.ecuConnectionLost:
        return 'توقفت المركبة عن الرد';
    }
  }

  /// أسباب انتهاء لا تضمن أن الرحلة سُجّلت حتى نهايتها الفعلية (ملاحظة
  /// على البيانات، لا تغيّر أن الرحلة مكتملة).
  bool get impliesPartial =>
      this == TripEndReason.connectionLost ||
      this == TripEndReason.deviceDisconnected ||
      this == TripEndReason.appClosed ||
      this == TripEndReason.unknown;
}

/// ثوابت منهجية الحساب (تُخزَّن نصاً مع كل رحلة ليبقى مصدر القيمة واضحاً).
class TripMethods {
  TripMethods._();

  /// المسافة من تكامل السرعة (شبه منحرف) بين قراءتين متتاليتين.
  static const String speedIntegration = 'speed_integration';

  /// الوقود المستهلك من تكامل PID 015E (معدل استهلاك الوقود لتر/ساعة).
  static const String fuelRateIntegration = 'fuel_rate_integration';

  /// تقدير الوقود من تدفق الهواء MAF بافتراض بنزين متكافئ.
  static const String mafStoichGasoline = 'maf_stoich_gasoline';

  /// نسبة الهواء/الوقود المتكافئة المفترضة للبنزين.
  static const double gasolineAfr = 14.7;

  /// كثافة البنزين المفترضة (كغ/لتر).
  static const double gasolineDensityKgPerL = 0.745;

  static const String gpsRecordedNote =
      'من GNSS جهاز Freematics أثناء الرحلة. محفوظ على هذا الهاتف فقط.';

  static const String gpsNotRecordedNote = 'لم يُسجَّل مسار لهذه الرحلة.';

  static const String gpsUnavailableNote =
      'موقع GPS من جهاز Freematics غير متاح للتطبيق في هذا الإصدار — '
      'لم يُسجَّل أي مسار جغرافي.';
}

/// انقطاع في قراءات السرعة أثناء رحلة، والسرعتان حوله (كم/س).
class TripGap {
  const TripGap({
    required this.startMs,
    required this.endMs,
    required this.startKph,
    required this.endKph,
  });

  final int startMs;
  final int endMs;
  final double startKph;
  final double endKph;

  int get durationMs => endMs - startMs;

  List<num> toRow() => <num>[startMs, endMs, startKph, endKph];

  static List<TripGap> listFrom(Object? raw) => <TripGap>[
        if (raw is List)
          for (final row in raw)
            if (row
                case [
                  final int start,
                  final int end,
                  final num from,
                  final num to
                ] when end > start && from.isFinite && to.isFinite)
              TripGap(
                  startMs: start,
                  endMs: end,
                  startKph: from.toDouble(),
                  endKph: to.toDouble()),
      ];
}

class TripSummary {
  const TripSummary({
    required this.id,
    required this.vehicleId,
    required this.startedAt,
    this.endedAt,
    this.endReason = TripEndReason.unknown,
    required this.durationSeconds,
    this.distanceKm,
    this.distanceMethod = TripMethods.speedIntegration,
    this.estimatedDistanceKm = 0,
    this.distanceGaps = const <TripGap>[],
    this.distanceCoverageRatio = 0,
    this.averageSpeedKph,
    this.maxSpeedKph,
    this.movingSeconds = 0,
    this.idleSeconds = 0,
    this.engineRunSeconds = 0,
    this.coolantMaxC,
    this.coolantAvgC,
    this.fuelUsedL,
    this.fuelEstimateL,
    this.fuelEstimateMethod,
    this.fuelCoverageRatio,
    this.fuelType,
    this.fuelStartPct,
    this.fuelEndPct,
    this.refuelDetected = false,
    this.route,
    this.sampleCount = 0,
    this.gapCount = 0,
    this.coverageRatio = 0,
    this.dtcCodes = const <String>[],
    this.abnormalReadings = const <String>[],
    this.conditionSeconds = const <String, int>{},
    this.odometerStartKm,
    this.odometerStartSource,
    this.odometerEndKm,
    this.odometerEndSource,
    this.completeness = TripCompleteness.insufficient,
    this.completenessReasons = const <String>[],
    this.gpsAvailable = false,
    this.gpsNote = TripMethods.gpsUnavailableNote,
  });

  static const int schemaVersion = 1;

  final String id;

  /// هوية المركبة كما يستخدمها سجل الصحة (مثل `vehicle:<id>`).
  final String vehicleId;
  final DateTime startedAt;

  /// `null` يعني أن الرحلة ما زالت قيد التسجيل (معاينة حية).
  final DateTime? endedAt;
  final TripEndReason endReason;
  final int durationSeconds;

  /// المسافة: المقاسة من تكامل السرعة، ومعها [estimatedDistanceKm] إن وُجد.
  /// `null` بلا قراءات سرعة متتالية صالحة.
  final double? distanceKm;
  final String distanceMethod;

  /// الجزء المقدَّر من [distanceKm] أثناء انقطاع القراءات (لا مقاس).
  final double estimatedDistanceKm;

  /// انقطاعات لم تُقدَّر مسافتها.
  final List<TripGap> distanceGaps;

  /// أقل من 50 متراً لا يستحق علامة تقدير.
  bool get hasEstimatedDistance => estimatedDistanceKm >= 0.05;

  /// المسافة المقاسة وحدها، لما لا يقبل تقديراً (مثل معدل الوقود).
  double? get measuredDistanceKm => distanceKm == null
      ? null
      : math.max(0, distanceKm! - estimatedDistanceKm);

  /// نسبة مدة الرحلة التي غطّتها قراءات السرعة المتكاملة (0..1).
  final double distanceCoverageRatio;

  /// متوسط زمني للسرعة خلال الفترات المغطاة بقراءات السرعة (يشمل التوقفات).
  final double? averageSpeedKph;
  final double? maxSpeedKph;
  final int movingSeconds;
  final int idleSeconds;
  final int engineRunSeconds;
  final double? coolantMaxC;

  /// متوسط حسابي لقراءات حرارة سائل التبريد المستلمة.
  final double? coolantAvgC;

  /// وقود مستهلك من تكامل معدل الوقود المُبلَّغ من ECU فقط.
  final double? fuelUsedL;

  /// تقدير منخفض الثقة من MAF — يُحسب فقط إن لم يتوفر معدل الوقود.
  final double? fuelEstimateL;
  final String? fuelEstimateMethod;

  /// نسبة مدة الرحلة التي غطّتها قراءات الوقود المستخدمة (فعلية أو تقديرية).
  final double? fuelCoverageRatio;

  /// رمز نوع وقود المركبة عند بدء الرحلة (VehicleFuelType.code) إن عُرف.
  final String? fuelType;

  /// مستوى الخزان (%) من PID 012F في أول الرحلة وآخرها؛ null = لم يُقرأ.
  final double? fuelStartPct;
  final double? fuelEndPct;

  /// ارتفع مستوى الخزان أثناء الرحلة (تزوّد بالوقود).
  final bool refuelDetected;

  /// ملخص المسار المسجّل؛ null = لا مسار. الإحداثيات ليست هنا.
  final TripRouteInfo? route;
  final int sampleCount;
  final int gapCount;

  /// نسبة مدة الرحلة المغطاة بفترات بين لقطات لا تتجاوز الفجوة القصوى.
  final double coverageRatio;
  final List<String> dtcCodes;
  final List<String> abnormalReadings;

  /// ثوانٍ لكل ظرف تشغيل (مفتاح = `OperatingCondition.name`).
  final Map<String, int> conditionSeconds;
  final double? odometerStartKm;
  final String? odometerStartSource;
  final double? odometerEndKm;
  final String? odometerEndSource;
  final TripCompleteness completeness;
  final List<String> completenessReasons;
  final bool gpsAvailable;
  final String gpsNote;

  bool get isActive => endedAt == null;

  /// نسخة تحمل ملخص المسار المسجّل.
  TripSummary withRoute(TripRouteInfo? info) {
    if (info == null) return this;
    return TripSummary.fromJson(<String, dynamic>{
      ...toJson(),
      'route': info.toJson(),
      'gpsAvailable': info.isDrawable,
      'gpsNote': TripMethods.gpsRecordedNote,
    })!;
  }

  /// نسخة تضيف [km] مقدَّرة من المسار، ويتبعها عداد النهاية المحسوب.
  TripSummary withEstimatedDistance(double km, {required List<TripGap> open}) {
    final distance = (distanceKm ?? 0) + km;
    final estimated = estimatedDistanceKm + km;
    final start = odometerStartKm;
    return TripSummary.fromJson(<String, dynamic>{
      ...toJson(),
      'distanceKm': distance,
      'estimatedDistanceKm': estimated,
      'distanceGaps': [for (final gap in open) gap.toRow()],
      if (start != null && odometerEndSource == 'estimated')
        'odometerEndKm': start + distance,
      'completenessReasons': [
        for (final reason in completenessReasons)
          if (reason.startsWith(gapNotePrefix))
            gapNote(gapCount, estimatedKm: estimated, open: open.length)
          else
            reason,
      ],
    })!;
  }

  static const String gapNotePrefix = 'فجوات في القراءات';

  static String gapNote(int count,
          {required double estimatedKm, required int open}) =>
      estimatedKm < 0.05
          ? '$gapNotePrefix: $count لم تُحتسب.'
          : '$gapNotePrefix: $count، قُدّرت مسافتها بنحو '
              '${estimatedKm.toStringAsFixed(1)} كم'
              '${open == 0 ? '.' : '، وبقي $open بلا تقدير.'}';

  /// الفرق بين قراءتي العداد إن توفرتا (لا يُخلط بمسافة تكامل السرعة).
  double? get odometerDeltaKm {
    final start = odometerStartKm;
    final end = odometerEndKm;
    if (start == null || end == null || end < start) return null;
    return end - start;
  }

  bool get hasFuelEstimateOnly => fuelUsedL == null && fuelEstimateL != null;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'v': schemaVersion,
        'id': id,
        'vehicleId': vehicleId,
        'startedAt': startedAt.toUtc().toIso8601String(),
        'endedAt': endedAt?.toUtc().toIso8601String(),
        'endReason': endReason.name,
        'durationSeconds': durationSeconds,
        'distanceKm': distanceKm,
        'distanceMethod': distanceMethod,
        if (estimatedDistanceKm > 0) 'estimatedDistanceKm': estimatedDistanceKm,
        if (distanceGaps.isNotEmpty)
          'distanceGaps': [for (final gap in distanceGaps) gap.toRow()],
        'distanceCoverageRatio': distanceCoverageRatio,
        'averageSpeedKph': averageSpeedKph,
        'maxSpeedKph': maxSpeedKph,
        'movingSeconds': movingSeconds,
        'idleSeconds': idleSeconds,
        'engineRunSeconds': engineRunSeconds,
        'coolantMaxC': coolantMaxC,
        'coolantAvgC': coolantAvgC,
        'fuelUsedL': fuelUsedL,
        'fuelEstimateL': fuelEstimateL,
        'fuelEstimateMethod': fuelEstimateMethod,
        'fuelCoverageRatio': fuelCoverageRatio,
        if (fuelType != null) 'fuelType': fuelType,
        if (fuelStartPct != null) 'fuelStartPct': fuelStartPct,
        if (fuelEndPct != null) 'fuelEndPct': fuelEndPct,
        if (refuelDetected) 'refuelDetected': true,
        if (route != null) 'route': route!.toJson(),
        'sampleCount': sampleCount,
        'gapCount': gapCount,
        'coverageRatio': coverageRatio,
        'dtcCodes': dtcCodes,
        'abnormalReadings': abnormalReadings,
        'conditionSeconds': conditionSeconds,
        'odometerStartKm': odometerStartKm,
        'odometerStartSource': odometerStartSource,
        'odometerEndKm': odometerEndKm,
        'odometerEndSource': odometerEndSource,
        'completeness': completeness.name,
        'completenessReasons': completenessReasons,
        'gpsAvailable': gpsAvailable,
        'gpsNote': gpsNote,
      };

  /// يعيد `null` للمدخلات التالفة بدل رمي استثناء.
  static TripSummary? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final vehicleId = raw['vehicleId'];
    final startedAt = _date(raw['startedAt']);
    if (id is! String || id.isEmpty) return null;
    if (vehicleId is! String || vehicleId.isEmpty) return null;
    if (startedAt == null) return null;
    final duration = _int(raw['durationSeconds']);
    if (duration == null || duration < 0) return null;
    return TripSummary(
      id: id,
      vehicleId: vehicleId,
      startedAt: startedAt,
      endedAt: _date(raw['endedAt']),
      endReason: _enumByName(
          TripEndReason.values, raw['endReason'], TripEndReason.unknown),
      durationSeconds: duration,
      distanceKm: _double(raw['distanceKm']),
      distanceMethod:
          _string(raw['distanceMethod']) ?? TripMethods.speedIntegration,
      estimatedDistanceKm:
          math.max(0, _double(raw['estimatedDistanceKm']) ?? 0),
      distanceGaps: TripGap.listFrom(raw['distanceGaps']),
      distanceCoverageRatio: _ratio(raw['distanceCoverageRatio']) ?? 0,
      averageSpeedKph: _double(raw['averageSpeedKph']),
      maxSpeedKph: _double(raw['maxSpeedKph']),
      movingSeconds: _int(raw['movingSeconds']) ?? 0,
      idleSeconds: _int(raw['idleSeconds']) ?? 0,
      engineRunSeconds: _int(raw['engineRunSeconds']) ?? 0,
      coolantMaxC: _double(raw['coolantMaxC']),
      coolantAvgC: _double(raw['coolantAvgC']),
      fuelUsedL: _double(raw['fuelUsedL']),
      fuelEstimateL: _double(raw['fuelEstimateL']),
      fuelEstimateMethod: _string(raw['fuelEstimateMethod']),
      fuelCoverageRatio: _ratio(raw['fuelCoverageRatio']),
      fuelType: _string(raw['fuelType']),
      fuelStartPct: _double(raw['fuelStartPct']),
      fuelEndPct: _double(raw['fuelEndPct']),
      refuelDetected: raw['refuelDetected'] == true,
      route: TripRouteInfo.fromJson(raw['route']),
      sampleCount: _int(raw['sampleCount']) ?? 0,
      gapCount: _int(raw['gapCount']) ?? 0,
      coverageRatio: _ratio(raw['coverageRatio']) ?? 0,
      dtcCodes: _stringList(raw['dtcCodes']),
      abnormalReadings: _stringList(raw['abnormalReadings']),
      conditionSeconds: _intMap(raw['conditionSeconds']),
      odometerStartKm: _double(raw['odometerStartKm']),
      odometerStartSource: _string(raw['odometerStartSource']),
      odometerEndKm: _double(raw['odometerEndKm']),
      odometerEndSource: _string(raw['odometerEndSource']),
      completeness: _completeness(raw['completeness']),
      completenessReasons: _stringList(raw['completenessReasons']),
      gpsAvailable: raw['gpsAvailable'] == true,
      gpsNote: _string(raw['gpsNote']) ?? TripMethods.gpsUnavailableNote,
    );
  }

  /// رحلات محفوظة من إصدارات سابقة كجزئية تُعرض مكتملة كالجديدة.
  /// الافتراضي عند الغموض "غير كافية".
  static TripCompleteness _completeness(Object? raw) {
    final value = _enumByName(
        TripCompleteness.values, raw, TripCompleteness.insufficient);
    return value == TripCompleteness.partial
        ? TripCompleteness.complete
        : value;
  }

  /// في التسجيل نقص (فجوات أو انقطاع): المسافة الفعلية قد تكون أكبر.
  bool get hasMissingData =>
      completeness == TripCompleteness.partial ||
      completenessReasons.isNotEmpty;

  /// حمولة الإرسال إلى الباك إند (snake_case، القيم المجهولة `null` صراحة).
  Map<String, dynamic> toBackendPayload() => <String, dynamic>{
        'schema': 'trip_summary_v$schemaVersion',
        'trip_id': id,
        'vehicle_id': vehicleId,
        'started_at': startedAt.toUtc().toIso8601String(),
        'ended_at': endedAt?.toUtc().toIso8601String(),
        'end_reason': endReason.name,
        'duration_s': durationSeconds,
        'completeness': completeness.name,
        'completeness_reasons': completenessReasons,
        'distance': <String, dynamic>{
          'km': distanceKm,
          'method': distanceMethod,
          'coverage_ratio': distanceCoverageRatio,
        },
        'speed': <String, dynamic>{
          'average_kph': averageSpeedKph,
          'max_kph': maxSpeedKph,
        },
        'time': <String, dynamic>{
          'moving_s': movingSeconds,
          'idle_s': idleSeconds,
          'engine_run_s': engineRunSeconds,
        },
        'coolant': <String, dynamic>{
          'max_c': coolantMaxC,
          'avg_c': coolantAvgC,
        },
        'fuel': <String, dynamic>{
          'used_l': fuelUsedL,
          'used_method':
              fuelUsedL == null ? null : TripMethods.fuelRateIntegration,
          'estimate_l': fuelEstimateL,
          'estimate_method': fuelEstimateMethod,
          'estimate_confidence': fuelEstimateL == null ? null : 'low',
          'coverage_ratio': fuelCoverageRatio,
          'type': fuelType,
          'start_level_pct': fuelStartPct,
          'end_level_pct': fuelEndPct,
          'refuel_detected': refuelDetected,
        },
        'data_quality': <String, dynamic>{
          'sample_count': sampleCount,
          'gap_count': gapCount,
          'coverage_ratio': coverageRatio,
        },
        'dtc_codes': dtcCodes,
        'abnormal_readings': abnormalReadings,
        'condition_seconds': conditionSeconds,
        'odometer': <String, dynamic>{
          'start_km': odometerStartKm,
          'start_source': odometerStartSource,
          'end_km': odometerEndKm,
          'end_source': odometerEndSource,
        },
        'gps': <String, dynamic>{
          'available': gpsAvailable,
          'note': gpsNote,
          // ملخص فقط: الإحداثيات لا تُرسل ما دام الخادم بلا تحقق من
          // الملكية (TRIP_ROUTE_AND_TELEMETRY_BACKEND_REQUIREMENTS.md).
          if (route != null) ...<String, dynamic>{
            'source': route!.source,
            'point_count': route!.pointCount,
            'gap_count': route!.gapCount,
          },
        },
      };

  static DateTime? _date(Object? value) {
    if (value is! String) return null;
    return DateTime.tryParse(value)?.toUtc();
  }

  static String? _string(Object? value) =>
      value is String && value.isNotEmpty ? value : null;

  static double? _double(Object? value) {
    if (value is! num) return null;
    final result = value.toDouble();
    return result.isFinite ? result : null;
  }

  static double? _ratio(Object? value) {
    final result = _double(value);
    if (result == null) return null;
    return math.min(1.0, math.max(0.0, result));
  }

  static int? _int(Object? value) {
    if (value is int) return value;
    if (value is num && value.isFinite) return value.round();
    return null;
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const <String>[];
    return List<String>.unmodifiable(
        value.whereType<String>().where((item) => item.isNotEmpty));
  }

  static Map<String, int> _intMap(Object? value) {
    if (value is! Map) return const <String, int>{};
    return Map<String, int>.unmodifiable(<String, int>{
      for (final entry in value.entries)
        if (_int(entry.value) != null && _int(entry.value)! >= 0)
          '${entry.key}': _int(entry.value)!,
    });
  }

  static T _enumByName<T extends Enum>(
      List<T> values, Object? name, T fallback) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return fallback;
  }
}

/// مجاميع الرحلات المعروضة في الشاشة.
///
/// تُجمع المسافة من الرحلات المكتملة والجزئية فقط (تُستثنى "غير الكافية")،
/// والرحلات الجزئية قد تنقص مسافتها عن الحقيقة — لذلك يُرفق [label].
class TripTotals {
  const TripTotals({
    required this.completeCount,
    required this.partialCount,
    required this.insufficientCount,
    required this.distanceKm,
    required this.tripsWithDistance,
    required this.durationSeconds,
  });

  final int completeCount;
  final int partialCount;
  final int insufficientCount;

  /// `null` إن لم تتوفر مسافة في أي رحلة مكتملة أو جزئية.
  final double? distanceKm;
  final int tripsWithDistance;
  final int durationSeconds;

  int get countedTrips => completeCount + partialCount;

  String get label => partialCount > 0
      ? 'مجموع المسافة من $countedTrips رحلة مكتملة وجزئية — الرحلات '
          'الجزئية تُحتسب بالجزء المسجّل منها فقط.'
      : 'مجموع المسافة من $countedTrips رحلة مكتملة.';

  static TripTotals of(Iterable<TripSummary> trips) {
    var complete = 0;
    var partial = 0;
    var insufficient = 0;
    var distance = 0.0;
    var withDistance = 0;
    var duration = 0;
    for (final trip in trips) {
      if (trip.isActive) continue;
      switch (trip.completeness) {
        case TripCompleteness.complete:
          complete++;
        case TripCompleteness.partial:
          partial++;
        case TripCompleteness.insufficient:
          insufficient++;
          continue;
      }
      duration += trip.durationSeconds;
      final km = trip.distanceKm;
      if (km != null) {
        distance += km;
        withDistance++;
      }
    }
    return TripTotals(
      completeCount: complete,
      partialCount: partial,
      insufficientCount: insufficient,
      distanceKm: withDistance == 0 ? null : distance,
      tripsWithDistance: withDistance,
      durationSeconds: duration,
    );
  }
}
