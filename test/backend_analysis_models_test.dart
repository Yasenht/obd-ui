import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MultiSessionAnalysisResult', () {
    test('يقرأ snake_case والأرقام النصية دون اختراع قيم', () {
      final result = MultiSessionAnalysisResult.fromJson(<String, dynamic>{
        'analysis_id': 'an-1',
        'status': 'COMPLETED',
        'summary': 'تكرار P0171 مع ارتفاع LTFT',
        'overall_confidence': '0.65',
        'related_faults': <Object>[
          <String, dynamic>{
            'codes': <String>['p0171', 'P0174', 'P0171'],
            'relationship': 'both banks lean',
            'evidence': 'LTFT +18% in 3 sessions',
            'confidence': 0.6,
          },
          'junk',
        ],
        'root_causes': <Object>[
          <String, dynamic>{
            'cause': 'تسريب هواء بعد حساس MAF',
            'likelihood': 'likely',
            'evidence': <String>['LTFT مرتفع في الخمول'],
            'confidence': 75, // خارج 0..1 → null
            'verification_tests': <Object>[
              'smoke test',
              <String, dynamic>{'text': 'فحص الخراطيم'},
            ],
          },
          <String, dynamic>{'cause': 'حساس MAF', 'likelihood': 'certain'},
        ],
        'recurring_faults': <Object>[
          <String, dynamic>{
            'code': 'p0171',
            'occurrences': '3',
            'first_seen': '2026-10-01T10:00:00Z',
            'last_seen': '2026-11-20T10:00:00Z',
          },
        ],
        'sensor_degradation': <Object>[
          <String, dynamic>{
            'sensor_key': 'ltft_pct',
            'trend': 'increasing',
            'evidence': <String>['+2%/week'],
          },
        ],
        'repair_priorities': <Object>[
          <String, dynamic>{'priority': 2, 'action': 'فحص الحساس'},
          <String, dynamic>{
            'priority': '1',
            'action': 'فحص التسريب',
            'codes': <String>['P0171'],
            'safety_critical': false,
          },
        ],
        'recommended_tests': <String>['smoke test'],
        'future_risks': <Object>[
          <String, dynamic>{
            'risk': 'misfire',
            'evidence': 'lean',
            'confidence': 0.3
          },
        ],
        'limitations': <String>['لا توجد قراءات Mode 06'],
        'disclaimer': 'ليس بديلاً عن فحص فني',
        'generated_at': '2026-11-30T12:00:00Z',
        'session_ids': <String>['s1', 's2'],
      });

      expect(result.analysisId, 'an-1');
      expect(result.status, AnalysisJobStatus.completed);
      expect(result.overallConfidence, 0.65);
      expect(result.relatedFaults, hasLength(1));
      expect(result.relatedFaults.single.codes, <String>['P0171', 'P0174']);
      expect(result.relatedFaults.single.evidence,
          <String>['LTFT +18% in 3 sessions']);
      expect(result.relatedFaults.single.causalityConfirmed, isFalse);
      expect(result.rootCauses.first.confidence, isNull);
      expect(result.rootCauses.first.verificationTests,
          <String>['smoke test', 'فحص الخراطيم']);
      expect(result.rootCauses.last.likelihood, isNull);
      expect(result.rootCauses.any((c) => c.isConfirmed), isFalse);
      expect(result.recurringFaults.single.code, 'P0171');
      expect(result.recurringFaults.single.occurrences, 3);
      expect(result.recurringFaults.single.returnedAfterRepair, isNull);
      expect(result.sensorDegradation.single.confidence, isNull);
      expect(result.repairPriorities.map((p) => p.priority), <int>[1, 2]);
      expect(result.repairPriorities.first.safetyCritical, isFalse);
      expect(result.repairPriorities.last.safetyCritical, isNull);
      expect(result.futureRisks.single.evidence, <String>['lean']);
      expect(result.generatedAt, DateTime.utc(2026, 11, 30, 12));
      expect(result.sessionIds, <String>['s1', 's2']);
      expect(result.missingSections, isEmpty);
      expect(result.isPartial, isFalse);
    });

    test('النتيجة المعلّقة ليست جزئية والمكتملة الناقصة جزئية', () {
      final pending = MultiSessionAnalysisResult.fromJson(
          <String, dynamic>{'analysisId': 'an-2', 'status': 'pending'});
      expect(pending.isPending, isTrue);
      expect(pending.isPartial, isFalse);
      expect(
          pending.missingSections, MultiSessionAnalysisResult.expectedSections);

      final partial = MultiSessionAnalysisResult.fromJson(<String, dynamic>{
        'status': 'completed',
        'summary': 'x',
        'rootCauses': <Object>[],
      });
      expect(partial.isPartial, isTrue);
      expect(partial.missingSections, contains('relatedFaults'));
      expect(partial.missingSections, isNot(contains('rootCauses')));

      final flagged = MultiSessionAnalysisResult.fromJson(<String, dynamic>{
        for (final s in MultiSessionAnalysisResult.expectedSections)
          s: s == 'summary' ? 'x' : <Object>[],
        'status': 'completed',
        'partial': true,
      });
      expect(flagged.isPartial, isTrue);
    });

    test('يقرأ النتيجة المتداخلة ويستنتج الاكتمال عند غياب status', () {
      final nested = MultiSessionAnalysisResult.fromJson(<String, dynamic>{
        'id': 'an-3',
        'result': <String, dynamic>{'summary': 'داخلي'},
      });
      expect(nested.analysisId, 'an-3');
      expect(nested.summary, 'داخلي');
      expect(nested.status, AnalysisJobStatus.completed);

      final failed = MultiSessionAnalysisResult.fromJson(
          <String, dynamic>{'status': 'failed', 'error': 'model timeout'});
      expect(failed.isFailed, isTrue);
      expect(failed.errorMessage, 'model timeout');
      expect(failed.isPartial, isFalse);
    });

    test('toJson ثم fromJson يحافظ على الأقسام والنقص', () {
      final original = MultiSessionAnalysisResult.fromJson(<String, dynamic>{
        'analysisId': 'an-4',
        'status': 'completed',
        'summary': 's',
        'rootCauses': <Object>[
          <String, dynamic>{'cause': 'c', 'likelihood': 'confirmed'}
        ],
      });
      final copy = MultiSessionAnalysisResult.fromJson(original.toJson());
      expect(copy.analysisId, 'an-4');
      expect(copy.rootCauses.single.isConfirmed, isTrue);
      expect(copy.missingSections, original.missingSections);
    });
  });

  group('RemoteHealthScore', () {
    test('يقرأ الأنظمة والعوامل ويحافظ على null', () {
      final score = RemoteHealthScore.fromJson(<String, dynamic>{
        'overall_score': 68.5,
        'status': 'attention',
        'confidence': '0.55',
        'coverage': 0.7,
        'systems': <Object>[
          <String, dynamic>{
            'system': 'engine',
            'score': 60,
            'status': 'warning',
            'factors': <Object>[
              'P0171 recurring',
              <String, dynamic>{'factor': 'LTFT', 'impact': -8},
            ],
          },
          <String, dynamic>{
            'system': 'abs',
            'score': null,
            'status': 'insufficient_data',
            'supported': false,
          },
        ],
        'factors': <Object>[
          <String, dynamic>{
            'factor': 'recurring_dtc',
            'impact': '-12',
            'description': 'P0171 عاد بعد المسح',
          },
        ],
        'recommendations': <Object>[
          'افحص تسريب الهواء',
          <String, dynamic>{'title': 'راجع الفلتر'},
        ],
        'generated_at': '2026-11-30T09:00:00Z',
        'based_on_scan_id': 'scan-9',
      });

      expect(score.overallScore, 68.5);
      expect(score.healthStatus, HealthStatus.attention);
      expect(score.confidence, 0.55);
      expect(score.insufficientData, isFalse);
      expect(score.hasScore, isTrue);
      expect(score.systems.first.healthSystem, HealthSystem.engine);
      expect(score.systems.first.factors.first.factor, 'P0171 recurring');
      expect(score.systems.first.factors.last.isPenalty, isTrue);
      expect(score.systems.last.score, isNull);
      expect(score.systems.last.supported, isFalse);
      expect(score.systems.last.healthStatus, HealthStatus.insufficientData);
      expect(score.factors.single.impact, -12);
      expect(
          score.recommendations, <String>['افحص تسريب الهواء', 'راجع الفلتر']);
      expect(score.basedOnScanId, 'scan-9');
    });

    test('درجة غائبة أو خارج النطاق تعني بيانات غير كافية', () {
      final missing = RemoteHealthScore.fromJson(<String, dynamic>{
        'status': 'good',
        'insufficientData': false,
      });
      expect(missing.overallScore, isNull);
      expect(missing.insufficientData, isTrue);
      expect(missing.hasScore, isFalse);

      final outOfRange =
          RemoteHealthScore.fromJson(<String, dynamic>{'overallScore': 140});
      expect(outOfRange.overallScore, isNull);

      final declared = RemoteHealthScore.fromJson(<String, dynamic>{
        'overallScore': 90,
        'insufficient_data': true,
      });
      expect(declared.overallScore, 90);
      expect(declared.insufficientData, isTrue);
      expect(declared.hasScore, isFalse);
    });

    test('HealthScorePoint يرفض النقاط الناقصة', () {
      expect(HealthScorePoint.fromJson(<String, dynamic>{'score': 70}), isNull);
      expect(
          HealthScorePoint.fromJson(
              <String, dynamic>{'at': '2026-11-01T00:00:00Z'}),
          isNull);
      final point = HealthScorePoint.fromJson(<String, dynamic>{
        'generated_at': '2026-11-01T00:00:00Z',
        'overall_score': '81',
      });
      expect(point!.score, 81);
      expect(point.at, DateTime.utc(2026, 11, 1));
    });
  });
}
