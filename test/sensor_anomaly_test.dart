import 'package:drive_scope/models/baseline.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/live_value.dart';
import 'package:drive_scope/models/monitoring.dart';
import 'package:drive_scope/models/sensor_anomaly.dart';
import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/services/dtc_classifier.dart';
import 'package:drive_scope/services/local_alert_rules.dart';
import 'package:drive_scope/services/notification_center.dart';
import 'package:drive_scope/services/operating_condition.dart';
import 'package:drive_scope/services/sensor_anomaly_tracker.dart';
import 'package:drive_scope/services/sensor_reference.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _v = 'vehicle:1';

/// قراءات خمول ساخن مستقر (لتعديلات الوقود).
Map<String, num> warmIdle([Map<String, num> extra = const {}]) => {
      'rpm': 750,
      'speed_kph': 0,
      'coolant_c': 90,
      'throttle_pct': 14,
      ...extra,
    };

void main() {
  final t0 = DateTime.utc(2026, 12, 7, 10);
  var tick = 0;
  LiveSample s(Map<String, num> values, {int step = 2}) =>
      LiveSample(at: t0.add(Duration(seconds: step * tick++)), values: values);

  setUp(() {
    tick = 0;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('new sensor rules', () {
    test('lean fuel trims: medium, then high when the sum is extreme', () {
      final e = LiveAlertEvaluator();
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 5; i++) {
        last = e.evaluate(_v, s(warmIdle({'ltft_pct': 17, 'stft_pct': 3})));
      }
      final lean = last.single;
      expect(lean.dedupeKey, 'sensor:fuel_trim_lean');
      expect(lean.severity, NotificationSeverity.medium);
      expect(lean.anomaly!.type, SensorAnomalyType.aboveRange);
      expect(lean.anomaly!.expectedMax, 10);
      expect(lean.anomaly!.operatingCondition, OperatingCondition.idle.label);
      expect(lean.relatedConditionKeys, containsAll(['dtc:P0171', 'dtc:P0174']));
      for (var i = 0; i < 5; i++) {
        last = e.evaluate(_v, s(warmIdle({'ltft_pct': 18, 'stft_pct': 10})));
      }
      expect(last.single.dedupeKey, 'sensor:fuel_trim_lean_severe');
      expect(last.single.severity, NotificationSeverity.high);
    });

    test('trims are ignored cold, while accelerating or decelerating', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      for (var i = 0; i < 8; i++) {
        out.addAll(e.evaluate(_v, s(warmIdle({'coolant_c': 40, 'ltft_pct': 25}))));
      }
      for (var i = 0; i < 8; i++) {
        // تسارع: السرعة تتغير بسرعة.
        out.addAll(e.evaluate(
            _v,
            s({
              'rpm': 3000,
              'speed_kph': 20 + i * 8,
              'coolant_c': 90,
              'throttle_pct': 70,
              'engine_load_pct': 80,
              'ltft_pct': 25,
            })));
      }
      expect(out, isEmpty);
    });

    test('rich trims are detected symmetrically', () {
      final e = LiveAlertEvaluator();
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 5; i++) {
        last = e.evaluate(_v, s(warmIdle({'ltft_pct': -18})));
      }
      expect(last.single.dedupeKey, 'sensor:fuel_trim_rich');
      expect(last.single.anomaly!.type, SensorAnomalyType.belowRange);
    });

    test('MAF reporting ~0 while the engine runs is a relationship anomaly',
        () {
      final e = LiveAlertEvaluator();
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 3; i++) {
        last = e.evaluate(_v, s({'rpm': 900, 'maf_gps': 0.1}));
      }
      expect(last.single.anomaly!.type, SensorAnomalyType.relationship);
      expect(last.single.anomaly!.sensorKey, 'maf_gps');
      expect(e.evaluate(_v, s({'rpm': 900, 'maf_gps': 4.2})), isEmpty);
    });

    test('engine never warming up after 15 minutes (thermostat)', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      for (var i = 0; i < 95; i++) {
        out.addAll(e.evaluate(
            _v, s({'rpm': 1800, 'speed_kph': 60, 'coolant_c': 58}, step: 10)));
      }
      expect(out.where((n) => n.dedupeKey == 'sensor:thermostat'), isNotEmpty);
      expect(out.first.severity, NotificationSeverity.low);
    });

    test('a frozen value while rpm changes is flagged, steady rpm is not', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      for (var i = 0; i < 50; i++) {
        out.addAll(e.evaluate(
            _v, s({'rpm': 1000 + (i % 2) * 900, 'map_kpa': 42}, step: 2)));
      }
      final frozen = out.where((n) => n.dedupeKey == 'sensor:frozen:map_kpa');
      expect(frozen, hasLength(1), reason: 'reported once per episode');
      expect(frozen.single.body, contains('ليس بالضرورة عطلاً'));
      expect(frozen.single.anomaly!.type, SensorAnomalyType.frozen);
      // تعافٍ: القيمة تتغير.
      final r = e.evaluateDetailed(_v, s({'rpm': 1500, 'map_kpa': 55}));
      expect(r.recovered.map((x) => x.dedupeKey),
          contains('sensor:frozen:map_kpa'));

      final steady = LiveAlertEvaluator();
      final none = <VehicleNotification>[];
      for (var i = 0; i < 60; i++) {
        none.addAll(steady.evaluate(_v, s({'rpm': 800, 'map_kpa': 42})));
      }
      expect(none, isEmpty, reason: 'constant at steady idle is normal');
    });

    test('unstable fuel pressure at warm idle', () {
      final e = LiveAlertEvaluator();
      final out = <VehicleNotification>[];
      for (var i = 0; i < 12; i++) {
        out.addAll(e.evaluate(
            _v, s(warmIdle({'fuel_pressure_kpa': i.isEven ? 200 : 380}))));
      }
      expect(out.where((n) => n.dedupeKey == 'sensor:fuel_pressure_unstable'),
          isNotEmpty);
    });

    test('anomaly details carry previous value, deviation and range source',
        () {
      final e = LiveAlertEvaluator(thresholdSourceFor: (_) => 'manufacturer');
      e.evaluate(_v, s({'coolant_c': 110}));
      e.evaluate(_v, s({'coolant_c': 113}));
      final n = e
          .evaluate(_v, s({'coolant_c': 114}))
          .firstWhere((n) => n.conditionKey == 'coolant');
      expect(n.anomaly!.previousValue, 113);
      expect(n.anomaly!.expectedMax, 105);
      expect(n.anomaly!.deviation, closeTo(9, 0.001));
      expect(n.anomaly!.rangeSource, 'manufacturer');
      expect(n.relatedConditionKeys, contains('dtc:P0217'));
    });

    test('potential anomalies before confirmation; active conditions after',
        () {
      final e = LiveAlertEvaluator();
      final first = e.evaluateDetailed(_v, s({'coolant_c': 114}));
      expect(first.candidates, isEmpty);
      expect(first.potential.map((p) => p.sensorKey), contains('coolant_c'));
      e.evaluateDetailed(_v, s({'coolant_c': 114}));
      final third = e.evaluateDetailed(_v, s({'coolant_c': 114}));
      expect(third.activeConditions, contains('coolant'));
      expect(third.potential.where((p) => p.conditionKey == 'coolant'),
          isEmpty);
    });

    test('markActive re-arms recovery after a reconnection reset', () {
      final e = LiveAlertEvaluator();
      e.markActive(_v, ['sensor:coolant_critical', 'fault:new:P0300']);
      List<String> recovered = const [];
      for (var i = 0; i < 3; i++) {
        recovered = e
            .evaluateDetailed(_v, s({'coolant_c': 90}))
            .recovered
            .map((r) => r.dedupeKey)
            .toList();
      }
      expect(recovered, contains('sensor:coolant_critical'));
    });
  });

  group('gradual change against the frozen baseline reference', () {
    SensorConditionStats stats(double mean, double sd, int count, int days) {
      final st = SensorConditionStats(
        sensorKey: 'ltft_pct',
        condition: OperatingCondition.idle,
        ambient: AmbientBand.mild,
      );
      for (var i = 0; i < count; i++) {
        // أيام مختلفة فعلاً حسب days (يحسب النموذج مفتاح اليوم من الوقت).
        st.add(mean + (i.isEven ? sd : -sd),
            t0.subtract(Duration(days: i % days)), 's$i');
      }
      return st;
    }

    test('flags a sustained mean shift with enough data', () {
      final result = detectBaselineDrift(
        vehicleId: _v,
        current: [stats(9, 1, 150, 2)],
        reference: [stats(2, 1, 200, 4)],
        at: t0,
      );
      expect(result.candidates.single.anomaly!.type,
          SensorAnomalyType.gradualChange);
      expect(result.candidates.single.anomaly!.baselineValue, closeTo(2, 0.01));
      expect(result.driftingGroups, hasLength(1));
    });

    test('never judges on insufficient data', () {
      expect(
          detectBaselineDrift(
            vehicleId: _v,
            current: [stats(9, 1, 40, 2)],
            reference: [stats(2, 1, 200, 4)],
            at: t0,
          ).candidates,
          isEmpty);
      expect(
          detectBaselineDrift(
            vehicleId: _v,
            current: [stats(9, 1, 150, 2)],
            reference: [stats(2, 1, 200, 1)], // يوم واحد فقط
            at: t0,
          ).candidates,
          isEmpty);
    });
  });

  group('AI-suggested thresholds are validated and clamped', () {
    test('cannot relax critical safety limits or touch fuel settings', () {
      final t = AlertThresholds.fromAiSuggestion(<String, dynamic>{
        'coolantWarnC': 115,
        'coolantHighC': 125,
        'coolantCriticalC': 138,
        'highVoltageV': 16.4,
        'lowFuelPct': 3,
        'overRevRpm': 4500, // ديزل: حد أدنى مقبول
      });
      expect(t.coolantCriticalC, 125);
      expect(t.coolantHighC, 118);
      expect(t.coolantWarnC, 110);
      expect(t.highVoltageV, closeTo(15.5, 0.001));
      expect(t.lowFuelPct, 15);
      expect(t.overRevRpm, 4500);
    });

    test('precedence: user > manufacturer > ai > generic', () {
      final ai = <String, dynamic>{'coolantWarnC': 100};
      expect(
          MonitoringPreferences.effectiveThresholds(null, null, ai: ai).$2,
          ThresholdSource.ai);
      expect(
          MonitoringPreferences.effectiveThresholds(
                  null, {'coolantWarnC': 98}, ai: ai)
              .$1
              .coolantWarnC,
          98);
      expect(
          MonitoringPreferences.effectiveThresholds(
                  {'coolantWarnC': 103}, null, ai: ai)
              .$2,
          ThresholdSource.user);
    });
  });

  group('SensorAnomalyTracker lifecycle', () {
    late DateTime now;
    late List<SensorAnomalyRecord> synced;
    SensorAnomalyTracker tracker() {
      synced = <SensorAnomalyRecord>[];
      return SensorAnomalyTracker(
        clock: () => now,
        onSync: synced.add,
        persistAfter: const Duration(minutes: 5),
      );
    }

    setUp(() => now = t0);

    test('one record per episode: confirm → persist → escalate → recover',
        () {
      final tr = tracker();
      final e = LiveAlertEvaluator();
      var at = t0;
      List<VehicleNotification> feed(num coolant) {
        at = at.add(const Duration(seconds: 2));
        final sample = LiveSample(at: at, values: {'coolant_c': coolant});
        return tr.ingest(_v, e.evaluateDetailed(_v, sample),
            values: sample.values, at: at, activeDtcs: ['P0217', 'P0420']);
      }

      feed(106);
      feed(106);
      final confirmed = feed(107);
      final record = tr.openFor(_v).single;
      expect(record.status, SensorAnomalyStatus.confirmed);
      expect(confirmed.single.anomaly!.anomalyId, record.id);
      expect(record.relatedDtcs, ['P0217']);
      for (var i = 0; i < 160; i++) {
        feed(107); // 5+ دقائق
      }
      expect(tr.recordsFor(_v), hasLength(1), reason: 'no record per reading');
      expect(record.status, SensorAnomalyStatus.persistent);
      feed(121);
      feed(122);
      expect(record.status, SensorAnomalyStatus.escalated);
      expect(record.maxSeverity, NotificationSeverity.critical);
      expect(record.maxValue, 122);
      // الحلقة تبدأ عند التأكيد: قراءتا "الشذوذ المحتمل" (106) قبله لا تُحتسبان.
      expect(record.minValue, 107);
      for (var i = 0; i < 4; i++) {
        feed(95);
      }
      expect(record.status, SensorAnomalyStatus.recovered);
      expect(record.recoveredAt, isNotNull);
      expect(synced.length, lessThan(30), reason: 'event-based sync only');

      // عودة الحالة بعد التعافي = حلقة جديدة مرقّمة.
      for (var i = 0; i < 3; i++) {
        feed(108);
      }
      final coolant =
          tr.recordsFor(_v).where((r) => r.conditionKey == 'coolant').toList();
      expect(coolant, hasLength(2));
      expect(coolant.first.status.open, isTrue);
      expect(coolant.first.occurrences, 2);
      tr.dispose();
    });

    test('status per sensor for the live screen', () {
      final tr = tracker();
      LiveValue value(num v, {int count = 5, DateTime? at}) {
        final lv = LiveValue(
            key: 'coolant_c', label: 'c', unit: '°C', value: v, at: at ?? now);
        for (var i = 1; i < count; i++) {
          lv.update(v, at ?? now);
        }
        return lv;
      }

      SensorStatus status(LiveValue? v, {bool supported = true}) =>
          tr.statusFor(_v, 'coolant_c',
              value: v,
              now: now,
              staleAfter: const Duration(seconds: 12),
              supported: supported);

      expect(status(null), SensorStatus.insufficientData);
      expect(status(null, supported: false), SensorStatus.unavailable);
      expect(status(value(90, count: 1)), SensorStatus.insufficientData);
      expect(status(value(90)), SensorStatus.normal);
      expect(
          status(value(90, at: now.subtract(const Duration(minutes: 1)))),
          SensorStatus.stale);

      final e = LiveAlertEvaluator();
      final sample = LiveSample(at: now, values: {'coolant_c': 114});
      tr.ingest(_v, e.evaluateDetailed(_v, sample),
          values: sample.values, at: now);
      expect(status(value(114)), SensorStatus.monitoring);
      for (var i = 1; i < 3; i++) {
        final next = LiveSample(
            at: now.add(Duration(seconds: 2 * i)), values: {'coolant_c': 114});
        tr.ingest(_v, e.evaluateDetailed(_v, next),
            values: next.values, at: next.at);
      }
      expect(status(value(114)), SensorStatus.aboveExpected);
      tr.dispose();
    });

    test('persists and restores; remote open records are not live here',
        () async {
      final tr = tracker();
      final e = LiveAlertEvaluator();
      for (var i = 0; i < 3; i++) {
        final at = t0.add(Duration(seconds: 2 * i));
        final sample = LiveSample(at: at, values: {'oil_temp_c': 140});
        tr.ingest(_v, e.evaluateDetailed(_v, sample),
            values: sample.values, at: at);
      }
      await Future<void>.delayed(Duration.zero);
      tr.dispose();
      final again = SensorAnomalyTracker();
      await again.load(_v);
      expect(again.recordsFor(_v).single.sensorKey, 'oil_temp_c');
      final added = await again.mergeRemote(_v, [
        {
          'id': 'anomaly:remote:1',
          'vehicleId': _v,
          'sensorKey': 'battery_v',
          'conditionKey': 'charging_low',
          'anomalyType': 'belowRange',
          'severity': 'high',
          'status': 'persistent',
          'firstDetectedAt': '2026-12-01T10:00:00Z',
          'lastDetectedAt': '2026-12-01T10:05:00Z',
        },
        {'id': 'garbage'},
        {
          'id': 'anomaly:other',
          'vehicleId': 'vehicle:2',
          'sensorKey': 'x',
          'conditionKey': 'x',
          'anomalyType': 'frozen',
          'severity': 'low',
          'status': 'recovered',
          'firstDetectedAt': '2026-12-01T10:00:00Z',
          'lastDetectedAt': '2026-12-01T10:05:00Z',
        },
      ]);
      expect(added, 1);
      expect(again.byId(_v, 'anomaly:remote:1')!.status,
          SensorAnomalyStatus.recovered);
      again.dispose();
    });
  });

  group('single notification service: DTC and sensor are one event', () {
    test('sensor critical active → equivalent DTC alert is suppressed',
        () async {
      final now = DateTime.utc(2026, 12, 7, 9);
      final center = NotificationCenter(clock: () => now);
      final e = LiveAlertEvaluator();
      List<VehicleNotification> candidates = const [];
      for (var i = 0; i < 2; i++) {
        candidates = e.evaluate(
            _v,
            LiveSample(
                at: now.add(Duration(seconds: 2 * i)),
                values: {'coolant_c': 124}));
      }
      expect(await center.postAll(candidates), 1);
      final dtc = LocalAlertRules(clock: () => now).evaluateDtcScan(
        vehicleId: _v,
        sessionId: 's1',
        newCodes: ['P0217'],
        criticalCodes: ['P0217'],
        assessments: {'P0217': DtcAlertClassifier.assess('P0217')},
      );
      expect(dtc.single.relatedConditionKeys, contains('coolant'));
      expect(await center.post(dtc.single), isFalse);
      // كود لا علاقة له بالحرارة يُنشر عادياً.
      final other = LocalAlertRules(clock: () => now).evaluateDtcScan(
          vehicleId: _v, sessionId: 's1', newCodes: ['P0420']);
      expect(await center.post(other.single), isTrue);
      center.dispose();
    });

    test('equivalence map is consistent both ways', () {
      expect(dtcConditionKeysFor('fuel_trim_lean'),
          containsAll(['dtc:P0171', 'dtc:P0174']));
      expect(relatedDtcsFor('coolant', ['p0217', 'P0300']), ['P0217']);
      expect(relatedDtcsFor('coolant', ['P0420']), isEmpty);
    });
  });

  group('reference ranges always carry their source', () {
    test('thresholds, generic trims, AI and baseline', () {
      final coolant = referenceRangesFor(
        sensorKey: 'coolant_c',
        thresholds: const AlertThresholds(),
        thresholdSource: ThresholdSource.defaults,
        aiRanges: const [
          SensorReferenceRange(
              sensorKey: 'coolant_c',
              source: 'ai',
              normalMin: 85,
              normalMax: 100),
        ],
        baseline: const PreliminaryComparisonItem(
          sensorKey: 'coolant_c',
          condition: OperatingCondition.cruise,
          ambient: AmbientBand.mild,
          referenceMean: 92,
          referenceStdDev: 2,
          currentValue: 93,
          deviationPct: 1,
          sampleCount: 120,
          distinctDays: 4,
          source: PreliminaryReferenceSource.lastSubmitted,
        ),
      );
      expect(coolant.map((r) => r.source), ['generic', 'ai', 'baseline']);
      expect(coolant.last.normalMin, 88);
      expect(coolant[1].sourceLabel, contains('ليس مواصفات المصنّع'));

      final trims = referenceRangesFor(
          sensorKey: 'ltft_pct',
          thresholds: const AlertThresholds(),
          thresholdSource: ThresholdSource.server);
      expect(trims.single.normalMin, -10);
      expect(trims.single.source, 'generic');

      // لا نطاق مختلق لحساس بلا مرجع.
      expect(
          referenceRangesFor(
              sensorKey: 'maf_gps',
              thresholds: const AlertThresholds(),
              thresholdSource: ThresholdSource.defaults),
          isEmpty);
    });

    test('invalid AI ranges are rejected', () {
      expect(
          SensorReferenceRange.fromJson(
              {'sensorKey': 'x', 'normalMin': 10, 'normalMax': 5}),
          isNull);
      expect(SensorReferenceRange.fromJson({'sensorKey': 'x'}), isNull);
      expect(
          SensorReferenceRange.fromJson(
                  {'sensorKey': 'x', 'normalMax': 5, 'source': 'manufacturer'},
                  forceSource: 'ai')!
              .source,
          'ai');
    });
  });
}
