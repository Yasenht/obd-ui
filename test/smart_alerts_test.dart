import 'package:drive_scope/models/baseline.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/monitoring.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/services/dtc_change_detector.dart';
import 'package:drive_scope/services/dtc_classifier.dart';
import 'package:drive_scope/services/local_alert_rules.dart';
import 'package:drive_scope/services/notification_center.dart';
import 'package:drive_scope/services/operating_condition.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _v = 'vehicle:1';

void main() {
  final t0 = DateTime.utc(2026, 12, 1, 10);
  var tick = 0;
  LiveSample s(Map<String, num> values, {int stepSeconds = 2}) =>
      LiveSample(at: t0.add(Duration(seconds: stepSeconds * tick++)),
          values: values);

  setUp(() {
    tick = 0;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('engine temperature', () {
    test('escalates warn → high → critical, one candidate per sample', () {
      final e = LiveAlertEvaluator();
      List<VehicleNotification> run(num coolant) =>
          e.evaluate(_v, s({'coolant_c': coolant}));
      run(106);
      run(106);
      final warn = run(107);
      expect(warn.single.dedupeKey, 'sensor:coolant_warn');
      expect(warn.single.severity, NotificationSeverity.medium);
      expect(warn.single.conditionKey, 'coolant');
      expect(warn.single.sensorValue, 107);
      expect(warn.single.recommendation, isNotNull);

      VehicleNotification coolant(List<VehicleNotification> out) =>
          out.where((n) => n.conditionKey == 'coolant').single;
      run(113);
      run(113);
      final high = run(114);
      expect(coolant(high).dedupeKey, 'sensor:coolant_high');

      run(121);
      final critical = coolant(run(122));
      expect(critical.dedupeKey, 'sensor:coolant_critical');
      expect(critical.severity, NotificationSeverity.critical);
      expect(critical.system, 'نظام تبريد المحرك');
    });

    test('recovery needs the exit threshold (hysteresis) for 3 samples', () {
      final e = LiveAlertEvaluator();
      for (var i = 0; i < 3; i++) {
        e.evaluate(_v, s({'coolant_c': 113}));
      }
      // داخل هامش التخلّف (108–112): لا تعافٍ مهما طال.
      for (var i = 0; i < 5; i++) {
        final r = e.evaluateDetailed(_v, s({'coolant_c': 110}));
        expect(r.recovered.where((c) => c.dedupeKey == 'sensor:coolant_high'),
            isEmpty);
      }
      e.evaluateDetailed(_v, s({'coolant_c': 100}));
      e.evaluateDetailed(_v, s({'coolant_c': 100}));
      final done = e.evaluateDetailed(_v, s({'coolant_c': 100}));
      final recovered =
          done.recovered.firstWhere((c) => c.dedupeKey == 'sensor:coolant_high');
      expect(recovered.conditionKey, 'coolant');
      expect(recovered.note, contains('100'));
    });

    test('normal warm-up through 95°C is not a "rapid rise"', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      for (final c in [80, 84, 88, 91, 94, 97, 99]) {
        out.addAll(e.evaluate(_v, s({'coolant_c': c}, stepSeconds: 5)));
      }
      expect(out.where((n) => n.dedupeKey == 'sensor:coolant_rising'),
          isEmpty);
    });

    test('a hot engine climbing fast is flagged', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      for (final c in [96, 98, 100, 102, 104, 106, 108]) {
        out.addAll(e.evaluate(_v, s({'coolant_c': c}, stepSeconds: 5)));
      }
      expect(out.where((n) => n.dedupeKey == 'sensor:coolant_rising'),
          isNotEmpty);
    });

    test('a single implausible spike never counts', () {
      final e = LiveAlertEvaluator();
      e.evaluate(_v, s({'coolant_c': 90}));
      e.evaluate(_v, s({'coolant_c': 150})); // قفزة 60°م خلال ثانيتين
      expect(e.evaluate(_v, s({'coolant_c': 90})), isEmpty);
    });

    test('out-of-range values are ignored and reported as data quality', () {
      final e = LiveAlertEvaluator();
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 3; i++) {
        last = e.evaluate(_v, s({'battery_v': 25.0, 'rpm': 0}));
      }
      expect(last.single.dedupeKey, 'sensor:implausible:battery_v');
      expect(last.single.severity, NotificationSeverity.low);
    });
  });

  group('fuel, oil, rpm, fuel pressure', () {
    test('low and critical fuel follow configurable thresholds', () {
      final e = LiveAlertEvaluator(
          thresholds: const AlertThresholds(lowFuelPct: 20));
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 3; i++) {
        last = e.evaluate(_v, s({'fuel_level_pct': 18}));
      }
      expect(last.single.type, VehicleNotificationType.lowFuel);
      expect(last.single.severity, NotificationSeverity.medium);
      for (var i = 0; i < 3; i++) {
        last = e.evaluate(_v, s({'fuel_level_pct': 5}, stepSeconds: 20));
      }
      expect(last.single.dedupeKey, 'sensor:fuel_critical');
    });

    test('a fast fuel drop confirmed by several readings is abnormal', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      for (final f in [60, 59, 58, 52, 47, 44, 43, 42]) {
        out.addAll(e.evaluate(_v, s({'fuel_level_pct': f}, stepSeconds: 20)));
      }
      expect(out.where((n) => n.dedupeKey == 'sensor:fuel_drop'), isNotEmpty);
    });

    test('slow normal consumption never triggers a drop alert', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      for (var i = 0; i < 20; i++) {
        out.addAll(
            e.evaluate(_v, s({'fuel_level_pct': 60 - i * 0.2}, stepSeconds: 15)));
      }
      expect(out, isEmpty);
    });

    test('oil temperature high and critical', () {
      final e = LiveAlertEvaluator();
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 3; i++) {
        last = e.evaluate(_v, s({'oil_temp_c': 140}));
      }
      expect(last.single.type, VehicleNotificationType.highOilTemp);
      e.evaluate(_v, s({'oil_temp_c': 152}));
      last = e.evaluate(_v, s({'oil_temp_c': 153}));
      expect(last.single.severity, NotificationSeverity.critical);
    });

    test('over-rev and zero fuel pressure while running', () {
      final e = LiveAlertEvaluator();
      e.evaluate(_v, s({'rpm': 6800}));
      expect(e.evaluate(_v, s({'rpm': 6900})).single.dedupeKey,
          'sensor:rpm_over');

      final f = LiveAlertEvaluator();
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 3; i++) {
        last = f.evaluate(_v, s({'rpm': 900, 'fuel_pressure_kpa': 0}));
      }
      expect(last.single.dedupeKey, 'sensor:fuel_pressure_zero');
    });
  });

  group('battery / charging', () {
    test('engine start dip + alternator step is not a fluctuation', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      // سكون 12.5 ← تشغيل 11.8 ← شحن 14.3 ثابت.
      out.addAll(e.evaluate(_v, s({'battery_v': 12.5, 'rpm': 0})));
      for (var i = 0; i < 20; i++) {
        out.addAll(e.evaluate(
            _v, s({'battery_v': i == 0 ? 11.8 : 14.3, 'rpm': 800})));
      }
      expect(out.where((n) => n.dedupeKey == 'charging:fluctuation'), isEmpty);
    });

    test('real oscillation after the engine settled is flagged', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      for (var i = 0; i < 16; i++) {
        out.addAll(e.evaluate(_v, s({'battery_v': 14.2, 'rpm': 800})));
      }
      for (final v in [12.4, 14.4, 12.3, 14.5, 12.4, 14.3]) {
        out.addAll(e.evaluate(_v, s({'battery_v': v, 'rpm': 800})));
      }
      expect(out.where((n) => n.dedupeKey == 'charging:fluctuation'),
          isNotEmpty);
    });

    test('critically low resting voltage escalates over low', () {
      final e = LiveAlertEvaluator();
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 3; i++) {
        last = e.evaluate(_v, s({'battery_v': 10.8, 'rpm': 0}));
      }
      expect(last.single.dedupeKey, 'sensor:battery_critical_resting');
      expect(last.single.severity, NotificationSeverity.high);
    });
  });

  test('per-vehicle thresholds are used for that vehicle only', () {
    final e = LiveAlertEvaluator(
      thresholdsFor: (id) =>
          id == 'vehicle:2' ? const AlertThresholds(coolantHighC: 118) : null,
    );
    for (var i = 0; i < 2; i++) {
      e.evaluate('vehicle:1', s({'coolant_c': 115}));
      e.evaluate('vehicle:2', s({'coolant_c': 115}));
    }
    final one = e.evaluate('vehicle:1', s({'coolant_c': 115}));
    final two = e.evaluate('vehicle:2', s({'coolant_c': 115}));
    expect(one.single.dedupeKey, 'sensor:coolant_high');
    expect(two.single.dedupeKey, 'sensor:coolant_warn');
  });

  test('local baseline deviation needs a strong, sustained z-score', () {
    PreliminaryComparisonItem item(double value) => PreliminaryComparisonItem(
          sensorKey: 'coolant_c',
          condition: OperatingCondition.values.first,
          ambient: AmbientBand.values.first,
          referenceMean: 90,
          referenceStdDev: 2,
          currentValue: value,
          deviationPct: (value - 90) / 90 * 100,
          sampleCount: 200,
          distinctDays: 5,
          source: PreliminaryReferenceSource.values.first,
        );
    final e = LiveAlertEvaluator();
    final out = <VehicleNotification>[];
    for (var i = 0; i < 5; i++) {
      out.addAll(e
          .evaluateDetailed(_v, s({'rpm': 800}), baseline: [item(100)])
          .candidates);
    }
    expect(out.single.type, VehicleNotificationType.baselineDeviation);
    expect(out.single.origin, NotificationOrigin.local);
    var recovered = <String>[];
    for (var i = 0; i < 3; i++) {
      recovered = e
          .evaluateDetailed(_v, s({'rpm': 800}), baseline: [item(91)])
          .recovered
          .map((r) => r.dedupeKey)
          .toList();
    }
    expect(recovered, contains('baseline:local:coolant_c'));
  });

  group('AlertThresholds validation', () {
    test('ignores out-of-range and contradictory values', () {
      final t = AlertThresholds.fromJson(<String, dynamic>{
        'lowFuelPct': 18,
        'criticalFuelPct': 20, // أعلى من المنخفض: مرفوض كمجموعة
        'coolantCriticalC': 500, // خارج النطاق
        'overRevRpm': 'x',
      });
      expect(t.lowFuelPct, 15);
      expect(t.criticalFuelPct, 7);
      expect(t.coolantCriticalC, 120);
      expect(t.overRevRpm, 6500);
      final ok = AlertThresholds.fromJson(
          const <String, dynamic>{'lowFuelPct': 25, 'oilTempHighC': 130});
      expect(ok.lowFuelPct, 25);
      expect(ok.oilTempHighC, 130);
      expect(AlertThresholds.fromJson(ok.toJson()).toJson(), ok.toJson());
    });

    test('effective thresholds: user > server > defaults', () {
      final server = <String, dynamic>{'lowFuelPct': 12};
      final user = <String, dynamic>{'lowFuelPct': 22};
      expect(MonitoringPreferences.effectiveThresholds(null, null).$2,
          ThresholdSource.defaults);
      final fromServer =
          MonitoringPreferences.effectiveThresholds(null, server);
      expect(fromServer.$1.lowFuelPct, 12);
      expect(fromServer.$2, ThresholdSource.server);
      final fromUser = MonitoringPreferences.effectiveThresholds(user, server);
      expect(fromUser.$1.lowFuelPct, 22);
      expect(fromUser.$2, ThresholdSource.user);
    });

    test('monitoring preferences round-trip', () {
      const prefs = MonitoringPreferences(
        sound: false,
        minSystemSeverity: NotificationSeverity.high,
        reminderInterval: null,
        vehicleThresholds: {
          'vehicle:1': {'lowFuelPct': 20}
        },
      );
      final back = MonitoringPreferences.fromJson(prefs.toJson());
      expect(back.sound, isFalse);
      expect(back.minSystemSeverity, NotificationSeverity.high);
      expect(back.reminderInterval, isNull);
      expect(back.vehicleThresholds['vehicle:1']!['lowFuelPct'], 20);
      expect(MonitoringPreferences.fromJson('garbage').autoDtcScan, isTrue);
    });
  });

  group('DTC classification (local, no network)', () {
    test('critical codes are critical; pending is one step lower', () {
      expect(DtcAlertClassifier.assess('P0217').isCritical, isTrue);
      expect(DtcAlertClassifier.assess('p0524').isCritical, isTrue);
      expect(DtcAlertClassifier.assess('P0218').systemLabel, 'ناقل الحركة');
      expect(
          DtcAlertClassifier.assess('P0217', state: DtcState.pending).severity,
          NotificationSeverity.high);
      expect(DtcAlertClassifier.assess('P0420').severity,
          NotificationSeverity.low);
    });

    test('families and unknown codes get honest generic text', () {
      final misfire = DtcAlertClassifier.assess('P0304');
      expect(misfire.severity, NotificationSeverity.high);
      expect(misfire.description, contains('4'));
      expect(DtcAlertClassifier.assess('B0012').systemLabel,
          'الوسائد الهوائية (SRS)');
      expect(DtcAlertClassifier.assess('C0040').severity,
          NotificationSeverity.high);
      final unknown = DtcAlertClassifier.assess('P1234');
      expect(unknown.description, isNull);
      expect(unknown.severity, NotificationSeverity.medium);
    });

    test('system mapping kept identical for the health engine', () {
      expect(dtcSystemFor('P0700'), HealthSystem.transmission);
      expect(dtcSystemFor('P0128'), HealthSystem.cooling);
      expect(dtcSystemFor('P0420'), HealthSystem.emissions);
      expect(dtcSystemFor('U0100'), HealthSystem.electrical);
      expect(dtcSystemFor('C0035'), HealthSystem.brakes);
      expect(dtcSystemFor('P0301'), HealthSystem.engine);
    });

    test('evaluateDtcScan enriches with system, action and odometer', () {
      final rules = LocalAlertRules(clock: () => t0);
      final out = rules.evaluateDtcScan(
        vehicleId: _v,
        sessionId: 's1',
        newCodes: ['P0217', 'P0420'],
        criticalCodes: ['P0217'],
        assessments: {
          'P0217': DtcAlertClassifier.assess('P0217'),
          'P0420': DtcAlertClassifier.assess('P0420'),
        },
        odometerKm: 120500,
      );
      final critical = out.firstWhere((n) => n.dtcCode == 'P0217');
      expect(critical.severity, NotificationSeverity.critical);
      expect(critical.system, 'نظام تبريد المحرك');
      expect(critical.recommendation, contains('أوقف'));
      expect(critical.odometerKm, 120500);
      expect(critical.conditionKey, 'dtc:P0217');
      final low = out.firstWhere((n) => n.dtcCode == 'P0420');
      expect(low.severity, NotificationSeverity.low);
    });

    test('status change alert only for escalations', () {
      final rules = LocalAlertRules(clock: () => t0);
      expect(
          rules.faultStatusChanged(
              vehicleId: _v,
              sessionId: 's',
              code: 'P0171',
              from: DtcState.confirmed,
              to: DtcState.pending),
          isNull);
      final up = rules.faultStatusChanged(
          vehicleId: _v,
          sessionId: 's',
          code: 'P0171',
          from: DtcState.pending,
          to: DtcState.confirmed)!;
      expect(up.type, VehicleNotificationType.faultStatusChanged);
      expect(up.body, contains('معلّق'));
    });
  });

  group('DTC change detection', () {
    DtcSnapshot snap(Map<String, DtcState> states) =>
        DtcSnapshot(states: states, at: t0);

    test('appeared, resolved and status changes', () {
      final d = diffDtcSnapshots(
        snap({'P0171': DtcState.pending, 'P0300': DtcState.stored}),
        snap({'P0171': DtcState.confirmed, 'P0420': DtcState.stored}),
      );
      expect(d.appeared, {'P0420'});
      expect(d.resolved, {'P0300'});
      expect(d.escalations.single.code, 'P0171');
      expect(d.hasChanges, isTrue);
    });

    test('stored vs confirmed is the same rank (no false change)', () {
      final d = diffDtcSnapshots(snap({'P0171': DtcState.stored}),
          snap({'P0171': DtcState.confirmed}));
      expect(d.hasChanges, isFalse);
    });

    test('strongest state wins and JSON round-trips', () {
      final s = DtcSnapshot.fromScan(<ScannedDtc>[
        const ScannedDtc(
            code: 'p0420', state: DtcState.pending, sourceMode: '07'),
        const ScannedDtc(
            code: 'P0420', state: DtcState.permanent, sourceMode: '0A'),
      ], t0);
      expect(s.states, {'P0420': DtcState.permanent});
      final back = DtcSnapshot.fromJson(s.toJson())!;
      expect(back.states, s.states);
      expect(DtcSnapshot.fromJson({'at': 'x'}), isNull);
    });
  });

  group('NotificationCenter — conditions, escalation, recovery', () {
    late DateTime now;
    NotificationCenter center() => NotificationCenter(clock: () => now);
    VehicleNotification n(String id, NotificationSeverity severity,
            {String dedupe = 'sensor:coolant_high',
            String condition = 'coolant'}) =>
        VehicleNotification(
          id: id,
          vehicleId: _v,
          type: VehicleNotificationType.highCoolantTemp,
          severity: severity,
          title: id,
          body: '',
          createdAt: now,
          dedupeKey: dedupe,
          origin: NotificationOrigin.local,
          conditionKey: condition,
        );

    setUp(() => now = DateTime.utc(2026, 12, 1, 9));

    test('active condition suppresses repeats; escalation passes', () async {
      final c = center();
      expect(await c.post(n('a', NotificationSeverity.medium,
          dedupe: 'sensor:coolant_warn')), isTrue);
      now = now.add(const Duration(hours: 2)); // بعد انتهاء التهدئة
      expect(
          await c.post(n('b', NotificationSeverity.medium,
              dedupe: 'sensor:coolant_warn')),
          isFalse,
          reason: 'still the same unresolved condition');
      expect(await c.post(n('c', NotificationSeverity.critical,
          dedupe: 'sensor:coolant_critical')), isTrue);
      expect(c.activeCritical(vehicleId: _v).single.id, 'c');
      c.dispose();
    });

    test('recovery resolves and allows a new alert if it returns', () async {
      final c = center();
      final posted = <String>[];
      final changed = <String>[];
      c.posted.listen((n) => posted.add(n.id));
      c.changed.listen((items) => changed.addAll(items.map((n) => n.id)));
      await c.post(n('a', NotificationSeverity.critical,
          dedupe: 'sensor:coolant_critical'));
      final resolved = await c.resolveCondition(_v,
          dedupeKey: 'sensor:coolant_critical', note: 'عادت 100°م');
      expect(resolved.single.resolutionNote, 'عادت 100°م');
      expect(c.activeCritical(), isEmpty);
      // يعود خلال دقائق (داخل فترة التهدئة) بعد تعافٍ مؤكد: يُنبَّه.
      now = now.add(const Duration(minutes: 3));
      expect(await c.post(n('b', NotificationSeverity.critical,
          dedupe: 'sensor:coolant_critical')), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(posted, ['a', 'b']);
      expect(changed, ['a']);
      c.dispose();
    });

    test('acknowledge keeps history but clears the sticky state', () async {
      final c = center();
      await c.post(n('a', NotificationSeverity.critical,
          dedupe: 'fault:critical:P0217', condition: 'dtc:P0217'));
      await c.acknowledge('a');
      expect(c.activeCritical(), isEmpty);
      expect(c.byId('a')!.read, isTrue);
      expect(c.byId('a')!.isAcknowledged, isTrue);
      expect(c.unresolvedHighPriority, isEmpty);
      c.dispose();
    });

    test('new fields persist across restarts', () async {
      final c = center();
      await c.post(VehicleNotification(
        id: 'x',
        vehicleId: _v,
        type: VehicleNotificationType.lowFuel,
        severity: NotificationSeverity.high,
        title: 't',
        body: 'b',
        createdAt: now,
        dedupeKey: 'sensor:fuel_critical',
        origin: NotificationOrigin.local,
        conditionKey: 'fuel',
        sensorValue: 6,
        sensorUnit: '%',
        recommendation: 'تزوّد بالوقود',
        system: 'نظام الوقود',
        odometerKm: 1000,
        dtcCode: null,
      ));
      await c.resolveCondition(_v, conditionKey: 'fuel');
      c.dispose();
      final again = center();
      await again.load();
      final x = again.byId('x')!;
      expect(x.sensorValue, 6);
      expect(x.sensorUnit, '%');
      expect(x.recommendation, 'تزوّد بالوقود');
      expect(x.system, 'نظام الوقود');
      expect(x.odometerKm, 1000);
      expect(x.isResolved, isTrue);
      expect(x.type.category, NotificationCategory.fuel);
      again.dispose();
    });
  });
}
