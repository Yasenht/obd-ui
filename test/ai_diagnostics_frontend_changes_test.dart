// تغييرات الخادم في AI_DIAGNOSTICS_FRONTEND_CHANGES.md (§2، §3، §7، §10):
// غلاف الأخطاء، 503/504/413/400، الحقول القابلة للعدم، الأكواد غير الصالحة،
// وبطاقات المساعد بحقولها الاختيارية. ردود محاكاة فقط (MockClient).
import 'dart:convert';

import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/dtc_analysis.dart';
import 'package:drive_scope/models/dtc_analysis_context.dart';
import 'package:drive_scope/models/fault_insight.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/dtc_analysis_response_mapper.dart';
import 'package:drive_scope/services/dtc_analysis_service.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/assistant_components.dart';
import 'package:drive_scope/widgets/diagnostic_fault_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';

http.Response _reply(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

/// غلاف الخطأ الموحد للمشروع.
http.Response _error(int status, String code, String message) => _reply({
      'status': false,
      'messages': [
        {'code': code, 'message': message}
      ],
    }, status);

ScannedDtc _dtc(String code, [String ecu = '7E8']) => ScannedDtc(
    code: code, state: DtcState.stored, sourceMode: '03', ecuId: ecu);

FaultObservation _obs(String code, [String ecu = '7E8']) =>
    FaultObservation(code: code, ecuId: ecu, entries: [_dtc(code, ecu)]);

final _context = DtcAnalysisContext(
  vehicleId: 'vehicle:v1',
  trigger: 'comprehensive_scan',
  vehicle: const {'make': 'Honda', 'year': 2015},
  observations: [_obs('P0171'), _obs('P0171', '7E9')],
  freezeFrames: const [FreezeFrameRecord(frame: 0, triggerDtc: 'P0171')],
  readings: [
    DtcEvidenceReading(
        key: 'ltft_pct',
        label: 'LTFT',
        value: 12,
        unit: '%',
        sampledAt: DateTime.utc(2026)),
  ],
  history: [
    DtcEvidenceHistory(
        code: 'P0171',
        firstSeenAt: DateTime.utc(2026),
        lastSeenAt: DateTime.utc(2026, 2),
        occurrenceCount: 3),
  ],
);

/// نجاح بغلاف المشروع `{status: true, data}`، و`data` بلا `success`.
Map<String, dynamic> _ok(List<Map<String, dynamic>> faults) => {
      'status': true,
      'data': {
        'status': 'faults_found',
        'title': 'خليط فقير',
        'description': 'وصف قصير.',
        'codes': [for (final f in faults) f['code']],
        'totalFaults': 1,
        'analyzedCount': faults.length,
        'failedCount': 0,
        'vehicleId': 'vehicle:v1',
        'promptVersion': 'dtc-2026-12-11',
        'relatedFaults': <Object>[],
        'faults': faults,
      },
    };

/// عطل بالحقول التي صارت قابلة للعدم أو الغياب (§3.3).
Map<String, dynamic> _sparse(String observationId) => {
      'code': 'P0171',
      'observationId': observationId,
      'module': observationId.split('|').last,
      'statuses': ['stored'],
      'success': true,
      'title': 'خليط الوقود فقير',
      'summary': 'يصل إلى المحرك هواء أكثر من الوقود.',
      'severity': 'unknown',
      'severityPercentage': null,
      'confidence': null,
      'nextAction': null,
      'repairAction': null,
      'replacementCondition': null,
      // safetyNote غائب (لا null).
      'suspectedComponents': [
        {'name': 'خراطيم سحب الهواء'}, // بلا reason
      ],
      'likelyCauses': ['تسريب هواء'],
    };

Widget _host(Widget child, {String language = 'ar'}) => MaterialApp(
      theme: AppTheme.light(),
      locale: Locale(language),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  group('/analyze/dtc errors (§2)', () {
    test('503 ANALYSIS_UNAVAILABLE: temporarily unavailable, safe message',
        () async {
      var calls = 0;
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((_) async {
                calls++;
                return _error(503, 'ANALYSIS_UNAVAILABLE',
                    'خدمة التحليل غير متاحة مؤقتاً. حاول مرة أخرى بعد قليل.');
              }));
      await expectLater(
          service.analyzeCodes(['P0171'], context: _context),
          throwsA(isA<DtcAnalysisException>()
              .having((e) => e.kind, 'kind', DtcAnalysisErrorKind.unavailable)
              .having((e) => e.code, 'code', 'ANALYSIS_UNAVAILABLE')
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.temporarilyUnavailable, 'temporary', isTrue)
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.message, 'message',
                  'خدمة التحليل غير متاحة مؤقتاً. حاول مرة أخرى بعد قليل.')));
      expect(calls, 1, reason: '503 ليس رفضاً للحقول: لا إعادة بالأكواد وحدها');
    });

    test('504 ANALYSIS_TIMEOUT and an empty 503 body', () async {
      final timeout = DtcAnalysisService(
          clientFactory: () => MockClient(
              (_) async => _error(504, 'ANALYSIS_TIMEOUT', 'انتهت المهلة.')));
      await expectLater(
          timeout.analyzeCodes(['P0171'], context: _context),
          throwsA(isA<DtcAnalysisException>()
              .having((e) => e.kind, 'kind', DtcAnalysisErrorKind.timeout)
              .having((e) => e.message, 'message', 'انتهت المهلة.')));

      final empty = DtcAnalysisService(
          clientFactory: () => MockClient((_) async => http.Response('', 503)));
      await expectLater(
          empty.analyzeCodes(['P0171']),
          throwsA(isA<DtcAnalysisException>()
              .having((e) => e.kind, 'kind', DtcAnalysisErrorKind.unavailable)
              .having((e) => e.message, 'message',
                  contains('غير متاح مؤقتاً'))));
    });

    test('400: codes only once, and the validator text is never shown',
        () async {
      final bodies = <Map<String, dynamic>>[];
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((request) async {
                bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
                return _error(400, 'VALIDATION_ERROR',
                    'body/language must be equal to one of the allowed values');
              }));
      await expectLater(
          service.analyzeCodes(['P0171'], context: _context),
          throwsA(isA<DtcAnalysisException>()
              .having((e) => e.kind, 'kind', DtcAnalysisErrorKind.rejected)
              .having((e) => e.message, 'message',
                  isNot(contains('body/language')))));
      expect(bodies.map((b) => b.keys.length > 1), [true, false]);
    });

    test('413: lighter evidence first, then codes only', () async {
      final bodies = <Map<String, dynamic>>[];
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((request) async {
                final body = jsonDecode(request.body) as Map<String, dynamic>;
                bodies.add(body);
                return body.length == 1
                    ? _reply(_ok([
                        {'code': 'P0171', 'success': true, 'title': 'x'}
                      ]))
                    : _error(413, 'PAYLOAD_TOO_LARGE', 'too large');
              }));
      final result = await service.analyzeCodes(['P0171'], context: _context);
      expect(result.faults.single.code, 'P0171');
      expect(bodies, hasLength(3));
      expect(bodies[0].keys,
          containsAll(['freezeFrames', 'liveReadings', 'history']));
      expect(bodies[1].keys, containsAll(['observations', 'vehicle']));
      expect(bodies[1].keys, isNot(contains('freezeFrames')));
      expect(bodies[1].keys, isNot(contains('liveReadings')));
      expect(bodies[1].keys, isNot(contains('history')));
      expect(bodies[2], {
        'codes': ['P0171']
      });

      // 413 لا يعني رفض الحقول: الطلب التالي يرسل الأدلة كاملة من جديد.
      bodies.clear();
      await service.analyzeCodes(['P0171'], context: _context);
      expect(bodies.first.keys, contains('freezeFrames'));
    });

    test('the legacy 200 analysis_failed is treated as unavailable', () async {
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((_) async => _reply({
                'success': false,
                'status': 'analysis_failed',
                'title': '',
                'description': '',
                'codes': ['P0171'],
                'faults': [
                  {'code': 'P0171', 'success': false, 'error': 'تعذر'}
                ],
              })));
      await expectLater(
          service.analyzeCodes(['P0171']),
          throwsA(isA<DtcAnalysisException>().having(
              (e) => e.kind, 'kind', DtcAnalysisErrorKind.unavailable)));
    });
  });

  group('/analyze/dtc answer (§3, §10)', () {
    test('v2 request: every observationId comes back to its own ECU',
        () async {
      late Map<String, dynamic> body;
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((request) async {
                body = jsonDecode(request.body) as Map<String, dynamic>;
                return _reply(_ok([_sparse('P0171|7E8'), _sparse('P0171|7E9')]));
              }));
      final result = await service.analyzeCodes(['P0171'], context: _context);
      expect(body['schemaVersion'], 2);
      expect([for (final o in body['observations'] as List) o['observationId']],
          ['P0171|7E8', 'P0171|7E9']);
      expect(result.success, isTrue, reason: 'data بلا success');
      expect(result.faultForObservation(_obs('P0171'))!.module, '7E8');
      expect(result.faultForObservation(_obs('P0171', '7E9'))!.module, '7E9');
    });

    test('null severityPercentage, confidence, nextAction; no safetyNote', () {
      final fault = DtcFault.fromJson(_sparse('P0171|7E8'));
      expect(fault.severityPercentage, isNull);
      expect(fault.confidence, isNull);
      expect(fault.nextAction, isNull);
      expect(fault.safetyNote, isNull);
      expect(fault.suspectedComponents.single.reason, isNull);

      final insight = const DTCAnalysisResponseMapper()
          .mapFault(_obs('P0171'), fault: fault);
      expect(insight.source, FaultInsightSource.ai);
      expect(insight.confidence, isNull);
      // بلا خطوة من التحليل: خطوة تحقق من الإرشاد المحلي.
      expect(insight.nextAction?.text, isNotEmpty);
      expect(insight.severity, isNot(FaultSeverityLevel.unknown),
          reason: 'unknown من الخادم → التصنيف المحلي');
      expect(insight.suspectedComponents.single.name, 'خراطيم سحب الهواء');
    });

    test('local validation matches [PCBU][0-3]xxx', () {
      for (final code in ['P0171', 'C0035', 'B1000', 'U3FFF', 'p0300']) {
        expect(isValidDtcCode(code), isTrue, reason: code);
      }
      for (final code in ['P4000', 'P9999', 'X0100', 'P017', 'P01711']) {
        expect(isValidDtcCode(code), isFalse, reason: code);
      }
    });

    test('P4000 alone: no request, one invalid-code row', () async {
      var calls = 0;
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((_) async {
                calls++;
                return _reply({});
              }));
      final result = await service.analyzeCodes(['P4000'], context: _context);
      expect(calls, 0);
      final fault = result.faultForCode('P4000')!;
      expect(fault.failed, isTrue);
      expect(fault.invalidCode, isTrue);
      expect(fault.error, 'رمز العطل غير صالح');
      expect(result.status, 'analysis_failed');

      final insight = const DTCAnalysisResponseMapper()
          .map(FaultObservation(code: 'P4000'), analysis: result);
      expect(insight.source, FaultInsightSource.invalidCode);
      expect(insight.title, 'رمز عطل غير صالح');
      expect(insight.repairAction, isNull);
      expect(insight.replacementCondition, isNull);
    });

    test('P4000 with a valid code: only the valid one is sent', () async {
      late Map<String, dynamic> body;
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((request) async {
                body = jsonDecode(request.body) as Map<String, dynamic>;
                return _reply(_ok([_sparse('P0171|7E8')]));
              }));
      final result =
          await service.analyzeCodes(['P0171', 'P4000'], context: _context);
      expect(body['codes'], ['P0171']);
      expect(result.codes, containsAll(['P0171', 'P4000']));
      expect(result.faultForCode('P0171')!.failed, isFalse);
      expect(result.faultForCode('P4000')!.invalidCode, isTrue);
    });

    test('completeCodes does not ask again for an invalid code', () async {
      var calls = 0;
      final service = DtcAnalysisService(
          clientFactory: () => MockClient((_) async {
                calls++;
                return _reply({});
              }));
      final first = await service.completeCodes(['P4000'], null);
      final again = await service.completeCodes(['P4000'], first);
      expect(calls, 0);
      expect(again!.faultForCode('P4000')!.invalidCode, isTrue);
    });
  });

  group('fault cards', () {
    testWidgets('a sparse analysis renders without errors', (tester) async {
      final fault = DtcFault.fromJson(_sparse('P0171|7E8'));
      final insight = const DTCAnalysisResponseMapper()
          .mapFault(_obs('P0171'), fault: fault);
      await tester.pumpWidget(
          _host(DiagnosticFaultCard(insight: insight, fault: fault)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(FaultRecommendedAction), findsOneWidget);
      expect(find.textContaining('الثقة'), findsNothing);
    });

    testWidgets('an invalid code says so instead of "unavailable"',
        (tester) async {
      final insight = const DTCAnalysisResponseMapper()
          .mapFault(FaultObservation(code: 'P4000'));
      await tester.pumpWidget(_host(DiagnosticFaultCard(insight: insight)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('رمز العطل غير صالح — تحقق من الكود المُدخل.'),
          findsOneWidget);
      expect(find.textContaining('غير متاح مؤقتاً'), findsNothing);
    });

    AssistantDtcCard card(Map<String, dynamic> extra) =>
        AssistantDtcCard.fromJson({
          'code': 'p0171',
          'title': 'خليط الوقود فقير',
          'severity': 'medium',
          'status': 'stored',
          ...extra,
        })!;

    testWidgets('assistant card with likelyCause, component and next step',
        (tester) async {
      await tester.pumpWidget(_host(AssistantDtcCardView(
          card: card({
        'likelyCause': 'تسريب هواء بعد حساس MAF',
        'suspectedComponent': 'خراطيم سحب الهواء',
        'nextAction': 'افحص خراطيم السحب بحثاً عن تسريب.',
      }))));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('السبب المرجّح', findRichText: true),
          findsOneWidget);
      expect(find.textContaining('خراطيم سحب الهواء', findRichText: true),
          findsOneWidget);
      expect(find.textContaining('افحص خراطيم السحب', findRichText: true),
          findsOneWidget);
    });

    group('بطاقة الصيانة في رد المساعد', () {
      final now = DateTime.utc(2026, 12, 15, 19, 35);
      AssistantMaintenanceText text(Map<String, dynamic> raw,
              {bool english = false}) =>
          AssistantMaintenanceText(AssistantMaintenanceCard.fromJson(raw)!,
              english: english, now: now);
      const brakeFluid = {
        'title': 'brakeFluid',
        'state': 'overdue',
        'remainingKm': -9006,
        'nextDueDate': '2028-12-10T00:00:00Z',
        'lastDoneAt': '2026-12-10T00:00:00Z',
      };

      test('متأخر بالمسافة: لا إشارة سالبة ولا تاريخ بعيد يناقض الحالة', () {
        final t = text(brakeFluid);
        expect(t.title, 'زيت الفرامل');
        expect(t.status, 'متأخر 9,006 كم');
        expect(t.due, isNull);
        expect(t.lastDone, 'آخر صيانة: 10 ديسمبر 2026');
      });

      test('مستحق الآن مع مسافة متبقية', () {
        final t = text({
          'title': 'cabin_air_filter',
          'state': 'dueNow',
          'remainingKm': 390,
          'nextDueDate': '2027-12-10T00:00:00Z',
          'lastDoneKm': 45000,
        });
        expect(t.title, 'فلتر هواء المقصورة (المكيّف)');
        expect(t.status, 'مستحق الآن • متبقٍ 390 كم');
        expect(t.due, isNull);
        expect(t.lastDone, 'آخر صيانة: عند 45,000 كم');
      });

      test('متأخر بالتاريخ، وقادم، واليوم نفسه', () {
        final late = text({
          'title': 'battery',
          'state': 'overdue',
          'remainingKm': 500,
          'nextDueDate': '2026-11-01T00:00:00Z',
        });
        expect(late.status, 'متأخر');
        expect(late.due, 'كان موعده: 1 نوفمبر 2026');
        final next = text({
          'title': 'engineOil',
          'state': 'upcoming',
          'remainingKm': 800,
          'nextDueDate': '2027-02-01T00:00:00Z',
        });
        expect(next.status, 'يقترب موعده • متبقٍ 800 كم');
        expect(next.due, 'موعده: 1 فبراير 2027');
        final today = text({
          'title': 'engineOil',
          'state': 'dueNow',
          'nextDueDate': '2026-12-15T00:00:00Z',
        });
        expect(today.due, 'موعده: 15 ديسمبر 2026');
      });

      test('بند مخصّص أو حالة مجهولة تُعرض كما وصلت', () {
        final t = text({'title': 'تغيير مساحات الزجاج', 'state': 'paused'});
        expect(t.title, 'تغيير مساحات الزجاج');
        expect(t.status, 'paused');
        expect(text({'title': 'x'}).status, isNull);
      });

      test('الواجهة الإنجليزية', () {
        final t = text(brakeFluid, english: true);
        expect(t.title, 'Brake fluid');
        expect(t.status, 'Overdue by 9,006 km');
        expect(t.lastDone, 'Last service: 10 December 2026');
      });

      testWidgets('لا مفاتيح برمجية على البطاقة', (tester) async {
        await tester.pumpWidget(_host(AssistantMaintenanceCardView(
            card: AssistantMaintenanceCard.fromJson(brakeFluid)!)));
        await tester.pump();
        expect(find.text('متأخر 9,006 كم'), findsOneWidget);
        expect(find.textContaining('brakeFluid'), findsNothing);
        expect(find.textContaining('overdue'), findsNothing);
        expect(find.textContaining('02:00'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('assistant card without the optional fields', (tester) async {
      final plain = card(const {});
      expect(plain.likelyCause, isNull);
      expect(plain.suspectedComponent, isNull);
      expect(plain.nextAction, isNull);
      await tester.pumpWidget(_host(AssistantDtcCardView(card: plain)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('خليط الوقود فقير'), findsOneWidget);
      expect(find.textContaining('السبب المرجّح', findRichText: true),
          findsNothing);
    });

    test('assistant card fields keep the server limits', () {
      final long = card({
        'likelyCause': List.filled(40, 'سبب').join(' '),
        'suspectedComponent': List.filled(40, 'قطعة').join(' '),
        'nextAction': {'type': 'inspect', 'text': List.filled(60, 'افحص').join(' ')},
      });
      expect(long.likelyCause!.length,
          lessThanOrEqualTo(AssistantDtcCard.maxLikelyCause));
      expect(long.suspectedComponent!.length,
          lessThanOrEqualTo(AssistantDtcCard.maxSuspectedComponent));
      expect(long.nextAction!.length,
          lessThanOrEqualTo(AssistantDtcCard.maxNextAction));
      expect(long.nextAction, endsWith('…'));
      expect(card({'likelyCause': '   '}).likelyCause, isNull);
    });
  });
}
