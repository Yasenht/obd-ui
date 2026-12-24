/// سجل شذوذ الحساسات ودورة حياته لكل مركبة (مواصفة §9 و§10).
///
/// لا يكتشف شيئاً بنفسه: يستهلك ناتج `LiveAlertEvaluator` (المحرك الوحيد
/// للكشف) ويحوّله إلى حلقات: محتمل ← مؤكد ← مستمر/متصاعد ← عاد طبيعياً.
/// حلقة واحدة تُحدَّث في مكانها طوال الحالة — لا سجل لكل قراءة. والإشعارات
/// نفسها تمر عبر `NotificationCenter` (المصدر الوحيد للإشعارات)؛ هنا يُضاف
/// فقط معرّف الحلقة والأكواد ذات الصلة إلى المرشّح قبل نشره.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/live_value.dart';
import '../models/sensor_anomaly.dart';
import '../models/vehicle_notification.dart';
import 'dtc_classifier.dart';
import 'local_alert_rules.dart';

class SensorAnomalyTracker extends ChangeNotifier {
  SensorAnomalyTracker({
    Future<SharedPreferences> Function()? preferencesLoader,
    DateTime Function()? clock,
    this.onSync,
    this.persistAfter = const Duration(minutes: 5),
    this.historyCap = 100,
    this.syncThrottle = const Duration(seconds: 60),
  })  : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  static const String storagePrefix = 'sensor_anomalies_v1.';

  /// طلب مزامنة سجل مع الخادم (صندوق الإرسال المؤجل — آخر نسخة تفوز).
  final void Function(SensorAnomalyRecord record)? onSync;

  /// مدة بعدها تصبح الحلقة المؤكدة "مستمرة".
  final Duration persistAfter;
  final int historyCap;

  /// أقصى تواتر لمزامنة تحديثات القيم أثناء الحلقة المفتوحة.
  final Duration syncThrottle;
  final Future<SharedPreferences> Function() _preferencesLoader;
  final DateTime Function() _clock;

  /// الأحدث أولاً، لكل مركبة.
  final Map<String, List<SensorAnomalyRecord>> _records =
      <String, List<SensorAnomalyRecord>>{};
  final Map<String, Future<void>> _loading = <String, Future<void>>{};
  final Map<String, List<PotentialAnomaly>> _potential =
      <String, List<PotentialAnomaly>>{};
  final Map<String, DateTime> _lastSynced = <String, DateTime>{};
  final Map<String, DateTime> _lastPersisted = <String, DateTime>{};
  bool _disposed = false;
  int _sequence = 0;

  DateTime _now() => _clock().toUtc();

  // ------------------------------------------------------------ قراءة

  List<SensorAnomalyRecord> recordsFor(String vehicleKey) =>
      List<SensorAnomalyRecord>.unmodifiable(
          _records[vehicleKey] ?? const <SensorAnomalyRecord>[]);

  List<SensorAnomalyRecord> openFor(String vehicleKey) =>
      recordsFor(vehicleKey).where((r) => r.status.open).toList();

  SensorAnomalyRecord? byId(String vehicleKey, String id) {
    for (final record
        in _records[vehicleKey] ?? const <SensorAnomalyRecord>[]) {
      if (record.id == id) return record;
    }
    return null;
  }

  /// سجلات حساس معيّن (الأحدث أولاً).
  List<SensorAnomalyRecord> forSensor(String vehicleKey, String sensorKey) =>
      recordsFor(vehicleKey).where((r) => r.sensorKey == sensorKey).toList();

  List<PotentialAnomaly> potentialFor(String vehicleKey) =>
      List<PotentialAnomaly>.unmodifiable(
          _potential[vehicleKey] ?? const <PotentialAnomaly>[]);

  /// حالة الحساس للعرض. [supported] = المركبة أعلنت دعمه.
  SensorStatus statusFor(
    String? vehicleKey,
    String sensorKey, {
    required LiveValue? value,
    required DateTime now,
    required Duration staleAfter,
    bool supported = true,
  }) {
    if (value == null) {
      return supported
          ? SensorStatus.insufficientData
          : SensorStatus.unavailable;
    }
    if (value.isStaleAt(now, staleAfter)) return SensorStatus.stale;
    if (vehicleKey != null) {
      SensorAnomalyRecord? worst;
      for (final record in openFor(vehicleKey)) {
        if (record.sensorKey != sensorKey) continue;
        if (worst == null || record.severity.rank > worst.severity.rank) {
          worst = record;
        }
      }
      if (worst != null) {
        if (worst.severity == NotificationSeverity.critical) {
          return SensorStatus.critical;
        }
        return switch (worst.type) {
          SensorAnomalyType.aboveRange ||
          SensorAnomalyType.rapidIncrease =>
            SensorStatus.aboveExpected,
          SensorAnomalyType.belowRange ||
          SensorAnomalyType.rapidDecrease =>
            SensorStatus.belowExpected,
          SensorAnomalyType.fluctuation => SensorStatus.abnormalFluctuation,
          _ => SensorStatus.warning,
        };
      }
      if (potentialFor(vehicleKey).any((p) => p.sensorKey == sensorKey)) {
        return SensorStatus.monitoring;
      }
    }
    if (value.count < 3) return SensorStatus.insufficientData;
    return SensorStatus.normal;
  }

  // ------------------------------------------------------------ تخزين

  Future<void> load(String vehicleKey) =>
      _loading[vehicleKey] ??= _load(vehicleKey);

  Future<void> _load(String vehicleKey) async {
    try {
      final prefs = await _preferencesLoader();
      final raw = prefs.getString('$storagePrefix$vehicleKey');
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final loaded = <SensorAnomalyRecord>[
        for (final item in decoded)
          if (SensorAnomalyRecord.fromJson(item) case final record?)
            if (record.vehicleId == vehicleKey) record,
      ];
      final known = (_records[vehicleKey] ?? const <SensorAnomalyRecord>[])
          .map((r) => r.id)
          .toSet();
      _records[vehicleKey] = <SensorAnomalyRecord>[
        ...?_records[vehicleKey],
        ...loaded.where((r) => !known.contains(r.id)),
      ]..sort((a, b) => b.firstDetectedAt.compareTo(a.firstDetectedAt));
      _notify();
    } catch (error) {
      debugPrint('SensorAnomalyTracker: load failed: $error');
    }
  }

  /// حُذفت المركبة نهائياً: ينساها المتتبع، ومحو القرص على المستدعي.
  void forget(String vehicleKey) {
    _records.remove(vehicleKey);
    _loading.remove(vehicleKey);
    _lastPersisted.remove(vehicleKey);
    _notify();
  }

  Future<void> _persist(String vehicleKey) async {
    try {
      final prefs = await _preferencesLoader();
      await prefs.setString(
          '$storagePrefix$vehicleKey',
          jsonEncode(<Map<String, dynamic>>[
            for (final record in _records[vehicleKey] ?? const [])
              record.toJson(),
          ]));
      _lastPersisted[vehicleKey] = _now();
    } catch (error) {
      debugPrint('SensorAnomalyTracker: persist failed: $error');
    }
  }

  /// دمج سجلات قادمة من الخادم (جهاز آخر) دون استبدال سجلات محلية.
  Future<int> mergeRemote(
      String vehicleKey, List<Map<String, dynamic>> items) async {
    await load(vehicleKey);
    final list =
        _records.putIfAbsent(vehicleKey, () => <SensorAnomalyRecord>[]);
    final known = list.map((r) => r.id).toSet();
    var added = 0;
    for (final raw in items) {
      final record = SensorAnomalyRecord.fromJson(raw);
      if (record == null ||
          record.vehicleId != vehicleKey ||
          known.contains(record.id)) {
        continue;
      }
      // سجل من جهاز آخر لا يُعدّ مفتوحاً هنا (لا قراءات حية له على هذا الجهاز).
      if (record.status.open) record.status = SensorAnomalyStatus.recovered;
      list.add(record);
      known.add(record.id);
      added++;
    }
    if (added == 0) return 0;
    list.sort((a, b) => b.firstDetectedAt.compareTo(a.firstDetectedAt));
    _cap(list);
    _notify();
    await _persist(vehicleKey);
    return added;
  }

  void _cap(List<SensorAnomalyRecord> list) {
    while (list.length > historyCap) {
      // يُحذف الأقدم المغلق أولاً؛ المفتوح لا يُحذف.
      final index = list.lastIndexWhere((r) => !r.status.open);
      if (index < 0) break;
      list.removeAt(index);
    }
  }

  // ------------------------------------------------------------ الاستيعاب

  /// يستوعب ناتج تقييم لقطة ويعيد المرشّحين مُثرين بمعرّف الحلقة والأكواد
  /// ذات الصلة — جاهزين للنشر عبر `NotificationCenter`.
  List<VehicleNotification> ingest(
    String vehicleKey,
    LiveAlertEvaluation evaluation, {
    required Map<String, num> values,
    required DateTime at,
    Iterable<String> activeDtcs = const <String>[],
    String? scanId,
  }) {
    final list =
        _records.putIfAbsent(vehicleKey, () => <SensorAnomalyRecord>[]);
    final when = at.toUtc();
    var structural = false;
    final changedRecords = <SensorAnomalyRecord>{};
    final enriched = <VehicleNotification>[];

    for (final candidate in evaluation.candidates) {
      final condition = candidate.conditionKey;
      final details = candidate.anomaly;
      if (condition == null || details == null) {
        enriched.add(candidate);
        continue;
      }
      final related = relatedDtcsFor(condition, activeDtcs);
      var record = _open(list, condition);
      if (record == null) {
        record = SensorAnomalyRecord(
          id: 'anomaly:$vehicleKey:$condition:'
              '${when.microsecondsSinceEpoch}:${_sequence++}',
          vehicleId: vehicleKey,
          sensorKey: details.sensorKey,
          conditionKey: condition,
          type: details.type,
          severity: candidate.severity,
          maxSeverity: candidate.severity,
          firstDetectedAt: when,
          lastDetectedAt: when,
          status: SensorAnomalyStatus.confirmed,
          pid: details.pid,
          unit: candidate.sensorUnit,
          operatingCondition: details.operatingCondition,
          relatedScanId: scanId,
          occurrences:
              list.where((r) => r.conditionKey == condition).length + 1,
          title: candidate.title,
        )..notificationIds.add(candidate.id);
        list.insert(0, record);
        structural = true;
      } else {
        record.lastDetectedAt = when;
        if (candidate.severity.rank > record.severity.rank) {
          record
            ..severity = candidate.severity
            ..maxSeverity = candidate.severity
            ..type = details.type
            ..status = SensorAnomalyStatus.escalated
            ..title = candidate.title
            ..dedupeKey = candidate.dedupeKey;
          record.notificationIds.add(candidate.id);
          structural = true;
        }
      }
      final deviation = details.deviation;
      if (deviation != null &&
          (record.maxDeviation == null || deviation > record.maxDeviation!)) {
        record.maxDeviation = deviation;
      }
      for (final code in related) {
        if (!record.relatedDtcs.contains(code)) {
          record.relatedDtcs.add(code);
          structural = true;
        }
      }
      changedRecords.add(record);
      enriched.add(candidate.copyWith(
        anomaly: details.copyWith(
          anomalyId: record.id,
          relatedDtcs: List<String>.unmodifiable(record.relatedDtcs),
        ),
      ));
    }

    // القيم أثناء الحلقة (حتى داخل هامش التخلّف) والحالة الزمنية والتعافي.
    for (final record in list.where((r) => r.status.open).toList()) {
      if (record.conditionKey.startsWith('drift:')) continue;
      final value = values[record.sensorKey];
      if (value != null && value.isFinite) {
        record.addValue(value.toDouble());
        changedRecords.add(record);
      }
      if (!evaluation.activeConditions.contains(record.conditionKey)) {
        record
          ..status = SensorAnomalyStatus.recovered
          ..recoveredAt = when;
        changedRecords.add(record);
        structural = true;
        continue;
      }
      if (record.status == SensorAnomalyStatus.confirmed &&
          when.difference(record.firstDetectedAt) >= persistAfter) {
        record.status = SensorAnomalyStatus.persistent;
        structural = true;
      }
    }

    _potential[vehicleKey] = evaluation.potential;
    _cap(list);
    _flush(vehicleKey, changedRecords, structural, when);
    return enriched;
  }

  /// الانحراف التدريجي عن خط الأساس (يُقيَّم كل بضع دقائق لا مع كل لقطة).
  List<VehicleNotification> ingestDrift(
    String vehicleKey,
    BaselineDriftResult result, {
    required DateTime at,
    Iterable<String> activeDtcs = const <String>[],
  }) {
    final list =
        _records.putIfAbsent(vehicleKey, () => <SensorAnomalyRecord>[]);
    final when = at.toUtc();
    final changed = <SensorAnomalyRecord>{};
    final enriched = <VehicleNotification>[];
    for (final candidate in result.candidates) {
      final condition = candidate.conditionKey!;
      final details = candidate.anomaly!;
      var record = _open(list, condition);
      if (record == null) {
        record = SensorAnomalyRecord(
          id: 'anomaly:$vehicleKey:$condition:'
              '${when.microsecondsSinceEpoch}:${_sequence++}',
          vehicleId: vehicleKey,
          sensorKey: details.sensorKey,
          conditionKey: condition,
          type: details.type,
          severity: candidate.severity,
          maxSeverity: candidate.severity,
          firstDetectedAt: when,
          lastDetectedAt: when,
          status: SensorAnomalyStatus.confirmed,
          pid: details.pid,
          unit: candidate.sensorUnit,
          operatingCondition: details.operatingCondition,
          occurrences:
              list.where((r) => r.conditionKey == condition).length + 1,
          title: candidate.title,
        )..notificationIds.add(candidate.id);
        list.insert(0, record);
      } else {
        record.lastDetectedAt = when;
        if (record.status == SensorAnomalyStatus.confirmed &&
            when.difference(record.firstDetectedAt) >= persistAfter) {
          record.status = SensorAnomalyStatus.persistent;
        }
      }
      final value = candidate.sensorValue;
      if (value != null) record.addValue(value.toDouble());
      if (details.deviation != null &&
          (record.maxDeviation == null ||
              details.deviation! > record.maxDeviation!)) {
        record.maxDeviation = details.deviation;
      }
      changed.add(record);
      enriched.add(
          candidate.copyWith(anomaly: details.copyWith(anomalyId: record.id)));
    }
    for (final record in list.where((r) =>
        r.status.open &&
        r.conditionKey.startsWith('drift:') &&
        !result.driftingGroups.contains(r.conditionKey.substring(6)))) {
      record
        ..status = SensorAnomalyStatus.recovered
        ..recoveredAt = when;
      changed.add(record);
    }
    _flush(vehicleKey, changed, changed.isNotEmpty, when);
    return enriched;
  }

  /// مفاتيح حالات الانحراف التدريجي التي أُغلقت للتو (لحلّ إشعاراتها).
  Set<String> recoveredDriftConditions(String vehicleKey, DateTime since) => {
        for (final record in recordsFor(vehicleKey))
          if (record.conditionKey.startsWith('drift:') &&
              record.recoveredAt != null &&
              !record.recoveredAt!.isBefore(since))
            record.conditionKey,
      };

  /// عند إعادة الاتصال: الشذوذ المحتمل يُنسى (يُعاد التحقق بقراءات جديدة).
  void resetPotential([String? vehicleKey]) {
    if (vehicleKey == null) {
      _potential.clear();
    } else {
      _potential.remove(vehicleKey);
    }
    _notify();
  }

  SensorAnomalyRecord? _open(List<SensorAnomalyRecord> list, String condition) {
    for (final record in list) {
      if (record.conditionKey == condition && record.status.open) return record;
    }
    return null;
  }

  void _flush(String vehicleKey, Set<SensorAnomalyRecord> changed,
      bool structural, DateTime at) {
    if (changed.isEmpty && !structural) {
      _notify();
      return;
    }
    for (final record in changed) {
      final last = _lastSynced[record.id];
      final closed = !record.status.open;
      if (structural ||
          closed ||
          last == null ||
          at.difference(last) >= syncThrottle) {
        _lastSynced[record.id] = at;
        onSync?.call(record);
      }
    }
    final lastSave = _lastPersisted[vehicleKey];
    if (structural ||
        lastSave == null ||
        at.difference(lastSave) >= syncThrottle) {
      unawaited(_persist(vehicleKey));
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
