import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/drive_verdict.dart';
import 'package:drive_scope/services/local_alert_rules.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/drive_verdict_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final DateTime _scanTime = DateTime.utc(2026, 12, 22, 12);

ScannedDtc _dtc(String code, [DtcState state = DtcState.stored]) =>
    ScannedDtc(code: code, state: state, sourceMode: '03', ecuId: '7E8');

ScanStepResult _step(String id, ScanStepStatus status) =>
    ScanStepResult(id: id, label: id, status: status);

ComprehensiveScanResult _scan({
  List<ScannedDtc> dtcs = const [],
  double? coolant = 91,
  double? oil,
  ScanStepStatus stored = ScanStepStatus.ok,
  ScanStepStatus? pending = ScanStepStatus.ok,
  ScanStepStatus? permanent = ScanStepStatus.unsupported,
  ScanCompleteness completeness = ScanCompleteness.complete,
  bool cancelled = false,
  bool? milOn = false,
  int? milCount,
}) =>
    ComprehensiveScanResult(
      startedAt: _scanTime,
      completedAt: _scanTime,
      completeness: completeness,
      steps: [
        _step('dtc_stored', stored),
        if (pending != null) _step('dtc_pending', pending),
        if (permanent != null) _step('dtc_permanent', permanent),
      ],
      systems: const [],
      dtcs: dtcs,
      legacyFirmware: false,
      milOn: milOn,
      milDtcCount: milCount,
      cancelled: cancelled,
      liveSnapshot: {
        if (coolant != null) HealthSensorKeys.coolant: coolant,
        if (oil != null) HealthSensorKeys.oilTemperature: oil,
      },
    );

DriveVerdict _verdict(
  ComprehensiveScanResult scan, {
  List<ScannedDtc>? current,
  Duration age = const Duration(minutes: 5),
  AlertThresholds thresholds = const AlertThresholds(),
}) =>
    DriveVerdict.evaluate(
      result: scan,
      currentDtcs: current ?? scan.dtcs,
      thresholds: thresholds,
      now: _scanTime.add(age),
    );

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  group('توقف', () {
    for (final code in ['P0524', 'P0217', 'P0218']) {
      test('عطل حرج مؤكد $code', () {
        final v = _verdict(_scan(dtcs: [_dtc('P0420'), _dtc(code)]));
        expect(v.answer, DriveAnswer.stop);
        expect(v.mainFault!.code, code);
      });
    }

    test('حدود الحرارة الحرجة نفسها حدود التنبيهات', () {
      expect(_verdict(_scan(coolant: 120)).answer, DriveAnswer.stop);
      expect(_verdict(_scan(coolant: 119)).answer, DriveAnswer.caution);
      expect(_verdict(_scan(oil: 150)).answer, DriveAnswer.stop);
      expect(_verdict(_scan(oil: 149)).answer, DriveAnswer.caution);
      expect(
        _verdict(_scan(coolant: 116),
                thresholds: const AlertThresholds(coolantCriticalC: 115))
            .answer,
        DriveAnswer.stop,
      );
    });

    test('الأخطر يغلب: فحص ملغى أو ناقص أو قديم أو تغيّرت أكواده', () {
      final fault = [_dtc('P0524')];
      expect(
        _verdict(_scan(dtcs: fault, cancelled: true, pending: null)).answer,
        DriveAnswer.stop,
      );
      expect(
        _verdict(_scan(dtcs: fault), age: const Duration(days: 3)).answer,
        DriveAnswer.stop,
      );
      expect(_verdict(_scan(), current: fault).answer, DriveAnswer.stop);
      expect(
        _verdict(
          _scan(
              stored: ScanStepStatus.failed,
              completeness: ScanCompleteness.failed),
          current: fault,
        ).answer,
        DriveAnswer.stop,
      );
    });
  });

  group('افحصها قريباً', () {
    test('عطل متوسط أو مرتفع، والأخطر أولاً', () {
      final v = _verdict(_scan(dtcs: [_dtc('P0171'), _dtc('P0302')]));
      expect(v.answer, DriveAnswer.caution);
      expect(v.faults.map((f) => f.code), ['P0302', 'P0171']);
      expect(
          _verdict(_scan(dtcs: [_dtc('P0171')])).answer, DriveAnswer.caution);
    });

    test('عطل حرج لم يتأكد لا يوقف القيادة ولا يُهمل', () {
      for (final state in [
        DtcState.pending,
        DtcState.intermittent,
        DtcState.historical,
        DtcState.unknown,
      ]) {
        expect(_verdict(_scan(dtcs: [_dtc('P0524', state)])).answer,
            DriveAnswer.caution,
            reason: state.name);
      }
    });

    test('حرارة مرتفعة دون الحرجة', () {
      final v = _verdict(_scan(coolant: 112));
      expect(v.answer, DriveAnswer.caution);
      expect(v.temperature, DriveTemperature.coolant);
      expect(_verdict(_scan(oil: 135)).temperature, DriveTemperature.oil);
      expect(_verdict(_scan(coolant: 111, oil: 134)).answer,
          DriveAnswer.nothingFound);
    });

    test('الكود نفسه بحالتين عطل واحد بأخطر حالتيه', () {
      final v = _verdict(_scan(dtcs: [
        _dtc('P0524', DtcState.pending),
        _dtc('P0524', DtcState.permanent),
      ]));
      expect(v.answer, DriveAnswer.stop);
      expect(v.faults, hasLength(1));
    });
  });

  group('لم يجد ما يمنع القيادة', () {
    test('بلا أعطال أو بعطل بسيط فقط', () {
      expect(_verdict(_scan()).answer, DriveAnswer.nothingFound);
      final v = _verdict(_scan(dtcs: [_dtc('P0420')], milOn: true));
      expect(v.answer, DriveAnswer.nothingFound);
      expect(v.mainFault!.code, 'P0420');
    });

    test('ما لم يُفحص يُذكر، إلا وحدة أبلغت بعطل', () {
      expect(_verdict(_scan()).notChecked,
          ['المكابح', 'الإطارات', 'ABS', 'الوسائد الهوائية']);
      expect(_verdict(_scan(dtcs: [_dtc('C0035')])).notChecked,
          isNot(contains('ABS')));
      expect(_verdict(_scan(dtcs: [_dtc('B0001')])).notChecked,
          isNot(contains('الوسائد الهوائية')));
    });
  });

  group('لا يمكن الحكم', () {
    void unknown(DriveVerdict v, DriveUnknownReason reason) {
      expect(v.answer, DriveAnswer.unknown);
      expect(v.unknownReason, reason);
    }

    test('لم تُقرأ الأعطال كلها', () {
      unknown(_verdict(_scan(stored: ScanStepStatus.failed)),
          DriveUnknownReason.faultsNotRead);
      unknown(_verdict(_scan(pending: ScanStepStatus.failed)),
          DriveUnknownReason.faultsNotRead);
      unknown(_verdict(_scan(pending: null, permanent: null)),
          DriveUnknownReason.faultsNotRead);
    });

    test('أُلغي قبل قراءة الأعطال، لا بعدها', () {
      unknown(_verdict(_scan(cancelled: true, permanent: null)),
          DriveUnknownReason.cancelled);
      expect(_verdict(_scan(cancelled: true)).answer, DriveAnswer.nothingFound);
    });

    test('ضوء المحرك مضاء بلا كود', () {
      unknown(_verdict(_scan(milOn: true)), DriveUnknownReason.lampWithoutCode);
      unknown(_verdict(_scan(milOn: null, milCount: 1)),
          DriveUnknownReason.lampWithoutCode);
    });

    test('تغيّرت الأكواد بعد الفحص، ومنه المسح', () {
      unknown(_verdict(_scan(dtcs: [_dtc('P0524')]), current: const []),
          DriveUnknownReason.codesChanged);
      unknown(_verdict(_scan(), current: [_dtc('P0171')]),
          DriveUnknownReason.codesChanged);
    });

    test('مر أكثر من يوم، أو ساعة الهاتف قبل الفحص', () {
      expect(_verdict(_scan(), age: const Duration(hours: 24)).answer,
          DriveAnswer.nothingFound);
      unknown(_verdict(_scan(), age: const Duration(hours: 25)),
          DriveUnknownReason.expired);
      unknown(_verdict(_scan(), age: const Duration(hours: -2)),
          DriveUnknownReason.expired);
      // حرارة الأمس لا تصف المحرك الآن.
      unknown(_verdict(_scan(coolant: 125), age: const Duration(hours: 25)),
          DriveUnknownReason.expired);
    });
  });

  group('البطاقة', () {
    final cases = <String, (DriveVerdict, String)>{
      'توقف': (
        _verdict(_scan(dtcs: [_dtc('P0524')], coolant: 125)),
        'توقف، ولا تكمل القيادة'
      ),
      'حذر': (
        _verdict(_scan(dtcs: [_dtc('P0302'), _dtc('P0420')])),
        'قُد بحذر، وافحصها قريباً'
      ),
      'لا شيء': (_verdict(_scan()), 'لم يجد الفحص ما يمنع القيادة'),
      'لا حكم': (
        _verdict(_scan(stored: ScanStepStatus.failed)),
        'لا يمكن الحكم من هذا الفحص'
      ),
    };

    Future<void> pump(
      WidgetTester tester,
      DriveVerdict verdict, {
      bool dark = false,
      double textScale = 1,
      void Function(String, String)? onShowFault,
      VoidCallback? onRescan,
    }) async {
      tester.view.physicalSize = const Size(320, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: DriveVerdictCard(
                  verdict: verdict,
                  scannedAt: _scanTime,
                  now: _scanTime.add(const Duration(minutes: 5)),
                  onShowFault: onShowFault ?? (_, __) {},
                  onRescan: onRescan,
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    for (final MapEntry(key: name, value: (verdict, title)) in cases.entries) {
      for (final dark in [false, true]) {
        testWidgets(
            '$name، ${dark ? 'داكن' : 'فاتح'}: بلا فيض بخط كبير، وتباين كافٍ',
            (tester) async {
          await pump(tester, verdict, dark: dark, textScale: 1.6);
          expect(tester.takeException(), isNull);
          expect(find.text(title), findsOneWidget);
          await pump(tester, verdict, dark: dark, onRescan: () {});
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        });
      }
    }

    testWidgets('زر التفاصيل يفتح أخطر عطل بوحدته', (tester) async {
      (String, String)? opened;
      await pump(tester, cases['حذر']!.$1,
          onShowFault: (code, ecu) => opened = (code, ecu));
      expect(find.textContaining('الأسطوانة 2'), findsOneWidget);
      expect(find.textContaining('يومض، فتوقف'), findsOneWidget);
      expect(find.textContaining('وعطل آخر'), findsOneWidget);
      expect(find.textContaining('لم يُفحص: المكابح'), findsOneWidget);
      expect(find.textContaining('حسب فحص اليوم'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('drive-verdict-fault')));
      expect(opened, ('P0302', '7E8'));
    });

    testWidgets('إعادة الفحص تعمل، وتتعطل حين لا يمكن الفحص', (tester) async {
      var rescans = 0;
      final button = find.byKey(const ValueKey('drive-verdict-rescan'));
      await pump(tester, cases['لا حكم']!.$1, onRescan: () => rescans++);
      await tester.tap(button);
      expect(rescans, 1);
      await pump(tester, cases['لا حكم']!.$1);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    });

    testWidgets('حرارة حرجة بجانب عطل بسيط: السبب هو الحرارة', (tester) async {
      await pump(tester, _verdict(_scan(dtcs: [_dtc('P0420')], coolant: 125)));
      expect(find.textContaining('حرارة المحرك 125°'), findsOneWidget);
      expect(find.textContaining('P0420'), findsNothing);
      expect(find.byKey(const ValueKey('drive-verdict-fault')), findsNothing);
    });
  });
}
