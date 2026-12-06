import 'dart:convert';

import 'package:drive_scope/data/baseline_store.dart';
import 'package:drive_scope/models/baseline.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/baseline_collector.dart';
import 'package:drive_scope/services/operating_condition.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final DateTime base = DateTime.utc(2026, 11, 1, 12);

LiveSample idle(DateTime at, {num coolant = 90}) =>
    LiveSample(at: at, values: <String, num>{
      HealthSensorKeys.rpm: 750,
      HealthSensorKeys.speed: 0,
      HealthSensorKeys.coolant: coolant,
    });

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('collector state round-trips per vehicle', () async {
    final store = BaselineStore();
    final collector =
        BaselineCollector(vehicleId: 'vehicle:a', windowStartedAt: base);
    for (var i = 0; i < 20; i++) {
      collector.addSample(
          idle(base.add(Duration(seconds: i)), coolant: 88 + i % 3),
          sessionId: 's1');
    }
    collector.setActiveFaultContext(['P0171']);
    collector.addSample(idle(base.add(const Duration(minutes: 1))));
    collector.markSubmitted(base.add(const Duration(minutes: 2)));
    collector.addSample(idle(base.add(const Duration(minutes: 3))));
    await store.saveCollector(collector);

    final loaded = await store.loadCollector('vehicle:a', now: base);
    expect(loaded.restored, isTrue);
    expect(loaded.corrupted, isFalse);
    expect(loaded.warning, isNull);
    final r = loaded.collector;
    expect(r.lastSubmittedAt, base.add(const Duration(minutes: 2)));
    expect(r.activeFaultCodes, ['P0171']);
    expect(r.excludedDuringFaultCount, 1);
    final reference = r.lastSubmittedReference.firstWhere((s) =>
        s.sensorKey == HealthSensorKeys.coolant &&
        s.condition == OperatingCondition.idle);
    final original = collector.lastSubmittedReference.firstWhere((s) =>
        s.sensorKey == HealthSensorKeys.coolant &&
        s.condition == OperatingCondition.idle);
    expect(reference.count, original.count);
    expect(reference.mean, closeTo(original.mean, 1e-12));
    expect(reference.m2, closeTo(original.m2, 1e-12));

    // مركبة أخرى لا ترى هذه الحالة.
    final other = await store.loadCollector('vehicle:b', now: base);
    expect(other.restored, isFalse);
    expect(other.collector.lastSubmittedReference, isEmpty);
  });

  test('corrupt JSON is preserved in a backup key, not silently wiped',
      () async {
    final key = BaselineStore.collectorKey('vehicle:a');
    SharedPreferences.setMockInitialValues(<String, Object>{key: '{broken'});
    final store = BaselineStore();
    final loaded = await store.loadCollector('vehicle:a', now: base);
    expect(loaded.corrupted, isTrue);
    expect(loaded.restored, isFalse);
    expect(loaded.warning, isNotNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(BaselineStore.corruptBackupKey(key)), '{broken');
    // الأصل لم يُمس حتى أول حفظ صريح.
    expect(prefs.getString(key), '{broken');
  });

  test('partially corrupt entries are skipped, counted and backed up',
      () async {
    final collector =
        BaselineCollector(vehicleId: 'vehicle:a', windowStartedAt: base);
    collector.addSample(idle(base));
    final json = collector.toJson();
    final current = json['current'] as Map<String, dynamic>;
    (current['aggregates'] as List).add(<String, dynamic>{'sensorKey': 'x'});
    final raw = jsonEncode(json);
    final key = BaselineStore.collectorKey('vehicle:a');
    SharedPreferences.setMockInitialValues(<String, Object>{key: raw});

    final loaded = await BaselineStore().loadCollector('vehicle:a', now: base);
    expect(loaded.restored, isTrue);
    expect(loaded.droppedEntries, 1);
    expect(loaded.warning, contains('1'));
    expect(loaded.collector.acceptedSampleCount, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(BaselineStore.corruptBackupKey(key)), raw);
  });

  test('remote comparison cache round-trips with fetchedAt', () async {
    final store = BaselineStore();
    expect(await store.loadRemote('vehicle:a'), isNull);
    const comparison = BaselineComparison(
      vehicleId: 'vehicle:a',
      baselineVersion: '7',
      status: 'establishing',
      completeness: 0.3,
      deviations: [
        BaselineDeviation(sensorKey: 'battery_v', deviationPct: -4.2),
      ],
    );
    final fetchedAt = DateTime.utc(2026, 11, 2, 9);
    await store.saveRemote('vehicle:a', comparison, fetchedAt);
    final cached = (await store.loadRemote('vehicle:a'))!;
    expect(cached.fetchedAt, fetchedAt);
    expect(cached.comparison.toJson(), comparison.toJson());
    expect(cached.comparison.confidence, isNull);
  });

  test('corrupt remote cache returns null and keeps a backup', () async {
    final key = BaselineStore.remoteKey('vehicle:a');
    SharedPreferences.setMockInitialValues(<String, Object>{key: 'nope'});
    expect(await BaselineStore().loadRemote('vehicle:a'), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(BaselineStore.corruptBackupKey(key)), 'nope');
  });
}
