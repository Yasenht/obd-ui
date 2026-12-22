import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/trip_store.dart';
import '../models/live_sample.dart';
import '../models/odometer.dart';
import '../models/trip.dart';
import '../models/vehicle_health.dart';
import 'operating_condition.dart';
import 'trip_disconnect_handler.dart';
import 'trip_recorder.dart';

/// منسّق سجل الرحلات: يغذّي [TripRecorder] باللقطات الحية، ويحفظ الملخصات
/// ولقطة الرحلة الجارية عبر [TripStore]، ويستعيد الرحلات المقطوعة كمكتملة.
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
    this.alwaysAutoRecord = false,
    this.classifier = const OperatingConditionClassifier(),
    this.odometerLookup,
    this.fuelTypeLookup,
    this.silenceGrace = const Duration(minutes: 2),
    this.isSilenceExcused,
    this.isDeviceConnected,
    this.readInterval,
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

  /// التسجيل تلقائي دائماً: يُتجاهل أي إيقاف محفوظ من إصدار سابق.
  final bool alwaysAutoRecord;
  final OperatingConditionClassifier classifier;

  /// مصدر اختياري لقراءة العداد عند بداية/نهاية الرحلة. تُقبل القراءة فقط
  /// إن سُجّلت خلال [odometerMaxAge] من اللحظة المطلوبة (لا قيم قديمة).
  final OdometerReading? Function(String vehicleId)? odometerLookup;
  static const Duration odometerMaxAge = Duration(seconds: 60);

  /// رمز نوع وقود المركبة (يُحفظ مع الرحلة عند بدئها).
  final String? Function(String vehicleId)? fuelTypeLookup;

  /// صمت المركبة هذه المدة والجهاز متصل = فقد تواصل مؤكد يُنهي الرحلة.
  /// الأقصر (قراءات فائتة) فجوة داخلها. انقطاع الجهاز نفسه لا ينتظرها:
  /// يصل عبر [onConnectionLost].
  final Duration silenceGrace;
  final bool Function()? isSilenceExcused;

  /// هل الجهاز متصل الآن؟ يحدد سبب الانتهاء: صمت المركبة أم فقد البلوتوث.
  final bool Function()? isDeviceConnected;

  /// الفترة المقصودة بين قراءتين الآن. القراءة البطيئة عمداً (الخلفية،
  /// K-Line، الفيرموير القديم) ليست انقطاعاً، فيتبعها الحد المقبول.
  final Duration Function()? readInterval;
  static const Duration maxAllowedGap = Duration(seconds: 30);
  Duration _lastInterval = Duration.zero;

  /// قراءتان ونصف من أبطأ الفترتين: القراءة السابقة ربما جُدولت قبل الانتقال
  /// بين المقدمة والخلفية. لا يقل عن [maxGap].
  Duration _allowedGap() {
    final current = readInterval?.call() ?? Duration.zero;
    final slowest = current > _lastInterval ? current : _lastInterval;
    _lastInterval = current;
    final gap = slowest * 2.5;
    if (gap <= maxGap) return maxGap;
    return gap > maxAllowedGap ? maxAllowedGap : gap;
  }

  late final TripDisconnectHandler _disconnect = TripDisconnectHandler(
    grace: silenceGrace,
    isExcused: isSilenceExcused,
    onConfirmed: () => unawaited(_finalizeAfterSilence()),
  );

  /// يُثري ملخص الرحلة بعد حفظها وقبل الإعلان عن انتهائها (مثل المسار).
  Future<TripSummary> Function(TripSummary trip)? onFinalizing;

  /// يُستدعى بعد إنهاء كل رحلة وحفظها (بما فيها غير الكافية —
  /// الحقل `completeness` يحدد ما يُرسل للباك إند).
  void Function(TripSummary trip)? onTripCompleted;

  /// يُستدعى بعد أن يحذف المستخدم رحلة محفوظة (لا عند قصّ الأقدم آلياً).
  void Function(TripSummary trip)? onTripDeleted;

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
      // تغيّرت المركبة أثناء التسجيل: تُنهى الرحلة (سبب غير معروف).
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
      _autoRecord =
          alwaysAutoRecord || (await _store.loadAutoRecord() ?? false);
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

  /// يُنهي أي رحلة بقيت جارية من جلسة سابقة عند آخر قراءة (أُغلق التطبيق).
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
      _emitCompleted(await _enrich(summary));
    }
    if (recovered > 0) {
      warnings.add(recovered == 1
          ? 'استُعيدت رحلة انقطع تسجيلها عند إغلاق التطبيق وحُفظت في السجل.'
          : 'استُعيدت $recovered رحلات انقطع تسجيلها عند إغلاق التطبيق '
              'وحُفظت في السجل.');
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

  /// اتصال جديد بالجهاز: يُستأنف التسجيل التلقائي حتى لو أنهى المستخدم
  /// الرحلة السابقة ثم انقطع الاتصال قبل رصد توقف المحرك.
  void onDeviceConnected() => _autoStartSuppressed = false;

  void onLiveSample(LiveSample sample) {
    if (_disposed || _vehicleId == null) return;
    // جهد الجهاز وحده ليس تواصلاً مع المركبة: منفذ OBD يبقى مغذّى والمفتاح
    // مطفأ، فلا يُبقي ذلك الرحلة مفتوحة.
    if (!sample.values.keys.any((key) => key != HealthSensorKeys.battery)) {
      return;
    }
    final rpm = sample[HealthSensorKeys.rpm];
    var recorder = _recorder;
    final lastAt = recorder?.lastSampleAt;
    if (recorder != null &&
        recorder.isActive &&
        lastAt != null &&
        sample.at.difference(lastAt) >= silenceGrace &&
        _disconnect.confirmedBefore(_clock())) {
      // عاد التواصل بعد انقطاع مؤكد لم يُعالج في وقته (التطبيق معلّق).
      unawaited(_finalizeAfterSilence());
      recorder = null;
    }
    if (recorder == null || !recorder.isActive) {
      if (rpm != null && rpm <= 0) _autoStartSuppressed = false;
      if (!ready || !_autoRecord || _autoStartSuppressed) return;
      // قراءة تأخرت عن انقطاع الجهاز لا تبدأ رحلة جديدة.
      if (isDeviceConnected?.call() == false) return;
      if (rpm == null || rpm <= 0) return;
      recorder = _beginTrip(sample.at);
    }
    if (!recorder.addSample(sample, allowedGap: _allowedGap())) return;
    _disconnect.seen();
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

  /// انقطع الاتصال بالجهاز: تُنهى الرحلة الجارية عند آخر قراءة.
  ///
  /// يستدعيها التطبيق فور انقطاع الجهاز، مقصوداً كان أو مفاجئاً.
  Future<TripSummary?> onConnectionLost(
      [TripEndReason reason = TripEndReason.connectionLost]) async {
    _autoStartSuppressed = false;
    final recorder = _recorder;
    if (recorder == null || !recorder.isActive) return null;
    return _finalize(reason, at: recorder.lastSampleAt ?? _clock());
  }

  Future<TripSummary?> _finalizeAfterSilence() => onConnectionLost(
      isDeviceConnected?.call() ?? false
          ? TripEndReason.ecuConnectionLost
          : TripEndReason.connectionLost);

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
      final target = _trips.where((trip) => trip.id == tripId).firstOrNull;
      final deleted = await _store.deleteTrip(vehicleId, tripId);
      _trips = _trips.where((trip) => trip.id != tripId).toList();
      if (deleted && target != null) onTripDeleted?.call(target);
      _notify();
      return deleted;
    } catch (error) {
      _error = 'تعذّر حذف الرحلة: $error';
      _notify();
      return false;
    }
  }

  /// يحذف محلياً رحلة حذفها الخادم (جهاز آخر أو `409 TRIP_DELETED`) دون
  /// [onTripDeleted]: لا طلب حذف جديد ولا رسالة خطأ. لأي مركبة. آمن للتكرار.
  Future<bool> removeDeletedTrip(String vehicleId, String tripId) async {
    try {
      final deleted = await _store.deleteTrip(vehicleId, tripId);
      if (vehicleId == _vehicleId &&
          _trips.any((trip) => trip.id == tripId)) {
        _trips = _trips.where((trip) => trip.id != tripId).toList();
        _notify();
      }
      return deleted;
    } catch (error) {
      debugPrint('TripLogController: تعذّر حذف الرحلة $tripId: $error');
      return false;
    }
  }

  // ------------------------------------------------------------------

  TripRecorder _beginTrip(DateTime at) {
    final vehicleId = _vehicleId!;
    final recorder = TripRecorder(maxGap: maxGap, classifier: classifier)
      ..start(vehicleId, at,
          // آخر قراءة معروفة (بمصدرها): تبقى ثابتة مع الرحلة.
          odometer: odometerLookup?.call(vehicleId),
          fuelType: fuelTypeLookup?.call(vehicleId));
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
    _disconnect.stop();
    var summary =
        recorder.stop(at, reason, odometer: _endOdometer(recorder, at));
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
    summary = await _enrich(summary);
    _emitCompleted(summary);
    _notify();
    return summary;
  }

  /// الرحلة محفوظة قبل هذه الخطوة: فشلها أو انقطاعها لا يفقد شيئاً.
  Future<TripSummary> _enrich(TripSummary summary) async {
    final hook = onFinalizing;
    if (hook == null) return summary;
    try {
      final enriched = await hook(summary);
      if (identical(enriched, summary)) return summary;
      await _store.saveTrip(enriched);
      _trips = <TripSummary>[
        for (final trip in _trips) trip.id == enriched.id ? enriched : trip,
      ];
      return enriched;
    } catch (error) {
      debugPrint('TripLogController: enrich failed: $error');
      return summary;
    }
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

  /// قراءة مؤكدة حديثة أُخذت أثناء الرحلة؛ وإلا يُحسب عداد النهاية.
  OdometerReading? _endOdometer(TripRecorder recorder, DateTime at) {
    final reading = odometerLookup?.call(recorder.vehicleId!);
    if (reading == null ||
        reading.isEstimated ||
        !reading.recordedAt.isAfter(recorder.startedAt!)) {
      return null;
    }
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
    _disconnect.stop();
    // لا تُنهى الرحلة هنا: تُحفظ لقطتها وتُستعاد في التشغيل التالي.
    _persistNow();
    _disposed = true;
    super.dispose();
  }
}
