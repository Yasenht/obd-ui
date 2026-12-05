import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/trip_store.dart';
import '../models/live_sample.dart';
import '../models/odometer.dart';
import '../models/trip.dart';
import '../models/vehicle_health.dart';
import 'operating_condition.dart';
import 'trip_recorder.dart';

/// منسّق سجل الرحلات: يغذّي [TripRecorder] باللقطات الحية، ويحفظ الملخصات
/// ولقطة الرحلة الجارية عبر [TripStore]، ويستعيد الرحلات المقطوعة كجزئية.
///
/// التوصيل المطلوب من التطبيق:
/// - [load] عند تغيّر المركبة المختارة (بهوية سجل الصحة `vehicle:<id>`).
/// - [onLiveSample] لكل لقطة حية مقروءة فعلاً.
/// - [onConnectionLost] عند انقطاع BLE.
/// - [onDtcCodes] بعد كل قراءة أكواد أعطال ناجحة.
/// - [flush] عند انتقال التطبيق للخلفية.
class TripLogController extends ChangeNotifier {
  TripLogController({
    required TripStore store,
    DateTime Function()? clock,
    this.maxGap = const Duration(seconds: 10),
    this.engineOffFor = const Duration(seconds: 60),
    this.persistEvery = const Duration(seconds: 15),
    this.autoRecordDefault = false,
    this.classifier = const OperatingConditionClassifier(),
    this.odometerLookup,
  })  : _store = store,
        _clock = clock ?? DateTime.now;

  final TripStore _store;
  final DateTime Function() _clock;

  /// أقصى فجوة بين لقطتين تُحتسب فترة مغطاة.
  final Duration maxGap;

  /// مدة توقف المحرك المستمر (rpm == 0) لإنهاء الرحلة تلقائياً.
  final Duration engineOffFor;

  /// أقل فاصل بين حفظَين للقطة الرحلة الجارية.
  final Duration persistEvery;
  final bool autoRecordDefault;
  final OperatingConditionClassifier classifier;

  /// مصدر اختياري لقراءة العداد عند بداية/نهاية الرحلة. تُقبل القراءة فقط
  /// إن سُجّلت خلال [odometerMaxAge] من اللحظة المطلوبة (لا قيم قديمة).
  final OdometerReading? Function(String vehicleId)? odometerLookup;
  static const Duration odometerMaxAge = Duration(seconds: 60);

  /// يُستدعى بعد إنهاء كل رحلة وحفظها (بما فيها الجزئية وغير الكافية —
  /// الحقل `completeness` يحدد ما يُرسل للباك إند).
  void Function(TripSummary trip)? onTripCompleted;

  String? _vehicleId;
  bool _loading = false;
  bool _loaded = false;
  bool _recoveryDone = false;
  String? _error;
  String? _warning;
  bool _autoRecord = false;
  List<TripSummary> _trips = const <TripSummary>[];
  TripRecorder? _recorder;
  TripSummary? _activePreview;
  bool _autoStartSuppressed = false;
  DateTime? _lastPersistAt;
  int _loadToken = 0;
  bool _disposed = false;

  String? get vehicleId => _vehicleId;
  bool get loading => _loading;
  bool get loaded => _loaded;
  String? get error => _error;
  String? get warning => _warning;
  bool get autoRecord => _autoRecord;
  bool get isRecording => _recorder?.isActive ?? false;

  /// معاينة حية للرحلة الجارية (`endedAt == null`)، أو `null`.
  TripSummary? get activeTrip => _activePreview;

  /// وقت آخر لقطة قُبلت في الرحلة الجارية.
  DateTime? get lastSampleAt => _recorder?.lastSampleAt;

  /// الرحلات المحفوظة للمركبة الحالية، الأحدث أولاً.
  List<TripSummary> get trips => _trips;

  TripTotals get totals => TripTotals.of(_trips);

  /// جاهز لبدء الرحلات: مركبة محددة وانتهت استعادة الرحلات المقطوعة.
  bool get ready => _vehicleId != null && _recoveryDone;

  /// الساعة المستخدمة في الحساب (للعرض الحي المتسق مع الاختبارات).
  DateTime now() => _clock();

  // ------------------------------------------------------------------
  // التحميل والاستعادة
  // ------------------------------------------------------------------

  Future<void> load(String? vehicleId) async {
    final token = ++_loadToken;
    final active = _recorder;
    if (active != null && active.isActive && active.vehicleId != vehicleId) {
      // تغيّرت المركبة أثناء التسجيل: تُنهى الرحلة كجزئية (سبب غير معروف).
      await _finalize(TripEndReason.unknown,
          at: active.lastSampleAt ?? _clock());
    }
    final changed = vehicleId != _vehicleId;
    _vehicleId = vehicleId;
    if (changed) {
      _trips = const <TripSummary>[];
      _loaded = false;
      _autoStartSuppressed = false;
    }
    _loading = true;
    _error = null;
    _notify();
    final warnings = <String>[];
    try {
      final storedAuto = await _store.loadAutoRecord();
      _autoRecord = storedAuto ?? autoRecordDefault;
      if (!_recoveryDone) {
        await _recoverInterrupted(warnings);
        _recoveryDone = true;
      }
      if (token != _loadToken) return;
      if (vehicleId == null) {
        _loaded = true;
        return;
      }
      final result = await _store.loadTrips(vehicleId);
      if (token != _loadToken) return;
      final pending = _activePreview;
      _trips = result.trips;
      if (pending != null) {
        _trips = _trips.where((trip) => trip.id != pending.id).toList();
      }
      final storeWarning = result.warning;
      if (storeWarning != null) warnings.add(storeWarning);
      _loaded = true;
    } catch (error) {
      if (token == _loadToken) _error = 'تعذّر تحميل سجل الرحلات: $error';
    } finally {
      // الاستعادة تُعد منتهية حتى عند الفشل كي لا تتعطل الرحلات الجديدة.
      _recoveryDone = true;
      if (token == _loadToken) {
        _loading = false;
        if (warnings.isNotEmpty) _warning = warnings.join('\n');
      }
      _notify();
    }
  }

  /// يُنهي أي رحلة بقيت جارية من جلسة سابقة كرحلة جزئية (أُغلق التطبيق).
  Future<void> _recoverInterrupted(List<String> warnings) async {
    final ids = await _store.inProgressVehicleIds();
    var recovered = 0;
    for (final id in ids) {
      final load = await _store.loadInProgress(id);
      if (load.corrupted) {
        warnings.add('تعذّرت قراءة رحلة جارية محفوظة من جلسة سابقة — '
            'حُفظت نسخة احتياطية منها.');
        continue;
      }
      final snapshot = load.snapshot;
      if (snapshot == null) {
        await _store.clearInProgress(id);
        continue;
      }
      final recorder = TripRecorder.fromSnapshot(snapshot,
          maxGap: maxGap, classifier: classifier);
      if (recorder == null || !recorder.isActive) {
        await _store.quarantineInProgress(id);
        warnings.add('تعذّرت استعادة رحلة جارية من جلسة سابقة — '
            'حُفظت نسخة احتياطية منها.');
        continue;
      }
      // نهاية الرحلة المستعادة = آخر لقطة مرصودة (لا يُفترض ما بعدها).
      final summary = recorder.stop(
        recorder.lastSampleAt ?? recorder.startedAt!,
        TripEndReason.appClosed,
      );
      await Future.wait<void>(<Future<void>>[
        _store.saveTrip(summary),
        _store.clearInProgress(id),
      ]);
      recovered++;
      _emitCompleted(summary);
    }
    if (recovered > 0) {
      warnings.add(recovered == 1
          ? 'استُعيدت رحلة انقطع تسجيلها عند إغلاق التطبيق وحُفظت كرحلة جزئية.'
          : 'استُعيدت $recovered رحلات انقطع تسجيلها عند إغلاق التطبيق '
              'وحُفظت كرحلات جزئية.');
    }
  }

  // ------------------------------------------------------------------
  // الإعدادات
  // ------------------------------------------------------------------

  Future<void> setAutoRecord(bool value) async {
    if (_autoRecord == value) return;
    _autoRecord = value;
    _autoStartSuppressed = false;
    _notify();
    try {
      await _store.saveAutoRecord(value);
    } catch (error) {
      _error = 'تعذّر حفظ إعداد التسجيل التلقائي: $error';
      _notify();
    }
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  void clearWarning() {
    if (_warning == null) return;
    _warning = null;
    _notify();
  }

  // ------------------------------------------------------------------
  // التسجيل
  // ------------------------------------------------------------------

  /// يبدأ رحلة يدوياً الآن. يعيد `false` إن لا مركبة أو رحلة جارية بالفعل.
  bool startTrip() {
    if (_disposed || !ready || isRecording) return false;
    _beginTrip(_clock());
    _notify();
    return true;
  }

  /// يوقف الرحلة الجارية بطلب المستخدم.
  Future<TripSummary?> stopTrip() async {
    if (!isRecording) return null;
    // لا تُبدأ رحلة تلقائية جديدة فوراً والمحرك ما زال يعمل — حتى يُرصد
    // توقف المحرك أو ينقطع الاتصال.
    _autoStartSuppressed = true;
    return _finalize(TripEndReason.userStopped, at: _clock());
  }

  void onLiveSample(LiveSample sample) {
    if (_disposed || _vehicleId == null) return;
    final rpm = sample[HealthSensorKeys.rpm];
    var recorder = _recorder;
    if (recorder == null || !recorder.isActive) {
      if (rpm != null && rpm <= 0) _autoStartSuppressed = false;
      if (!ready || !_autoRecord || _autoStartSuppressed) return;
      if (rpm == null || rpm <= 0) return;
      recorder = _beginTrip(sample.at);
    }
    if (!recorder.addSample(sample)) return;
    if (_autoRecord &&
        recorder.shouldAutoEnd(sample, engineOffFor: engineOffFor)) {
      unawaited(_finalize(TripEndReason.engineOff, at: sample.at));
      return;
    }
    _refreshPreview();
    _maybePersist();
    _notify();
  }

  void onDtcCodes(List<String> codes) {
    final recorder = _recorder;
    if (_disposed || recorder == null || !recorder.isActive) return;
    if (codes.isEmpty) return;
    recorder.addDtcCodes(codes);
    _refreshPreview();
    _persistNow();
    _notify();
  }

  /// قراءة غير طبيعية رصدها محرك التحليل أثناء الرحلة (نص عربي جاهز للعرض).
  void onAbnormalReading(String description) {
    final recorder = _recorder;
    if (_disposed || recorder == null || !recorder.isActive) return;
    recorder.addAbnormalReading(description);
    _refreshPreview();
    _persistNow();
    _notify();
  }

  /// انقطع الاتصال بالجهاز: تُنهى الرحلة الجارية كجزئية.
  Future<TripSummary?> onConnectionLost() async {
    _autoStartSuppressed = false;
    final recorder = _recorder;
    if (recorder == null || !recorder.isActive) return null;
    return _finalize(TripEndReason.connectionLost,
        at: recorder.lastSampleAt ?? _clock());
  }

  /// يحفظ لقطة الرحلة الجارية فوراً (مثلاً عند انتقال التطبيق للخلفية).
  Future<void> flush() async {
    final recorder = _recorder;
    if (recorder == null || !recorder.isActive) return;
    _lastPersistAt = _clock();
    try {
      await _store.saveInProgress(recorder.vehicleId!, recorder.toSnapshot());
    } catch (error) {
      _error = 'تعذّر حفظ حالة الرحلة الجارية: $error';
      _notify();
    }
  }

  Future<bool> deleteTrip(String tripId) async {
    final vehicleId = _vehicleId;
    if (vehicleId == null) return false;
    try {
      final deleted = await _store.deleteTrip(vehicleId, tripId);
      _trips = _trips.where((trip) => trip.id != tripId).toList();
      _notify();
      return deleted;
    } catch (error) {
      _error = 'تعذّر حذف الرحلة: $error';
      _notify();
      return false;
    }
  }

  // ------------------------------------------------------------------

  TripRecorder _beginTrip(DateTime at) {
    final vehicleId = _vehicleId!;
    final recorder = TripRecorder(maxGap: maxGap, classifier: classifier)
      ..start(vehicleId, at, odometer: _freshOdometer(vehicleId, at));
    _recorder = recorder;
    _lastPersistAt = null;
    _refreshPreview();
    _persistNow();
    return recorder;
  }

  Future<TripSummary> _finalize(TripEndReason reason,
      {required DateTime at}) async {
    final recorder = _recorder!;
    final vehicleId = recorder.vehicleId!;
    _recorder = null;
    _activePreview = null;
    final summary =
        recorder.stop(at, reason, odometer: _freshOdometer(vehicleId, at));
    if (summary.vehicleId == _vehicleId) {
      _trips = <TripSummary>[
        summary,
        ..._trips.where((trip) => trip.id != summary.id),
      ];
    }
    _notify();
    try {
      // يُدرج الطلبان في طابور المخزن معاً قبل أي انتظار، كي لا تُمسح لقطة
      // رحلة جديدة تبدأ أثناء الحفظ.
      await Future.wait<void>(<Future<void>>[
        _store.saveTrip(summary),
        _store.clearInProgress(vehicleId),
      ]);
    } catch (error) {
      _error = 'تعذّر حفظ الرحلة: $error';
    }
    _emitCompleted(summary);
    _notify();
    return summary;
  }

  void _emitCompleted(TripSummary summary) {
    final callback = onTripCompleted;
    if (callback == null) return;
    try {
      callback(summary);
    } catch (error) {
      _error = 'تعذّر تمرير الرحلة للإرسال: $error';
    }
  }

  OdometerReading? _freshOdometer(String vehicleId, DateTime at) {
    final lookup = odometerLookup;
    if (lookup == null) return null;
    final reading = lookup(vehicleId);
    if (reading == null) return null;
    final age = at.difference(reading.recordedAt).abs();
    return age <= odometerMaxAge ? reading : null;
  }

  void _refreshPreview() {
    final recorder = _recorder;
    _activePreview = recorder != null && recorder.isActive
        ? recorder.preview(_clock())
        : null;
  }

  void _maybePersist() {
    final last = _lastPersistAt;
    if (last == null || _clock().difference(last) >= persistEvery) {
      _persistNow();
    }
  }

  void _persistNow() {
    final recorder = _recorder;
    if (recorder == null || !recorder.isActive) return;
    _lastPersistAt = _clock();
    _store
        .saveInProgress(recorder.vehicleId!, recorder.toSnapshot())
        .catchError((Object error) {
      _error = 'تعذّر حفظ حالة الرحلة الجارية: $error';
      _notify();
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    // لا تُنهى الرحلة هنا: تُحفظ لقطتها وتُستعاد كجزئية في التشغيل التالي.
    _persistNow();
    _disposed = true;
    super.dispose();
  }
}
