/// مزامنة عداد المسافة: يضيف مسافة كل رحلة منتهية إلى عداد مركبتها مرة
/// واحدة فقط، ويعيد الحساب عند أي قراءة مؤكدة جديدة.
///
/// القيمة المعروضة في كل الشاشات تبقى `MaintenanceCenterController
/// .currentOdometer` (المصدر الوحيد). هذه الخدمة تكتب فيه القراءة المحسوبة
/// فقط، وتحفظ في [OdometerLedger] ما يمنع التكرار:
///
/// 1. تُحفظ الرحلة المطبّقة وأثرها في كتابة واحدة (السجل أولاً).
/// 2. ثم تُكتب القراءة المحسوبة في سجل العداد.
/// 3. ثم تُضاف إلى صندوق الإرسال الموجود.
///
/// إغلاق التطبيق بين أي خطوتين لا يضاعف المسافة ولا يفقدها: الحساب من
/// القراءة المرجعية + الرحلات، فتكراره يعطي القيمة نفسها.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/odometer_ledger_store.dart';
import '../models/odometer.dart';
import '../models/odometer_ledger.dart';
import '../models/trip.dart';
import 'health_backend_api.dart';
import 'maintenance_center_controller.dart';
import 'odometer_conflict_resolver.dart';
import 'trip_odometer_update_handler.dart';

/// مدى الاعتماد على العداد المعروض.
enum OdometerReliability {
  /// لا قراءة مرجعية بعد.
  unknown,

  /// قراءة مباشرة (ECU أو لوحة العدادات) لم تُضف بعدها رحلات.
  confirmed,

  /// قراءة مؤكدة + رحلات مسجّلة.
  estimated,

  /// تقدير بعيد عن آخر قراءة مؤكدة أو مبني على رحلات جزئية.
  low,
}

/// وصل الخدمة بمركز الصيانة الموجود: يقرأ سجل العداد ويكتب القراءة المحسوبة.
/// إعادة حساب الاستحقاقات وتنبيهاتها تبقى في مركز الصيانة (عند كل كتابة).
class MaintenanceOdometerSyncHandler {
  const MaintenanceOdometerSyncHandler(this.center);

  final MaintenanceCenterController center;

  /// null = السجل غير معروف بعد (جارٍ التحميل).
  Future<List<OdometerReading>?> historyOf(String vehicleId) =>
      center.odometerHistoryFor(vehicleId);

  Future<bool> project(
    String vehicleId, {
    required DateTime since,
    required OdometerReading? estimate,
  }) =>
      center.setTripEstimate(vehicleId, since: since, estimate: estimate);

  Future<bool> insert(String vehicleId, OdometerReading reading) =>
      center.recordOdometerFor(vehicleId, reading);
}

class OdometerSynchronizationService extends ChangeNotifier {
  OdometerSynchronizationService({
    required MaintenanceCenterController maintenance,
    OdometerLedgerStore? store,
    DateTime Function()? clock,
    this.resolver = const OdometerConflictResolver(),
    this.tripHandler = const TripOdometerUpdateHandler(),
    this.onSubmit,
    this.activeTrip,
  })  : _maintenance = MaintenanceOdometerSyncHandler(maintenance),
        _store = store ?? OdometerLedgerStore(),
        _clock = clock ?? DateTime.now;

  final MaintenanceOdometerSyncHandler _maintenance;
  final OdometerLedgerStore _store;
  final DateTime Function() _clock;
  final OdometerConflictResolver resolver;
  final TripOdometerUpdateHandler tripHandler;

  /// يضيف قراءة إلى صندوق الإرسال الموجود بالمعرّف المعطى.
  final Future<void> Function(
      String vehicleId, String submissionId, OdometerReading reading)? onSubmit;

  /// الرحلة الجارية (لطرح ما قُطع منها قبل قراءة يدوية أثناءها).
  final TripSummary? Function()? activeTrip;

  static const double _epsilon = 0.0005;
  static const Duration _freshReading = Duration(minutes: 2);

  final Map<String, OdometerLedger> _ledgers = <String, OdometerLedger>{};
  Future<void> _queue = Future<void>.value();
  List<OdometerReading>? _seenHistory;
  bool _started = false;
  bool _disposed = false;

  bool get started => _started;

  /// معرّف واحد لكل مركبة للقراءة المحسوبة: الأحدث تحل محل ما لم يُرسل بعد،
  /// فلا تتراكم قراءات قديمة في الصندوق أثناء انقطاع الشبكة.
  static String estimateSubmissionId(String vehicleId) =>
      'odometer-estimate:$vehicleId';

  // ------------------------------------------------------------------
  // القراءة (للواجهة)
  // ------------------------------------------------------------------

  OdometerLedger? ledgerFor(String? vehicleId) => _ledgers[vehicleId];

  /// سجل تحديثات العداد، الأحدث أولاً (OdometerUpdateHistory).
  List<OdometerUpdateRecord> historyFor(String? vehicleId) =>
      List<OdometerUpdateRecord>.unmodifiable(
          _ledgers[vehicleId]?.history ?? const <OdometerUpdateRecord>[]);

  OdometerConflict? conflictFor(String? vehicleId) =>
      _ledgers[vehicleId]?.conflict;

  /// مسافة رحلات مسجّلة تنتظر قراءة أولى للعداد.
  double pendingTripKm(String? vehicleId) {
    final ledger = _ledgers[vehicleId];
    if (ledger == null || ledger.reference != null) return 0;
    return ledger.trips.values
        .where((trip) => !trip.removed)
        .fold(0, (sum, trip) => sum + trip.km);
  }

  /// ما أضافته رحلة إلى العداد الحالي، أو null إن لم تُعالج.
  double? countedKmOf(String vehicleId, String tripId) =>
      _ledgers[vehicleId]?.trips[tripId]?.countedKm;

  /// مجموع مسافات الرحلات المضافة فوق آخر قراءة مؤكدة.
  double accumulatedKm(String? vehicleId) => _counted(_ledgers[vehicleId])
      .fold(0, (sum, trip) => sum + trip.countedKm);

  Iterable<AppliedTrip> _counted(OdometerLedger? ledger) =>
      ledger?.trips.values.where((trip) => trip.countedKm > 0) ??
      const <AppliedTrip>[];

  OdometerReliability reliabilityOf(String? vehicleId) {
    final ledger = _ledgers[vehicleId];
    final reference = ledger?.reference;
    if (ledger == null || reference == null) return OdometerReliability.unknown;
    final counted = _counted(ledger).toList();
    if (counted.isEmpty) {
      return reference.isEstimated
          ? OdometerReliability.low
          : OdometerReliability.confirmed;
    }
    final added = counted.fold<double>(0, (sum, t) => sum + t.countedKm);
    final partialKm = counted
        .where((t) => t.partial)
        .fold<double>(0, (sum, t) => sum + t.countedKm);
    final age = _clock().toUtc().difference(reference.recordedAt);
    return added > 1500 ||
            partialKm > added / 2 ||
            age > const Duration(days: 90) ||
            reference.isEstimated
        ? OdometerReliability.low
        : OdometerReliability.estimated;
  }

  // ------------------------------------------------------------------
  // دورة الحياة
  // ------------------------------------------------------------------

  /// يبدأ متابعة سجل العداد: كل قراءة جديدة من أي شاشة تصبح مرجعاً.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    _maintenance.center.addListener(_onMaintenanceChanged);
    _onMaintenanceChanged();
  }

  void _onMaintenanceChanged() {
    final center = _maintenance.center;
    final vehicleId = center.vehicleId;
    if (vehicleId == null || center.loading) {
      _seenHistory = null;
      return;
    }
    // مركز الصيانة يُشعر بكل تغيير؛ ما يعنينا تغيّر سجل العداد فقط.
    if (identical(center.odometerHistory, _seenHistory)) return;
    _seenHistory = center.odometerHistory;
    unawaited(reconcile(vehicleId));
  }

  // ------------------------------------------------------------------
  // الرحلات
  // ------------------------------------------------------------------

  /// رحلة انتهت: تُضاف مسافتها إن كانت صالحة ولم تُحتسب. آمن للتكرار.
  Future<TripOdometerRejection?> applyTrip(TripSummary trip) async {
    final result = tripHandler.evaluate(trip, now: _clock());
    final applied = result.trip;
    if (applied == null) return result.rejection;
    await _guard(() => _applyTrips(trip.vehicleId, <AppliedTrip>[applied]));
    return null;
  }

  /// يعالج رحلات محفوظة (بعد إعادة تشغيل انقطعت أثناء المعالجة، أو رحلات
  /// قديمة قبل توفر المزامنة). ما عولج سابقاً لا يتغير.
  Future<void> catchUp(String vehicleId, Iterable<TripSummary> trips) {
    final now = _clock();
    final valid = <AppliedTrip>[
      for (final trip in trips)
        if (trip.vehicleId == vehicleId)
          if (tripHandler.evaluate(trip, now: now).trip
              case final AppliedTrip applied)
            applied,
    ];
    return _guard(() => _applyTrips(vehicleId, valid));
  }

  /// حذف المستخدم رحلة: تُطرح مسافتها إن كانت ما تزال ضمن العداد المحسوب.
  /// رحلة شملتها قراءة مؤكدة لاحقة لا تغيّر شيئاً.
  Future<void> removeTrip(TripSummary trip) async {
    final applied = tripHandler.evaluate(trip, now: _clock()).trip;
    if (applied == null) return;
    await _guard(() async {
      final ledger = await _ledger(trip.vehicleId);
      final known = ledger.trips[trip.id] ?? applied;
      if (known.removed) return;
      ledger.trips[trip.id] = known.copyWith(removed: true);
      await _reconcile(trip.vehicleId, ledger, dirty: true);
    });
  }

  Future<void> _applyTrips(String vehicleId, List<AppliedTrip> trips) async {
    final ledger = await _ledger(vehicleId);
    final dirty = _putTrips(ledger, trips);
    await _reconcile(vehicleId, ledger, dirty: dirty);
  }

  bool _putTrips(OdometerLedger ledger, List<AppliedTrip> trips) {
    var dirty = false;
    for (final trip in trips) {
      final known = ledger.trips[trip.id];
      if (known != null &&
          (known.removed ||
              known.sameInputs(trip) ||
              // نسخة هذا الجهاز من الرحلة هي المرجع.
              (trip.fromBackend && !known.fromBackend))) {
        continue;
      }
      final offset = ledger.openTripOffset;
      final open = offset != null && offset.tripId == trip.id ? offset : null;
      ledger.trips[trip.id] = trip.copyWith(
        countedKm: known?.countedKm,
        referenceOffsetKm: known?.referenceOffsetKm ?? open?.km,
        referenceOffsetAt: known?.referenceOffsetAt ?? open?.at,
      );
      if (open != null) ledger.openTripOffset = null;
      dirty = true;
    }
    return dirty;
  }

  // ------------------------------------------------------------------
  // القراءات
  // ------------------------------------------------------------------

  /// هل تُسجَّل قراءة ECU التلقائية للمركبة المحمّلة؟ قراءة أقل من العداد
  /// المؤكد لا تُسجَّل، ويظهر تعارض ينتظر قرار المستخدم.
  bool acceptAutomaticReading(OdometerReading reading) {
    final center = _maintenance.center;
    final vehicleId = center.vehicleId;
    if (vehicleId == null) return true;
    // السجل لم يُحمَّل بعد: الكتابة الآن قد تطمس المحفوظ.
    if (center.loading) return false;
    final reference = resolver.referenceOf(center.odometerHistory);
    final decision = resolver.automaticReading(reading, reference: reference);
    if (decision == OdometerReadingDecision.conflict) {
      unawaited(_guard(() async {
        final ledger = await _ledger(vehicleId);
        if (_noteConflict(vehicleId, ledger,
            OdometerConflict(reading: reading, trusted: reference!))) {
          await _save(vehicleId, ledger);
        }
      }));
    }
    return decision == OdometerReadingDecision.accept;
  }

  /// يدمج قراءات ورحلات من الخادم (أجهزة أخرى) دون أن تطمس قراءات موثوقة.
  Future<void> mergeRemote(
    String vehicleId, {
    List<OdometerReading> readings = const <OdometerReading>[],
    List<Map<String, dynamic>> trips = const <Map<String, dynamic>>[],
  }) =>
      _guard(() async {
        final ledger = await _ledger(vehicleId);
        final now = _clock();
        var dirty = _putTrips(ledger, <AppliedTrip>[
          for (final raw in trips)
            if (tripHandler.fromBackend(raw, vehicleId: vehicleId, now: now)
                case final AppliedTrip trip)
              trip,
        ]);
        final sorted = [...readings]
          ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
        final imported = <OdometerReading>[];
        for (final reading in sorted) {
          final history = await _maintenance.historyOf(vehicleId);
          if (history == null) break;
          final verdict = resolver.remoteReading(reading, history, now: now);
          switch (verdict.decision) {
            case OdometerReadingDecision.accept:
              if (await _maintenance.insert(vehicleId, reading)) {
                imported.add(reading);
              }
            case OdometerReadingDecision.conflict:
              if (_noteConflict(
                  vehicleId,
                  ledger,
                  OdometerConflict(
                    reading: reading,
                    trusted: verdict.against!,
                    fromBackend: true,
                  ))) {
                dirty = true;
              }
            case OdometerReadingDecision.duplicate:
            case OdometerReadingDecision.invalid:
              break;
          }
        }
        await _reconcile(vehicleId, ledger, dirty: dirty, imported: imported);
      });

  bool _noteConflict(
      String vehicleId, OdometerLedger ledger, OdometerConflict conflict) {
    if (ledger.conflict != null ||
        ledger.resolvedConflicts.contains(conflict.signature)) {
      return false;
    }
    ledger
      ..conflict = conflict
      ..addHistory(OdometerUpdateRecord(
        vehicleId: vehicleId,
        previousKm: conflict.trusted.km,
        km: conflict.reading.km,
        cause: OdometerUpdateCause.conflict,
        source: conflict.reading.source,
        at: _clock().toUtc(),
      ));
    return true;
  }

  /// يعتمد القيمة الحالية ويتجاهل القراءة المتعارضة (لا تظهر مرة أخرى).
  Future<void> keepCurrent(String vehicleId) => _guard(() async {
        final ledger = await _ledger(vehicleId);
        if (_resolveConflict(ledger)) await _save(vehicleId, ledger);
      });

  bool _resolveConflict(OdometerLedger ledger) {
    final conflict = ledger.conflict;
    if (conflict == null) return false;
    ledger
      ..conflict = null
      ..resolvedConflicts.add(conflict.signature);
    while (ledger.resolvedConflicts.length > 50) {
      ledger.resolvedConflicts.remove(ledger.resolvedConflicts.first);
    }
    return true;
  }

  // ------------------------------------------------------------------
  // الحساب
  // ------------------------------------------------------------------

  /// يعيد حساب عداد المركبة من قراءاتها ورحلاتها (آمن للتكرار).
  Future<void> reconcile(String vehicleId) => _guard(() async {
        await _reconcile(vehicleId, await _ledger(vehicleId));
      });

  Future<void> _reconcile(
    String vehicleId,
    OdometerLedger ledger, {
    bool dirty = false,
    List<OdometerReading> imported = const <OdometerReading>[],
  }) async {
    final history = await _maintenance.historyOf(vehicleId);
    if (history == null) {
      // الرحلة محفوظة الآن؛ يُكمَل الحساب عند انتهاء تحميل السجل.
      if (dirty) await _save(vehicleId, ledger);
      return;
    }
    final reference = resolver.referenceOf(history);
    if (reference == null) {
      if (ledger.reference != null || ledger.currentKm != null) {
        ledger
          ..reference = null
          ..currentKm = null;
        for (final trip in ledger.trips.values.toList()) {
          ledger.trips[trip.id] = trip.copyWith(countedKm: 0);
        }
        dirty = true;
      }
      if (dirty) await _save(vehicleId, ledger);
      return;
    }

    final contributions =
        resolver.contributions(reference, ledger.trips.values);
    double next(AppliedTrip trip) => contributions[trip.id] ?? 0;
    bool unchanged(AppliedTrip trip) =>
        (next(trip) - trip.countedKm).abs() < _epsilon;

    final now = _clock().toUtc();
    final referenceChanged = !reference.sameAs(ledger.reference);
    final ecuProgress = referenceChanged &&
        _isEcuProgress(ledger, reference) &&
        ledger.trips.values.every(unchanged);
    OdometerReading? submitReference;
    var running = reference.km +
        ledger.trips.values.fold<double>(0, (sum, t) => sum + t.countedKm);

    if (referenceChanged && !ecuProgress) {
      var kept = 0.0;
      for (final trip in ledger.trips.values.toList()) {
        final keep = next(trip) < trip.countedKm ? next(trip) : trip.countedKm;
        kept += keep;
        ledger.trips[trip.id] = trip.copyWith(countedKm: keep);
      }
      running = reference.km + kept;
      _recordReference(vehicleId, ledger, reference, running, now, imported);
      if (reference.source == OdometerSource.manual &&
          !imported.any(reference.sameAs)) {
        submitReference = reference;
      }
      _captureOpenTrip(vehicleId, ledger, reference, now);
      dirty = true;
    }
    ledger.reference = reference;

    var tripsChanged = false;
    final sorted = ledger.trips.values.toList()
      ..sort(OdometerConflictResolver.compareTrips);
    for (final trip in sorted) {
      if (unchanged(trip)) continue;
      final after = running + next(trip) - trip.countedKm;
      ledger
        ..trips[trip.id] = trip.copyWith(countedKm: next(trip))
        ..addHistory(OdometerUpdateRecord(
          vehicleId: vehicleId,
          previousKm: running,
          km: after,
          cause: trip.removed
              ? OdometerUpdateCause.tripRemoved
              : trip.countedKm == 0
                  ? OdometerUpdateCause.trip
                  : OdometerUpdateCause.tripEdited,
          source: OdometerSource.estimated,
          at: now,
          tripId: trip.id,
          submissionId: estimateSubmissionId(vehicleId),
        ));
      running = after;
      tripsChanged = true;
    }

    final estimate = _estimate(reference, ledger, contributions);
    ledger.currentKm = estimate?.km ?? reference.km;
    if (tripsChanged) {
      ledger.needsSubmit = estimate != null;
      dirty = true;
    }
    // السجل أولاً: إن انقطع التطبيق بعده تُكتب القراءة عند التشغيل التالي.
    if (dirty) await _save(vehicleId, ledger);
    await _maintenance.project(vehicleId,
        since: reference.recordedAt, estimate: estimate);

    final submit = onSubmit;
    if (submit == null) return;
    if (submitReference != null) {
      await submit(
          vehicleId,
          HealthBackendApi.odometerIdempotencyKey(vehicleId, submitReference),
          submitReference);
    }
    if (ledger.needsSubmit && estimate != null) {
      await submit(vehicleId, estimateSubmissionId(vehicleId), estimate);
      ledger.needsSubmit = false;
      await _save(vehicleId, ledger);
    }
  }

  OdometerReading? _estimate(
    OdometerReading reference,
    OdometerLedger ledger,
    Map<String, double> contributions,
  ) {
    if (contributions.isEmpty) return null;
    var km = reference.km;
    AppliedTrip? last;
    for (final entry in contributions.entries) {
      km += entry.value;
      final trip = ledger.trips[entry.key]!;
      if (last == null || trip.endedAt.isAfter(last.endedAt)) last = trip;
    }
    return OdometerReading(
      km: km,
      source: OdometerSource.estimated,
      recordedAt: last!.endedAt,
      note: '${OdometerReading.tripAccumulatedNote}:${last.id}',
    );
  }

  /// قراءات ECU الحية تتوالى كل ثوانٍ: تقدّم أقل من كيلومتر لا يستحق سطراً
  /// في السجل ولا كتابة.
  bool _isEcuProgress(OdometerLedger ledger, OdometerReading reference) {
    if (reference.source != OdometerSource.ecu || ledger.history.isEmpty) {
      return false;
    }
    final last = ledger.history.first;
    return ledger.reference?.source == OdometerSource.ecu &&
        last.cause == OdometerUpdateCause.ecu &&
        (reference.km - last.km).abs() < 1;
  }

  void _recordReference(
    String vehicleId,
    OdometerLedger ledger,
    OdometerReading reference,
    double km,
    DateTime now,
    List<OdometerReading> imported,
  ) {
    final cause = imported.any(reference.sameAs)
        ? OdometerUpdateCause.backendSync
        : ledger.currentKm == null
            ? OdometerUpdateCause.initial
            : reference.source == OdometerSource.ecu
                ? OdometerUpdateCause.ecu
                : OdometerUpdateCause.manual;
    final manual = reference.source == OdometerSource.manual;
    var previousKm = ledger.currentKm;
    // قراءات ECU في اليوم نفسه سطر واحد يتحدّث.
    if (cause == OdometerUpdateCause.ecu && ledger.history.isNotEmpty) {
      final last = ledger.history.first;
      if (last.cause == OdometerUpdateCause.ecu &&
          now.difference(last.at) < const Duration(hours: 12)) {
        previousKm = last.previousKm;
        ledger.history.removeAt(0);
      }
    }
    ledger.addHistory(OdometerUpdateRecord(
      vehicleId: vehicleId,
      previousKm: previousKm,
      km: km,
      cause: cause,
      source: reference.source,
      at: now,
      reason: manual ? reference.note : '',
      submissionId: manual
          ? HealthBackendApi.odometerIdempotencyKey(vehicleId, reference)
          : null,
    ));
    if (manual) {
      ledger.lastManualAt = reference.recordedAt;
      _resolveConflict(ledger);
    } else if (ledger.conflict?.fromBackend == false) {
      ledger.conflict = null;
    }
    if (reference.source == OdometerSource.ecu) {
      ledger.resolvedConflicts.remove('local|${OdometerSource.ecu.name}');
    }
  }

  /// قراءة يدوية أثناء رحلة جارية تشمل ما قُطع منها حتى الآن.
  void _captureOpenTrip(
    String vehicleId,
    OdometerLedger ledger,
    OdometerReading reference,
    DateTime now,
  ) {
    final trip = activeTrip?.call();
    final km = trip?.distanceKm;
    if (trip == null ||
        km == null ||
        trip.vehicleId != vehicleId ||
        reference.source != OdometerSource.manual ||
        trip.startedAt.isAfter(reference.recordedAt) ||
        now.difference(reference.recordedAt).abs() > _freshReading) {
      return;
    }
    ledger.openTripOffset = (tripId: trip.id, km: km, at: reference.recordedAt);
  }

  // ------------------------------------------------------------------
  // التخزين
  // ------------------------------------------------------------------

  Future<OdometerLedger> _ledger(String vehicleId) async =>
      _ledgers[vehicleId] ??= await _store.load(vehicleId);

  Future<void> _save(String vehicleId, OdometerLedger ledger) async {
    ledger.prune();
    await _store.save(vehicleId, ledger);
  }

  /// يُسلسل كل العمليات: لا قراءتان متداخلتان للسجل نفسه. عند الفشل تُهمل
  /// النسخة في الذاكرة ويُقرأ المحفوظ من جديد (لا أثر لتعديل لم يُحفظ).
  Future<void> _guard(Future<void> Function() action) {
    final run = _queue.then((_) async {
      if (_disposed) return;
      try {
        await action();
      } catch (error, stack) {
        _ledgers.clear();
        debugPrint('OdometerSynchronizationService: $error\n$stack');
      }
      if (!_disposed) notifyListeners();
    });
    _queue = run;
    return run;
  }

  @override
  void dispose() {
    _disposed = true;
    if (_started) _maintenance.center.removeListener(_onMaintenanceChanged);
    super.dispose();
  }
}
