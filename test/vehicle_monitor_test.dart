import 'dart:async';

import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/monitoring.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/dtc_change_detector.dart';
import 'package:drive_scope/services/monitoring_settings.dart';
import 'package:drive_scope/services/vehicle_monitor.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// منفذ وهمي يسجّل كل قراءة ويتحكم في الشروط.
class _FakePort implements VehicleMonitorPort {
  String? vehicle = 'vehicle:1';
  bool exclusive = false;
  Duration readDelay = Duration.zero;
  List<ScannedDtc> dtcs = const <ScannedDtc>[];
  bool readOk = true;
  int reads = 0;
  int activeReads = 0;
  int maxConcurrentReads = 0;
  int samples = 0;
  final List<DtcChangeSet> changes = <DtcChangeSet>[];

  /// يُستدعى أثناء القراءة (لمحاكاة تغيّر المركبة/انقطاع أثناء الفحص).
  void Function()? duringRead;

  @override
  String? get monitorableVehicle => vehicle;
  @override
  bool get exclusiveOperationActive => exclusive;

  @override
  Future<MonitorDtcRead> readDtcs() async {
    reads++;
    activeReads++;
    if (activeReads > maxConcurrentReads) maxConcurrentReads = activeReads;
    try {
      if (readDelay > Duration.zero) await Future<void>.delayed(readDelay);
      duringRead?.call();
      return readOk
          ? MonitorDtcRead(ok: true, dtcs: dtcs, raw: 'raw')
          : const MonitorDtcRead.failed('NO DATA');
    } finally {
      activeReads--;
    }
  }

  @override
  Future<bool> sampleSensors() async {
    samples++;
    return true;
  }

  @override
  Future<void> onDtcChange(String vehicleKey, DtcSnapshot? previous,
      DtcSnapshot current, DtcChangeSet changes, MonitorDtcRead read) async {
    this.changes.add(changes);
  }
}

ScannedDtc _dtc(String code, [DtcState state = DtcState.stored]) =>
    ScannedDtc(code: code, state: state, sourceMode: '03');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  /// يجهّز المنظِّم داخل FakeAsync بعد تحميل الإعدادات.
  (VehicleMonitor, _FakePort, MonitoringSettings) build(FakeAsync async,
      {MonitoringPreferences prefs = const MonitoringPreferences()}) {
    final settings = MonitoringSettings();
    unawaited(settings.load());
    async.flushMicrotasks();
    unawaited(settings.update(prefs));
    async.flushMicrotasks();
    final port = _FakePort();
    final monitor = VehicleMonitor(
      port: port,
      settings: settings,
      clock: () => DateTime.utc(2026, 12, 1).add(async.elapsed),
    );
    return (monitor, port, settings);
  }

  test('scans every 60 seconds, start-to-start, while monitorable', () {
    fakeAsync((async) {
      final (monitor, port, _) = build(async,
          prefs: const MonitoringPreferences(sensorMonitoring: false));
      monitor.refresh();
      async.elapse(const Duration(seconds: 14));
      expect(port.reads, 0, reason: 'short settle delay before the first scan');
      async.elapse(const Duration(seconds: 1));
      expect(port.reads, 1);
      async.elapse(const Duration(seconds: 59));
      expect(port.reads, 1);
      async.elapse(const Duration(seconds: 1));
      expect(port.reads, 2, reason: 'then every 60 seconds');
      async.elapse(const Duration(minutes: 3));
      expect(port.reads, 5);
      expect(monitor.scansCompleted, 5);
      monitor.dispose();
    });
  });

  test('DS-38: المحرك متوقف يبطئ الفحص، وعودته لا تنتظر الموعد البعيد', () {
    fakeAsync((async) {
      final settings = MonitoringSettings();
      unawaited(settings.load());
      async.flushMicrotasks();
      final port = _FakePort();
      var idle = false;
      final monitor = VehicleMonitor(
        port: port,
        settings: settings,
        clock: () => DateTime.utc(2026, 12, 1).add(async.elapsed),
        dtcIntervalOf: () =>
            idle ? const Duration(minutes: 10) : const Duration(minutes: 1),
        sensorIntervalOf: () => Duration(seconds: idle ? 15 : 5),
      );
      monitor.refresh();
      async.elapse(const Duration(seconds: 15));
      expect(port.reads, 1);
      idle = true;
      async.elapse(const Duration(minutes: 1)); // الموعد المجدول من قبل.
      expect(port.reads, 2);
      final samples = port.samples;
      async.elapse(const Duration(minutes: 5));
      expect(port.reads, 2);
      expect(port.samples - samples, 20, reason: 'كل 15 ثانية');

      idle = false;
      monitor.refresh();
      async.elapse(const Duration(seconds: 5));
      expect(port.reads, 3);
      expect(port.samples - samples, 21);
      async.elapse(const Duration(minutes: 1));
      expect(port.reads, 4);
      monitor.dispose();
    });
  });

  test('never overlaps: a slow read delays the next scan', () {
    fakeAsync((async) {
      final (monitor, port, _) = build(async,
          prefs: const MonitoringPreferences(sensorMonitoring: false));
      port.readDelay = const Duration(seconds: 90);
      monitor.refresh();
      monitor.refresh(); // استدعاء مكرر لا يُنشئ مؤقتاً ثانياً
      async.elapse(const Duration(minutes: 6));
      expect(port.maxConcurrentReads, 1);
      // كل دورة 90 ث (القراءة أطول من الفترة): 60 + 90×n.
      expect(port.reads, inInclusiveRange(3, 4));
      monitor.dispose();
    });
  });

  test('defers while a user operation is running, then retries', () {
    fakeAsync((async) {
      final (monitor, port, _) = build(async,
          prefs: const MonitoringPreferences(sensorMonitoring: false));
      port.exclusive = true;
      monitor.refresh();
      async.elapse(const Duration(seconds: 70));
      expect(port.reads, 0);
      port.exclusive = false;
      async.elapse(const Duration(seconds: 5));
      expect(port.reads, 1);
      monitor.dispose();
    });
  });

  test('suspends when communication is lost and resumes on refresh', () {
    fakeAsync((async) {
      final (monitor, port, _) = build(async,
          prefs: const MonitoringPreferences(sensorMonitoring: false));
      monitor.refresh();
      async.elapse(const Duration(seconds: 60));
      expect(port.reads, 1);
      port.vehicle = null; // انقطاع
      async.elapse(const Duration(minutes: 5));
      expect(port.reads, 1);
      expect(monitor.running, isFalse);
      port.vehicle = 'vehicle:1';
      monitor.refresh(); // عودة الاتصال
      expect(monitor.running, isTrue);
      async.elapse(const Duration(seconds: 60));
      expect(port.reads, 2);
      monitor.dispose();
    });
  });

  test('a result read while the vehicle changed is discarded', () {
    fakeAsync((async) {
      final (monitor, port, _) = build(async,
          prefs: const MonitoringPreferences(sensorMonitoring: false));
      port.dtcs = <ScannedDtc>[_dtc('P0217')];
      port.duringRead = () => port.vehicle = 'vehicle:2';
      monitor.refresh();
      async.elapse(const Duration(seconds: 16));
      expect(port.reads, 1);
      expect(port.changes, isEmpty);
      expect(monitor.scansCompleted, 0);
      // المراقبة انتقلت إلى المركبة الجديدة بلقطة خاصة بها.
      expect(monitor.vehicleKey, 'vehicle:2');
      monitor.dispose();
    });
  });

  test('only changes reach the app (no duplicate records)', () {
    fakeAsync((async) {
      final (monitor, port, settings) = build(async,
          prefs: const MonitoringPreferences(sensorMonitoring: false));
      port.dtcs = <ScannedDtc>[_dtc('P0171', DtcState.pending)];
      monitor.refresh();
      async.elapse(const Duration(seconds: 60));
      expect(port.changes.single.appeared, {'P0171'});

      async.elapse(const Duration(minutes: 3)); // لا تغيير
      expect(port.changes, hasLength(1));

      port.dtcs = <ScannedDtc>[_dtc('P0171', DtcState.confirmed)];
      async.elapse(const Duration(seconds: 60));
      expect(port.changes, hasLength(2));
      expect(port.changes.last.escalations.single.code, 'P0171');

      port.dtcs = const <ScannedDtc>[];
      async.elapse(const Duration(seconds: 60));
      expect(port.changes, hasLength(2), reason: 'غياب واحد لا يكفي (DS-22)');
      async.elapse(const Duration(seconds: 60));
      expect(port.changes.last.resolved, {'P0171'});
      expect(port.reads, 7);
      settings.dispose();
      monitor.dispose();
    });
  });

  test('failed reads are counted and do not record anything', () {
    fakeAsync((async) {
      final (monitor, port, _) = build(async,
          prefs: const MonitoringPreferences(sensorMonitoring: false));
      port.readOk = false;
      monitor.refresh();
      async.elapse(const Duration(minutes: 2));
      expect(port.reads, 2);
      expect(monitor.consecutiveFailures, 2);
      expect(monitor.lastScanError, 'NO DATA');
      expect(port.changes, isEmpty);
      monitor.dispose();
    });
  });

  test('sensor collection runs on its own faster cadence', () {
    fakeAsync((async) {
      final (monitor, port, _) =
          build(async, prefs: const MonitoringPreferences(autoDtcScan: false));
      monitor.refresh();
      async.elapse(const Duration(seconds: 30));
      expect(port.samples, 6);
      expect(port.reads, 0);
      expect(monitor.lastSensorAt, isNotNull);
      monitor.dispose();
    });
  });

  test('adaptive interval and immediate collection without a second timer', () {
    fakeAsync((async) {
      final settings = MonitoringSettings();
      unawaited(settings.load());
      async.flushMicrotasks();
      final port = _FakePort();
      var interval = const Duration(seconds: 2);
      final monitor = VehicleMonitor(
        port: port,
        settings: settings,
        sensorIntervalOf: () => interval,
        clock: () => DateTime.utc(2026, 12, 1).add(async.elapsed),
      );
      monitor.refresh();
      monitor.collectNow(); // بدء فوري بعد التواصل مع ECU
      async.flushMicrotasks();
      expect(port.samples, 1);
      async.elapse(const Duration(seconds: 10));
      expect(port.samples, 6); // كل 2 ث
      interval = const Duration(seconds: 5); // التطبيق في الخلفية مثلاً
      async.elapse(const Duration(seconds: 2)); // يكمل الجدول السابق
      async.elapse(const Duration(seconds: 10));
      expect(port.samples, 9);
      monitor.collectNow();
      monitor.collectNow(); // لا دورتان متزامنتان
      async.flushMicrotasks();
      expect(port.samples, 10);
      monitor.dispose();
      expect(async.pendingTimers.where((t) => t.isActive), isEmpty);
    });
  });

  test('a direct tick while a timer is pending leaves no orphan timer', () {
    fakeAsync((async) {
      final (monitor, port, _) = build(async);
      monitor.refresh(); // يجدول دورتي الأعطال والحساسات
      unawaited(monitor.sensorTick());
      unawaited(monitor.dtcTick());
      async.flushMicrotasks();
      expect(port.samples, 1);
      expect(port.reads, 1);
      // مؤقت واحد فعّال لكل دورة، لا سلسلتان متوازيتان.
      expect(async.pendingTimers.where((t) => t.isActive), hasLength(2));
      async.elapse(const Duration(seconds: 5));
      expect(port.samples, 2);
      monitor.dispose();
      expect(async.pendingTimers.where((t) => t.isActive), isEmpty);
    });
  });

  test('disabling auto-scan stops scans; dispose cancels everything', () {
    fakeAsync((async) {
      final (monitor, port, settings) = build(async);
      monitor.refresh();
      async.elapse(const Duration(seconds: 60));
      expect(port.reads, 1);
      unawaited(settings.update(const MonitoringPreferences(
          autoDtcScan: false, sensorMonitoring: false)));
      async.flushMicrotasks();
      monitor.refresh();
      expect(monitor.running, isFalse);
      async.elapse(const Duration(minutes: 5));
      expect(port.reads, 1);

      unawaited(settings.update(const MonitoringPreferences()));
      async.flushMicrotasks();
      monitor.refresh();
      monitor.dispose();
      final samples = port.samples;
      async.elapse(const Duration(minutes: 5));
      expect(port.reads, 1);
      expect(port.samples, samples);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('snapshots are per vehicle (multi-vehicle isolation)', () {
    fakeAsync((async) {
      final (monitor, port, settings) = build(async,
          prefs: const MonitoringPreferences(sensorMonitoring: false));
      port.dtcs = <ScannedDtc>[_dtc('P0300')];
      monitor.refresh();
      async.elapse(const Duration(seconds: 60));
      expect(port.changes.single.appeared, {'P0300'});

      // مركبة ثانية بلا أعطال: لا "اختفاء" منسوب خطأً إلى الأولى.
      port.vehicle = 'vehicle:2';
      port.dtcs = const <ScannedDtc>[];
      monitor.refresh();
      async.elapse(const Duration(seconds: 60));
      expect(port.changes, hasLength(1));

      DtcSnapshot? first;
      unawaited(settings.snapshotFor('vehicle:1').then((s) => first = s));
      async.flushMicrotasks();
      expect(first?.codes, {'P0300'});
      monitor.dispose();
    });
  });

  test('status derivation is honest about every state', () {
    MonitoringInputs base({
      bool enabled = true,
      bool bluetooth = true,
      bool connected = true,
      bool registered = true,
      bool ecu = true,
      bool background = false,
      bool backgroundCapable = false,
      DateTime? last,
    }) =>
        MonitoringInputs(
          enabled: enabled,
          bluetoothOn: bluetooth,
          deviceConnected: connected,
          hasRegisteredVehicle: registered,
          vehicleSupported: true,
          vinMatches: true,
          ecuResponding: ecu,
          appInBackground: background,
          backgroundCapable: backgroundCapable,
          now: DateTime.utc(2026, 12, 1, 12),
          lastActivityAt: last ?? DateTime.utc(2026, 12, 1, 12),
        );

    expect(deriveMonitoringStatus(base()).status, MonitoringStatus.active);
    expect(deriveMonitoringStatus(base(enabled: false)).pauseReason,
        MonitoringPauseReason.disabledByUser);
    expect(deriveMonitoringStatus(base(bluetooth: false)).status,
        MonitoringStatus.bluetoothDisconnected);
    expect(deriveMonitoringStatus(base(connected: false)).status,
        MonitoringStatus.bluetoothDisconnected);
    expect(deriveMonitoringStatus(base(ecu: false)).status,
        MonitoringStatus.vehicleDisconnected);
    expect(deriveMonitoringStatus(base(registered: false)).pauseReason,
        MonitoringPauseReason.noRegisteredVehicle);
    expect(deriveMonitoringStatus(base(background: true)).status,
        MonitoringStatus.backgroundUnavailable);
    expect(
        deriveMonitoringStatus(base(background: true, backgroundCapable: true))
            .status,
        MonitoringStatus.active);
    // لا نشاط منذ دقائق (علّق النظام التطبيق): لا يُدّعى أنها نشطة.
    expect(
        deriveMonitoringStatus(base(last: DateTime.utc(2026, 12, 1, 11, 50)))
            .pauseReason,
        MonitoringPauseReason.stalled);
  });

  group('holdUnconfirmed (DS-22)', () {
    final at = DateTime.utc(2026, 12, 22);
    DtcSnapshot snap(Map<String, DtcState> states) =>
        DtcSnapshot(states: states, at: at);
    Map<String, DtcState> hold(DtcSnapshot before, Map<String, DtcState> now,
            Map<String, int> misses, [Set<DtcState> unread = const {}]) =>
        holdUnconfirmed(before, snap(now), unread: unread, misses: misses)
            .states;

    test('يزول بعد غيابين متتاليين، وظهوره بينهما يعيد العدّ', () {
      final before = snap({'P0171': DtcState.stored});
      final misses = <String, int>{};
      expect(hold(before, {}, misses), before.states);
      expect(hold(before, before.states, misses), before.states);
      expect(misses, isEmpty);
      expect(hold(before, {}, misses), before.states);
      expect(hold(before, {}, misses), isEmpty);
      expect(misses, isEmpty);
    });

    test('وضع لم يُقرأ لا يُعدّ غياباً مهما تكرر', () {
      final before = snap({'P0171': DtcState.pending});
      final misses = <String, int>{};
      for (var i = 0; i < 5; i++) {
        expect(hold(before, {}, misses, {DtcState.pending}), before.states);
      }
      expect(misses, isEmpty);
    });

    test('تراجع الحالة يُؤكَّد أيضاً، وتصاعدها فوري', () {
      final permanent = snap({'P0301': DtcState.permanent});
      final misses = <String, int>{};
      expect(hold(permanent, {'P0301': DtcState.stored}, misses),
          permanent.states);
      expect(hold(permanent, {'P0301': DtcState.stored}, misses),
          {'P0301': DtcState.stored});
      expect(
          hold(snap({'P0301': DtcState.pending}),
              {'P0301': DtcState.stored, 'P0420': DtcState.pending}, {}),
          {'P0301': DtcState.stored, 'P0420': DtcState.pending});
    });
  });
}
