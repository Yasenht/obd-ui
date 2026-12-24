// بطاقات الأعطال المختصرة: التجميع، الربط، الخطورة، المكوّنات، الإصلاح،
// العلاقات، والطلب المعزّز بالسياق. بلا شبكة حقيقية.
import 'dart:convert';

import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/dtc_analysis.dart';
import 'package:drive_scope/models/dtc_analysis_context.dart';
import 'package:drive_scope/models/fault_insight.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/concise_text.dart';
import 'package:drive_scope/services/dtc_analysis_response_mapper.dart';
import 'package:drive_scope/services/dtc_analysis_service.dart';
import 'package:drive_scope/services/dtc_classifier.dart';
import 'package:drive_scope/services/dtc_component_guide.dart';
import 'package:drive_scope/services/related_faults_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

ScannedDtc _dtc(String code, DtcState state, [String ecu = '7E8']) =>
    ScannedDtc(
      code: code,
      state: state,
      sourceMode: state == DtcState.pending ? '07' : '03',
      ecuId: ecu,
    );

FaultObservation _obs(String code,
        {DtcState state = DtcState.stored, String ecu = '7E8'}) =>
    FaultObservation(code: code, ecuId: ecu, entries: [_dtc(code, state, ecu)]);

DtcAnalysisResult _result(List<Map<String, dynamic>> faults,
        {List<Map<String, dynamic>>? related, String? vehicleId}) =>
    DtcAnalysisResult.fromJson({
      'success': true,
      'status': 'faults_detected',
      'title': 't',
      'description': 'd',
      'codes': [for (final f in faults) f['code']],
      'faults': faults,
      if (related != null) 'relatedFaults': related,
      if (vehicleId != null) 'vehicleId': vehicleId,
    });

http.Response _reply(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  const ar = DTCAnalysisResponseMapper();
  const en = DTCAnalysisResponseMapper(en: true);

  group('observations', () {
    test('one per code and ECU; statuses of one ECU stay together', () {
      final items = FaultObservation.group([
        _dtc('P0171', DtcState.stored),
        _dtc('P0171', DtcState.permanent),
        _dtc('P0171', DtcState.pending, '7E9'),
        _dtc('U0100', DtcState.stored, '7E9'),
      ], codes: [
        'P0171',
        'U0100',
        'P0420'
      ], ecus: const [
        DiscoveredEcu(id: '7E9', name: 'TCM'),
      ]);
      expect(items.map((i) => i.id),
          ['P0171|7E8', 'P0171|7E9', 'U0100|7E9', 'P0420|']);
      expect(items[0].states, [DtcState.stored, DtcState.permanent]);
      expect(items[0].moduleLabel, 'ECU 7E8');
      expect(items[1].moduleLabel, 'TCM (7E9)');
      // كود بلا قراءة مفصّلة لا يُفقد.
      expect(items.last.states, isEmpty);
    });
  });

  group('association', () {
    test('each ECU gets its own analysis; another ECU is never borrowed', () {
      final result = _result([
        {'code': 'P0171', 'module': '7E8', 'summary': 'تحليل الأول.'},
        {'code': 'P0171', 'observationId': 'P0171|7E9', 'summary': 'الثاني.'},
        {'code': 'P0300', 'module': '7EA', 'summary': 'لوحدة أخرى.'},
      ]);
      expect(ar.map(_obs('P0171'), analysis: result).summary, 'تحليل الأول.');
      expect(ar.map(_obs('P0171', ecu: '7E9'), analysis: result).summary,
          'الثاني.');
      final other = ar.map(_obs('P0300'), analysis: result);
      expect(other.source, FaultInsightSource.local);
      expect(other.summary, isNull);
    });

    test('legacy result without module applies to the code', () {
      final result = _result([
        {'code': 'p0171', 'meaning': 'خليط فقير.'}
      ]);
      expect(ar.map(_obs('P0171'), analysis: result).summary, 'خليط فقير.');
    });

    test('codes that were not requested are dropped', () {
      final result = _result([
        {'code': 'P0171'},
        {'code': 'P9999'},
      ], related: [
        {
          'codes': ['P0171', 'P9999'],
          'summary': 'مختلق'
        }
      ]).restrictedTo(['P0171']);
      expect(result.faults.map((f) => f.code), ['P0171']);
      expect(result.relatedFaults, isEmpty);
      expect(result.totalFaults, 1);
    });
  });

  group('severity', () {
    test('AI never downgrades a locally critical fault', () {
      final result = _result([
        {'code': 'P0217', 'severity': 'low', 'nextAction': 'راقبه لاحقاً.'}
      ]);
      final insight = ar.map(_obs('P0217'), analysis: result);
      expect(insight.severity, FaultSeverityLevel.critical);
      expect(insight.nextAction!.kind, FaultActionKind.stopDriving);
      expect(insight.nextAction!.text, contains('أوقف المركبة'));
    });

    test('status does not raise severity: permanent equals stored', () {
      expect(ar.map(_obs('P0420', state: DtcState.permanent)).severity,
          ar.map(_obs('P0420')).severity);
    });

    test('service severity maps to the shared scale', () {
      FaultSeverityLevel level(Object? severity, [num? pct]) => ar
          .map(_obs('P0171'),
              analysis: _result([
                {
                  'code': 'P0171',
                  'severity': severity,
                  'severityPercentage': pct
                }
              ]))
          .severity;
      expect(level('high'), FaultSeverityLevel.high);
      expect(level('متوسط'), FaultSeverityLevel.warning);
      expect(level('low'), FaultSeverityLevel.info);
      // نفس قاعدة تنبيه الأعطال الحرجة (≥ 85%).
      expect(level('medium', 90), FaultSeverityLevel.critical);
      // بلا خطورة من الخدمة: التصنيف المحلي.
      expect(level(null), FaultSeverityLevel.warning);
    });

    test('unknown and manufacturer codes stay unknown without analysis', () {
      for (final code in ['P1234', 'P2ABC', 'C1500']) {
        expect(ar.map(_obs(code)).severity, FaultSeverityLevel.unknown,
            reason: code);
      }
    });
  });

  group('components and repair guidance', () {
    test('every guide verifies first and never replaces unconditionally', () {
      const codes = [
        'P0101', 'P0106', 'P0112', 'P0118', 'P0122', 'P0128', 'P0133', //
        'P0171', 'P0172', 'P0203', 'P0217', 'P0218', 'P0300', 'P0304',
        'P0327', 'P0335', 'P0340', 'P0401', 'P0420', 'P0442', 'P0480',
        'P0500', 'P0507', 'P0522', 'P0524', 'P0562', 'P0606', 'P0730',
        'C0035', 'B0012', 'U0100',
      ];
      for (final code in codes) {
        final guide = DtcComponentGuide.lookup(code);
        expect(guide, isNotNull, reason: code);
        expect(guide!.nextKind, isNot(FaultActionKind.replace), reason: code);
        expect(guide.components, isNotEmpty, reason: code);
        final replace = guide.replace;
        if (replace != null) {
          expect(replace.ar, matches('فقط|قبل'), reason: code);
          expect(replace.en.toLowerCase(), matches('only|before'),
              reason: code);
        }
        for (final mapper in [ar, en]) {
          final insight = mapper.map(_obs(code));
          expect(insight.nextAction!.text.length, lessThanOrEqualTo(130));
          expect(insight.likelyCauses.length, lessThanOrEqualTo(2));
          expect(insight.suspectedComponents.length, lessThanOrEqualTo(2));
          if (mapper.en) {
            expect(insight.title, isNot(matches(RegExp(r'[؀-ۿ]'))),
                reason: code);
          }
        }
      }
    });

    test('manufacturer code: no invented component, one verification step', () {
      final insight = ar.map(_obs('P1234'));
      expect(insight.manufacturerSpecific, isTrue);
      expect(insight.knownDefinition, isFalse);
      expect(insight.suspectedComponents, isEmpty);
      expect(insight.likelyCauses, isEmpty);
      expect(insight.repairAction, isNull);
      expect(insight.replacementCondition, isNull);
      expect(insight.nextAction!.kind, FaultActionKind.professional);
      expect(isManufacturerSpecificDtc('P3401'), isFalse);
      expect(isManufacturerSpecificDtc('P3101'), isTrue);
      expect(isManufacturerSpecificDtc('U2100'), isTrue);
    });

    test('legacy solutions: replacement becomes conditional, steps first', () {
      final insight = ar.map(_obs('P0301'),
          analysis: _result([
            {
              'code': 'P0301',
              'possibleCauses': ['بوجيه تالف', 'ملف إشعال', 'بخاخ', 'ضغط'],
              'diagnosticSteps': ['استبدل البوجيه.', 'افحص ملف الإشعال.'],
              'solutions': ['استبدال البوجيه', 'إصلاح الأسلاك'],
            }
          ]));
      expect(insight.likelyCauses, ['بوجيه تالف', 'ملف إشعال']);
      expect(insight.nextAction!.text, 'افحص ملف الإشعال.');
      expect(insight.repairAction!.text, 'إصلاح الأسلاك');
      expect(insight.replacementCondition, contains('فقط بعد أن يؤكد الفحص'));
    });

    test('a conditional replacement is kept as written', () {
      final insight = ar.map(_obs('P0301'),
          analysis: _result([
            {
              'code': 'P0301',
              'replacementCondition': 'يُستبدل الملف فقط إذا انتقل العطل معه.'
            }
          ]));
      expect(insight.replacementCondition,
          'يُستبدل الملف فقط إذا انتقل العطل معه.');
    });

    test('prices, part numbers and unsuitable cleaning are not shown', () {
      final insight = en.map(_obs('P0133'),
          analysis: _result([
            {
              'code': 'P0133',
              'diagnosticSteps': [
                'Clean the oxygen sensor with solvent.',
                'Order part number 12345.',
                'Test the sensor signal.',
              ],
              'solutions': ['Buy a new one for 120 USD', 'Repair the wiring.'],
            }
          ]));
      expect(insight.nextAction!.text, 'Test the sensor signal.');
      expect(insight.repairAction!.text, 'Repair the wiring.');
    });

    test('cleaning is allowed where it is appropriate', () {
      final insight = ar.map(_obs('P0171'),
          analysis: _result([
            {
              'code': 'P0171',
              'repairAction': {'type': 'clean', 'text': 'نظّف حساس MAF.'}
            }
          ]));
      expect(insight.repairAction!.kind, FaultActionKind.clean);
    });

    test('structured response fields win and stay concise', () {
      final long = List.filled(40, 'كلمة').join(' ');
      final insight = ar.map(_obs('P0171'),
          analysis: _result([
            {
              'code': 'P0171',
              'summary': 'الأولى. الثانية. الثالثة.',
              'likelyCauses': [long, 'ب', 'ج'],
              'suspectedComponents': [
                {'name': 'حساس MAF', 'reason': 'تعديل الوقود +12%'},
                'خرطوم السحب',
                'مضخة الوقود'
              ],
              'nextAction': {'type': 'check_leak', 'text': 'ابحث عن تسريب.'},
              'safetyNote': long,
            }
          ]));
      expect(insight.summary, 'الأولى. الثانية.');
      expect(insight.likelyCauses, hasLength(2));
      expect(insight.likelyCauses.first.length, lessThanOrEqualTo(91));
      expect(insight.suspectedComponents.map((c) => c.name),
          ['حساس MAF', 'خرطوم السحب']);
      expect(insight.nextAction!.kind, FaultActionKind.leak);
      // ملاحظة السلامة لا تُختصر.
      expect(insight.safetyNote, long);
    });
  });

  group('source state', () {
    test('loading / unavailable / failed code keep useful guidance', () {
      final loading = ar.map(_obs('P0171'), loading: true);
      expect(loading.source, FaultInsightSource.loading);
      final offline = ar.map(_obs('P0171'), unavailable: true);
      expect(offline.source, FaultInsightSource.unavailable);
      expect(offline.nextAction, isNotNull);
      final failed = ar.map(_obs('P0171'),
          analysis: _result([
            {'code': 'P0171', 'success': false, 'error': 'x'}
          ]));
      expect(failed.source, FaultInsightSource.unavailable);
      expect(failed.suspectedComponents, isNotEmpty);
    });
  });

  group('related faults', () {
    List<RelatedFaultGroup> of(List<String> codes,
            {List<RelatedFaultGroup> server = const []}) =>
        RelatedFaultsAnalyzer.analyze(codes.map(_obs), server: server);

    test('documented relations only, always phrased as possible', () {
      expect(of(['P0171', 'P0174']).single.codes, ['P0171', 'P0174']);
      expect(of(['P0562', 'U0100', 'U0121']).single.codes,
          ['P0562', 'U0100', 'U0121']);
      for (final codes in [
        ['P0171', 'P0302'],
        ['P0301', 'P0302'],
        ['P0300', 'P0420'],
        ['U0100', 'U0121'],
        ['P0128', 'P0117'],
        ['P0335', 'P0340'],
      ]) {
        expect(of(codes).single.summary, contains('قد'), reason: '$codes');
      }
    });

    test('unrelated faults are never linked', () {
      expect(of(['P0171', 'B0012']), isEmpty);
      expect(of(['P0442', 'C0035', 'P0500']), isEmpty);
      expect(of(['P0171']), isEmpty);
      // الكود نفسه من وحدتين ليس «علاقة» بين كودين.
      expect(
          RelatedFaultsAnalyzer.analyze(
              [_obs('P0171'), _obs('P0171', ecu: '7E9')]),
          isEmpty);
    });

    test('server relations are validated and not duplicated', () {
      const good = RelatedFaultGroup(
          codes: ['P0171', 'P0174'], summary: 'من الخادم.', fromServer: true);
      const foreign =
          RelatedFaultGroup(codes: ['P0171', 'P0999'], summary: 'مختلق');
      final groups = of(['P0171', 'P0174'], server: const [good, foreign]);
      expect(groups.single.summary, 'من الخادم.');
    });
  });

  group('historical compatibility', () {
    test('an old saved analysis round-trips unchanged', () {
      final old = <String, dynamic>{
        'code': 'P0171', 'success': true, 'error': null, //
        'category': 'c', 'type': 't', 'nameEn': 'n', 'title': 'ع',
        'description': 'و', 'system': 's', 'meaning': 'م', 'severity': 'medium',
        'severityPercentage': 55.0, 'severityExplanation': 'x',
        'possibleCauses': ['a'], 'possibleSymptoms': ['b'],
        'diagnosticSteps': ['c'], 'solutions': ['d'], 'status': 's',
        'confidence': 0.8,
      };
      expect(DtcFault.fromJson(old).toJson(), old);
    });

    test('structured fields round-trip through the saved scan', () {
      final fault = DtcFault.fromJson({
        'code': 'P0171',
        'observationId': 'P0171|7E8',
        'summary': 'س',
        'suspectedComponents': ['حساس'],
        'nextAction': {'type': 'test', 'text': 'اختبر'},
        'evidenceIds': ['ff-0'],
      });
      final again = DtcFault.fromJson(
          jsonDecode(jsonEncode(fault.toJson())) as Map<String, dynamic>);
      expect(again.toJson(), fault.toJson());
      expect(again.nextAction!.kind, FaultActionKind.test);
    });

    test('malformed structured fields are ignored, not fatal', () {
      final fault = DtcFault.fromJson({
        'code': 'P0171',
        'suspectedComponents': 'x',
        'nextAction': 5,
        'likelyCauses': null,
        'summary': {'a': 1},
        'statuses': [null, 3],
      });
      expect(fault.suspectedComponents, isEmpty);
      expect(fault.nextAction, isNull);
      expect(fault.summary, isNull);
      expect(fault.likelyCauses, isEmpty);
    });
  });

  group('concise text', () {
    test('strips filler, keeps decimals, cuts on a word', () {
      expect(
          conciseText('يشير هذا الكود إلى أن الخليط فقير عند 12.5 لتر. ثم. و.'),
          'الخليط فقير عند 12.5 لتر. ثم.');
      expect(conciseText('This code indicates that the mixture is lean.'),
          'The mixture is lean.');
      final cut = conciseText(List.filled(60, 'word').join(' '), maxChars: 50);
      expect(cut, endsWith('…'));
      expect(cut.length, lessThanOrEqualTo(51));
      expect(cut, isNot(contains('wor…')));
    });
  });

  group('analyze service', () {
    final context = DtcAnalysisContext(
      vehicleId: 'vehicle:v1',
      trigger: 'comprehensive_scan',
      vehicle: const {'make': 'Honda', 'year': 2015},
      observations: [_obs('P0171'), _obs('P0420')],
      freezeFrames: const [FreezeFrameRecord(frame: 0, triggerDtc: 'P0420')],
      readings: [
        DtcEvidenceReading(
            key: 'ltft_pct',
            label: 'LTFT',
            value: 12,
            unit: '%',
            sampledAt: DateTime.utc(2026)),
      ],
    );
    Map<String, dynamic> ok([String? vehicle]) => {
          'success': true,
          'status': 's',
          'title': 't',
          'description': 'd',
          'codes': ['P0171'],
          'faults': [
            {'code': 'P0171', 'title': 'x'},
            {'code': 'P7777', 'title': 'not requested'},
          ],
          if (vehicle != null) 'vehicleId': vehicle,
        };

    test('sends only the evidence of the requested codes, never a VIN',
        () async {
      late Map<String, dynamic> body;
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((request) async {
                body = jsonDecode(request.body) as Map<String, dynamic>;
                return _reply(ok('vehicle:v1'));
              }));
      final result =
          await service.analyzeCodes(['p0171', 'P0171'], context: context);
      expect(body['codes'], ['P0171']);
      expect(body['responseStyle'], 'concise');
      expect(body['observations'], [
        {
          'observationId': 'P0171|7E8',
          'code': 'P0171',
          'module': '7E8',
          'statuses': ['stored'],
        }
      ]);
      expect(body.containsKey('freezeFrames'), isFalse);
      expect((body['liveReadings'] as List).single['parameter'], 'ltft_pct');
      expect(jsonEncode(body).toLowerCase(), isNot(contains('vin')));
      expect(result.faults.map((f) => f.code), ['P0171']);
    });

    test('falls back to codes only once when the server rejects the context',
        () async {
      final bodies = <Map<String, dynamic>>[];
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((request) async {
                final body = jsonDecode(request.body) as Map<String, dynamic>;
                bodies.add(body);
                return body.length > 1
                    ? _reply({'detail': 'extra'}, 422)
                    : _reply(ok());
              }));
      await service.analyzeCodes(['P0171'], context: context);
      await service.analyzeCodes(['P0171'], context: context);
      // الأولى طلبان، والثانية طلب واحد (لا ازدواج دائم).
      expect(bodies.map((b) => b.keys.length > 1), [true, false, false]);
    });

    test('without context the original request shape is unchanged', () async {
      late Object? body;
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((request) async {
                body = jsonDecode(request.body);
                return _reply({'data': ok()});
              }));
      await service.analyzeCodes(['P0171']);
      expect(body, {
        'codes': ['P0171']
      });
    });

    test('an analysis of another vehicle is refused', () async {
      final service = DtcAnalysisService(
          clientFactory: () =>
              MockClient((_) async => _reply(ok('vehicle:other'))));
      await expectLater(service.analyzeCodes(['P0171'], context: context),
          throwsA(isA<DtcAnalysisException>()));
    });

    test('server errors stay readable', () async {
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((_) async => _reply({}, 503)));
      await expectLater(
          service.analyzeCodes(['P0171'], context: context),
          throwsA(isA<DtcAnalysisException>()
              .having((e) => e.kind, 'kind', DtcAnalysisErrorKind.unavailable)
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.message, 'message',
                  contains('غير متاح مؤقتاً'))));
    });

    test('signature changes with evidence, not with live readings', () {
      DtcAnalysisContext make(
              {DtcState state = DtcState.pending,
              String ecu = '7E8',
              num? ltft,
              num? frame}) =>
          DtcAnalysisContext(
            vehicleId: 'vehicle:v1',
            observations: [_obs('P0171', state: state, ecu: ecu)],
            freezeFrames: [
              if (frame != null)
                FreezeFrameRecord(frame: 0, triggerDtc: 'P0171', values: [
                  FreezeFrameValue(pid: 5, label: 'c', value: frame, unit: '')
                ])
            ],
            readings: [
              if (ltft != null)
                DtcEvidenceReading(
                    key: 'k',
                    label: 'l',
                    value: ltft,
                    unit: '',
                    sampledAt: DateTime.utc(2026)),
            ],
          );
      final base = make().signature(['P0171']);
      expect(make(ltft: 3).signature(['p0171']), base);
      expect(make(state: DtcState.stored).signature(['P0171']), isNot(base));
      expect(make(ecu: '7E9').signature(['P0171']), isNot(base));
      expect(make(frame: 90).signature(['P0171']), isNot(base));
      expect(make().signature(['P0171', 'P0420']), isNot(base));
    });
  });
}
