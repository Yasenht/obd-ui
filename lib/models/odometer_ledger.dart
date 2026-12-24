/// سجل مزامنة العداد لمركبة واحدة: الرحلات المطبّقة وسجل التحديثات.
///
/// العداد المعروض يبقى في سجل قراءات مركز الصيانة (المصدر الوحيد). هذا السجل
/// يحفظ فقط ما يلزم لحسابه دون تكرار: مسافة كل رحلة بمعرّفها، وأثر كل تغيير.
library;

import 'odometer.dart';

/// رحلة سُجّلت مسافتها في عداد المركبة (أو تنتظر قراءة مرجعية).
class AppliedTrip {
  const AppliedTrip({
    required this.id,
    required this.km,
    required this.startedAt,
    required this.endedAt,
    this.partial = false,
    this.fromBackend = false,
    this.removed = false,
    this.countedKm = 0,
  });

  final String id;

  /// مسافة الرحلة كاملة (كم، بلا تقريب).
  final double km;
  final DateTime startedAt;
  final DateTime endedAt;

  /// سُجّل جزء من الرحلة فقط: المسافة الفعلية قد تكون أكبر.
  final bool partial;

  /// وصلت من الخادم (سجّلها جهاز آخر).
  final bool fromBackend;

  /// حُذفت من سجل الرحلات: تبقى هنا بمسافتها (الحذف لا يغيّر العداد)
  /// وكعلامة حتى لا تُضاف من جديد.
  final bool removed;

  /// ما أضافته إلى العداد الحالي (0 إن شملتها القراءة المرجعية).
  final double countedKm;

  AppliedTrip copyWith({
    bool? removed,
    double? countedKm,
    bool? fromBackend,
  }) =>
      AppliedTrip(
        id: id,
        km: km,
        startedAt: startedAt,
        endedAt: endedAt,
        partial: partial,
        fromBackend: fromBackend ?? this.fromBackend,
        removed: removed ?? this.removed,
        countedKm: countedKm ?? this.countedKm,
      );

  /// المدخلات نفسها (دون [countedKm] المحسوب): لا حاجة لإعادة المعالجة.
  bool sameInputs(AppliedTrip other) =>
      other.id == id &&
      (other.km - km).abs() < 0.0005 &&
      other.startedAt.isAtSameMomentAs(startedAt) &&
      other.endedAt.isAtSameMomentAs(endedAt) &&
      other.partial == partial;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'km': km,
        'startedAt': startedAt.toUtc().toIso8601String(),
        'endedAt': endedAt.toUtc().toIso8601String(),
        if (partial) 'partial': true,
        if (fromBackend) 'fromBackend': true,
        if (removed) 'removed': true,
        if (countedKm != 0) 'countedKm': countedKm,
      };

  static AppliedTrip? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final km = _km(raw['km']);
    final start = _date(raw['startedAt']);
    final end = _date(raw['endedAt']);
    if (id is! String || id.isEmpty) return null;
    if (km == null || start == null || end == null) return null;
    return AppliedTrip(
      id: id,
      km: km,
      startedAt: start,
      endedAt: end,
      partial: raw['partial'] == true,
      fromBackend: raw['fromBackend'] == true,
      removed: raw['removed'] == true,
      countedKm: _km(raw['countedKm']) ?? 0,
    );
  }
}

/// حالة مزامنة العداد مع الخادم.
enum OdometerSyncState { none, synced, pending, failed, conflict }

/// سبب تغيّر العداد.
enum OdometerUpdateCause {
  /// أول قراءة معروفة للمركبة.
  initial,
  manual,
  ecu,
  trip,
  tripEdited,
  tripRemoved,

  /// قراءة وصلت من الخادم (تحتفظ بمصدرها الأصلي في [OdometerUpdateRecord.source]).
  backendSync,

  /// قراءة متعارضة لم تُطبَّق.
  conflict;

  static OdometerUpdateCause? byName(Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

/// سطر في سجل تحديثات العداد (OdometerUpdateHistory).
class OdometerUpdateRecord {
  const OdometerUpdateRecord({
    required this.vehicleId,
    required this.km,
    required this.cause,
    required this.source,
    required this.at,
    this.previousKm,
    this.tripId,
    this.reason = '',
    this.submissionId,
    this.warning,
  });

  final String vehicleId;

  /// القراءة بعد التحديث (في [OdometerUpdateCause.conflict]: القراءة المرفوضة).
  final double km;
  final double? previousKm;
  final OdometerUpdateCause cause;
  final OdometerSource source;
  final DateTime at;
  final String? tripId;

  /// سبب التصحيح اليدوي كما اختاره المستخدم.
  final String reason;

  /// معرّف عنصر صندوق الإرسال (لعرض حالة المزامنة)، أو null إن لم يُرسل.
  final String? submissionId;

  /// تحذير أعاده الخادم عند قبول القراءة (مثل [kOdometerDecreasedWarning]).
  final String? warning;

  OdometerUpdateRecord withWarning(String? value) => OdometerUpdateRecord(
        vehicleId: vehicleId,
        km: km,
        previousKm: previousKm,
        cause: cause,
        source: source,
        at: at,
        tripId: tripId,
        reason: reason,
        submissionId: submissionId,
        warning: value,
      );

  double? get differenceKm => previousKm == null ? null : km - previousKm!;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'vehicleId': vehicleId,
        'km': km,
        if (previousKm != null) 'previousKm': previousKm,
        'cause': cause.name,
        'source': source.name,
        'at': at.toUtc().toIso8601String(),
        if (tripId != null) 'tripId': tripId,
        if (reason.isNotEmpty) 'reason': reason,
        if (submissionId != null) 'submissionId': submissionId,
        if (warning != null) 'warning': warning,
      };

  static OdometerUpdateRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final vehicleId = raw['vehicleId'];
    final km = _km(raw['km']);
    final cause = OdometerUpdateCause.byName(raw['cause']);
    final at = _date(raw['at']);
    if (vehicleId is! String || km == null || cause == null || at == null) {
      return null;
    }
    return OdometerUpdateRecord(
      vehicleId: vehicleId,
      km: km,
      previousKm: _km(raw['previousKm']),
      cause: cause,
      source: OdometerSource.values.firstWhere(
          (item) => item.name == raw['source'],
          orElse: () => OdometerSource.estimated),
      at: at,
      tripId: raw['tripId'] is String ? raw['tripId'] as String : null,
      reason: raw['reason'] is String ? raw['reason'] as String : '',
      submissionId:
          raw['submissionId'] is String ? raw['submissionId'] as String : null,
      warning: raw['warning'] is String ? raw['warning'] as String : null,
    );
  }
}

/// قراءة لم تُطبَّق لأنها تناقض قراءة موثوقة؛ تنتظر قرار المستخدم.
class OdometerConflict {
  const OdometerConflict({
    required this.reading,
    required this.trusted,
    this.fromBackend = false,
  });

  final OdometerReading reading;
  final OdometerReading trusted;
  final bool fromBackend;

  /// هوية التعارض: لا يُعاد تسجيله ولا إظهاره بعد حلّه.
  ///
  /// قراءة الجهاز المباشرة المتعارضة تتكرر مع كل دورة، فلها هوية واحدة.
  String get signature => fromBackend
      ? 'backend|${reading.source.name}|${reading.km.round()}|'
          '${reading.recordedAt.toUtc().toIso8601String()}'
      : 'local|${reading.source.name}';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'reading': reading.toJson(),
        'trusted': trusted.toJson(),
        if (fromBackend) 'fromBackend': true,
      };

  static OdometerConflict? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final reading = OdometerReading.fromJson(raw['reading']);
    final trusted = OdometerReading.fromJson(raw['trusted']);
    if (reading == null || trusted == null) return null;
    return OdometerConflict(
      reading: reading,
      trusted: trusted,
      fromBackend: raw['fromBackend'] == true,
    );
  }
}

/// حالة العداد لمركبة واحدة — تُحفظ كلها بكتابة واحدة (ذرّية).
class OdometerLedger {
  OdometerLedger({
    Map<String, AppliedTrip>? trips,
    List<OdometerUpdateRecord>? history,
    this.reference,
    this.currentKm,
    this.conflict,
    Set<String>? resolvedConflicts,
    this.lastManualAt,
    this.needsSubmit = false,
    this.tripsCursor,
    this.server,
  })  : trips = trips ?? <String, AppliedTrip>{},
        history = history ?? <OdometerUpdateRecord>[],
        resolvedConflicts = resolvedConflicts ?? <String>{};

  static const int schemaVersion = 1;
  static const int maxHistory = 200;

  /// حد الرحلات المحفوظة التي شملتها قراءة مؤكدة (غير المشمولة لا تُقص).
  static const int maxCoveredTrips = 400;

  final Map<String, AppliedTrip> trips;

  /// الأحدث أولاً.
  final List<OdometerUpdateRecord> history;

  /// آخر قراءة مؤكدة (ECU/يدوية) بُني عليها العداد.
  OdometerReading? reference;

  /// آخر قيمة محسوبة للعداد.
  double? currentKm;
  OdometerConflict? conflict;
  final Set<String> resolvedConflicts;
  DateTime? lastManualAt;

  /// أكبر `received_at` وصل من `GET .../trips?since=` (وقت الخادم كما أرسله،
  /// لا ساعة الجهاز). يُحفظ مع أثر الرحلات نفسها في الكتابة ذاتها.
  String? tripsCursor;

  /// آخر قيمة للعداد حسبها الخادم، أو null.
  ServerOdometer? server;

  /// تغيّر العداد ولم يُضف بعد إلى صندوق الإرسال (إغلاق مفاجئ بين الخطوتين).
  bool needsSubmit;

  void addHistory(OdometerUpdateRecord record) {
    history.insert(0, record);
    if (history.length > maxHistory) {
      history.removeRange(maxHistory, history.length);
    }
  }

  /// يقص أقدم الرحلات التي لم تعد تؤثر في العداد: رحلة انتهت قبل القراءة
  /// المرجعية تُستبعد بتاريخها حتى لو أُعيدت معالجتها.
  void prune() {
    final at = reference?.recordedAt;
    if (at == null || trips.length <= maxCoveredTrips) return;
    final covered = trips.values
        .where((trip) => trip.countedKm == 0 && !trip.endedAt.isAfter(at))
        .toList()
      ..sort((a, b) => a.endedAt.compareTo(b.endedAt));
    for (final trip in covered) {
      if (trips.length <= maxCoveredTrips) break;
      trips.remove(trip.id);
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'v': schemaVersion,
        'trips': <Map<String, dynamic>>[
          for (final trip in trips.values) trip.toJson(),
        ],
        'history': <Map<String, dynamic>>[
          for (final record in history) record.toJson(),
        ],
        if (reference != null) 'reference': reference!.toJson(),
        if (currentKm != null) 'currentKm': currentKm,
        if (conflict != null) 'conflict': conflict!.toJson(),
        if (resolvedConflicts.isNotEmpty)
          'resolvedConflicts': resolvedConflicts.toList(),
        if (lastManualAt != null)
          'lastManualAt': lastManualAt!.toUtc().toIso8601String(),
        if (needsSubmit) 'needsSubmit': true,
        if (tripsCursor != null) 'tripsCursor': tripsCursor,
        if (server != null) 'server': server!.toJson(),
      };

  /// null إن كان الشكل غير معروف (يُحفظ الخام احتياطياً في المخزن).
  static OdometerLedger? fromJson(Object? raw) {
    if (raw is! Map || raw['v'] != schemaVersion) return null;
    final trips = raw['trips'];
    final history = raw['history'];
    if (trips is! List || history is! List) return null;
    final resolved = raw['resolvedConflicts'];
    return OdometerLedger(
      trips: <String, AppliedTrip>{
        for (final entry in trips)
          if (AppliedTrip.fromJson(entry) case final AppliedTrip trip)
            trip.id: trip,
      },
      history: <OdometerUpdateRecord>[
        for (final entry in history)
          if (OdometerUpdateRecord.fromJson(entry)
              case final OdometerUpdateRecord record)
            record,
      ],
      reference: OdometerReading.fromJson(raw['reference']),
      currentKm: _km(raw['currentKm']),
      conflict: OdometerConflict.fromJson(raw['conflict']),
      resolvedConflicts: <String>{
        if (resolved is List) ...resolved.whereType<String>(),
      },
      lastManualAt: _date(raw['lastManualAt']),
      needsSubmit: raw['needsSubmit'] == true,
      tripsCursor:
          raw['tripsCursor'] is String ? raw['tripsCursor'] as String : null,
      server: ServerOdometer.fromJson(raw['server']),
    );
  }
}

double? _km(Object? raw) =>
    raw is num && raw.isFinite && raw >= 0 ? raw.toDouble() : null;

DateTime? _date(Object? raw) =>
    raw is String ? DateTime.tryParse(raw)?.toUtc() : null;
