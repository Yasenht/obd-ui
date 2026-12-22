/// المراقبة التلقائية: فحص أعطال كل 60 ثانية + قراءة الحساسات الحرجة.
///
/// منظِّم زمني فقط — لا يتحدث مع البلوتوث مباشرة. كل قراءة تمر عبر
/// [VehicleMonitorPort] الذي ينفذه `AppController` باستخدام الخدمات
/// الموجودة نفسها (`DiagnosticScanService`، مسار البيانات الحية، سجل الصحة)،
/// فلا يوجد نظام تشخيص ثانٍ.
///
/// الضمانات:
/// - **لا تداخل**: مؤقتات أحادية متسلسلة؛ الفحص التالي يُجدول بعد انتهاء
///   الحالي (بداية-إلى-بداية = [dtcInterval]) ولا يبدأ فحص وآخر جارٍ.
/// - **لا تعارض مع المستخدم**: إن كانت عملية حصرية جارية (فحص شامل، أمر
///   يدوي، قراءة VIN...) تُؤجَّل الدورة [busyRetry] ثم تُعاد المحاولة.
/// - **إيقاف/استئناف تلقائي**: عند فقد الاتصال أو تغيّر المركبة تتوقف
///   المؤقتات؛ [refresh] يعيد تشغيلها عند عودة الشروط.
/// - **لا سجلات مكررة**: تُحفظ جلسة جديدة فقط إن تغيّرت الأكواد أو حالاتها
///   مقارنة بآخر لقطة محفوظة للمركبة نفسها.
/// - **لا تسرّب**: [dispose] يلغي كل المؤقتات، ولا تُجدول دورة بعده.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/diagnostic_scan.dart';
import '../models/vehicle_health.dart';
import 'dtc_change_detector.dart';
import 'monitoring_settings.dart';

/// نتيجة قراءة أكواد هادئة (بلا سجل أوامر ولا رسائل واجهة).
class MonitorDtcRead {
  const MonitorDtcRead({
    required this.ok,
    this.dtcs = const <ScannedDtc>[],
    this.raw = '',
    this.error,
    this.modes = const <String>['03'],
    this.unread = const <DtcState>{},
  });

  const MonitorDtcRead.failed(String this.error)
      : ok = false,
        dtcs = const <ScannedDtc>[],
        raw = '',
        unread = const <DtcState>{},
        modes = const <String>[];

  final bool ok;
  final List<ScannedDtc> dtcs;
  final String raw;
  final String? error;

  /// الأوضاع التي قُرئت فعلاً ('03'، '07'، '0A').
  final List<String> modes;

  /// حالات سُئلت المركبة عنها ولم ترد: غيابها هنا لا يعني زوالها.
  final Set<DtcState> unread;
}

/// ما يحتاجه المنظِّم من التطبيق.
abstract interface class VehicleMonitorPort {
  /// مفتاح المركبة (`vehicle:<id>`) إن كان التشخيص ممكناً الآن (اتصال،
  /// مركبة مسجّلة مدعومة، VIN مطابق، ECU لا تُبلغ بعدم الاستجابة)، وإلا null.
  String? get monitorableVehicle;

  /// عملية حصرية يقودها المستخدم جارية — تُؤجَّل الدورة.
  bool get exclusiveOperationActive;

  /// قراءة الأكواد بهدوء (أولوية منخفضة في طابور BLE).
  Future<MonitorDtcRead> readDtcs();

  /// دورة جمع بيانات حية واحدة عبر المجمّع المركزي الوحيد (كل PIDs
  /// المدعومة بتدرّج الأولوية) وتمريرها لمسار البيانات المشترك (لوحة،
  /// تنبيهات، رحلات، خط أساس). يعيد true إن قُرئت أي قيمة.
  Future<bool> sampleSensors();

  /// تغيّرت الأكواد عن آخر لقطة للمركبة نفسها.
  Future<void> onDtcChange(
    String vehicleKey,
    DtcSnapshot? previous,
    DtcSnapshot current,
    DtcChangeSet changes,
    MonitorDtcRead read,
  );
}

class VehicleMonitor extends ChangeNotifier {
  VehicleMonitor({
    required this.port,
    required this.settings,
    this.dtcInterval = const Duration(seconds: 60),
    this.sensorInterval = const Duration(seconds: 5),
    this.busyRetry = const Duration(seconds: 5),
    this.initialDelay = const Duration(seconds: 15),
    this.sensorIntervalOf,
    this.dtcIntervalOf,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// فترة جمع متكيّفة (حسب البروتوكول والفيرموير وحالة التطبيق)؛ null =
  /// [sensorInterval] الثابتة.
  final Duration Function()? sensorIntervalOf;

  /// مثلها لفحص الأعطال؛ null = [dtcInterval] الثابتة.
  final Duration Function()? dtcIntervalOf;

  Duration get _dtcPeriod => dtcIntervalOf?.call() ?? dtcInterval;

  Duration get _sensorPeriod => sensorIntervalOf?.call() ?? sensorInterval;

  final VehicleMonitorPort port;
  final MonitoringSettings settings;
  final Duration dtcInterval;
  final Duration sensorInterval;
  final Duration busyRetry;

  /// أول فحص بعد بدء المراقبة (اتصال/إعادة اتصال/تغيير مركبة): مهلة قصيرة
  /// لاستقرار البلوتوث، ثم كل [dtcInterval]. اللقطة المحفوظة تمنع تكرار
  /// السجل إن لم يتغير شيء.
  final Duration initialDelay;
  final DateTime Function() _clock;

  Timer? _dtcTimer;
  Timer? _sensorTimer;
  bool _dtcInFlight = false;
  bool _sensorInFlight = false;
  bool _disposed = false;
  String? _vehicleKey;

  DateTime? _monitoringSince;
  DateTime? _lastDtcScanAt;
  DateTime? _nextDtcScanAt;
  DateTime? _lastSensorAt;
  DateTime? _lastChangeAt;
  DtcChangeSet? _lastChanges;
  String? _lastScanError;
  int _scansCompleted = 0;
  int _consecutiveFailures = 0;

  /// كم فحصاً متتالياً غاب فيه كل كود (انظر [holdUnconfirmed]).
  final Map<String, int> _misses = <String, int>{};
  bool _clearExpected = false;

  /// مسح المستخدم الأكواد: غيابها في الفحص التالي متوقع ولا ينتظر تأكيداً.
  void expectCleared() => _clearExpected = true;

  DateTime _now() => _clock().toUtc();

  String? get vehicleKey => _vehicleKey;
  bool get running => _vehicleKey != null;
  bool get dtcScanInProgress => _dtcInFlight;
  DateTime? get monitoringSince => _monitoringSince;
  DateTime? get lastDtcScanAt => _lastDtcScanAt;
  DateTime? get nextDtcScanAt => _nextDtcScanAt;
  DateTime? get lastSensorAt => _lastSensorAt;
  DateTime? get lastChangeAt => _lastChangeAt;
  DtcChangeSet? get lastChanges => _lastChanges;
  String? get lastScanError => _lastScanError;
  int get scansCompleted => _scansCompleted;
  int get consecutiveFailures => _consecutiveFailures;

  /// آخر دورة مراقبة ناجحة (لاشتقاق حالة "متوقفة" بصدق).
  DateTime? get lastActivityAt {
    final a = _lastDtcScanAt;
    final b = _lastSensorAt;
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  /// إعادة تقييم الشروط — يُستدعى عند تغيّر الاتصال/المركبة/التفضيلات.
  /// آمن للاستدعاء المتكرر: لا يُنشئ مؤقتاً ثانياً أبداً.
  void refresh() {
    if (_disposed) return;
    final key = port.monitorableVehicle;
    final prefs = settings.preferences;
    if (key == null || !prefs.anyMonitoring) {
      _stop();
      return;
    }
    if (_vehicleKey != key) {
      _stop(notify: false);
      _vehicleKey = key;
      _monitoringSince = _now();
      _consecutiveFailures = 0;
      _lastScanError = null;
      _misses.clear();
      _clearExpected = false;
    }
    if (prefs.autoDtcScan) {
      if (_dtcTimer == null && !_dtcInFlight) {
        _scheduleDtc(_lastDtcScanAt == null ||
                _now().difference(_lastDtcScanAt!) >= _dtcPeriod
            ? initialDelay
            : _dtcPeriod - _now().difference(_lastDtcScanAt!));
      } else if (_dtcTimer != null) {
        // قصرت الفترة (عاد المحرك أو فُتح التطبيق): لا يُنتظر الموعد البعيد.
        // بلا فحص ناجح بعد (فشل الأخير) تُحسب الفترة من الآن.
        final due = (_lastDtcScanAt ?? _now()).add(_dtcPeriod);
        if (_nextDtcScanAt!.difference(due) > busyRetry) {
          _scheduleDtc(due.difference(_now()));
        }
      }
    } else {
      _cancelDtc();
    }
    if (prefs.sensorMonitoring) {
      if (!_sensorInFlight &&
          (_sensorTimer == null ||
              _sensorDueAt!.difference(_now()) > _sensorPeriod)) {
        _scheduleSensor(_sensorPeriod);
      }
    } else {
      _sensorTimer?.cancel();
      _sensorTimer = null;
    }
    _notify();
  }

  void _stop({bool notify = true}) {
    final wasRunning = _vehicleKey != null;
    _cancelDtc();
    _sensorTimer?.cancel();
    _sensorTimer = null;
    _vehicleKey = null;
    _monitoringSince = null;
    if (wasRunning && notify) _notify();
  }

  void _cancelDtc() {
    _dtcTimer?.cancel();
    _dtcTimer = null;
    _nextDtcScanAt = null;
  }

  void _scheduleDtc(Duration delay) {
    if (_disposed || _vehicleKey == null) return;
    _dtcTimer?.cancel();
    final safe = delay.isNegative ? Duration.zero : delay;
    _nextDtcScanAt = _now().add(safe);
    _dtcTimer = Timer(safe, () => unawaited(dtcTick()));
  }

  void _scheduleSensor(Duration delay) {
    if (_disposed || _vehicleKey == null) return;
    _sensorTimer?.cancel();
    _sensorDueAt = _now().add(delay);
    _sensorTimer = Timer(delay, () => unawaited(sensorTick()));
  }

  DateTime? _sensorDueAt;

  bool _stillMonitoring(String key) =>
      !_disposed && _vehicleKey == key && port.monitorableVehicle == key;

  /// دورة فحص أعطال واحدة (عامة للاختبار).
  @visibleForTesting
  Future<void> dtcTick() async {
    // إلغاء لا إسقاط: نداء مباشر أثناء انتظار مؤقت لا يترك مؤقتاً يتيماً
    // يطلق دورة موازية بعد الإيقاف.
    _dtcTimer?.cancel();
    _dtcTimer = null;
    final key = _vehicleKey;
    if (_disposed || key == null) return;
    if (!_stillMonitoring(key) || !settings.preferences.autoDtcScan) {
      refresh();
      return;
    }
    if (_dtcInFlight) return;
    if (port.exclusiveOperationActive) {
      _scheduleDtc(busyRetry);
      return;
    }
    _dtcInFlight = true;
    _nextDtcScanAt = null;
    final started = _now();
    _notify();
    try {
      final read = await port.readDtcs();
      // انقطع الاتصال أو تغيّرت المركبة أثناء القراءة: النتيجة لا تُنسب.
      if (!_stillMonitoring(key)) return;
      if (!read.ok) {
        _lastScanError = read.error ?? 'تعذرت قراءة الأكواد.';
        _consecutiveFailures++;
        return;
      }
      final at = _now();
      _lastScanError = null;
      _consecutiveFailures = 0;
      _lastDtcScanAt = at;
      _scansCompleted++;
      final previous = await settings.snapshotFor(key);
      final current = holdUnconfirmed(
        previous,
        DtcSnapshot.fromScan(read.dtcs, at),
        unread: _clearExpected ? const <DtcState>{} : read.unread,
        misses: _misses,
        needed: _clearExpected ? 1 : 2,
      );
      _clearExpected = false;
      final changes = diffDtcSnapshots(previous, current);
      if (!_stillMonitoring(key)) return;
      if (changes.hasChanges) {
        _lastChanges = changes;
        _lastChangeAt = at;
        await port.onDtcChange(key, previous, current, changes, read);
      }
      await settings.saveSnapshot(key, current);
    } catch (error) {
      _lastScanError = '$error';
      _consecutiveFailures++;
    } finally {
      _dtcInFlight = false;
      if (_stillMonitoring(key) && settings.preferences.autoDtcScan) {
        _scheduleDtc(_dtcPeriod - _now().difference(started));
      } else if (!_disposed) {
        refresh();
      }
      _notify();
    }
  }

  /// دورة قراءة حساسات واحدة (عامة للاختبار).
  @visibleForTesting
  Future<void> sensorTick() async {
    _sensorTimer?.cancel();
    _sensorTimer = null;
    final key = _vehicleKey;
    if (_disposed || key == null) return;
    if (!_stillMonitoring(key) || !settings.preferences.sensorMonitoring) {
      refresh();
      return;
    }
    if (_sensorInFlight || port.exclusiveOperationActive) {
      _scheduleSensor(busyRetry);
      return;
    }
    _sensorInFlight = true;
    try {
      final ok = await port.sampleSensors();
      if (ok && _stillMonitoring(key)) _lastSensorAt = _now();
    } catch (error) {
      debugPrint('VehicleMonitor: sensor sample failed: $error');
    } finally {
      _sensorInFlight = false;
      if (_stillMonitoring(key) && settings.preferences.sensorMonitoring) {
        _scheduleSensor(_sensorPeriod);
      }
      _notify();
    }
  }

  /// جمع فوري (بدء الجمع التلقائي بعد الاتصال، أو طلب المستخدم) ثم يستمر
  /// الجدول المعتاد. لا يُنشئ دورة ثانية إن كانت واحدة جارية.
  void collectNow() {
    if (_disposed || _vehicleKey == null || _sensorInFlight) return;
    if (!settings.preferences.sensorMonitoring) return;
    _sensorTimer?.cancel();
    _sensorTimer = null;
    unawaited(sensorTick());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelDtc();
    _sensorTimer?.cancel();
    _sensorTimer = null;
    super.dispose();
  }
}
