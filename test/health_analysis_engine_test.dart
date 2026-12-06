import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/health_analysis_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const engine = HealthAnalysisEngine();
  final now = DateTime.utc(2026, 11, 20, 12);

  DiagnosticScanSession scan({
    String id = 'scan-1',
    DateTime? completedAt,
    List<String> codes = const <String>[],
    bool? milOn,
    List<String> readiness = const <String>[],
  }) {
    return DiagnosticScanSession(
      id: id,
      vehicleId: 'vin:TESTVIN1234567890',
      mode: ScanMode.dtcScan,
      startedAt: completedAt ?? now.subtract(const Duration(minutes: 1)),
      completedAt: completedAt ?? now,
      status: ScanStatus.completed,
      readOnly: true,
      dtcCodes: codes,
      milOn: milOn,
      readinessIncomplete: readiness,
      dataCoverage: 0.8,
    );
  }

  DtcRecord dtc(
    String code, {
    bool active = true,
    DateTime? firstSeenAt,
    DateTime? lastSeenAt,
    int occurrences = 1,
    bool freezeFrame = false,
  }) {
    return DtcRecord(
      code: code,
      status: DtcState.stored,
      firstSeenAt: firstSeenAt ?? now.subtract(const Duration(days: 3)),
      lastSeenAt: lastSeenAt ?? now,
      occurrenceCount: occurrences,
      scanCount: occurrences,
      activeInLatestScan: active,
      source: ObservationOrigin.ecu,
      freezeFrame: freezeFrame,
      lastNotReportedAt: active ? null : now,
    );
  }

  SensorReading reading(
    String key,
    double value,
    DateTime at, {
    String unit = '',
  }) {
    return SensorReading(
      id: 'r-$key-${at.microsecondsSinceEpoch}-$value',
      vehicleId: 'vin:TESTVIN1234567890',
      key: key,
      label: HealthSensorKeys.label(key),
      value: value,
      unit: unit.isEmpty ? HealthSensorKeys.unit(key) : unit,
      recordedAt: at,
      source: ObservationOrigin.ecu,
    );
  }

  test('لا يصدر درجة عند غياب كل البيانات', () {
    final result = engine.analyze(
      vehicleId: 'vin:TEST',
      scans: const <DiagnosticScanSession>[],
      dtcs: const <DtcRecord>[],
      readings: const <SensorReading>[],
      now: now,
    );

    expect(result.overallScore, isNull);
    expect(result.overallStatus, HealthStatus.insufficientData);
    expect(result.dataCoverage, 0);
    expect(result.machineLearningUsed, isFalse);
    expect(result.methodology, isNotEmpty);
    expect(result.limitations, isNotEmpty);
  });

  test('an incomplete scan alone does not imply a healthy DTC scan', () {
    final result = engine.analyze(
      vehicleId: 'vehicle:test',
      scans: [
        DiagnosticScanSession(
          id: 'partial',
          vehicleId: 'vehicle:test',
          mode: ScanMode.firstConnection,
          startedAt: now,
          status: ScanStatus.partial,
          readOnly: true,
        )
      ],
      dtcs: const [],
      readings: const [],
      now: now,
    );
    expect(result.overallScore, isNull);
    expect(result.overallStatus, HealthStatus.insufficientData);
  });

  test('جلسة فحص بلا أكواد تعطي تقييماً بثقة وتغطية محدودتين', () {
    final result = engine.analyze(
      vehicleId: 'vin:TEST',
      scans: <DiagnosticScanSession>[scan(milOn: false)],
      dtcs: const <DtcRecord>[],
      readings: const <SensorReading>[],
      now: now,
    );

    expect(result.overallScore, isNotNull);
    expect(result.overallScore, inInclusiveRange(0, 100));
    expect(result.overallConfidence, inInclusiveRange(0, 1));
    expect(result.dataCoverage, greaterThan(0));
    expect(result.dataCoverage, lessThan(1)); // لا تغطية كاملة من فحص واحد.
    expect(result.machineLearningUsed, isFalse);
    expect(result.dtcCount, 0);
  });

  test('الكود النشط يُسجَّل كملاحظة ECU ويخفض درجة نظامه', () {
    final withCode = engine.analyze(
      vehicleId: 'vin:TEST',
      scans: <DiagnosticScanSession>[
        scan(codes: const ['P0300'])
      ],
      dtcs: <DtcRecord>[dtc('P0300', freezeFrame: true)],
      readings: const <SensorReading>[],
      now: now,
    );

    final engineSystem = withCode.systemFor(HealthSystem.engine);
    expect(engineSystem, isNotNull);
    expect(engineSystem!.score, lessThan(100));
    expect(
      engineSystem.findings.any((finding) => finding.ruleId == 'dtc-active'),
      isTrue,
    );
    final finding = engineSystem.findings
        .firstWhere((finding) => finding.ruleId == 'dtc-active');
    expect(finding.evidence.join(' '), contains('P0300'));
    expect(finding.evidence.join(' '), contains('إطار التجميد'));
    expect(withCode.dtcCount, 1);
  });

  test('الكود التاريخي لا يُعامل كعطل نشط ولا يخفض الدرجة', () {
    final result = engine.analyze(
      vehicleId: 'vin:TEST',
      scans: <DiagnosticScanSession>[scan()],
      dtcs: <DtcRecord>[dtc('P0420', active: false)],
      readings: const <SensorReading>[],
      now: now,
    );

    final emissions = result.systemFor(HealthSystem.emissions);
    expect(emissions, isNotNull);
    expect(emissions!.score, 100);
    expect(result.dtcCount, 0);
    final historical = emissions.findings
        .where((finding) => finding.ruleId == 'dtc-historical')
        .toList();
    expect(historical, isNotEmpty);
    expect(historical.first.severity, FindingSeverity.info);
  });

  test('MIL المضاء والجاهزية غير المكتملة يظهران كملاحظات انبعاثات', () {
    final result = engine.analyze(
      vehicleId: 'vin:TEST',
      scans: <DiagnosticScanSession>[
        scan(milOn: true, readiness: const ['Catalyst', 'O2 Sensor']),
      ],
      dtcs: const <DtcRecord>[],
      readings: const <SensorReading>[],
      now: now,
    );

    final emissions = result.systemFor(HealthSystem.emissions);
    expect(emissions, isNotNull);
    expect(
      emissions!.findings.any((finding) => finding.ruleId == 'mil-on'),
      isTrue,
    );
    expect(
      emissions.findings
          .any((finding) => finding.ruleId == 'readiness-incomplete'),
      isTrue,
    );
    expect(emissions.score, lessThan(100));
  });

  test('اتجاه هبوط جهد البطارية يحتاج عينات متعددة ويُعرض كإنذار مبكر', () {
    final readings = <SensorReading>[
      for (var day = 0; day < 8; day++)
        reading(
          HealthSensorKeys.battery,
          14.2 - day * 0.1,
          now.subtract(Duration(days: 7 - day)),
        ),
      for (var day = 0; day < 4; day++)
        reading(
          HealthSensorKeys.rpm,
          800 + day * 5,
          now.subtract(Duration(days: 3 - day)),
        ),
    ];

    final result = engine.analyze(
      vehicleId: 'vin:TEST',
      scans: <DiagnosticScanSession>[scan()],
      dtcs: const <DtcRecord>[],
      readings: readings,
      now: now,
    );

    final battery = result.systemFor(HealthSystem.battery);
    expect(battery, isNotNull);
    expect(
      battery!.findings
          .any((finding) => finding.ruleId == 'trend-battery-decline'),
      isTrue,
    );
    expect(result.trends.any((trend) => trend.key == HealthSensorKeys.battery),
        isTrue);
    expect(result.readingCount, readings.length);
  });

  test('الشذوذ المتكرر في آخر القراءات يُكتشف إحصائياً دون ادعاء عطل مؤكد', () {
    final readings = <SensorReading>[
      for (var i = 0; i < 12; i++)
        reading(
          HealthSensorKeys.coolant,
          88 + (i.isEven ? 0.5 : -0.5),
          now.subtract(Duration(minutes: 30 - i * 2)),
        ),
      for (var i = 0; i < 3; i++)
        reading(
          HealthSensorKeys.coolant,
          118.0 + i,
          now.subtract(Duration(minutes: 3 - i)),
        ),
    ];

    final result = engine.analyze(
      vehicleId: 'vin:TEST',
      scans: <DiagnosticScanSession>[scan()],
      dtcs: const <DtcRecord>[],
      readings: readings,
      now: now,
    );

    final anomalies = result.findings
        .where((finding) => finding.kind == FindingKind.anomaly)
        .toList();
    expect(anomalies, isNotEmpty);
    expect(anomalies.first.confidence, lessThan(1));
    expect(anomalies.first.explanation, contains('ليس'));
  });

  test('التغطية والثقة لا تتجاوزان 100% مع بيانات كثيفة', () {
    final readings = <SensorReading>[
      for (final key in HealthSensorKeys.anomalyEligible)
        for (var i = 0; i < 20; i++)
          reading(key, 80 + i * 0.1, now.subtract(Duration(minutes: 40 - i))),
    ];
    final result = engine.analyze(
      vehicleId: 'vin:TEST',
      scans: <DiagnosticScanSession>[scan()],
      dtcs: const <DtcRecord>[],
      readings: readings,
      now: now,
    );

    expect(result.dataCoverage, inInclusiveRange(0, 1));
    expect(result.overallConfidence, inInclusiveRange(0, 1));
    for (final system in result.systems) {
      expect(system.coverage, inInclusiveRange(0, 1));
      expect(system.confidence, inInclusiveRange(0, 1));
      if (system.score != null) {
        expect(system.score, inInclusiveRange(0, 100));
      }
    }
  });
}
