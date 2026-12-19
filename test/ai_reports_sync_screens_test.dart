import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/pending_submission_queue.dart';
import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/ai_analysis_screen.dart';
import 'package:drive_scope/screens/reports_center_screen.dart';
import 'package:drive_scope/screens/sync_status_screen.dart';
import 'package:drive_scope/services/report_service.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/common.dart';
import 'package:drive_scope/widgets/remote_health_score_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// جهاز BLE وهمي: لا Bluetooth حقيقي، وكل أمر يُرد عليه بـ NO DATA.
class _FakeBle extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<String> sendCommand(String command,
          {Duration timeout = const Duration(seconds: 30),
          CommandPriority priority = CommandPriority.normal}) async =>
      'NO DATA';

  @override
  Future<void> dispose() => states.close();
}

/// متحكم بحالة درجة خادم ثابتة (بيانات اختبار فقط).
class _ScoreController extends AppController {
  _ScoreController({
    this.unavailable = false,
    this.score,
    this.scoreHistory = const <HealthScorePoint>[],
  }) : super(
          bleService: _FakeBle(),
          healthRepository: LocalHealthRecordRepository(),
        );

  final bool unavailable;
  final RemoteHealthScore? score;
  final List<HealthScorePoint> scoreHistory;

  @override
  bool get hasRegisteredVehicle => true;
  @override
  bool get remoteHealthScoreUnavailable => unavailable;
  @override
  RemoteHealthScore? get remoteHealthScore => score;
  @override
  List<HealthScorePoint> get remoteHealthScoreHistory => scoreHistory;
}

/// متحكم يحاكي غياب خدمة التحليل على الخادم (بيانات اختبار فقط).
class _UnavailableAnalysisController extends AppController {
  _UnavailableAnalysisController()
      : super(
          bleService: _FakeBle(),
          healthRepository: LocalHealthRecordRepository(),
        );

  @override
  bool get hasRegisteredVehicle => true;
  @override
  bool get multiAnalysisEndpointUnavailable => true;
  @override
  String? get multiAnalysisError =>
      'خدمة التحليل متعدد الجلسات غير متاحة على الخادم بعد.';
}

MultiSessionAnalysisResult _partialResult() =>
    MultiSessionAnalysisResult.fromJson(const {
      'analysisId': 'a-1',
      'status': 'completed',
      'summary': 'تكرر كود المحفز عبر الجلستين.',
      'overallConfidence': 0.55,
      'generatedAt': '2026-11-21T10:00:00Z',
      'sessionIds': ['scan-1', 'scan-2'],
      'relatedFaults': [
        {
          'codes': ['P0420', 'U0100'],
          'relationship': 'ظهرا في الجلسة نفسها',
          'evidence': ['ظهور متزامن في جلسة واحدة'],
          'confidence': 0.3,
        },
      ],
      'rootCauses': [
        {
          'cause': 'تلف المحفز',
          'likelihood': 'likely',
          'evidence': ['P0420 في جلستين'],
          'verificationTests': ['قياس حساس الأكسجين الخلفي'],
        },
        {'cause': 'تسريب في العادم', 'likelihood': 'possible'},
      ],
      'recurringFaults': [
        {'code': 'P0420', 'occurrences': 2},
      ],
      'sensorDegradation': [],
      'repairPriorities': [
        {'priority': 1, 'action': 'فحص المحفز', 'safetyCritical': true},
        {
          'action': 'فحص الشبكة',
          'codes': ['U0100']
        },
      ],
      'recommendedTests': ['فحص تسريب العادم'],
      // futureRisks وlimitations غائبان → نتيجة جزئية.
      'disclaimer': 'نتيجة استرشادية من الخادم.',
    });

AppController _controller() => AppController(
      bleService: _FakeBle(),
      healthRepository: LocalHealthRecordRepository(),
    );

final DateTime _base = DateTime.utc(2026, 11, 1, 9);

Vehicle _vehicle() => Vehicle(
      id: 'veh-1',
      vin: '1HGCM82633A004352',
      vehicleName: 'سيارة الاختبار',
      createdAt: _base,
      updatedAt: _base,
    );

List<DiagnosticScanSession> _sessions() => <DiagnosticScanSession>[
      DiagnosticScanSession(
        id: 'scan-1',
        vehicleId: 'vehicle:veh-1',
        mode: ScanMode.comprehensive,
        startedAt: _base,
        completedAt: _base.add(const Duration(minutes: 2)),
        status: ScanStatus.completed,
        readOnly: true,
        dtcCodes: const ['P0420'],
        pendingCodes: const ['P0171'],
        odometerKm: 120000,
        odometerSource: 'ecu',
        firmwareVersion: 'telelogger 5.1.0 / BLE v2',
        dtcAnalysis: const {
          'faults': [
            {'code': 'P0420', 'title': 'كفاءة المحفز', 'severity': 'medium'},
          ],
        },
        details: const {
          'systems': [
            {
              'system': 'emissions',
              'state': 'faultDetected',
              'codes': ['P0420'],
              'reason': '',
            },
          ],
        },
      ),
      DiagnosticScanSession(
        id: 'scan-2',
        vehicleId: 'vehicle:veh-1',
        mode: ScanMode.dtcScan,
        startedAt: _base.add(const Duration(days: 10)),
        completedAt: _base.add(const Duration(days: 10, minutes: 1)),
        status: ScanStatus.completed,
        readOnly: true,
        dtcCodes: const ['P0420', 'U0100'],
        dtcAnalysis: const {
          'faults': [
            {
              'code': 'U0100',
              'title': 'فقد الاتصال بالمحرك',
              'severity': 'high'
            },
          ],
        },
      ),
      DiagnosticScanSession(
        id: 'scan-3',
        vehicleId: 'vehicle:veh-1',
        mode: ScanMode.comprehensive,
        startedAt: _base.add(const Duration(days: 20)),
        completedAt: _base.add(const Duration(days: 20, minutes: 2)),
        status: ScanStatus.completed,
        readOnly: true,
        odometerKm: 121500,
        odometerSource: 'manual',
      ),
    ];

Widget _app(AppController controller, Widget home) {
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    ),
  );
}

void _setPhoneSize(WidgetTester tester, {double height = 800}) {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// أول Scrollable عمودي (قائمة الشاشة، لا PageView ولا حقل نص).
Finder _verticalLists() => find.byWidgetPredicate((widget) =>
    widget is Scrollable &&
    axisDirectionToAxis(widget.axisDirection) == Axis.vertical);

Finder _verticalList() => _verticalLists().first;

Future<void> _scrollThrough(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.drag(_verticalList(), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}

Future<void> _settleReal(WidgetTester tester) => tester
    .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));

Future<void> _tearDown(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(const SizedBox.shrink());
  controller.dispose();
}

/// يزرع جلسات محلية قبل إنشاء المتحكم ثم يختار المركبة ويحمّل السجل.
Future<AppController> _seededController(WidgetTester tester,
    {List<DiagnosticScanSession>? sessions}) async {
  late AppController controller;
  await tester.runAsync(() async {
    final seed = LocalHealthRecordRepository();
    for (final session in sessions ?? _sessions()) {
      await seed.saveScan(session);
    }
    controller = _controller();
    controller.selectVehicle(_vehicle());
    await controller.loadHealthData();
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  return controller;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AiAnalysisScreen', () {
    testWidgets('بلا مركبة مسجّلة تظهر حالة فراغ واضحة', (tester) async {
      _setPhoneSize(tester);
      final controller = _controller();
      await tester.pumpWidget(_app(controller, const AiAnalysisScreen()));
      await tester.pump();
      await _settleReal(tester);
      await tester.pumpAndSettle();

      expect(find.text('لا توجد مركبة مسجّلة مختارة'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });

    testWidgets('يعرض الجلسات المحفوظة ويختارها ويعاين الحمولة دون فيض',
        (tester) async {
      _setPhoneSize(tester, height: 1600);
      final controller = await _seededController(tester);
      expect(controller.healthScans, hasLength(3));

      await tester.pumpWidget(_app(controller, const AiAnalysisScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('جلسات الفحص المحفوظة'), findsOneWidget);
      expect(find.byType(Checkbox), findsNWidgets(3));
      expect(find.textContaining('المختار: 0 جلسة'), findsOneWidget);

      // لا رسالة في البداية، ولا بحث بالكود، ولا فلاتر ظاهرة خارج أيقونتها.
      expect(find.textContaining('اختر جلستين'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('كل الأنظمة'), findsNothing);
      expect(find.byKey(const ValueKey('sessions-next')), findsNothing);

      // اختيار جلستين.
      await tester.tap(find.byType(Checkbox).at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).at(1));
      await tester.pumpAndSettle();
      expect(find.textContaining('المختار: 2 جلسة'), findsOneWidget);
      expect(find.text('الجلسات (2)'), findsOneWidget);
      final boxes = tester.widgetList<Checkbox>(find.byType(Checkbox));
      expect(boxes.where((box) => box.value == true), hasLength(2));

      // جدول المقارنة.
      await tester.scrollUntilVisible(find.text('عرض'), 300,
          scrollable: _verticalList());
      await tester.tap(find.text('عرض'));
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
      expect(tester.takeException(), isNull);

      // المعاينة قبل الإرسال.
      await tester.scrollUntilVisible(find.text('معاينة ما سيُرسل'), 300,
          scrollable: _verticalList());
      await tester.tap(find.text('معاينة ما سيُرسل'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('ما سيُرسل إلى الخادم'), 300,
          scrollable: _verticalList());
      expect(find.text('ما سيُرسل إلى الخادم'), findsOneWidget);
      expect(find.text('إرسال للتحليل على الخادم'), findsOneWidget);
      await _scrollThrough(tester);

      // تبويب النتيجة: لا نتيجة بعد (لا استدعاء شبكة في هذا الاختبار).
      await tester.tap(find.text('النتيجة'));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد نتيجة تحليل بعد'), findsOneWidget);
      await tester.tap(find.text('السابقة'));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد تحليلات سابقة'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tearDown(tester, controller);
    });

    testWidgets('بلا جلسات: أيقونة الفلاتر ظاهرة وغير مفعّلة', (tester) async {
      _setPhoneSize(tester);
      final controller = await _seededController(tester, sessions: const []);
      await tester.pumpWidget(_app(controller, const AiAnalysisScreen()));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد جلسات فحص محفوظة'), findsOneWidget);
      expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('session-filters')))
              .onPressed,
          isNull);
      await _tearDown(tester, controller);
    });

    for (final size in const [Size(320, 568), Size(390, 844)]) {
      testWidgets('الفلاتر كلها خلف أيقونة واحدة، ونتيجتها فورية ($size)',
          (tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final controller = await _seededController(tester);
        await tester.pumpWidget(_app(controller, const AiAnalysisScreen()));
        await tester.pumpAndSettle();
        expect(find.text('3 جلسة'), findsOneWidget);

        final button = find.byKey(const ValueKey('session-filters'));
        Future<void> choose(String label) async {
          final chip = find.widgetWithText(ChoiceChip, label);
          await tester.ensureVisible(chip);
          await tester.pumpAndSettle();
          await tester.tap(chip);
          await tester.pumpAndSettle();
        }

        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('كل التواريخ'), findsOneWidget);
        expect(find.text('عرض الجلسات (3)'), findsOneWidget);
        await choose('شبكة الاتصال (U)');
        expect(find.text('عرض الجلسات (1)'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('session-filters-show')));
        await tester.pumpAndSettle();
        expect(find.text('1 من 3 جلسة حسب الفلاتر'), findsOneWidget);
        expect(find.descendant(of: button, matching: find.text('1')),
            findsOneWidget);

        // فلتران معاً بلا نتيجة، ثم مسحهما من الورقة.
        await tester.tap(button);
        await tester.pumpAndSettle();
        await choose('منخفضة');
        expect(find.text('لا جلسات مطابقة'), findsOneWidget);
        await tester.tap(find.text('مسح الفلاتر').last);
        await tester.pumpAndSettle();
        expect(find.text('عرض الجلسات (3)'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('session-filters-show')));
        await tester.pumpAndSettle();
        expect(find.text('3 جلسة'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _tearDown(tester, controller);
      });
    }

    testWidgets('خمس جلسات في كل صفحة، الأحدث أولاً، والاختيار يبقى بينها',
        (tester) async {
      _setPhoneSize(tester, height: 1800);
      final controller = await _seededController(tester, sessions: [
        for (var i = 1; i <= 12; i++)
          DiagnosticScanSession(
            id: 's$i',
            vehicleId: 'vehicle:veh-1',
            mode: ScanMode.dtcScan,
            startedAt: _base.add(Duration(days: i)),
            completedAt: _base.add(Duration(days: i, minutes: 1)),
            status: ScanStatus.completed,
            readOnly: true,
            dtcCodes: [if (i <= 6) 'U0100' else 'P0420'],
          ),
      ]);
      await tester.pumpWidget(_app(controller, const AiAnalysisScreen()));
      await tester.pumpAndSettle();
      final next = find.byKey(const ValueKey('sessions-next'));
      final previous = find.byKey(const ValueKey('sessions-previous'));
      bool enabled(Finder f) => tester.widget<IconButton>(f).onPressed != null;
      Future<void> go(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      expect(controller.healthScans.first.id, 's12');
      expect(find.byType(Checkbox), findsNWidgets(5));
      expect(find.text('صفحة 1 من 3'), findsOneWidget);
      expect(enabled(previous), isFalse);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();

      await go(next);
      expect(find.text('صفحة 2 من 3'), findsOneWidget);
      expect(find.byType(Checkbox), findsNWidgets(5));
      expect(
          tester
              .widgetList<Checkbox>(find.byType(Checkbox))
              .where((box) => box.value == true),
          isEmpty);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('المختار: 2 جلسة'), findsOneWidget);

      await go(next);
      expect(find.byType(Checkbox), findsNWidgets(2));
      expect(enabled(next), isFalse);
      await go(previous);
      await go(previous);
      expect(
          tester.widget<Checkbox>(find.byType(Checkbox).first).value, isTrue);

      // الفلتر يعيد إلى الصفحة الأولى: 6 جلسات في صفحتين.
      await go(next);
      await tester.ensureVisible(find.byKey(const ValueKey('session-filters')));
      await tester.tap(find.byKey(const ValueKey('session-filters')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'شبكة الاتصال (U)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('session-filters-show')));
      await tester.pumpAndSettle();
      expect(find.text('صفحة 1 من 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });

    testWidgets('الخط الزمني في المعاينة: ثلاثة أكواد، والباقي خلف الزر',
        (tester) async {
      _setPhoneSize(tester, height: 1600);
      const codes = ['P0301', 'P0302', 'P0303', 'P0304', 'P0420'];
      final controller = await _seededController(tester, sessions: [
        for (var i = 1; i <= 2; i++)
          DiagnosticScanSession(
            id: 's$i',
            vehicleId: 'vehicle:veh-1',
            mode: ScanMode.dtcScan,
            startedAt: _base.add(Duration(days: i)),
            completedAt: _base.add(Duration(days: i, minutes: 1)),
            status: ScanStatus.completed,
            readOnly: true,
            dtcCodes: codes,
          ),
      ]);
      await tester.pumpWidget(_app(
          controller, const AiAnalysisScreen(initialSelection: ['s1', 's2'])));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('معاينة ما سيُرسل'), 300,
          scrollable: _verticalList());
      await tester.tap(find.text('معاينة ما سيُرسل'));
      await tester.pumpAndSettle();
      final lines =
          find.textContaining('جلسة قُرئت أكوادها', skipOffstage: false);
      await tester.scrollUntilVisible(
          find.text('إرسال للتحليل على الخادم'), 300,
          scrollable: _verticalList());
      expect(find.text('الخط الزمني للأكواد (5)', skipOffstage: false),
          findsOneWidget);
      expect(lines, findsNWidgets(3));
      final more = find.text('عرض المزيد (2)', skipOffstage: false);
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(lines, findsNWidgets(5));
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });

    testWidgets('اختيار جلسة واحدة لا يكفي للإرسال وتظهر رسالة المجمّع',
        (tester) async {
      _setPhoneSize(tester);
      final controller = await _seededController(tester);
      await tester.pumpWidget(_app(
          controller, const AiAnalysisScreen(initialSelection: ['scan-2'])));
      await tester.pumpAndSettle();

      expect(find.textContaining('المختار: 1 جلسة'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('معاينة ما سيُرسل'), 300,
          scrollable: _verticalList());
      await tester.tap(find.text('معاينة ما سيُرسل'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
          find.text('لا يمكن الإرسال بهذا الاختيار'), 300,
          scrollable: _verticalList());
      expect(
          find.textContaining('جلستي فحص ناجحتين على الأقل'), findsOneWidget);
      expect(find.text('إرسال للتحليل على الخادم'), findsNothing);
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });

    testWidgets('ورقة تفاصيل الجلسة تعرض الأكواد وتحفظ الملاحظات',
        (tester) async {
      _setPhoneSize(tester);
      final controller = await _seededController(tester);
      await tester.pumpWidget(_app(controller, const AiAnalysisScreen()));
      await tester.pumpAndSettle();

      // القائمة الأحدث أولاً: الثانية هي scan-2 (تحمل P0420 وU0100).
      // البطاقات أطول قليلاً بحجم الخط الأدنى الجديد: نمرّر حتى تُبنى الثانية.
      final allDetails = find.byTooltip('تفاصيل الجلسة');
      for (var i = 0; i < 10 && allDetails.evaluate().length < 2; i++) {
        await tester.drag(_verticalList(), const Offset(0, -200));
        await tester.pumpAndSettle();
      }
      final details = allDetails.at(1);
      await tester.ensureVisible(details);
      await tester.pumpAndSettle();
      await tester.tap(details);
      await tester.pumpAndSettle();
      // المهم فقط أولاً: الحالة والأكواد والملاحظات.
      expect(find.text('أكواد مخزّنة (Mode 03)'), findsOneWidget);
      expect(find.text('لمبة MIL'), findsOneWidget);
      for (final hidden in const [
        'الفيرموير',
        'أكواد معلّقة (Mode 07)',
        'تحليل الخادم المحفوظ مع الجلسة',
        'دورة حياة الأكواد (سجل التطبيق)',
      ]) {
        expect(find.text(hidden, skipOffstage: false), findsNothing,
            reason: hidden);
      }
      await tester.tap(find.text('عرض المزيد'));
      await tester.pumpAndSettle();
      expect(find.text('الفيرموير', skipOffstage: false), findsOneWidget);
      expect(find.text('أكواد معلّقة (Mode 07)', skipOffstage: false),
          findsOneWidget);
      expect(find.text('دورة حياة الأكواد (سجل التطبيق)', skipOffstage: false),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('عرض أقل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('عرض أقل'));
      await tester.pumpAndSettle();
      expect(find.text('الفيرموير', skipOffstage: false), findsNothing);

      final notes = find.byWidgetPredicate(
          (widget) => widget is TextField && widget.maxLines == 5);
      await tester.scrollUntilVisible(find.text('حفظ الملاحظات'), 300,
          scrollable: _verticalLists().last);
      await tester.pumpAndSettle();
      await tester.enterText(notes, 'صوت عند التسارع');
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ الملاحظات'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await _settleReal(tester);
      }
      await tester.pumpAndSettle();
      expect(find.text('حُفظت ملاحظات الجلسة.'), findsOneWidget);
      expect(
        controller.healthScans
            .firstWhere((scan) => scan.id == 'scan-2')
            .userNotes,
        'صوت عند التسارع',
      );
      await _tearDown(tester, controller);
    });

    testWidgets('عرض نتيجة الخادم: المحتمل مميز والعلاقة غير سببية والجزئية',
        (tester) async {
      _setPhoneSize(tester);
      final controller = await _seededController(tester);
      controller.showCachedMultiAnalysis(_partialResult());
      await tester.pumpWidget(
          _app(controller, const AiAnalysisScreen(showResultsFirst: true)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      Finder all(String text) => find.text(text, skipOffstage: false);
      Future<void> toggle(String key) async {
        final button = find.descendant(
            of: find.byKey(ValueKey(key)), matching: find.byType(InkWell));
        await tester.ensureVisible(button.first);
        await tester.pumpAndSettle();
        await tester.tap(button.first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // إخلاء المسؤولية أعلى الصفحة خلف زره، وليس في آخرها.
      expect(all('إخلاء مسؤولية الخادم'), findsNothing);
      expect(all('ملاحظة التطبيق'), findsNothing);
      expect(tester.getTopLeft(all('إخلاء المسؤولية وملاحظة التطبيق')).dy,
          lessThan(tester.getTopLeft(all('نتيجة جزئية')).dy));
      await toggle('result-disclaimer');
      expect(all('نتيجة استرشادية من الخادم.'), findsOneWidget);
      expect(all('ملاحظة التطبيق'), findsOneWidget);
      await toggle('result-disclaimer');

      expect(find.textContaining('المخاطر المستقبلية، القيود'), findsOneWidget);

      // كل بطاقة عنوانها فقط حتى يُطلب محتواها.
      for (final title in const [
        'ملخص التحليل',
        'الأعطال المترابطة',
        'الأسباب الجذرية',
        'أولويات الإصلاح',
      ]) {
        expect(all(title), findsOneWidget, reason: title);
      }
      for (final hidden in const [
        'تكرر كود المحفز عبر الجلستين.',
        'علاقة محتملة',
        'سبب مرجّح (1)',
        'متعلق بالسلامة',
      ]) {
        expect(all(hidden), findsNothing, reason: hidden);
      }
      // ما يمسّ السلامة مذكور على البطاقة المطوية نفسها.
      expect(all('يتضمن ما يتعلق بالسلامة'), findsOneWidget);
      // القسم الغائب يقول ذلك بلا زر.
      expect(all('لم يُرسل الخادم هذا القسم.'), findsNWidgets(2));

      await toggle('result-more:summary');
      expect(all('تكرر كود المحفز عبر الجلستين.'), findsOneWidget);
      await toggle('result-more:relatedFaults');
      expect(all('علاقة محتملة'), findsOneWidget);
      expect(all('علاقة سببية مؤكدة من الخادم'), findsNothing);
      await toggle('result-more:rootCauses');
      expect(all('سبب محتمل — يحتاج تحقّقاً (1)'), findsOneWidget);
      expect(all('سبب مرجّح (1)'), findsOneWidget);
      await toggle('result-more:repairPriorities');
      expect(all('متعلق بالسلامة'), findsOneWidget);
      expect(all('أثر السلامة غير معروف'), findsOneWidget);
      expect(all('أولوية غير محددة'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('تقرير PDF للتحليل'), 300,
          scrollable: _verticalList());
      await _scrollThrough(tester);
      await _tearDown(tester, controller);
    });

    testWidgets('خدمة التحليل غير منشورة: حالة محايدة لا خطأ', (tester) async {
      _setPhoneSize(tester);
      final controller = _UnavailableAnalysisController();
      await tester.pumpWidget(
          _app(controller, const AiAnalysisScreen(showResultsFirst: true)));
      await tester.pump();
      await _settleReal(tester);
      await tester.pumpAndSettle();
      expect(find.text('الخدمة غير متاحة على الخادم بعد'), findsOneWidget);
      expect(find.byType(ErrorBanner), findsNothing);
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });
  });

  group('أقسام تقارير التحليل', () {
    test('تقرير التحليل يحترم الخيارات ولا يعرض العلاقة كسببية', () {
      final result = _partialResult();
      final full = buildAiAnalysisReportSections(
          result, ReportOptions.forType(ReportType.aiAnalysis));
      final related =
          full.firstWhere((section) => section.title == 'الأعطال المترابطة');
      expect(related.rows.single[2], 'علاقة محتملة');
      final risks =
          full.firstWhere((section) => section.title == 'المخاطر المستقبلية');
      expect(risks.paragraphs, contains('لم يُرسل الخادم هذا القسم.'));
      expect(full.map((s) => s.title), contains('أولويات الإصلاح'));
      expect(full.last.paragraphs.length, 2);

      final trimmed = buildAiAnalysisReportSections(
        result,
        ReportOptions.forType(ReportType.aiAnalysis)
            .copyWith(includeRecommendations: false, includeSummary: false),
      );
      expect(trimmed.map((s) => s.title), isNot(contains('أولويات الإصلاح')));
      expect(trimmed.map((s) => s.title), isNot(contains('ملخص التحليل')));
    });

    test('تقرير المقارنة مرتب زمنياً ويذكر الأوضاع غير المقروءة', () {
      final sections = buildMultiSessionComparisonSections(
        _sessions().reversed.toList(),
        const <DtcRecord>[],
        ReportOptions.forType(ReportType.multiSession)
            .copyWith(includeHistory: true),
      );
      final table = sections.first;
      expect(table.rows, hasLength(3));
      expect(table.rows.first.first, startsWith('2026-11-01'));
      // scan-2 فحص Mode 03 فقط: المعلّقة/الدائمة غير مقروءة.
      expect(table.rows[1][2], '2 / غير مقروء / غير مقروء');
      // scan-1 شامل بلا خطوات مسجّلة: الدائمة غير مقروءة (لا صفر مختلق).
      expect(table.rows[0][2], '1 / 1 / غير مقروء');
      final codes =
          sections.firstWhere((s) => s.title == 'الأكواد عبر الجلسات');
      expect(codes.rows.map((row) => row.first),
          containsAll(<String>['P0420', 'P0171', 'U0100']));
      final lifecycle = sections
          .firstWhere((s) => s.title == 'دورة حياة الأكواد (سجل التطبيق)');
      expect(lifecycle.rows.first[1], 'لا سجل');
    });

    test('الأقسام تُبنى في مستند PDF فعلي دون أخطاء', () async {
      final options = ReportOptions.forType(ReportType.aiAnalysis);
      final bytes = await DiagnosticReportService().build(
        DiagnosticReportData(
          vehicleLabel: 'سيارة الاختبار',
          vin: '1HGCM82633A004352',
          scannedAt: _base,
          dtcCodes: const <String>[],
          freezeFrameCodes: const <String>[],
          milStatus: null,
          liveMetrics: const <String, String>{},
          analysis: null,
          extraSections: <ReportSection>[
            ...buildAiAnalysisReportSections(_partialResult(), options,
                sessions: _sessions()),
            ...buildMultiSessionComparisonSections(
                _sessions(),
                const <DtcRecord>[],
                ReportOptions.forType(ReportType.multiSession)
                    .copyWith(includeHistory: true)),
          ],
        ),
        options: options.copyWith(maskVin: true),
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });

  group('ReportsCenterScreen', () {
    testWidgets('قبل أي فحص تُعطَّل التقارير المعتمدة على الفحص مع السبب',
        (tester) async {
      _setPhoneSize(tester, height: 2600);
      final controller = await _seededController(tester);
      expect(controller.hasReadDtc, isFalse);

      await tester.pumpWidget(_app(controller, const ReportsCenterScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (final type in ReportType.values) {
        expect(find.text(type.label), findsOneWidget);
      }
      expect(find.text(kReportNeedsScanReason), findsNWidgets(4));

      TextButton action(ReportType type) => tester.widget<TextButton>(
          find.byKey(ValueKey<String>('report-action-${type.name}')));
      for (final type in [
        ReportType.quick,
        ReportType.comprehensive,
        ReportType.dtc,
        ReportType.vehicleHealth,
      ]) {
        expect(action(type).onPressed, isNull, reason: type.name);
      }
      // التحليل الذكي والمقارنة ينتقلان إلى شاشة التحليل.
      expect(action(ReportType.aiAnalysis).onPressed, isNotNull);
      expect(action(ReportType.multiSession).onPressed, isNotNull);
      // لا سجلات صيانة → قبل/بعد الإصلاح معطّل.
      expect(action(ReportType.prePostRepair).onPressed, isNull);

      await tester.tap(
          find.byKey(const ValueKey<String>('report-action-multiSession')));
      await tester.pumpAndSettle();
      expect(find.byType(AiAnalysisScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tearDown(tester, controller);
    });

    testWidgets('بلا مركبة كل التقارير معطّلة دون فيض', (tester) async {
      _setPhoneSize(tester);
      final controller = _controller();
      await tester.pumpWidget(_app(controller, const ReportsCenterScreen()));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد مركبة مسجّلة مختارة'), findsOneWidget);
      await _scrollThrough(tester);
      await _tearDown(tester, controller);
    });
  });

  group('SyncStatusScreen', () {
    testWidgets('قائمة الإرسال الفارغة تعرض حالة فراغ وزر المزامنة',
        (tester) async {
      _setPhoneSize(tester);
      final controller = _controller();
      await tester.pumpWidget(_app(controller, const SyncStatusScreen()));
      await tester.pump();
      await _settleReal(tester);
      await tester.pumpAndSettle();

      expect(find.text('حالة المزامنة'), findsOneWidget);
      expect(find.text('لا توجد بيانات بانتظار الإرسال'), findsOneWidget);
      expect(find.text('مزامنة الآن'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('page-info:sync')));
      await tester.pumpAndSettle();
      expect(find.text('البيانات تبقى على جهازك حتى يقبلها الخادم'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });

    testWidgets('عناصر معلّقة وفاشلة: الحذف يتطلب تأكيداً', (tester) async {
      _setPhoneSize(tester);
      final future = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 20))
          .toIso8601String();
      SharedPreferences.setMockInitialValues({
        PendingSubmissionQueue.storageKey: jsonEncode({
          'v': PendingSubmissionQueue.schemaVersion,
          'pending': [
            {
              'id': 'trip-1',
              'kind': PendingSubmissionKind.trip,
              'vehicleId': 'vehicle:veh-9',
              'payload': {'distanceKm': 12},
              'createdAt': '2026-11-30T08:00:00Z',
              'attempts': 2,
              'lastError': 'الواجهة غير منشورة',
              'lastErrorKind': 'endpointUnavailable',
              'nextAttemptAt': future,
            },
          ],
          'failed': [
            {
              'id': 'odo-1',
              'kind': PendingSubmissionKind.odometer,
              'vehicleId': 'vehicle:veh-9',
              'payload': {'km': 1000},
              'createdAt': '2026-11-29T08:00:00Z',
              'attempts': 1,
              'lastError': 'رفض الخادم البيانات المرسلة (HTTP 400).',
              'lastErrorKind': 'validation',
              'failedAt': '2026-11-29T08:01:00Z',
            },
          ],
        }),
      });
      final controller = _controller();
      await tester.pumpWidget(_app(controller, const SyncStatusScreen()));
      await tester.pump();
      await _settleReal(tester);
      await tester.pumpAndSettle();

      expect(find.text('رفضها الخادم (1)'), findsOneWidget);
      expect(find.text('قراءة العداد'), findsOneWidget);
      expect(find.text('لا توجد بيانات بانتظار الإرسال'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('حذف'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف'));
      await tester.pumpAndSettle();
      expect(find.text('حذف العنصر نهائياً؟'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(controller.outbox.failedCount, 1);

      await tester.ensureVisible(find.text('حذف'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف نهائي'));
      await tester.pump();
      await _settleReal(tester);
      await tester.pumpAndSettle();
      expect(controller.outbox.failedCount, 0);
      expect(controller.outbox.pendingCount, 1);

      await tester.scrollUntilVisible(find.text('ملخص رحلة'), 300,
          scrollable: _verticalList());
      expect(find.text('ملخص رحلة'), findsOneWidget);
      expect(find.text('الواجهة غير منشورة بعد'), findsOneWidget);
      await _scrollThrough(tester);
      await _tearDown(tester, controller);
    });
  });

  group('RemoteHealthScoreCard', () {
    Widget host(AppController controller) => _app(
          controller,
          Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: const [RemoteHealthScoreCard()],
            ),
          ),
        );

    testWidgets('خدمة غير منشورة على الخادم: حالة محايدة بلا رقم',
        (tester) async {
      _setPhoneSize(tester);
      final controller = _ScoreController(unavailable: true);
      await tester.pumpWidget(host(controller));
      await tester.pumpAndSettle();

      expect(find.text('درجة الخادم'), findsOneWidget);
      expect(find.text('غير متاحة على الخادم بعد'), findsOneWidget);
      expect(find.text('تقدير محلي'), findsOneWidget);
      expect(find.text(RemoteHealthScoreCard.disclaimer), findsOneWidget);
      expect(find.text('/ 100'), findsNothing);
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });

    testWidgets('بيانات غير كافية: لا رقم', (tester) async {
      _setPhoneSize(tester);
      final controller = _ScoreController(
        score:
            RemoteHealthScore.fromJson(const {'status': 'insufficient_data'}),
      );
      await tester.pumpWidget(host(controller));
      await tester.pumpAndSettle();
      expect(find.text('بيانات غير كافية'), findsOneWidget);
      expect(find.text('/ 100'), findsNothing);
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });

    testWidgets('درجة كاملة مع الأنظمة والعوامل والسجل', (tester) async {
      _setPhoneSize(tester);
      final controller = _ScoreController(
        score: RemoteHealthScore.fromJson(const {
          'overallScore': 72,
          'status': 'attention',
          'confidence': 0.6,
          'coverage': 0.5,
          'systems': [
            {'system': 'engine', 'score': 80},
            {'system': 'abs', 'supported': false},
          ],
          'factors': [
            {'factor': 'P0420 متكرر', 'impact': -8},
          ],
          'recommendations': ['افحص المحفز'],
        }),
        scoreHistory: [
          HealthScorePoint(at: DateTime.utc(2026, 10, 1), score: 78),
          HealthScorePoint(at: DateTime.utc(2026, 11, 1), score: 72),
        ],
      );
      await tester.pumpWidget(host(controller));
      await tester.pumpAndSettle();
      expect(find.text('72'), findsOneWidget);
      expect(find.text('/ 100'), findsOneWidget);
      expect(find.text('غير مدعوم/لم يُفحص'), findsOneWidget);
      expect(find.text('−8'), findsOneWidget);
      expect(find.text('افحص المحفز'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });
  });
}
