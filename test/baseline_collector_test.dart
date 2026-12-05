import 'dart:math' as math;

import 'package:drive_scope/models/baseline.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/baseline_collector.dart';
import 'package:drive_scope/services/operating_condition.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime base = DateTime.utc(2026, 11, 1, 12);

LiveSample idle(
  DateTime at, {
  num coolant = 90,
  num rpm = 750,
  num? battery,
  num? ambient,
}) =>
    LiveSample(at: at, values: <String, num>{
      HealthSensorKeys.rpm: rpm,
      HealthSensorKeys.speed: 0,
      HealthSensorKeys.coolant: coolant,
      if (battery != null) HealthSensorKeys.battery: battery,
      if (ambient != null) HealthSensorKeys.ambientAir: ambient,
    });

LiveSample cruise(DateTime at, {num coolant = 92, num speed = 80}) =>
    LiveSample(at: at, values: <String, num>{
      HealthSensorKeys.rpm: 2000,
      HealthSensorKeys.speed: speed,
      HealthSensorKeys.coolant: coolant,
    });

/// يضيف [n] لقطة خمول بفاصل ثانية واحدة بدءاً من [start].
void addIdle(BaselineCollector c, DateTime start, int n,
    {num coolant = 90, num? battery, String session = 's1'}) {
  for (var i = 0; i < n; i++) {
    c.addSample(
      idle(start.add(Duration(seconds: i)), coolant: coolant, battery: battery),
      sessionId: session,
    );
  }
}

SensorConditionStats? find(
  List<SensorConditionStats> list,
  String key,
  OperatingCondition condition,
) {
  for (final item in list) {
    if (item.sensorKey == key && item.condition == condition) return item;
  }
  return null;
}

void main() {
  group('SensorConditionStats (Welford)', () {
    test('matches naive mean / sample variance / min / max', () {
      final random = math.Random(42);
      final values = List<double>.generate(
          1000, (_) => 1e6 + random.nextDouble() * 50 - 25);
      final stats = SensorConditionStats(
        sensorKey: HealthSensorKeys.coolant,
        condition: OperatingCondition.idle,
      );
      for (var i = 0; i < values.length; i++) {
        stats.add(values[i], base.add(Duration(seconds: i)), 's');
      }
      final mean = values.reduce((a, b) => a + b) / values.length;
      final variance = values
              .map((v) => (v - mean) * (v - mean))
              .reduce((a, b) => a + b) /
          (values.length - 1);

      expect(stats.count, values.length);
      expect(stats.mean, closeTo(mean, 1e-6));
      expect(stats.variance, closeTo(variance, 1e-6));
      expect(stats.stdDev, closeTo(math.sqrt(variance), 1e-6));
      expect(stats.min, values.reduce(math.min));
      expect(stats.max, values.reduce(math.max));
      expect(stats.firstAt, base);
      expect(stats.lastAt, base.add(const Duration(seconds: 999)));
    });

    test('variance is null below two samples; NaN is ignored', () {
      final stats = SensorConditionStats(
        sensorKey: HealthSensorKeys.coolant,
        condition: OperatingCondition.idle,
      );
      expect(stats.variance, isNull);
      stats.add(double.nan, base);
      expect(stats.count, 0);
      stats.add(5, base);
      expect(stats.variance, isNull);
      expect(stats.stdDev, isNull);
      stats.add(7, base);
      expect(stats.variance, closeTo(2, 1e-12));
    });

    test('merge (Chan) equals sequential accumulation', () {
      final random = math.Random(7);
      final values = List<double>.generate(400, (_) => random.nextDouble());
      final all = SensorConditionStats(
          sensorKey: 'k', condition: OperatingCondition.cruise);
      final a = SensorConditionStats(
          sensorKey: 'k', condition: OperatingCondition.cruise);
      final b = SensorConditionStats(
          sensorKey: 'k', condition: OperatingCondition.cruise);
      for (var i = 0; i < values.length; i++) {
        final at = base.add(Duration(days: i % 5));
        all.add(values[i], at, 's$i');
        (i < 150 ? a : b).add(values[i], at, 's$i');
      }
      a.merge(b);
      expect(a.count, all.count);
      expect(a.mean, closeTo(all.mean, 1e-12));
      expect(a.m2, closeTo(all.m2, 1e-9));
      expect(a.min, all.min);
      expect(a.max, all.max);
      expect(a.distinctDays, 5);
    });

    test('session and day sets are capped, keeping the newest', () {
      final stats = SensorConditionStats(
          sensorKey: 'k', condition: OperatingCondition.idle);
      for (var i = 0; i < 80; i++) {
        stats.add(1, base.add(Duration(days: i)), 'session-$i');
      }
      expect(stats.sessionIds.length, SensorConditionStats.maxSessionIds);
      expect(stats.dayKeys.length, SensorConditionStats.maxDayKeys);
      expect(stats.sessionIds.last, 'session-79');
      expect(stats.sessionIds.contains('session-0'), isFalse);
    });

    test('toJson / fromJson round-trip', () {
      final stats = SensorConditionStats(
        sensorKey: HealthSensorKeys.battery,
        condition: OperatingCondition.cruise,
        ambient: AmbientBand.hot,
      );
      stats.add(13.9, base, 'a');
      stats.add(14.2, base.add(const Duration(days: 1)), 'b');
      final restored = SensorConditionStats.fromJson(stats.toJson())!;
      expect(restored.groupKey, stats.groupKey);
      expect(restored.count, 2);
      expect(restored.mean, closeTo(stats.mean, 1e-12));
      expect(restored.m2, closeTo(stats.m2, 1e-12));
      expect(restored.sessionIds, <String>{'a', 'b'});
      expect(restored.distinctDays, 2);
    });
  });

  group('BaselineCollector', () {
    test('excludes physically implausible values and counts them', () {
      final c = BaselineCollector(vehicleId: 'v', windowStartedAt: base);
      final outcome = c.addSample(LiveSample(at: base, values: <String, num>{
        HealthSensorKeys.rpm: 750,
        HealthSensorKeys.speed: 0,
        HealthSensorKeys.coolant: 300, // > 215
        HealthSensorKeys.battery: 3, // < 5
        'unknown_key': 99999, // مفتاح غير معروف: يُتجاهل
      }));
      expect(outcome.invalidValues, 2);
      expect(c.excludedInvalidCount, 2);
      expect(outcome.condition, OperatingCondition.idle);
      expect(c.aggregates.map((s) => s.sensorKey), [HealthSensorKeys.rpm]);
      expect(c.acceptedSampleCount, 1);

      // RPM غير معقول لا يُفسد التصنيف: يُزال فيصبح الظرف غير محدد.
      final bad = c.addSample(LiveSample(
        at: base.add(const Duration(seconds: 1)),
        values: <String, num>{
          HealthSensorKeys.rpm: 20000,
          HealthSensorKeys.speed: 0,
          HealthSensorKeys.coolant: 90,
        },
      ));
      expect(bad.ineligibleCondition, isTrue);
      expect(c.excludedInvalidCount, 3);
      expect(c.excludedIneligibleConditionCount, 1);
      expect(find(c.aggregates, HealthSensorKeys.coolant,
          OperatingCondition.idle), isNull);
    });

    test('readings during active faults stay out of the healthy reference',
        () {
      final c = BaselineCollector(vehicleId: 'v', windowStartedAt: base);
      expect(c.setActiveFaultContext([' p0171 ', 'P0171', 'P0300']), isTrue);
      expect(c.activeFaultCodes, ['P0171', 'P0300']);
      addIdle(c, base, 10);
      expect(c.aggregates, isEmpty);
      expect(c.acceptedSampleCount, 0);
      expect(c.excludedDuringFaultCount, 10);
      expect(
          find(c.faultContextAggregates, HealthSensorKeys.coolant,
                  OperatingCondition.idle)!
              .count,
          10);
      // لا تصلح القراءات وقت الأعطال مرجعاً للمقارنة الأولية.
      addIdle(c, base.add(const Duration(minutes: 1)), 70);
      expect(c.preliminaryComparison(idle(base.add(const Duration(hours: 1)))),
          isEmpty);

      expect(c.setActiveFaultContext(const <String>[]), isTrue);
      addIdle(c, base.add(const Duration(minutes: 5)), 3);
      expect(c.acceptedSampleCount, 3);
      expect(c.excludedDuringFaultCount, 80);

      final json = c.snapshot(now: base).toJson();
      expect(json['faultCodesSeenInWindow'], ['P0171', 'P0300']);
      expect((json['faultContextAggregates'] as List), isNotEmpty);
      expect(json['excludedDuringFaultCount'], 80);
    });

    test('separates operating conditions; rpm is tracked at idle only', () {
      final c = BaselineCollector(vehicleId: 'v', windowStartedAt: base);
      addIdle(c, base, 5, coolant: 90);
      LiveSample? previous;
      for (var i = 0; i < 4; i++) {
        final sample =
            cruise(base.add(Duration(minutes: 1, seconds: i)), coolant: 95);
        final outcome = c.addSample(sample, previous: previous);
        if (previous != null) {
          expect(outcome.condition, OperatingCondition.cruise);
        }
        previous = sample;
      }
      // تشغيل بارد.
      c.addSample(idle(base.add(const Duration(minutes: 2)), coolant: 30));
      // تسارع: ظرف غير مؤهل.
      final a0 = cruise(base.add(const Duration(minutes: 3)), speed: 40);
      final a1 = cruise(base.add(const Duration(minutes: 3, seconds: 1)),
          speed: 60);
      c.addSample(a0);
      final accel = c.addSample(a1, previous: a0);
      expect(accel.condition, OperatingCondition.acceleration);
      expect(accel.ineligibleCondition, isTrue);

      final idleCoolant = find(
          c.aggregates, HealthSensorKeys.coolant, OperatingCondition.idle)!;
      final cruiseCoolant = find(
          c.aggregates, HealthSensorKeys.coolant, OperatingCondition.cruise)!;
      expect(idleCoolant.count, 5);
      expect(idleCoolant.mean, 90);
      expect(cruiseCoolant.count, 3);
      expect(cruiseCoolant.mean, 95);
      expect(
          find(c.aggregates, HealthSensorKeys.coolant,
                  OperatingCondition.coldStart)!
              .mean,
          30);
      expect(
          find(c.aggregates, HealthSensorKeys.rpm, OperatingCondition.idle)!
              .count,
          5);
      expect(
          find(c.aggregates, HealthSensorKeys.rpm, OperatingCondition.cruise),
          isNull);
      expect(
          find(c.aggregates, HealthSensorKeys.rpm,
              OperatingCondition.coldStart),
          isNull);
    });

    test('ambient band is a separate grouping dimension', () {
      final c = BaselineCollector(vehicleId: 'v', windowStartedAt: base);
      c.addSample(idle(base, ambient: 0));
      c.addSample(idle(base.add(const Duration(seconds: 1)), ambient: 35));
      final bands = c.aggregates
          .where((s) => s.sensorKey == HealthSensorKeys.coolant)
          .map((s) => s.ambient)
          .toSet();
      expect(bands, {AmbientBand.cold, AmbientBand.hot});
    });

    test('completeness = min(1, n/target) × min(1, days/target)', () {
      final c = BaselineCollector(
        vehicleId: 'v',
        windowStartedAt: base,
        config: const BaselineCollectorConfig(
          targetSamples: 10,
          targetDays: 2,
          minReferenceSamples: 8,
          minKeysForSufficient: 2,
        ),
      );
      expect(c.completeness().localStatus, BaselineLocalStatus.notStarted);
      expect(c.completeness().overall, 0);

      addIdle(c, base, 5); // يوم واحد، 5 عينات لكل من rpm و coolant.
      var result = c.completeness();
      expect(result.perKey[HealthSensorKeys.coolant], closeTo(0.25, 1e-12));
      expect(result.perKey[HealthSensorKeys.rpm], closeTo(0.25, 1e-12));
      expect(result.overall, closeTo(0.25, 1e-12));
      expect(result.localStatus, BaselineLocalStatus.collecting);

      addIdle(c, base.add(const Duration(seconds: 10)), 3); // 8 عينات
      expect(c.completeness().localStatus, BaselineLocalStatus.provisional);

      addIdle(c, base.add(const Duration(days: 1)), 7); // 15 عينة، يومان
      result = c.completeness();
      expect(result.perKey[HealthSensorKeys.coolant], 1);
      expect(result.overall, 1);
      expect(result.localStatus, BaselineLocalStatus.sufficientForSubmission);

      // ظرف ثانٍ أضعف لا يُنقص أفضل تقدّم للحساس.
      c.addSample(idle(base.add(const Duration(days: 2)), coolant: 30));
      expect(c.completeness().perKey[HealthSensorKeys.coolant], 1);
      final coldEntry = c.completeness().entries.firstWhere((e) =>
          e.sensorKey == HealthSensorKeys.coolant &&
          e.condition == OperatingCondition.coldStart);
      expect(coldEntry.progress, closeTo(0.1 * 0.5, 1e-12));

      // بعد الإرسال: الحساسات المعروفة تُحسب بصفر في النافذة الجديدة.
      c.markSubmitted(base.add(const Duration(days: 3)));
      result = c.completeness();
      expect(result.localStatus, BaselineLocalStatus.notStarted);
      expect(result.perKey.keys.toSet(),
          {HealthSensorKeys.coolant, HealthSensorKeys.rpm});
      expect(result.overall, 0);
    });

    test('preliminaryComparison needs ≥60 samples in the same condition', () {
      final c = BaselineCollector(vehicleId: 'v', windowStartedAt: base);
      addIdle(c, base, 59, coolant: 90);
      final probe = idle(base.add(const Duration(hours: 1)), coolant: 99);
      expect(c.preliminaryComparison(probe), isEmpty);

      addIdle(c, base.add(const Duration(minutes: 5)), 1, coolant: 90);
      final items = c.preliminaryComparison(probe);
      final coolant =
          items.firstWhere((i) => i.sensorKey == HealthSensorKeys.coolant);
      expect(coolant.condition, OperatingCondition.idle);
      expect(coolant.referenceMean, 90);
      expect(coolant.currentValue, 99);
      expect(coolant.deviationPct, closeTo(10, 1e-9));
      expect(coolant.sampleCount, 60);
      expect(coolant.source, PreliminaryReferenceSource.currentWindow);

      // ظرف مختلف (سير ثابت): لا مرجع سير → لا مقارنة.
      final c0 = cruise(base.add(const Duration(hours: 2)));
      final c1 = cruise(base.add(const Duration(hours: 2, seconds: 1)));
      expect(c.preliminaryComparison(c1, previous: c0), isEmpty);

      // نطاق حرارة خارجية معروف ومختلف عن المرجع → لا مقارنة.
      expect(
          c.preliminaryComparison(
              idle(base.add(const Duration(hours: 3)), ambient: 35)),
          isEmpty);

      // بعد الإرسال يصبح المرجع آخر دفعة مُرسلة.
      c.markSubmitted(base.add(const Duration(hours: 4)));
      final after = c.preliminaryComparison(probe);
      expect(after.first.source, PreliminaryReferenceSource.lastSubmitted);
      expect(c.aggregates, isEmpty);
      expect(c.lastSubmittedReference, isNotEmpty);
    });

    test('failed submission merges the sealed window back', () {
      final c = BaselineCollector(vehicleId: 'v', windowStartedAt: base);
      addIdle(c, base, 10);
      final originalId = c.collectionId;
      final batch =
          c.beginSubmission(now: base.add(const Duration(minutes: 1)));
      expect(batch.collectionId, originalId);
      expect(batch.acceptedSampleCount, 10);
      expect(c.hasPendingSubmission, isTrue);
      expect(c.acceptedSampleCount, 0);

      // قراءات تصل أثناء الإرسال لا تضيع.
      addIdle(c, base.add(const Duration(minutes: 2)), 4);
      c.abortSubmission();
      expect(c.hasPendingSubmission, isFalse);
      expect(c.acceptedSampleCount, 14);
      expect(c.collectionId, originalId);
      expect(
          find(c.aggregates, HealthSensorKeys.coolant,
                  OperatingCondition.idle)!
              .count,
          14);
      expect(c.lastSubmittedAt, isNull);

      c.beginSubmission(now: base.add(const Duration(minutes: 3)));
      addIdle(c, base.add(const Duration(minutes: 4)), 2);
      c.markSubmitted(base.add(const Duration(minutes: 5)));
      expect(c.lastSubmittedCollectionId, originalId);
      expect(c.acceptedSampleCount, 2);
      expect(
          find(c.lastSubmittedReference, HealthSensorKeys.coolant,
                  OperatingCondition.idle)!
              .count,
          14);
      expect(c.collectionId, isNot(originalId));
    });

    test('batch JSON exposes the documented fields', () {
      final c = BaselineCollector(vehicleId: 'vehicle:1', windowStartedAt: base);
      addIdle(c, base, 3, battery: 14.1);
      final json = c.snapshot(now: base, appVersion: '0.1.0+1').toJson();
      expect(
          json.keys.toSet(),
          containsAll(<String>[
            'schemaVersion',
            'collectionId',
            'vehicleId',
            'windowStartedAt',
            'generatedAt',
            'collectedFrom',
            'collectedTo',
            'odometerKm',
            'appVersion',
            'aggregates',
            'faultContextAggregates',
            'excludedInvalidCount',
            'excludedDuringFaultCount',
            'excludedIneligibleConditionCount',
            'acceptedSampleCount',
            'activeFaultCodes',
            'faultCodesSeenInWindow',
            'localCompleteness',
            'localStatus',
            'collectionTargets',
          ]));
      expect(json['vehicleId'], 'vehicle:1');
      expect(json['collectedFrom'], base.toIso8601String());
      final first = (json['aggregates'] as List).first as Map;
      expect(first['sensorKey'], HealthSensorKeys.rpm);
      expect(first['condition'], 'idle');
      expect(first['count'], 3);
    });

    test('state round-trips through JSON, merging an unresolved pending batch',
        () {
      final c = BaselineCollector(vehicleId: 'v', windowStartedAt: base);
      addIdle(c, base, 6);
      c.setActiveFaultContext(['P0420']);
      addIdle(c, base.add(const Duration(minutes: 1)), 2);
      c.beginSubmission(now: base.add(const Duration(minutes: 2)));
      addIdle(c, base.add(const Duration(minutes: 3)), 1);

      final restore =
          BaselineCollector.fromJson(c.toJson(), vehicleId: 'v')!;
      final r = restore.collector;
      expect(restore.droppedEntries, 0);
      expect(r.hasPendingSubmission, isFalse);
      expect(r.excludedDuringFaultCount, 3);
      expect(r.acceptedSampleCount, 6);
      expect(r.activeFaultCodes, ['P0420']);
      expect(r.windowStartedAt, base);

      expect(BaselineCollector.fromJson(c.toJson(), vehicleId: 'other'),
          isNull);
      expect(BaselineCollector.fromJson('garbage', vehicleId: 'v'), isNull);
    });
  });
}
