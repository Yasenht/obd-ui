import 'dart:math' as math;

import '../models/vehicle_health.dart';

/// محرك التحليل الصحي المحلي.
///
/// مبادئه:
/// - كل استنتاج مبني على بيانات محفوظة (أكواد ECU أو قراءات حساسات).
/// - لا تُخترع قيم أو تواريخ فشل؛ عند نقص البيانات تكون الدرجة `null`
///   والحالة «بيانات غير كافية».
/// - الشذوذ يحتاج نمطاً متكرراً لا قراءة واحدة شاذة.
/// - التعلّم الآلي غير مستخدم في هذه النسخة لغياب بيانات تدريب موثوقة.
class HealthAnalysisEngine {
  const HealthAnalysisEngine();

  static const String methodology =
      'درجة كل نظام تبدأ من 100 وتُخصم منها عقوبات موزونة حسب خطورة '
      'الأكواد النشطة وقيَم الحساسات والاتجاهات. تُحسب التغطية كنسبة '
      'الإشارات المتاحة من الإشارات المتوقعة، والثقة من التغطية وحجم '
      'العيّنات وحداثتها. الأكواد التاريخية لا تُعامل كأعطال نشطة. '
      'لا تُستخدم تواريخ تقديرية لفشل المكوّنات، ولا يوجد نموذج تعلّم '
      'آلي مُتحقَّق في هذه النسخة.';

  VehicleHealthAssessment analyze({
    required String vehicleId,
    required List<DiagnosticScanSession> scans,
    required List<DtcRecord> dtcs,
    required List<SensorReading> readings,
    List<MaintenanceRecord> maintenance = const <MaintenanceRecord>[],
    DateTime? now,
  }) {
    final generatedAt = (now ?? DateTime.now()).toUtc();
    final orderedScans = <DiagnosticScanSession>[...scans]..sort((a, b) {
        final aTime = a.completedAt ?? a.startedAt;
        final bTime = b.completedAt ?? b.startedAt;
        return bTime.compareTo(aTime);
      });
    final latestScan = orderedScans
        .where((scan) => scan.status == ScanStatus.completed)
        .cast<DiagnosticScanSession?>()
        .firstWhere((_) => true, orElse: () => null);

    final activeCodes = dtcs
        .where((record) => record.activeInLatestScan)
        .map((record) => record.code)
        .where((code) => code.isNotEmpty)
        .toSet()
        .toList(growable: false)
      ..sort();

    final series = _groupReadings(readings);
    final findingsBySystem = <HealthSystem, List<HealthFinding>>{
      for (final system in HealthSystem.values) system: <HealthFinding>[],
    };

    _addDtcFindings(findingsBySystem, dtcs, activeCodes);
    _addCorrelationFindings(findingsBySystem, activeCodes, series);
    _addSensorFindings(findingsBySystem, series, latestScan, generatedAt);

    final systems = <SystemHealth>[
      _buildSystem(
        system: HealthSystem.engine,
        findings: findingsBySystem[HealthSystem.engine]!,
        hasDtcScan: latestScan != null,
        score: _engineScore(
          activeCodes: activeCodes,
          series: series,
          latestScan: latestScan,
          generatedAt: generatedAt,
        ),
        coverage: _engineCoverage(
          hasDtcScan: latestScan != null,
          series: series,
          generatedAt: generatedAt,
        ),
        sampleCount: _sampleCount(series, const [
          HealthSensorKeys.rpm,
          HealthSensorKeys.stft,
          HealthSensorKeys.ltft,
          HealthSensorKeys.maf,
          HealthSensorKeys.engineLoad,
        ]),
        methodology: 'أكواد المحرك النشطة + تعديل الوقود + RPM/حمل المحرك. '
            'الأكواد التاريخية لا تُخصم. غياب قراءة حساس يقلل التغطية '
            'ولا يُترجم إلى عطل.',
        limitations: const [
          'لا تُقاس قوة الاحتراق أو ضغط الأسطوانات عبر OBD-II العام.',
          'لا تُستخدم تواريخ تقديرية لفشل المكوّنات.',
        ],
      ),
      _buildSystem(
        system: HealthSystem.transmission,
        findings: findingsBySystem[HealthSystem.transmission]!,
        hasDtcScan: latestScan != null,
        score: _codeOnlyScore(
          activeCodes,
          HealthSystem.transmission,
          latestScan: latestScan,
          penaltyPerCode: 34,
        ),
        coverage: latestScan != null ? 0.30 : 0.0,
        sampleCount: latestScan != null ? 1 : 0,
        methodology: 'تقييد محدود على أكواد P07/P08/P09/P17/P27/P28. لا تتوفر '
            'قراءات ضغط/انزلاق مباشرة عبر OBD-II العام.',
        limitations: const [
          'لا يمكن تقييم وظيفة ناقل الحركة بالكامل من أكواد OBD-II وحدها.',
          'فحص ناقل الحركة الفعلي يتطلب بيانات مصنّعة أو جهازاً متخصصاً.',
        ],
      ),
      _buildSystem(
        system: HealthSystem.brakes,
        findings: findingsBySystem[HealthSystem.brakes]!,
        hasDtcScan: latestScan != null,
        score: _codeOnlyScore(
          activeCodes,
          HealthSystem.brakes,
          latestScan: latestScan,
          penaltyPerCode: 30,
        ),
        coverage: latestScan != null ? 0.25 : 0.0,
        sampleCount: latestScan != null ? 1 : 0,
        methodology:
            'أكواد الشاسي C فقط. أنظمة ABS/EBD لا تُقرأ عبر محرك OBD-II '
            'العام؛ غياب الكود لا يثبت سلامة الفرامل.',
        limitations: const [
          'لا تتوفر قراءات ضغط الفرامل أو حساسات العجلات عبر OBD-II العام.',
          'سلامة الفرامل تتطلب فحصاً ميكانيكياً/كهربائياً متخصصاً.',
        ],
      ),
      _buildElectrical(
        activeCodes: activeCodes,
        series: series,
        latestScan: latestScan,
        findings: findingsBySystem[HealthSystem.electrical]!,
        generatedAt: generatedAt,
        batteryScore: _batteryScore(series, generatedAt),
      ),
      _buildBattery(
        series: series,
        findings: findingsBySystem[HealthSystem.battery]!,
        latestScan: latestScan,
        generatedAt: generatedAt,
      ),
      _buildSystem(
        system: HealthSystem.sensors,
        findings: findingsBySystem[HealthSystem.sensors]!,
        hasDtcScan: latestScan != null,
        score: _sensorScore(series, findingsBySystem[HealthSystem.sensors]!),
        coverage: _sensorCoverage(series),
        sampleCount: _sampleCount(series, HealthSensorKeys.anomalyEligible),
        methodology: 'عدد الحساسات ذات السلاسل الكافية + كشف شذوذ إحصائي (وسيط '
            'وانحراف مطلق) يتطلب تكرار الانحراف في آخر ثلاث قراءات. '
            'القراءة الشاذة المفردة لا تُعد دليلاً.',
        limitations: const [
          'الشذوذ الإحصائي قد يعكس ظرف تشغيل طبيعياً (حمل/حرارة محيط).',
          'يجب تأكيد أي شذوذ بفحص كهربائي/ميكانيكي أو قراءة تحت ظروف ثابتة.',
        ],
      ),
      _buildEmissions(
        latestScan: latestScan,
        activeCodes: activeCodes,
        findings: findingsBySystem[HealthSystem.emissions]!,
      ),
      _buildCooling(
        series: series,
        activeCodes: activeCodes,
        latestScan: latestScan,
        findings: findingsBySystem[HealthSystem.cooling]!,
        generatedAt: generatedAt,
      ),
      _buildSystem(
        system: HealthSystem.body,
        findings: findingsBySystem[HealthSystem.body]!,
        hasDtcScan: latestScan != null,
        score: _codeOnlyScore(
          activeCodes,
          HealthSystem.body,
          latestScan: latestScan,
          penaltyPerCode: 22,
        ),
        coverage: latestScan != null ? 0.20 : 0.0,
        sampleCount: latestScan != null ? 1 : 0,
        methodology: 'أكواد الهيكل B فقط. لا تتوفر قراءات وحدات BCM/SRS.',
        limitations: const [
          'وحدات الهيكل والوسائد الهوائية لا تُقرأ عبر OBD-II العام.',
        ],
      ),
    ];

    return _buildAssessment(
      vehicleId: vehicleId,
      generatedAt: generatedAt,
      systems: systems,
      scans: scans,
      dtcs: dtcs,
      readings: readings,
      maintenance: maintenance,
      activeCodes: activeCodes,
      series: series,
    );
  }

  // ============================================================
  // درجات الأنظمة
  // ============================================================

  double? _engineScore({
    required List<String> activeCodes,
    required Map<String, List<SensorReading>> series,
    required DiagnosticScanSession? latestScan,
    required DateTime generatedAt,
  }) {
    final engineCodes = activeCodes
        .where((code) => _systemForCode(code) == HealthSystem.engine)
        .toList(growable: false);
    final hasFuelTrim =
        _recent(series[HealthSensorKeys.stft], generatedAt, 3).length >= 2 &&
            _recent(series[HealthSensorKeys.ltft], generatedAt, 3).length >= 2;
    final hasRpm = _latest(series[HealthSensorKeys.rpm], generatedAt) != null;
    final hasLoad =
        _latest(series[HealthSensorKeys.engineLoad], generatedAt) != null ||
            _latest(series[HealthSensorKeys.maf], generatedAt) != null;

    if (latestScan == null && !hasFuelTrim && !hasRpm && !hasLoad) return null;

    var score = 100.0;
    for (final code in engineCodes) {
      score -= _codePenalty(code);
    }

    if (hasFuelTrim) {
      final stft = _latest(series[HealthSensorKeys.stft], generatedAt)!;
      final ltft = _latest(series[HealthSensorKeys.ltft], generatedAt)!;
      final total = stft.value.toDouble() + ltft.value.toDouble();
      final absolute = total.abs();
      if (absolute >= 25) {
        score -= 18;
      } else if (absolute >= 15) {
        score -= 10;
      } else if (absolute >= 8) {
        score -= 4;
      }
    }

    return score.clamp(0, 100).toDouble();
  }

  double _engineCoverage({
    required bool hasDtcScan,
    required Map<String, List<SensorReading>> series,
    required DateTime generatedAt,
  }) {
    final signals = <bool>[
      hasDtcScan,
      _recent(series[HealthSensorKeys.rpm], generatedAt, 3).isNotEmpty,
      _recent(series[HealthSensorKeys.stft], generatedAt, 3).length >= 2 &&
          _recent(series[HealthSensorKeys.ltft], generatedAt, 3).length >= 2,
      _recent(series[HealthSensorKeys.engineLoad], generatedAt, 3).isNotEmpty ||
          _recent(series[HealthSensorKeys.maf], generatedAt, 3).isNotEmpty,
    ];
    return signals.where((item) => item).length / signals.length;
  }

  double? _batteryScore(
    Map<String, List<SensorReading>> series,
    DateTime generatedAt,
  ) {
    final battery = _latest(series[HealthSensorKeys.battery], generatedAt);
    if (battery == null) return null;

    final rpm = _latest(series[HealthSensorKeys.rpm], generatedAt);
    final engineOn = rpm != null && rpm.value > 500;
    final voltage = battery.value.toDouble();

    var score = 100.0;
    if (engineOn) {
      if (voltage < 12.0) {
        score = 35;
      } else if (voltage < 13.2) {
        score = 62;
      } else if (voltage > 15.0) {
        score = 45;
      } else if (voltage > 14.8) {
        score = 78;
      }
    } else {
      if (voltage < 11.8) {
        score = 30;
      } else if (voltage < 12.2) {
        score = 55;
      } else if (voltage < 12.6) {
        score = 78;
      }
    }

    final trend = _trend(series[HealthSensorKeys.battery]);
    if (trend != null &&
        trend.slopePerDay <= -0.02 &&
        trend.r2 >= 0.30 &&
        trend.spanDays >= 2) {
      score -= trend.slopePerDay <= -0.05 ? 15 : 8;
    }

    return score.clamp(0, 100).toDouble();
  }

  double? _sensorScore(
    Map<String, List<SensorReading>> series,
    List<HealthFinding> sensorFindings,
  ) {
    final availableKeys =
        series.entries.where((entry) => entry.value.length >= 3).length;
    if (availableKeys == 0) return null;

    final anomalyCount = sensorFindings
        .where((finding) => finding.kind == FindingKind.anomaly)
        .length;
    return (100 - anomalyCount * 12).clamp(0, 100).toDouble();
  }

  double _sensorCoverage(Map<String, List<SensorReading>> series) {
    final expected = HealthSensorKeys.anomalyEligible.length;
    final available = HealthSensorKeys.anomalyEligible
        .where((key) => (series[key]?.length ?? 0) >= 3)
        .length;
    return available / expected;
  }

  double? _codeOnlyScore(
    List<String> activeCodes,
    HealthSystem system, {
    required DiagnosticScanSession? latestScan,
    required double penaltyPerCode,
  }) {
    if (latestScan == null) return null;
    final codes =
        activeCodes.where((code) => _systemForCode(code) == system).length;
    return (100 - codes * penaltyPerCode).clamp(0, 100).toDouble();
  }

  // ============================================================
  // بناء الأنظمة
  // ============================================================

  SystemHealth _buildSystem({
    required HealthSystem system,
    required List<HealthFinding> findings,
    required bool hasDtcScan,
    required double? score,
    required double coverage,
    required int sampleCount,
    required String methodology,
    required List<String> limitations,
  }) {
    final status = _statusFor(score, findings);
    return SystemHealth(
      system: system,
      score: score,
      status: status,
      confidence: _confidence(
        coverage: coverage,
        sampleCount: sampleCount,
        hasRecentData: coverage > 0,
      ),
      coverage: coverage.clamp(0, 1).toDouble(),
      sampleCount: sampleCount,
      methodology: methodology,
      findings: findings,
      limitations: limitations,
    );
  }

  SystemHealth _buildBattery({
    required Map<String, List<SensorReading>> series,
    required List<HealthFinding> findings,
    required DiagnosticScanSession? latestScan,
    required DateTime generatedAt,
  }) {
    final battery = _latest(series[HealthSensorKeys.battery], generatedAt);
    final batteryScore = _batteryScore(series, generatedAt);
    final sampleCount = series[HealthSensorKeys.battery]?.length ?? 0;
    final coverage = battery == null
        ? 0.0
        : (0.65 +
                (_latest(series[HealthSensorKeys.rpm], generatedAt) != null
                    ? 0.15
                    : 0) +
                (latestScan != null ? 0.10 : 0))
            .clamp(0, 1)
            .toDouble();

    return _buildSystem(
      system: HealthSystem.battery,
      findings: findings,
      hasDtcScan: latestScan != null,
      score: batteryScore,
      coverage: coverage,
      sampleCount: sampleCount,
      methodology: 'جهد البطارية الأخير مقارنة بحالة المحرك (RPM) واتجاه الجهد '
          'عبر الزمن. القيم المقاسة من جسر BATT وليست قراءة ECU بالضرورة.',
      limitations: const [
        'قد يتأثر الجهد بحالة الشحن ودرجة الحرارة وحمل الكهرباء.',
        'ثبات الجهد لا يثبت سعة البطارية؛ اختبار الحمل يبقى مطلوباً عند الشك.',
      ],
    );
  }

  SystemHealth _buildElectrical({
    required List<String> activeCodes,
    required Map<String, List<SensorReading>> series,
    required DiagnosticScanSession? latestScan,
    required List<HealthFinding> findings,
    required DateTime generatedAt,
    required double? batteryScore,
  }) {
    final networkCodes = activeCodes
        .where((code) => _systemForCode(code) == HealthSystem.electrical)
        .toList(growable: false);
    final hasBattery = batteryScore != null;
    final hasData = latestScan != null || hasBattery || networkCodes.isNotEmpty;
    if (!hasData) {
      return _buildSystem(
        system: HealthSystem.electrical,
        findings: findings,
        hasDtcScan: false,
        score: null,
        coverage: 0,
        sampleCount: 0,
        methodology: 'لا توجد بيانات كهربائية متاحة بعد.',
        limitations: const ['يتطلب فحصاً أو قراءة جهد أولاً.'],
      );
    }

    var score = 100.0;
    score -= networkCodes.length * 24;
    if (batteryScore != null && batteryScore < 70) score -= 12;
    if (networkCodes.length >= 2 && (batteryScore ?? 100) < 75) score -= 10;

    final coverage = (latestScan != null ? 0.30 : 0.0) +
        (hasBattery ? 0.45 : 0.0) +
        ((series[HealthSensorKeys.controlVoltage]?.isNotEmpty ?? false)
            ? 0.25
            : 0.0);

    return _buildSystem(
      system: HealthSystem.electrical,
      findings: findings,
      hasDtcScan: latestScan != null,
      score: score.clamp(0, 100).toDouble(),
      coverage: coverage,
      sampleCount:
          (series[HealthSensorKeys.battery]?.length ?? 0) + networkCodes.length,
      methodology: 'أكواد الشبكة U + جهد البطارية/وحدة التحكم. تعدد أكواد U مع '
          'جهد منخفض يرفع احتمال سبب كهربائي مشترك.',
      limitations: const [
        'لا تُقاس تيارات التسريب أو مقاومة التوصيلات عبر OBD-II.',
        'فحص الكهرباء الفعلي يتطلب مقياساً متعدداً وبيانات مصنّعة.',
      ],
    );
  }

  SystemHealth _buildEmissions({
    required DiagnosticScanSession? latestScan,
    required List<String> activeCodes,
    required List<HealthFinding> findings,
  }) {
    final hasScan = latestScan != null;
    final milOn = latestScan?.milOn;
    final hasReadiness = latestScan?.readinessIncomplete.isNotEmpty ?? false;
    if (!hasScan && activeCodes.isEmpty) {
      return _buildSystem(
        system: HealthSystem.emissions,
        findings: findings,
        hasDtcScan: false,
        score: null,
        coverage: 0,
        sampleCount: 0,
        methodology: 'لا توجد جلسة فحص أو حالة MIL متاحة.',
        limitations: const ['يتطلب فحص Mode 01 PID 01 / الوضع 03.'],
      );
    }

    final emissionsCodes = activeCodes
        .where((code) => _systemForCode(code) == HealthSystem.emissions)
        .toList(growable: false);
    final incomplete = latestScan?.readinessIncomplete.length ?? 0;

    var score = 100.0;
    if (milOn == true) score -= 20;
    score -= emissionsCodes.length * 15;
    score -= math.min(15, incomplete * 3);

    final coverage = (hasScan ? 0.30 : 0.0) +
        (milOn != null ? 0.30 : 0.0) +
        (hasReadiness ? 0.25 : 0.0);

    return _buildSystem(
      system: HealthSystem.emissions,
      findings: findings,
      hasDtcScan: hasScan,
      score: score.clamp(0, 100).toDouble(),
      coverage: coverage,
      sampleCount: (hasScan ? 1 : 0) + (hasReadiness ? 1 : 0),
      methodology: 'حالة MIL وجاهزية I/M وأكواد الانبعاثات P04/P2A. '
          'الاختبارات غير المكتملة ليست عطلاً بحد ذاتها.',
      limitations: const [
        'نتائج I/M تعتمد على دورة قيادة مكتملة وقد تكون غير متاحة بعد مسح الأكواد.',
        'لا تُقاس كفاءة المحفّز مباشرة من OBD-II العام.',
      ],
    );
  }

  SystemHealth _buildCooling({
    required Map<String, List<SensorReading>> series,
    required List<String> activeCodes,
    required DiagnosticScanSession? latestScan,
    required List<HealthFinding> findings,
    required DateTime generatedAt,
  }) {
    final coolant = _latest(series[HealthSensorKeys.coolant], generatedAt);
    final oil = _latest(series[HealthSensorKeys.oilTemperature], generatedAt);
    final coolingCodes = activeCodes
        .where((code) => _isCoolingCode(code))
        .toList(growable: false);
    final hasData = coolant != null ||
        oil != null ||
        coolingCodes.isNotEmpty ||
        latestScan != null;
    if (!hasData) {
      return _buildSystem(
        system: HealthSystem.cooling,
        findings: findings,
        hasDtcScan: false,
        score: null,
        coverage: 0,
        sampleCount: 0,
        methodology: 'لا توجد قراءة حرارة تبريد أو أكواد تبريد متاحة.',
        limitations: const ['يتطلب قراءة PID 05 أو 5C أو فحص أكواد.'],
      );
    }

    var score = 100.0;
    score -= coolingCodes.length * 25;
    if (coolant != null) {
      final value = coolant.value.toDouble();
      if (value >= 110) {
        score -= 35;
      } else if (value >= 105) {
        score -= 22;
      } else if (value >= 100) {
        score -= 8;
      }
    }
    if (oil != null && oil.value > 125) score -= 15;

    final coverage = (coolant != null ? 0.55 : 0.0) +
        (oil != null ? 0.20 : 0.0) +
        (latestScan != null ? 0.15 : 0.0);

    return _buildSystem(
      system: HealthSystem.cooling,
      findings: findings,
      hasDtcScan: latestScan != null,
      score: score.clamp(0, 100).toDouble(),
      coverage: coverage,
      sampleCount: (series[HealthSensorKeys.coolant]?.length ?? 0) +
          (series[HealthSensorKeys.oilTemperature]?.length ?? 0),
      methodology: 'أحدث حرارة تبريد/زيت + أكواد التبريد. تُقرأ الحرارة كقيمة '
          'لحظية وقد تتأثر بالحمل والظروف المحيطة.',
      limitations: const [
        'حرارة التبريد وحدها لا تكشف انسداد الرديتر أو ضعف المضخة يقيناً.',
        'الفحص الفعلي يتطلب اختبار ضغط/تدفق.',
      ],
    );
  }

  // ============================================================
  // الأكواد والارتباط
  // ============================================================

  void _addDtcFindings(
    Map<HealthSystem, List<HealthFinding>> findingsBySystem,
    List<DtcRecord> dtcs,
    List<String> activeCodes,
  ) {
    final activeSet = activeCodes.toSet();
    for (final record in dtcs) {
      final system = _systemForCode(record.code);
      if (record.activeInLatestScan && activeSet.contains(record.code)) {
        findingsBySystem[system]!.add(
          HealthFinding(
            id: 'dtc-active-${record.code}',
            system: system,
            kind: FindingKind.rule,
            severity: _severityForCode(record.code),
            title: 'كود عطل نشط: ${record.code}',
            explanation:
                'أبلغت وحدة التحكم عن الكود ${record.code} في آخر فحص ناجح. '
                'هذا تسجيل ECU وليس تشخيصاً نهائياً للسبب.',
            confidence: 0.96,
            evidence: <String>[
              'الكود: ${record.code}',
              'المصدر: ${record.source.label}',
              'ECU: ${record.ecu.isEmpty ? 'غير محدد' : record.ecu}',
              'أول مشاهدة سجّلها التطبيق: ${_fmt(record.firstSeenAt)}',
              'آخر مشاهدة: ${_fmt(record.lastSeenAt)}',
              'عدد المرات: ${record.occurrenceCount}',
              if (record.freezeFrame) 'ظهر أيضاً ضمن أكواد إطار التجميد',
            ],
            recommendedTests: _confirmationTestsFor(system, record.code),
            relatedCodes: <String>[record.code],
            ruleId: 'dtc-active',
          ),
        );
      } else if (record.isHistorical) {
        findingsBySystem[system]!.add(
          HealthFinding(
            id: 'dtc-historical-${record.code}',
            system: system,
            kind: FindingKind.information,
            severity: FindingSeverity.info,
            title: 'كود تاريخي: ${record.code}',
            explanation: 'سجّله التطبيق سابقاً ولم يظهر في آخر فحص ناجح. '
                'قد يكون أُصلح أو مسحاً من ECU؛ لا يمكن الجزم دون سجل ECU تاريخي.',
            confidence: 0.75,
            evidence: <String>[
              'آخر ظهور: ${_fmt(record.lastSeenAt)}',
              'آخر فحص لم يُبلغ عنه: ${_fmt(record.lastNotReportedAt!)}',
              'عدد المرات المسجّلة: ${record.occurrenceCount}',
            ],
            relatedCodes: <String>[record.code],
            ruleId: 'dtc-historical',
          ),
        );
      }
    }
  }

  void _addCorrelationFindings(
    Map<HealthSystem, List<HealthFinding>> findingsBySystem,
    List<String> activeCodes,
    Map<String, List<SensorReading>> series,
  ) {
    final set = activeCodes.toSet();
    final bySystem = <HealthSystem, List<String>>{};
    for (final code in activeCodes) {
      bySystem.putIfAbsent(_systemForCode(code), () => <String>[]).add(code);
    }

    for (final entry in bySystem.entries) {
      if (entry.value.length >= 2) {
        findingsBySystem[entry.key]!.add(
          HealthFinding(
            id: 'correlation-multi-${entry.key.name}',
            system: entry.key,
            kind: FindingKind.correlation,
            severity: FindingSeverity.medium,
            title: 'احتمال سبب جذري مشترك (${entry.key.label})',
            explanation: 'تعدد أكواد نشطة في النظام نفسه قد يشير إلى سبب مشترك '
                '(تغذية/تأريض/تسريب/حساس مرجعي). هذا احتمال يحتاج تأكيداً.',
            confidence: math.min(0.55 + entry.value.length * 0.07, 0.85),
            evidence: <String>[
              'الأكواد النشطة: ${entry.value.join('، ')}',
              'المصدر: ردود ECU في آخر فحص',
            ],
            recommendedTests:
                _confirmationTestsFor(entry.key, entry.value.first),
            relatedCodes: entry.value,
            ruleId: 'correlation-same-system',
          ),
        );
      }
    }

    final hasLean = set.any((code) =>
        code == 'P0171' ||
        code == 'P0174' ||
        code == 'P0172' ||
        code == 'P0175');
    final misfire = set.where((code) => _isMisfireCode(code)).toList()..sort();
    if (hasLean && misfire.isNotEmpty) {
      findingsBySystem[HealthSystem.engine]!.add(
        HealthFinding(
          id: 'correlation-lean-misfire',
          system: HealthSystem.engine,
          kind: FindingKind.correlation,
          severity: FindingSeverity.high,
          title: 'خلطة وقود غير سليمة مع اختلال اشتعال',
          explanation:
              'اجتماع كود خلطة الوقود مع كود/أكواد اختلال اشتعال قد يشير '
              'إلى تسريب هواء غير مقاس أو ضغط وقود غير كافٍ أو حساس MAF. '
              'الارتباط ليس تشخيصاً نهائياً.',
          confidence: 0.72,
          evidence: <String>[
            'أكواد الخلطة: ${set.where((code) => code.startsWith('P017')).join('، ')}',
            'أكواد الاشتعال: ${misfire.join('، ')}',
          ],
          recommendedTests: const <String>[
            'فحص تسريبات الهواء بعد حساس MAF (دخان/ضغط).',
            'قراءة ضغط الوقود وفحص فلتر الوقود.',
            'مقارنة MAF مع قيمة مرجعية وفحص البوجيهات/ملفات الإشعال.',
          ],
          relatedCodes: [
            ...set.where((code) => code.startsWith('P017')),
            ...misfire
          ],
          ruleId: 'correlation-lean-misfire',
        ),
      );
    }

    if (set.contains('P0128') &&
        (set.contains('P0116') ||
            set.contains('P0117') ||
            set.contains('P0118'))) {
      findingsBySystem[HealthSystem.cooling]!.add(
        HealthFinding(
          id: 'correlation-thermostat-sensor',
          system: HealthSystem.cooling,
          kind: FindingKind.correlation,
          severity: FindingSeverity.medium,
          title: 'احتمال خلل ترموستات/حساس حرارة',
          explanation:
              'كود P0128 مع كود حساس حرارة قد يشير إلى ترموستات عالق مفتوح '
              'أو إشارة حساس غير موثوقة. الأفضل التحقق من تطابق القراءة '
              'مع الحرارة الفعلية.',
          confidence: 0.66,
          evidence: <String>[
            'الأكواد: ${set.where((code) => <String>[
                  'P0128',
                  'P0116',
                  'P0117',
                  'P0118'
                ].contains(code)).join('، ')}',
          ],
          recommendedTests: const <String>[
            'مقارنة حرارة ECU مع مقياس حرارة خارجي بعد تبريد تام.',
            'فحص استجابة الترموستات أثناء التسخين.',
          ],
          relatedCodes: const <String>['P0128', 'P0116', 'P0117', 'P0118'],
          ruleId: 'correlation-thermostat-sensor',
        ),
      );
    }

    final battery = series[HealthSensorKeys.battery];
    final latestBattery = battery == null || battery.isEmpty
        ? null
        : battery.last.value.toDouble();
    final hasNetwork = set.any((code) => code.startsWith('U'));
    if (hasNetwork && latestBattery != null && latestBattery < 12.2) {
      findingsBySystem[HealthSystem.electrical]!.add(
        HealthFinding(
          id: 'correlation-network-battery',
          system: HealthSystem.electrical,
          kind: FindingKind.correlation,
          severity: FindingSeverity.high,
          title: 'أكواد شبكة مع جهد منخفض',
          explanation:
              'ظهور أكواد U مع جهد منخفض قد يكون السبب الجذري في الشبكة '
              'أو التغذية/التأريض بدل أعطال مستقلة في الوحدات.',
          confidence: 0.7,
          evidence: <String>[
            'أكواد الشبكة: ${set.where((code) => code.startsWith('U')).join('، ')}',
            'أحدث جهد مسجّل: ${latestBattery.toStringAsFixed(2)} V',
          ],
          recommendedTests: const <String>[
            'فحص البطارية تحت الحمل وفحص الشحن.',
            'فحص نقاط التأريض والتوصيلات قبل استبدال أي وحدة.',
          ],
          relatedCodes: set.where((code) => code.startsWith('U')).toList(),
          ruleId: 'correlation-network-battery',
        ),
      );
    }

    if (set.contains('P0420') &&
        (set.contains('P0171') || set.contains('P0174'))) {
      findingsBySystem[HealthSystem.emissions]!.add(
        HealthFinding(
          id: 'correlation-catalyst-lean',
          system: HealthSystem.emissions,
          kind: FindingKind.correlation,
          severity: FindingSeverity.medium,
          title: 'كفاءة محفّز مع خلطة فقيرة',
          explanation:
              'كود كفاءة المحفّز مع خلطة فقيرة قد يكون ناتجاً عن خلطة غير '
              'سليمة تؤثر في قراءة المحفّز، وليس بالضرورة محفّزاً تالفاً.',
          confidence: 0.62,
          evidence: <String>['الأكواد النشطة: P0420 مع كود خلطة'],
          recommendedTests: const <String>[
            'إصلاح سبب الخلطة أولاً ثم إعادة تقييم المحفّز.',
            'فحص تسريب العادم قبل الحكم على المحفّز.',
          ],
          relatedCodes: const <String>['P0420', 'P0171', 'P0174'],
          ruleId: 'correlation-catalyst-lean',
        ),
      );
    }
  }

  // ============================================================
  // الحساسات: شذوذ واتجاه
  // ============================================================

  void _addSensorFindings(
    Map<HealthSystem, List<HealthFinding>> findingsBySystem,
    Map<String, List<SensorReading>> series,
    DiagnosticScanSession? latestScan,
    DateTime generatedAt,
  ) {
    for (final key in HealthSensorKeys.anomalyEligible) {
      final points = series[key];
      if (points == null || points.length < 8) continue;
      final stats = _stats(points);
      if (stats == null) continue;

      final latest = points.last.value.toDouble();
      final recent = points.length >= 3
          ? points
              .sublist(points.length - 3)
              .map((point) => point.value.toDouble())
              .toList()
          : <double>[latest];
      final robustSigma = stats.mad == 0 ? stats.std : stats.mad * 1.4826;
      if (robustSigma <= 0) continue;

      final latestZ = (latest - stats.median).abs() / robustSigma;
      final repeated = recent
              .where(
                  (value) => (value - stats.median).abs() / robustSigma >= 2.5)
              .length >=
          2;
      if (latestZ < 3.5 || !repeated) continue;

      final system = key == HealthSensorKeys.battery
          ? HealthSystem.battery
          : key == HealthSensorKeys.coolant
              ? HealthSystem.cooling
              : key == HealthSensorKeys.ltft || key == HealthSensorKeys.stft
                  ? HealthSystem.engine
                  : HealthSystem.sensors;

      findingsBySystem[system]!.add(
        HealthFinding(
          id: 'anomaly-$key',
          system: system,
          kind: FindingKind.anomaly,
          severity:
              latestZ >= 5 ? FindingSeverity.high : FindingSeverity.medium,
          title: 'شذوذ متكرر في ${HealthSensorKeys.label(key)}',
          explanation:
              'آخر قراءات ${HealthSensorKeys.label(key)} تنحرف عن وسيط '
              'السلسلة التاريخية انحرافاً متكرراً. هذا مؤشر إحصائي وليس '
              'إثباتاً لعطل؛ قد يعود لظرف تشغيل طبيعي.',
          confidence: math.min(0.45 + latestZ * 0.03, 0.68),
          evidence: <String>[
            'عدد القراءات: ${points.length}',
            'الوسيط التاريخي: ${stats.median.toStringAsFixed(2)} ${HealthSensorKeys.unit(key)}',
            'القراءة الأخيرة: ${latest.toStringAsFixed(2)} ${HealthSensorKeys.unit(key)}',
            'الانحراف المعياري القوي (MAD): ${stats.mad.toStringAsFixed(3)}',
            'z-score التقريبي: ${latestZ.toStringAsFixed(2)}',
          ],
          recommendedTests: <String>[
            'إعادة القراءة تحت ظروف تشغيل ثابتة (المحرك دافئ، بلا حمل متغير).',
            'فحص موصل/توصيل الحساس ومراجعة بيانات المصنّع عند توفرها.',
          ],
          ruleId: 'anomaly-repeated-mad',
        ),
      );
    }

    final batteryTrend = _trend(series[HealthSensorKeys.battery]);
    if (batteryTrend != null &&
        batteryTrend.points >= 6 &&
        batteryTrend.spanDays >= 2 &&
        batteryTrend.slopePerDay <= -0.02 &&
        batteryTrend.r2 >= 0.30) {
      findingsBySystem[HealthSystem.battery]!.add(
        HealthFinding(
          id: 'trend-battery-decline',
          system: HealthSystem.battery,
          kind: FindingKind.trend,
          severity: batteryTrend.slopePerDay <= -0.05
              ? FindingSeverity.high
              : FindingSeverity.medium,
          title: 'اتجاه انخفاض في جهد البطارية',
          explanation:
              'سلسلة قراءات البطارية تُظهر ميلاً هبوطياً مع الوقت. هذا '
              'إنذار مبكر يحتاج تأكيداً باختبار حمل؛ لا نقدّر تاريخ فشل.',
          confidence: math.min(0.45 + batteryTrend.r2 * 0.25, 0.7),
          evidence: <String>[
            'عدد القراءات: ${batteryTrend.points}',
            'المدة: ${batteryTrend.spanDays.toStringAsFixed(1)} يوم',
            'الميل: ${batteryTrend.slopePerDay.toStringAsFixed(3)} V/يوم',
            'معامل التحديد R²: ${batteryTrend.r2.toStringAsFixed(2)}',
          ],
          recommendedTests: const <String>[
            'اختبار حمل البطارية وفحص نظام الشحن.',
            'مراجعة الأحمال الكهربائية المضافة قبل استبدال البطارية.',
          ],
          ruleId: 'trend-battery-decline',
        ),
      );
    }

    final trimTrend = _trend(series[HealthSensorKeys.ltft]);
    if (trimTrend != null &&
        trimTrend.points >= 6 &&
        trimTrend.spanDays >= 2 &&
        trimTrend.slopePerDay.abs() >= 0.5 &&
        trimTrend.r2 >= 0.35) {
      findingsBySystem[HealthSystem.engine]!.add(
        HealthFinding(
          id: 'trend-ltft-drift',
          system: HealthSystem.engine,
          kind: FindingKind.trend,
          severity: FindingSeverity.medium,
          title: 'انحراف تدريجي في تعديل الوقود طويل المدى',
          explanation:
              'تعديل الوقود طويل المدى يتحرك تدريجياً مع الوقت، وقد يعكس '
              'تدهوراً مبكراً في خلطة الوقود (تسريب هواء/ضغط وقود). '
              'يجب تأكيده تحت ظروف قيادة متشابهة.',
          confidence: math.min(0.4 + trimTrend.r2 * 0.2, 0.62),
          evidence: <String>[
            'عدد القراءات: ${trimTrend.points}',
            'الميل: ${trimTrend.slopePerDay.toStringAsFixed(2)} %/يوم',
            'R²: ${trimTrend.r2.toStringAsFixed(2)}',
          ],
          recommendedTests: const <String>[
            'تسجيل LTFT عند ثبات الحمل والحرارة لمقارنة عادلة.',
            'فحص تسريبات الهواء وضغط الوقود.',
          ],
          ruleId: 'trend-ltft-drift',
        ),
      );
    }

    if (latestScan != null && latestScan.readinessIncomplete.isNotEmpty) {
      findingsBySystem[HealthSystem.emissions]!.add(
        HealthFinding(
          id: 'readiness-incomplete',
          system: HealthSystem.emissions,
          kind: FindingKind.information,
          severity: FindingSeverity.low,
          title: 'اختبارات جاهزية غير مكتملة',
          explanation:
              'بعض اختبارات I/M لم تكتمل في آخر فحص. هذا يمنع الاعتماد '
              'على نتيجة الانبعاثات كاملة، لكنه ليس عطلاً بحد ذاته.',
          confidence: 0.9,
          evidence: latestScan.readinessIncomplete.take(8).toList(),
          recommendedTests: const <String>[
            'إكمال دورة قيادة مناسبة ثم إعادة الفحص.',
          ],
          ruleId: 'readiness-incomplete',
        ),
      );
    }

    final milOn = latestScan?.milOn;
    if (milOn == true) {
      findingsBySystem[HealthSystem.emissions]!.add(
        HealthFinding(
          id: 'mil-on',
          system: HealthSystem.emissions,
          kind: FindingKind.rule,
          severity: FindingSeverity.high,
          title: 'مصباح العطل (MIL) مضاء',
          explanation:
              'أبلغ ECU أن مصباح العطل مضاء؛ هذا يعني وجود عطل انبعاثات/محرك '
              'مسجّل. راجع الأكواد النشطة وأسبابها قبل أي مسح.',
          confidence: 0.98,
          evidence: <String>[
            'المصدر: رد Mode 01 PID 01',
            'عدد الأكواد المعلن: ${latestScan?.dtcCount ?? 'غير محدد'}',
          ],
          recommendedTests: const <String>[
            'قراءة الأكواد وتشخيص السبب الجذري قبل مسحها.',
          ],
          ruleId: 'mil-on',
        ),
      );
    }
  }

  // ============================================================
  // التقييم العام
  // ============================================================

  VehicleHealthAssessment _buildAssessment({
    required String vehicleId,
    required DateTime generatedAt,
    required List<SystemHealth> systems,
    required List<DiagnosticScanSession> scans,
    required List<DtcRecord> dtcs,
    required List<SensorReading> readings,
    required List<MaintenanceRecord> maintenance,
    required List<String> activeCodes,
    required Map<String, List<SensorReading>> series,
  }) {
    const weights = <HealthSystem, double>{
      HealthSystem.engine: 0.27,
      HealthSystem.transmission: 0.14,
      HealthSystem.brakes: 0.14,
      HealthSystem.electrical: 0.12,
      HealthSystem.battery: 0.10,
      HealthSystem.sensors: 0.07,
      HealthSystem.emissions: 0.08,
      HealthSystem.cooling: 0.05,
      HealthSystem.body: 0.03,
    };

    var weightedScore = 0.0;
    var scoredWeight = 0.0;
    var coverageWeighted = 0.0;
    var confidenceWeighted = 0.0;
    var totalWeight = 0.0;
    var worstFinding = FindingSeverity.info;

    for (final system in systems) {
      final weight = weights[system.system] ?? 0.05;
      totalWeight += weight;
      coverageWeighted += system.coverage * weight;
      confidenceWeighted += system.confidence * weight;
      if (system.score != null) {
        weightedScore += system.score! * weight;
        scoredWeight += weight;
      }
      for (final finding in system.findings) {
        if (finding.severity.index > worstFinding.index) {
          worstFinding = finding.severity;
        }
      }
    }

    final overallScore = scoredWeight == 0
        ? null
        : (weightedScore / scoredWeight).clamp(0, 100).toDouble();
    final coverage = totalWeight == 0
        ? 0.0
        : (coverageWeighted / totalWeight).clamp(0, 1).toDouble();
    final confidence = totalWeight == 0
        ? 0.0
        : (confidenceWeighted / totalWeight).clamp(0, 1).toDouble();

    HealthStatus status;
    if (overallScore == null) {
      status = HealthStatus.insufficientData;
    } else {
      status = _statusFor(overallScore, const <HealthFinding>[]);
      if (worstFinding == FindingSeverity.critical) {
        status = HealthStatus.critical;
      } else if (worstFinding == FindingSeverity.high &&
          status.index < HealthStatus.warning.index) {
        status = HealthStatus.warning;
      } else if (worstFinding == FindingSeverity.medium &&
          status.index < HealthStatus.attention.index) {
        status = HealthStatus.attention;
      }
    }

    final limitations = <String>[
      'كل الدرجات والإنذارات مبنية على البيانات المحفوظة من هذا الجهاز/المركبة فقط.',
      'غياب الكود لا يثبت سلامة النظام؛ وحدات ABS/SRS/BCM ومعلومات المصنّع غير متاحة عبر OBD-II العام.',
      'لا تُقدَّر تواريخ فشل المكوّنات لعدم وجود نموذج تنبؤي مُتحقَّق.',
      'القراءة المفردة غير الطبيعية لا تُعد دليلاً على عطل.',
    ];
    if (scans.isEmpty) {
      limitations.add('لم تُجرَ أي جلسة فحص بعد؛ الدرجات غير متاحة.');
    }
    if (readings.isEmpty) {
      limitations.add('لا توجد قراءات حساسات محفوظة؛ تغطية الأنظمة محدودة.');
    }
    if (maintenance.isNotEmpty) {
      limitations.add(
          'سجل الصيانة إدخال مستخدم؛ التحقق يعتمد على فحص لاحق وقد لا يثبت السبب.');
    }

    final trends = <SensorTrendSummary>[];
    for (final entry in series.entries) {
      if (entry.value.length < 2) continue;
      final points = entry.value;
      final stats = _stats(points);
      if (stats == null) continue;
      trends.add(
        SensorTrendSummary(
          key: entry.key,
          label: HealthSensorKeys.label(entry.key),
          unit: HealthSensorKeys.unit(entry.key),
          sampleCount: points.length,
          latest: points.last.value.toDouble(),
          min: stats.min,
          max: stats.max,
          mean: stats.mean,
          firstAt: points.first.recordedAt,
          lastAt: points.last.recordedAt,
        ),
      );
    }
    trends.sort((a, b) => a.key.compareTo(b.key));

    return VehicleHealthAssessment(
      vehicleId: vehicleId,
      generatedAt: generatedAt,
      overallScore: overallScore,
      overallStatus: status,
      overallConfidence: confidence,
      dataCoverage: coverage,
      systems: systems,
      limitations: limitations,
      methodology: methodology,
      scanCount: scans.length,
      dtcCount: activeCodes.length,
      readingCount: readings.length,
      trends: trends,
    );
  }

  // ============================================================
  // أدوات مساعدة
  // ============================================================

  HealthSystem _systemForCode(String code) {
    final value = code.toUpperCase();
    if (value.startsWith('C')) return HealthSystem.brakes;
    if (value.startsWith('U')) return HealthSystem.electrical;
    if (value.startsWith('B')) return HealthSystem.body;
    if (value.startsWith('P')) {
      if (RegExp(r'^P(07|08|09|17|27|28)').hasMatch(value)) {
        return HealthSystem.transmission;
      }
      if (_isCoolingCode(value)) return HealthSystem.cooling;
      if (value.startsWith('P04') || value.startsWith('P2A')) {
        return HealthSystem.emissions;
      }
      return HealthSystem.engine;
    }
    return HealthSystem.sensors;
  }

  bool _isCoolingCode(String code) => const <String>{
        'P0128',
        'P0116',
        'P0117',
        'P0118',
        'P0217',
        'P2181',
        'P2183',
        'P2184',
        'P2185',
      }.contains(code.toUpperCase());

  bool _isMisfireCode(String code) {
    final match = RegExp(r'^P03([0-9A-F]{2})$').firstMatch(code.toUpperCase());
    return match != null;
  }

  FindingSeverity _severityForCode(String code) {
    final value = code.toUpperCase();
    if (value.startsWith('U')) return FindingSeverity.high;
    if (value.startsWith('C')) return FindingSeverity.medium;
    if (value.startsWith('B')) return FindingSeverity.low;
    if (_isMisfireCode(value)) return FindingSeverity.high;
    if (<String>[
      'P0217',
      'P0600',
      'P0601',
      'P0602',
      'P0603',
      'P0604',
      'P0605',
      'P0606'
    ].contains(value)) {
      return FindingSeverity.high;
    }
    if (value.startsWith('P04') || value.startsWith('P2A')) {
      return FindingSeverity.medium;
    }
    return FindingSeverity.medium;
  }

  double _codePenalty(String code) {
    switch (_severityForCode(code)) {
      case FindingSeverity.critical:
        return 45;
      case FindingSeverity.high:
        return 22;
      case FindingSeverity.medium:
        return 14;
      case FindingSeverity.low:
        return 6;
      case FindingSeverity.info:
        return 0;
    }
  }

  List<String> _confirmationTestsFor(HealthSystem system, String code) {
    switch (system) {
      case HealthSystem.engine:
        return const <String>[
          'مراجعة بيانات Freeze Frame/ظروف التشغيل إن توفرت.',
          'فحص البوجيهات/ملفات الإشعال وتسريبات الهواء حسب الكود.',
          'مقارنة القراءات الحية مع القيم المرجعية للمصنّع.',
        ];
      case HealthSystem.transmission:
        return const <String>[
          'فحص مستوى/حالة زيت ناقل الحركة حسب المصنّع.',
          'قراءة أكواد ناقل الحركة عبر وحدة TCM وبروتوكول متخصص.',
        ];
      case HealthSystem.brakes:
        return const <String>[
          'فحص نظام ABS وقراءة أكواد وحدة الفرامل عبر UDS/بيانات المصنّع.',
          'فحص ميكانيكي للفرامل وحساسات السرعة.',
        ];
      case HealthSystem.electrical:
        return const <String>[
          'فحص البطارية تحت الحمل ونظام الشحن.',
          'فحص التأريض والتوصيلات وقياس تيار التسريب.',
        ];
      case HealthSystem.battery:
        return const <String>[
          'اختبار حمل البطارية وفحص جهد الشحن.',
        ];
      case HealthSystem.sensors:
        return const <String>[
          'إعادة القراءة تحت ظروف ثابتة ومقارنة القيمة بالمرجع.',
          'فحص موصل الحساس والتوصيل.',
        ];
      case HealthSystem.emissions:
        return const <String>[
          'إكمال دورة قيادة ثم إعادة فحص I/M.',
          'فحص تسريب العادم والخلطة قبل الحكم على المحفّز.',
        ];
      case HealthSystem.cooling:
        return const <String>[
          'مقارنة حرارة ECU مع قياس خارجي.',
          'فحص الترموستات والمروحة ومستوى سائل التبريد.',
        ];
      case HealthSystem.body:
        return const <String>[
          'قراءة وحدة الهيكل/الوسائد عبر بروتوكول متخصص.',
        ];
    }
  }

  List<SensorReading> _recent(
    List<SensorReading>? points,
    DateTime now,
    int days,
  ) {
    if (points == null || points.isEmpty) return const <SensorReading>[];
    return points
        .where((point) => now.difference(point.recordedAt).inDays <= days)
        .toList(growable: false);
  }

  SensorReading? _latest(List<SensorReading>? points, DateTime now) {
    if (points == null || points.isEmpty) return null;
    final latest = points.last;
    if (now.difference(latest.recordedAt).inDays > 30) return null;
    return latest;
  }

  int _sampleCount(
    Map<String, List<SensorReading>> series,
    List<String> keys,
  ) {
    var count = 0;
    for (final key in keys) {
      count += series[key]?.length ?? 0;
    }
    return count;
  }

  Map<String, List<SensorReading>> _groupReadings(
      List<SensorReading> readings) {
    final groups = <String, List<SensorReading>>{};
    for (final reading in readings) {
      if (reading.key.isEmpty || !reading.value.isFinite) continue;
      groups.putIfAbsent(reading.key, () => <SensorReading>[]).add(reading);
    }
    for (final points in groups.values) {
      points.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    }
    return groups;
  }

  HealthStatus _statusFor(
    double? score,
    List<HealthFinding> findings,
  ) {
    if (score == null) return HealthStatus.insufficientData;
    var status = score >= 85
        ? HealthStatus.good
        : score >= 70
            ? HealthStatus.attention
            : score >= 50
                ? HealthStatus.warning
                : HealthStatus.critical;

    for (final finding in findings) {
      if (finding.severity == FindingSeverity.critical) {
        return HealthStatus.critical;
      }
      if (finding.severity == FindingSeverity.high &&
          status.index < HealthStatus.warning.index) {
        status = HealthStatus.warning;
      } else if (finding.severity == FindingSeverity.medium &&
          status.index < HealthStatus.attention.index) {
        status = HealthStatus.attention;
      }
    }
    return status;
  }

  double _confidence({
    required double coverage,
    required int sampleCount,
    required bool hasRecentData,
  }) {
    if (coverage <= 0) return 0;
    final value = 0.15 +
        coverage * 0.45 +
        math.min(sampleCount, 50) / 50 * 0.25 +
        (hasRecentData ? 0.05 : 0);
    return value.clamp(0.1, 0.95).toDouble();
  }

  _Stats? _stats(List<SensorReading> points) {
    if (points.isEmpty) return null;
    final values = points.map((point) => point.value.toDouble()).toList()
      ..sort();
    final sorted = points.toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    final mean = values.reduce((a, b) => a + b) / values.length;
    final variance = values.length == 1
        ? 0.0
        : values
                .map((value) => math.pow(value - mean, 2))
                .reduce((a, b) => a + b) /
            values.length;
    final median = _median(values);
    final deviations = values.map((value) => (value - median).abs()).toList()
      ..sort();
    final mad = _median(deviations);
    return _Stats(
      min: values.first,
      max: values.last,
      mean: mean,
      std: math.sqrt(variance),
      median: median,
      mad: mad,
      firstAt: sorted.first.recordedAt,
      lastAt: sorted.last.recordedAt,
    );
  }

  _Trend? _trend(List<SensorReading>? points) {
    if (points == null || points.length < 3) return null;
    final sorted = points.toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    final start = sorted.first.recordedAt;
    final xs = sorted
        .map(
            (point) => point.recordedAt.difference(start).inMinutes / (60 * 24))
        .toList();
    final ys = sorted.map((point) => point.value.toDouble()).toList();
    final spanDays = xs.last - xs.first;
    if (spanDays <= 0) return null;

    final meanX = xs.reduce((a, b) => a + b) / xs.length;
    final meanY = ys.reduce((a, b) => a + b) / ys.length;
    var numerator = 0.0;
    var denominator = 0.0;
    for (var index = 0; index < xs.length; index++) {
      numerator += (xs[index] - meanX) * (ys[index] - meanY);
      denominator += math.pow(xs[index] - meanX, 2).toDouble();
    }
    if (denominator == 0) return null;
    final slope = numerator / denominator;
    final intercept = meanY - slope * meanX;
    var residual = 0.0;
    var total = 0.0;
    for (var index = 0; index < xs.length; index++) {
      final predicted = intercept + slope * xs[index];
      residual += math.pow(ys[index] - predicted, 2);
      total += math.pow(ys[index] - meanY, 2);
    }
    final r2 = total == 0 ? 0.0 : (1 - residual / total).clamp(0, 1).toDouble();
    return _Trend(
      slopePerDay: slope,
      r2: r2,
      spanDays: spanDays,
      points: sorted.length,
    );
  }

  double _median(List<double> sortedValues) {
    if (sortedValues.isEmpty) return 0;
    final middle = sortedValues.length ~/ 2;
    if (sortedValues.length.isOdd) return sortedValues[middle];
    return (sortedValues[middle - 1] + sortedValues[middle]) / 2;
  }

  String _fmt(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}

class _Stats {
  const _Stats({
    required this.min,
    required this.max,
    required this.mean,
    required this.std,
    required this.median,
    required this.mad,
    required this.firstAt,
    required this.lastAt,
  });

  final double min;
  final double max;
  final double mean;
  final double std;
  final double median;
  final double mad;
  final DateTime firstAt;
  final DateTime lastAt;
}

class _Trend {
  const _Trend({
    required this.slopePerDay,
    required this.r2,
    required this.spanDays,
    required this.points,
  });

  final double slopePerDay;
  final double r2;
  final double spanDays;
  final int points;
}
