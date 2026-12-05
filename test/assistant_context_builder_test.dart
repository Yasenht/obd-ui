// بناء سياق المساعد من السجلات الفعلية: اللقطات الحية، المراجع، الملخصات،
// حالة المزامنة، والاقتراحات المحلية. + عارض Markdown الخفيف.
import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/models/baseline.dart';
import 'package:drive_scope/models/live_value.dart';
import 'package:drive_scope/models/maintenance_plan.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/assistant_context_builder.dart';
import 'package:drive_scope/widgets/assistant_markdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _v1 = 'vehicle:veh-1';
final _now = DateTime.utc(2026, 12, 3, 10);

LiveValue _live(String key, num value,
    {Duration age = Duration.zero, String unit = '', String source = 'ecu'}) {
  final value0 = LiveValue(
    key: key,
    label: HealthSensorKeys.label(key),
    unit: unit,
    value: value,
    at: _now.subtract(age + const Duration(seconds: 20)),
    source: source,
  );
  value0.update(value * 1.1, _now.subtract(age + const Duration(seconds: 10)));
  value0.update(value, _now.subtract(age));
  return value0;
}

DtcRecord _dtc(String code,
        {bool active = false, bool returned = false, int reappear = 0}) =>
    DtcRecord(
      code: code,
      status: DtcState.confirmed,
      firstSeenAt: DateTime.utc(2026, 10, 1),
      lastSeenAt: DateTime.utc(2026, 12, 1),
      occurrenceCount: 3,
      scanCount: 4,
      activeInLatestScan: active,
      source: ObservationOrigin.ecu,
      returnedAfterClear: returned,
      reappearanceCount: reappear,
    );

void main() {
  const builder = AssistantContextBuilder();

  group('live snapshots (existing live values only)', () {
    test(
        'stale readings are excluded and named; timestamps, units, source kept',
        () {
      final snapshot = builder.liveSnapshot(
        values: [
          _live(HealthSensorKeys.rpm, 820),
          _live(HealthSensorKeys.speed, 0, unit: 'km/h'),
          _live(HealthSensorKeys.coolant, 91, unit: '°C'),
          _live(HealthSensorKeys.battery, 13.9, unit: 'V', source: 'adapter'),
          _live(HealthSensorKeys.ltft, 9,
              unit: '%', age: const Duration(seconds: 40)),
        ],
        now: _now,
        staleAfter: const Duration(seconds: 12),
      )!;
      expect(snapshot.readings.map((r) => r.parameter), [
        HealthSensorKeys.rpm,
        HealthSensorKeys.speed,
        HealthSensorKeys.coolant,
        HealthSensorKeys.battery,
      ]);
      expect(snapshot.excludedStale, [HealthSensorKeys.ltft]);
      final coolant = snapshot.readings[2];
      expect(coolant.unit, 'celsius');
      expect(coolant.unitLabel, '°C');
      expect(coolant.sampledAt, _now);
      expect(coolant.source, 'obd');
      expect(snapshot.readings[3].source, 'adapter');
      expect(snapshot.readings[3].unit, 'volt');
      // سرعة 0 ودورات منخفضة وحرارة دافئة ⇒ خمول.
      expect(snapshot.operatingCondition, 'idle');
      expect(snapshot.isLive, isTrue);
      final json = snapshot.toJson();
      expect(json['available'], isTrue);
      expect(json['excludedStale'], [HealthSensorKeys.ltft]);
      expect(json.containsKey('windowStart'), isFalse);
    });

    test('session summary carries min/max/avg and the recording window', () {
      final started = _now.subtract(const Duration(minutes: 5));
      final snapshot = builder.liveSnapshot(
        values: [_live(HealthSensorKeys.coolant, 90, unit: '°C')],
        now: _now,
        staleAfter: const Duration(seconds: 12),
        keys: {HealthSensorKeys.coolant},
        mode: AssistantLiveSnapshotMode.session,
        sessionStartedAt: started,
      )!;
      final reading = snapshot.readings.single;
      expect(reading.min, 90);
      expect(reading.max, closeTo(99, 0.01));
      expect(reading.count, 3);
      expect(reading.average, isNotNull);
      expect(snapshot.windowStart, started);
      expect(snapshot.windowEnd, _now);
    });

    test('nothing fresh → no snapshot (never stale data presented as current)',
        () {
      expect(
        builder.liveSnapshot(
          values: [
            _live(HealthSensorKeys.rpm, 800, age: const Duration(minutes: 2))
          ],
          now: _now,
          staleAfter: const Duration(seconds: 12),
        ),
        isNull,
      );
    });

    test('only selected sensors are sent, capped', () {
      final values = [
        for (final key in AssistantContextBuilder.coreLiveKeys) _live(key, 1),
      ];
      final snapshot = builder.liveSnapshot(
          values: values,
          now: _now,
          staleAfter: const Duration(seconds: 12),
          keys: {HealthSensorKeys.battery})!;
      expect(snapshot.readings.single.parameter, HealthSensorKeys.battery);
      final all = builder.liveSnapshot(
          values: values, now: _now, staleAfter: const Duration(seconds: 12))!;
      expect(all.readings.length,
          lessThanOrEqualTo(AssistantContextBuilder.maxSnapshotReadings));
    });

    test('recording attachment sends the summary, never the samples', () {
      final attachment = builder.recordingAttachment(
          _v1,
          {
            'id': 'rec-1',
            'vehicleId': _v1,
            'startedAt': '2026-12-03T09:00:00.000Z',
            'endedAt': '2026-12-03T09:10:00.000Z',
            'sampleCount': 300,
            'summary': {
              'rpm': {
                'label': 'RPM',
                'unit': 'rpm',
                'min': 700,
                'max': 3000,
                'avg': 1500,
                'count': 300
              }
            },
            'samples': [
              {
                'at': '2026-12-03T09:00:00.000Z',
                'values': {'rpm': 700}
              }
            ],
          },
          pendingUpload: true)!;
      expect(attachment.syncStatus, AssistantSyncStatus.pending);
      expect(attachment.inline!.containsKey('samples'), isFalse);
      expect(attachment.inline!['startedAt'], '2026-12-03T09:00:00.000Z');
      expect(attachment.inline!['endedAt'], '2026-12-03T09:10:00.000Z');
      expect(
          builder.recordingAttachment(
              _v1, {'id': 'rec-2', 'vehicleId': 'vehicle:other'}),
          isNull);
    });
  });

  group('record references', () {
    test('sessions: id only when confirmed on the server, summary otherwise',
        () {
      final session = DiagnosticScanSession(
        id: 'scan-1',
        vehicleId: _v1,
        mode: ScanMode.comprehensive,
        startedAt: DateTime.utc(2026, 12, 1, 8),
        status: ScanStatus.completed,
        readOnly: true,
        dtcCodes: const ['P0300'],
        pendingCodes: const ['P0171'],
        milOn: true,
      );
      final synced =
          builder.sessionAttachment(session, confirmedOnServer: true);
      expect(synced.syncStatus, AssistantSyncStatus.synced);
      expect(synced.inline, isNull);
      final local =
          builder.sessionAttachment(session, confirmedOnServer: false);
      expect(local.syncStatus, AssistantSyncStatus.unknown);
      expect(local.inline!['dtcCodes'], ['P0300']);
      expect(local.inline!['pendingCodes'], ['P0171']);
      expect(local.inline!['milOn'], isTrue);
    });

    test('records of unregistered identities are refused', () {
      final session = DiagnosticScanSession(
        id: 'scan-2',
        vehicleId: 'vin:1HGCM82633A004352',
        mode: ScanMode.comprehensive,
        startedAt: _now,
        status: ScanStatus.completed,
        readOnly: true,
      );
      expect(() => builder.sessionAttachment(session, confirmedOnServer: false),
          throwsArgumentError);
    });

    test('DTC attachment carries the known history only', () {
      final attachment = builder.dtcAttachment(
        vehicleId: _v1,
        code: ' p0300 ',
        record: _dtc('P0300', returned: true, reappear: 1),
        description: 'إخفاق إشعال عشوائي',
      );
      expect(attachment.id, 'P0300');
      expect(attachment.inline!['returnedAfterClear'], isTrue);
      expect(attachment.inline!['occurrenceCount'], 3);
      expect(attachment.inline!['firstSeenAt'], '2026-10-01T00:00:00.000Z');
      final bare = builder.dtcAttachment(vehicleId: _v1, code: 'P0420');
      expect(bare.inline!.keys, ['code']);
    });

    test('maintenance notes are sanitised and capped', () {
      final record = MaintenanceRecord(
        id: 'mr-1',
        vehicleId: _v1,
        type: MaintenanceType.repair,
        title: 'استبدال حساس MAF',
        performedAt: DateTime.utc(2026, 11, 20),
        createdAt: DateTime.utc(2026, 11, 20),
        notes: 'ملاحظة\u0007${'x' * 900}',
      );
      final attachment = builder.maintenanceRecordAttachment(record);
      expect(attachment.syncStatus, AssistantSyncStatus.localOnly);
      final notes = attachment.inline!['userNotes'] as String;
      expect(notes.length, 500);
      expect(notes.contains('\u0007'), isFalse);
    });

    test('sensor history gives statistics of recorded readings only', () {
      SensorReading reading(num value, int day, {String vehicle = _v1}) =>
          SensorReading(
            id: 'r$day$vehicle',
            vehicleId: vehicle,
            key: HealthSensorKeys.ltft,
            label: 'LTFT',
            value: value,
            unit: '%',
            recordedAt: DateTime.utc(2026, 11, day),
            source: ObservationOrigin.ecu,
          );
      final attachment =
          builder.sensorHistoryAttachment(_v1, HealthSensorKeys.ltft, [
        reading(4, 1),
        reading(8, 10),
        reading(12, 20),
        reading(99, 21, vehicle: 'vehicle:other'),
      ])!;
      expect(attachment.inline!['count'], 3);
      expect(attachment.inline!['min'], 4);
      expect(attachment.inline!['max'], 12);
      expect((attachment.inline!['latest'] as Map)['value'], 12);
      expect(builder.sensorHistoryAttachment(_v1, HealthSensorKeys.rpm, []),
          isNull);
    });
  });

  group('local suggestions', () {
    MaintenanceDueStatus due(MaintenanceDueState state) => MaintenanceDueStatus(
          item: const MaintenancePlanItem(
              id: 'oil',
              vehicleId: _v1,
              category: MaintenanceCategory.engineOil),
          state: state,
          remainingKm: 300,
        );

    test('derived from the vehicle condition, then general fallbacks', () {
      final suggestions = builder.localSuggestions(
        vehicleId: _v1,
        activeCodes: const ['P0300'],
        dtcRecords: [_dtc('P0171', returned: true)],
        maintenance: [due(MaintenanceDueState.overdue)],
        baseline: const BaselineComparison(deviations: [
          BaselineDeviation(sensorKey: HealthSensorKeys.ltft, deviationPct: 25),
        ]),
        healthScore: 48,
        max: 20,
      );
      final texts = suggestions.map((s) => s.text).join('\n');
      expect(texts, contains('P0171')); // عاد بعد المسح
      expect(texts, contains('P0300')); // عطل نشط
      expect(texts, contains('المتأخرة'));
      expect(texts, contains('تعديل وقود طويل المدى'));
      expect(texts, contains('درجة صحة'));
      expect(suggestions.last.origin, AssistantSuggestionOrigin.general);
      final active = suggestions.firstWhere((s) => s.text.contains('P0300'));
      expect(active.attachments.single.id, 'P0300');
      expect(active.origin, AssistantSuggestionOrigin.localData);
    });

    test('a vehicle without data gets only general questions', () {
      final suggestions = builder.localSuggestions(vehicleId: _v1);
      expect(suggestions, isNotEmpty);
      expect(
          suggestions
              .every((s) => s.origin == AssistantSuggestionOrigin.general),
          isTrue);
      expect(suggestions.every((s) => s.attachments.isEmpty), isTrue);
    });

    test('English labels', () {
      const en = AssistantContextBuilder(language: 'en');
      final suggestions =
          en.localSuggestions(vehicleId: _v1, activeCodes: const ['P0420']);
      expect(suggestions.first.text, 'What could have caused P0420?');
    });
  });

  group('markdown', () {
    testWidgets('headings, lists, tables and DTC codes render in RTL',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: AssistantMarkdown(
                '## الأسباب المحتملة\n'
                '- تسرب هواء بعد حساس **MAF**\n'
                '- ضعف ضغط الوقود\n\n'
                '1. افحص الكود P0171 أولاً\n'
                '2. قِس ضغط الوقود\n\n'
                '| الحساس | القيمة |\n|---|---|\n| LTFT | 12 % |\n\n'
                '> لا تستبدل القطع قبل الفحص\n\n'
                '```\nraw 41 07 8C\n```\n'
                'English paragraph with `code`.',
              ),
            ),
          ),
        ),
      ));
      expect(find.text('الأسباب المحتملة'), findsOneWidget);
      expect(find.textContaining('MAF'), findsOneWidget);
      expect(find.textContaining('P0171'), findsOneWidget);
      expect(find.byType(Table), findsOneWidget);
      expect(find.text('LTFT'), findsOneWidget);
      expect(find.text('raw 41 07 8C'), findsOneWidget);
      final english =
          tester.widget<Text>(find.textContaining('English paragraph'));
      expect(english.textDirection, TextDirection.ltr);
      final arabic = tester.widget<Text>(find.text('الأسباب المحتملة'));
      expect(arabic.textDirection, TextDirection.rtl);
      expect(tester.takeException(), isNull);
    });

    test('direction detection and plain text', () {
      expect(AssistantMarkdown.directionOf('P0300 يعني'), TextDirection.ltr);
      expect(AssistantMarkdown.directionOf('العطل P0300'), TextDirection.rtl);
      expect(AssistantMarkdown.directionOf('123'), TextDirection.rtl);
      expect(
          assistantPlainText(
              '## عنوان\n- **بند**\n| a | b |\n|---|---|\n| 1 | 2 |'),
          'عنوان\n• بند\na | b\n1 | 2');
    });
  });
}
