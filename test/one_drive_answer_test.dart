/// PA-10: جواب «هل أقود السيارة؟» وشاشة الأعطال وعدّاد «حرجة» لا يتناقضون.
library;

import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/dtc_analysis.dart';
import 'package:drive_scope/models/fault_insight.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/drive_verdict.dart';
import 'package:drive_scope/services/dtc_analysis_response_mapper.dart';
import 'package:drive_scope/services/dtc_classifier.dart';
import 'package:drive_scope/services/local_alert_rules.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 12, 23, 12);
const _mapper = DTCAnalysisResponseMapper();

ScannedDtc _dtc(String code,
        [DtcState state = DtcState.stored, String ecu = '7E8']) =>
    ScannedDtc(code: code, state: state, sourceMode: '03', ecuId: ecu);

DtcAnalysisResult _analysis(List<Map<String, dynamic>> faults) {
  final result = DtcAnalysisResult.fromJson({
    'success': true,
    'status': 'faults_detected',
    'codes': [for (final fault in faults) fault['code']],
    'faults': faults,
  });
  // تحليل لا يُقرأ يجعل كل المقارنات أدناه تنجح بلا معنى.
  expect(result.faults, hasLength(faults.length));
  return result;
}

DriveVerdict _verdict(List<ScannedDtc> dtcs, [DtcAnalysisResult? analysis]) =>
    DriveVerdict.evaluate(
      result: ComprehensiveScanResult(
        startedAt: _now,
        completedAt: _now,
        completeness: ScanCompleteness.complete,
        steps: const [
          ScanStepResult(
              id: 'dtc_stored', label: '', status: ScanStepStatus.ok),
          ScanStepResult(
              id: 'dtc_pending', label: '', status: ScanStepStatus.ok),
          ScanStepResult(
              id: 'dtc_permanent', label: '', status: ScanStepStatus.ok),
        ],
        systems: const [],
        dtcs: dtcs,
        legacyFirmware: false,
      ),
      currentDtcs: dtcs,
      analysis: analysis,
      thresholds: const AlertThresholds(),
      now: _now,
    );

FaultInsight _card(List<ScannedDtc> dtcs, [DtcAnalysisResult? analysis]) =>
    _mapper.map(FaultObservation.group(dtcs).first, analysis: analysis);

void main() {
  const codes = [
    'B0001', 'P0301', 'P0524', 'P0217', 'C0035', 'P0420', 'U0100', 'P1326', //
  ];

  group('ثمانية أكواد × درجات الخادم × حالات الكود', () {
    for (final severity in [null, 'low', 'medium', 'high', 'critical']) {
      for (final state in DtcState.values) {
        test('الخادم: ${severity ?? 'بلا تحليل'}، الحالة: ${state.name}', () {
          for (final code in codes) {
            final dtcs = [_dtc(code, state)];
            final analysis = severity == null
                ? null
                : _analysis([
                    {'code': code, 'severity': severity, 'title': 'عطل تجريبي'}
                  ]);
            final verdict = _verdict(dtcs, analysis);
            final card = _card(dtcs, analysis);
            final counted = DTCAnalysisResponseMapper.criticalCodes(dtcs,
                analysis: analysis);
            final reason = '$code: ${verdict.answer.name} / '
                '${card.severity.name}';

            final stop = verdict.answer == DriveAnswer.stop;
            expect(stop, card.severity == FaultSeverityLevel.critical,
                reason: reason);
            expect(counted.contains(code), stop, reason: reason);
            // «توقف» في خطوة البطاقة لا يظهر إلا مع جواب «توقف».
            if (card.nextAction?.kind == FaultActionKind.stopDriving) {
              expect(stop, isTrue, reason: reason);
            }
            if (card.severity.atLeast(FaultSeverityLevel.warning)) {
              expect(verdict.answer, isNot(DriveAnswer.nothingFound),
                  reason: reason);
            }
          }
        });
      }
    }
  });

  test('B0001 الذي عدّه الخادم حرجاً: توقف، والسبب مكتوب في البطاقة', () {
    final dtcs = [_dtc('B0001'), _dtc('P0524', DtcState.pending)];
    expect(_verdict(dtcs).answer, DriveAnswer.caution);
    final v = _verdict(
        dtcs,
        _analysis([
          {'code': 'B0001', 'severity': 'high', 'severityPercentage': 90}
        ]));
    expect(v.answer, DriveAnswer.stop);
    expect(v.mainFault!.code, 'B0001');
    expect(v.mainFault!.recommendation, contains('قبل مواصلة القيادة'));
  });

  test('الخادم يرفع الجواب ولا يخفّضه', () {
    final low = _analysis([
      {'code': 'P0217', 'severity': 'low'},
      {'code': 'P0301', 'severity': 'low'},
    ]);
    expect(_verdict([_dtc('P0217')], low).answer, DriveAnswer.stop);
    expect(_verdict([_dtc('P0301')], low).answer, DriveAnswer.caution);
  });

  test('خطوة «توقف عن القيادة» من الخادم تساوي عطلاً حرجاً', () {
    final analysis = _analysis([
      {
        'code': 'P0301',
        'severity': 'high',
        'nextAction': {'type': 'stopDriving', 'text': 'أوقف السيارة بأمان.'},
      }
    ]);
    expect(_verdict([_dtc('P0301')], analysis).answer, DriveAnswer.stop);
    expect(
        _card([_dtc('P0301')], analysis).severity, FaultSeverityLevel.critical);
    final pending = [_dtc('P0301', DtcState.pending)];
    expect(_verdict(pending, analysis).answer, DriveAnswer.caution);
    expect(_card(pending, analysis).nextAction!.kind,
        isNot(FaultActionKind.stopDriving));
  });

  test('تحليل فاشل، أو يخص وحدة أخرى، لا يغيّر الجواب', () {
    final failed = _analysis([
      {'code': 'P0420', 'success': false, 'severity': 'critical'}
    ]);
    expect(_verdict([_dtc('P0420')], failed).answer, DriveAnswer.nothingFound);
    final other = _analysis([
      {
        'code': 'P0420',
        'severity': 'critical',
        'module': '7E9',
        'observationId': 'P0420|7E9',
      }
    ]);
    expect(_card([_dtc('P0420')], other).severity,
        isNot(FaultSeverityLevel.critical));
    expect(_verdict([_dtc('P0420')], other).answer, DriveAnswer.nothingFound);
  });

  test('عطل حرج لم يتأكد: النص يشرح متى يتوقف، ولا يأمر بالتوقف الآن', () {
    for (final code in ['P0217', 'P0218', 'P0524']) {
      final fault = DtcAlertClassifier.assess(code, state: DtcState.pending);
      expect(fault.recommendation, contains('لم يتأكد'));
      expect(fault.recommendation, contains('ضوء أحمر'));
      expect(DtcAlertClassifier.assess(code).recommendation,
          isNot(contains('لم يتأكد')));
    }
  });
}
