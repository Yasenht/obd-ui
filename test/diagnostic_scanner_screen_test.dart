import 'dart:async';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/models.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/dtc_analysis.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/screens/device_management_screen.dart';
import 'package:drive_scope/screens/diagnostic_scanner_screen.dart';
import 'package:drive_scope/screens/vehicle_systems_screen.dart';
import 'package:drive_scope/services/diagnostic_scan_service.dart';
import 'package:drive_scope/theme/app_colors.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/common.dart';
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

/// متحكم بنتيجة فحص ثابتة لاختبار عرض النتائج (بيانات اختبار فقط).
class _ResultController extends AppController {
  _ResultController({
    required this.result,
    required this.vehicle,
    this.codesClearedSinceScan = false,
    this.analysis,
  }) : super(bleService: _FakeBle());

  final DtcAnalysisResult? analysis;
  @override
  DtcAnalysisResult? get dtcAnalysis => analysis;

  final ComprehensiveScanResult result;
  final VehicleDetailsRecord vehicle;
  final bool codesClearedSinceScan;

  @override
  ComprehensiveScanResult? get lastScanResult => result;
  @override
  VehicleDetailsRecord? get vehicleDetails => vehicle;
  // بعد فحص ناجح يطابق المتحكمُ قائمته الحالية مع نتيجة الفحص، ويفرغها المسح.
  @override
  List<ScannedDtc> get scannedDtcs =>
      codesClearedSinceScan ? const <ScannedDtc>[] : result.dtcs;
}

/// متحكم متصل يعيد نتيجة مسح محددة (بيانات اختبار فقط).
class _ClearController extends _ResultController {
  _ClearController(this.outcome)
      : super(result: _richResult(), vehicle: _vehicle());

  final DtcClearOutcome outcome;

  @override
  bool get connected => true;
  @override
  bool get canDiagnose => true;
  @override
  List<String> get dtcCodes => const ['P0301'];
  @override
  Future<DtcClearOutcome?> clearFaultCodes() async => outcome;
}

VehicleDetailsRecord _vehicle() => VehicleDetailsRecord(
      id: 'veh-1',
      name: 'هوندا أكورد العائلة',
      vin: '1HGCM82633A004352',
      vinSource: 'manual',
      createdAt: DateTime.utc(2026),
      make: 'Honda',
      model: 'Accord',
      year: 2015,
    );

Widget _app(AppController controller, Widget home, {ThemeData? theme}) {
  return AppScope(
    controller: controller,
    child: MaterialApp(
      theme: theme ?? AppTheme.light(),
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

/// تمرير القائمة حتى نهايتها مع التحقق من عدم وجود استثناء (مثل الفيض).
Future<void> _scrollThrough(WidgetTester tester) async {
  final scrollable = find.byType(Scrollable).first;
  for (var i = 0; i < 12; i++) {
    await tester.drag(scrollable, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}

Future<void> _tearDown(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(const SizedBox.shrink());
  controller.dispose();
}

ElevatedButton _elevatedWithLabel(WidgetTester tester, String label) {
  return tester.widget<ElevatedButton>(find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((widget) => widget is ElevatedButton),
  ));
}

ComprehensiveScanResult _richResult({DateTime? at}) {
  const dtcs = <ScannedDtc>[
    ScannedDtc(
        code: 'P0128', state: DtcState.stored, sourceMode: '03', ecuId: '7E8'),
    ScannedDtc(
        code: 'P0128',
        state: DtcState.permanent,
        sourceMode: '0A',
        ecuId: '7E8'),
    ScannedDtc(
        code: 'P0420', state: DtcState.stored, sourceMode: '03', ecuId: '7E8'),
    ScannedDtc(
        code: 'P0171', state: DtcState.pending, sourceMode: '07', ecuId: '7E8'),
    ScannedDtc(
        code: 'U0100',
        state: DtcState.confirmed,
        sourceMode: 'UDS19',
        ecuId: '7E9'),
  ];
  const ecus = <DiscoveredEcu>[
    DiscoveredEcu(
      id: '7E8',
      requestId: '7E0',
      name: 'ECM-EngineControl',
      role: 'وحدة المحرك/نظام الدفع (ECM/PCM) — عادةً',
      supportedPidCount: 42,
      respondedModes: {'01', '03', '06', '07', '09', '0A'},
      udsResult: 'رفضت الوحدة الطلب (NRC 0x11)',
    ),
    DiscoveredEcu(
      id: '7E9',
      requestId: '7E1',
      role: 'وحدة ناقل الحركة (TCM) — عادةً',
      supportedPidCount: 8,
      respondedModes: {'01', '03'},
    ),
  ];
  return ComprehensiveScanResult(
    startedAt: at ?? DateTime.utc(2026, 12, 1, 9),
    completedAt: at ?? DateTime.utc(2026, 12, 1, 9, 1, 30),
    completeness: ScanCompleteness.partial,
    legacyFirmware: false,
    protocol: 'ISO 15765-4 CAN (11/500)',
    vin: '1HGCM82633A004352',
    enhancedAttempted: true,
    milOn: true,
    milDtcCount: 2,
    readinessReported: true,
    readinessIncomplete: const ['المحفّز', 'نظام التبخير EVAP'],
    readinessComplete: const ['أخطاء الاشتعال', 'نظام الوقود'],
    dtcs: dtcs,
    ecus: ecus,
    systems: DiagnosticScanService.classifySystems(
      ecuReachable: true,
      dtcs: dtcs,
      ecus: ecus,
      readinessIncomplete: const ['المحفّز'],
      failedMonitors: 1,
      enhancedAttempted: true,
      legacy: false,
    ),
    steps: const [
      ScanStepResult(
        id: 'dtc_stored',
        label: 'الأكواد المخزّنة (Mode 03)',
        status: ScanStepStatus.ok,
        command: 'OBDH 03',
        raw: '7E8 06 43 02 01 28 04 20',
        durationMs: 420,
      ),
      ScanStepResult(
        id: 'dtc_pending',
        label: 'الأكواد المعلّقة (Mode 07)',
        status: ScanStepStatus.ok,
        command: 'OBDH 07',
        raw: '7E8 04 47 01 01 71',
        durationMs: 300,
      ),
      ScanStepResult(
        id: 'dtc_permanent',
        label: 'الأكواد الدائمة (Mode 0A)',
        status: ScanStepStatus.ok,
        command: 'OBDH 0A',
        raw: '7E8 04 4A 01 01 28',
        durationMs: 260,
      ),
      ScanStepResult(
        id: 'mode06',
        label: 'نتائج مراقبات Mode 06',
        status: ScanStepStatus.failed,
        detail: 'انتهت مهلة الرد من وحدة التحكم.',
        command: 'OBDH 06 00',
        raw: 'TIMEOUT',
        durationMs: 10000,
      ),
    ],
    freezeFrames: const [
      FreezeFrameRecord(
        frame: 0,
        ecuId: '7E8',
        triggerDtc: 'P0128',
        values: [
          FreezeFrameValue(
              pid: 0x05, label: 'حرارة سائل التبريد', value: 71, unit: '°C'),
          FreezeFrameValue(
              pid: 0x0C, label: 'دورات المحرك', value: 812.5, unit: 'rpm'),
        ],
      ),
    ],
    monitorTests: const [
      {
        'ecuId': '7E8',
        'mid': 0x21,
        'tid': 0x80,
        'unitScalingId': 1,
        'value': 120,
        'min': 0,
        'max': 100,
        'passed': false,
      },
      {
        'ecuId': '7E8',
        'mid': 0xA2,
        'tid': 0x0B,
        'unitScalingId': 0x24,
        'value': 0,
        'min': 0,
        'max': 65535,
        'passed': true,
      },
      {
        'ecuId': '7E8',
        'mid': 0x01,
        'tid': 0x05,
        'unitScalingId': 0x10,
        'value': 65,
        'min': 0,
        'max': 100,
        'passed': true,
      },
      {
        'ecuId': '7E8',
        'mid': 0x3C,
        'tid': 0x80,
        'unitScalingId': 0xFE,
        'value': 0,
        'min': 0,
        'max': 0,
        'passed': true,
      },
    ],
    odometer: OdometerReading(
      km: 123456,
      source: OdometerSource.ecu,
      recordedAt: DateTime.utc(2026, 12, 1, 9, 1),
    ),
    distanceSinceClearKm: 842,
    minutesSinceClear: 1310,
    warmUpsSinceClear: 37,
    distanceWithMilKm: 120,
    adapterVoltage: 12.62,
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DiagnosticScannerScreen', () {
    testWidgets('حالة عدم الاتصال تُعرض بلا فيض عند عرض 360', (tester) async {
      _setPhoneSize(tester);
      final controller = AppController(bleService: _FakeBle());
      await tester
          .pumpWidget(_app(controller, const DiagnosticScannerScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('جهاز التشخيص غير متصل'), findsOneWidget);
      expect(find.text('إدارة الجهاز والاتصال'), findsOneWidget);
      expect(find.text('اتصل بجهاز التشخيص أولاً.'), findsOneWidget);
      expect(_elevatedWithLabel(tester, 'بدء الفحص الشامل').onPressed, isNull);
      expect(find.text('فحص محسّن UDS (تجريبي)'), findsOneWidget);

      await _scrollThrough(tester);
      expect(find.text('لم يُجرَ فحص شامل بعد'), findsOneWidget);
      // لا لافتة فيرموير قديم قبل معرفة الفيرموير فعلاً.
      expect(find.textContaining('فيرموير قديم'), findsNothing);

      await _tearDown(tester, controller);
    });

    testWidgets('متصل بلا مركبة مسجّلة: يُمنع الفحص مع السبب، بلا فيض',
        (tester) async {
      _setPhoneSize(tester);
      final ble = _FakeBle();
      final controller = AppController(bleService: ble);
      await tester.runAsync(() async {
        controller.startServices();
        ble.states.add(ObdConnectionStatus.connected);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      expect(controller.connected, isTrue);

      await tester
          .pumpWidget(_app(controller, const DiagnosticScannerScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // عنوان الترويسة + بطاقة الحالة.
      expect(find.text('لا توجد مركبة مسجّلة'), findsNWidgets(2));
      expect(find.text('جهاز التشخيص غير متصل'), findsNothing);
      expect(find.text('اختر مركبة مسجّلة (الاسم ورقم الهيكل) أولاً.'),
          findsOneWidget);
      expect(_elevatedWithLabel(tester, 'بدء الفحص الشامل').onPressed, isNull);

      await _scrollThrough(tester);
      expect(find.text('لم يُجرَ فحص شامل بعد'), findsOneWidget);

      await _tearDown(tester, controller);
    });

    testWidgets('نتائج فحص جزئي تُعرض كاملة بلا فيض عند عرض 360',
        (tester) async {
      // نافذة طويلة جداً حتى تُبنى كل بطاقات النتيجة دفعة واحدة (المحتوى
      // أطول بعد رفع حجم الخط الأدنى إلى 11–12 للوصولية).
      _setPhoneSize(tester, height: 13000);
      final controller =
          _ResultController(result: _richResult(), vehicle: _vehicle());
      await tester
          .pumpWidget(_app(controller, const DiagnosticScannerScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('نتيجة الفحص: فحص جزئي'), findsOneWidget);
      expect(find.text('فحص جزئي'), findsWidgets);
      expect(find.text('الأعطال حسب النظام'), findsOneWidget);
      expect(find.text('P0420'), findsWidgets);
      expect(find.text('الإطار 0'), findsOneWidget);
      expect(find.text('خارج الحدود'), findsOneWidget);
      expect(
          find.text(
              'القيمة \u206665 ms\u2069 • المسموح \u2066100 ms\u2069 أو أقل'),
          findsOneWidget);
      expect(find.textContaining('زمن التحول من غني إلى فقير'), findsOneWidget);
      expect(find.text('لم يكتمل'), findsOneWidget);
      expect(find.text('ECM-EngineControl'), findsOneWidget);
      expect(find.textContaining('ليست عداد المسافة'), findsOneWidget);
      expect(find.text('مصباح العطل: مضاء'), findsOneWidget);
      expect(find.text('النتيجة أقدم من آخر قراءة للأكواد'), findsNothing);
      // لا تحليل من الخادم بعد: عدد الأعطال الحرجة غير معروف وليس صفراً.
      expect(find.textContaining('يتطلب تحليل الأكواد'), findsOneWidget);
      // النتائج من فحص سابق بينما الجهاز غير متصل: المسح معطّل.
      expect(_elevatedWithLabel(tester, 'مسح الأكواد').onPressed, isNull);

      // الرد الخام مطوي افتراضياً ويُعرض عند الطلب.
      expect(find.text('7E8 06 43 02 01 28 04 20'), findsNothing);
      await tester.ensureVisible(find.text('عرض الرد الخام').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('عرض الرد الخام').first);
      await tester.pumpAndSettle();
      expect(find.text('7E8 06 43 02 01 28 04 20'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tearDown(tester, controller);
    });
  });

  testWidgets('بعد مسح الأكواد تُعلَّم نتيجة الفحص السابقة بأنها قديمة',
      (tester) async {
    _setPhoneSize(tester);
    final controller = _ResultController(
      result: _richResult(),
      vehicle: _vehicle(),
      codesClearedSinceScan: true,
    );
    await tester.pumpWidget(_app(controller, const DiagnosticScannerScreen()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('النتيجة أقدم من آخر قراءة للأكواد'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('النتيجة أقدم من آخر قراءة للأكواد'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller);
  });

  testWidgets('جواب القيادة يسبق تفاصيل النتيجة', (tester) async {
    _setPhoneSize(tester, height: 12000);
    final controller =
        _ResultController(result: _richResult(), vehicle: _vehicle());
    await tester.pumpWidget(_app(controller, const DiagnosticScannerScreen()));
    await tester.pumpAndSettle();
    final answer = find.byKey(const ValueKey('drive-verdict'));
    expect(answer, findsOneWidget);
    expect(
      tester.getTopLeft(answer).dy,
      lessThan(tester.getTopLeft(find.text('نتيجة الفحص: فحص جزئي')).dy),
    );
    await _tearDown(tester, controller);
  });

  // PA-10: الجواب والعدّاد وبطاقة العطل في الشاشة نفسها لا يتناقضون.
  for (final (severity, title, critical) in const [
    ('low', 'قُد بحذر، وافحصها قريباً', 0),
    ('critical', 'توقف، ولا تكمل القيادة', 1),
  ]) {
    testWidgets('خطورة الخادم $severity: الجواب وعدّاد «حرجة» متفقان',
        (tester) async {
      _setPhoneSize(tester, height: 13000);
      final controller = _ResultController(
        // الجواب ينتهي بعد يوم من الفحص.
        result: _richResult(at: DateTime.now()),
        vehicle: _vehicle(),
        analysis: DtcAnalysisResult.fromJson({
          'success': true,
          'status': 'faults_detected',
          'faults': [
            {'code': 'P0420', 'severity': severity, 'title': 'كفاءة المحفّز'},
            // معلّق: لا يُعد حرجاً مهما قال الخادم.
            {'code': 'P0171', 'severity': severity, 'title': 'خليط فقير'},
          ],
        }),
      );
      await tester
          .pumpWidget(_app(controller, const DiagnosticScannerScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(title), findsOneWidget);
      expect(
          find.byWidgetPredicate((w) =>
              w is MetricTile && w.label == 'حرجة' && w.value == '$critical'),
          findsOneWidget);
      await _tearDown(tester, controller);
    });
  }

  // DS-17: الشاشة لا تعلن النجاح إلا بعد التأكد.
  for (final (outcome, text) in const [
    (DtcClearOutcome.cleared, 'بقيت أكواد دائمة: P0301'),
    (DtcClearOutcome.stillPresent, 'ما زالت هذه الأكواد موجودة بعد المسح'),
    (DtcClearOutcome.unverified, 'تعذر التأكد من نتيجته'),
  ]) {
    testWidgets('نتيجة المسح: ${outcome.name}', (tester) async {
      _setPhoneSize(tester);
      final controller = _ClearController(outcome);
      await tester
          .pumpWidget(_app(controller, const DiagnosticScannerScreen()));
      await tester.pumpAndSettle();
      final button = find.text('مسح الأكواد');
      await tester.scrollUntilVisible(button, 300,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextButton).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('امسح الأكواد الآن'));
      await tester.pumpAndSettle();
      expect(find.textContaining(text), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tearDown(tester, controller);
    });
  }

  group('VehicleSystemsList', () {
    const systems = <SystemScanStatus>[
      SystemScanStatus(
        system: VehicleSystemId.engine,
        state: SystemScanState.noFaults,
        reason: 'فُحص عبر OBD-II العام.',
      ),
      SystemScanStatus(
        system: VehicleSystemId.abs,
        state: SystemScanState.unsupported,
        reason: 'غير متاح عبر OBD-II العام بهذا الجهاز.',
      ),
      SystemScanStatus(
        system: VehicleSystemId.srs,
        state: SystemScanState.communicationFailed,
        reason: 'تعذر التواصل مع المركبة أثناء الفحص.',
      ),
      SystemScanStatus(
        system: VehicleSystemId.tpms,
        state: SystemScanState.notScanned,
        reason: 'لم يُفحص.',
      ),
    ];

    for (final dark in [false, true]) {
      testWidgets(
          'الأنظمة غير المدعومة/غير المفحوصة لا تُعرض بلون أو وصف السلامة'
          '${dark ? ' (داكن)' : ''}', (tester) async {
        _setPhoneSize(tester);
        final controller = AppController(bleService: _FakeBle());
        await tester.pumpWidget(_app(
          controller,
          const Scaffold(
            body: SingleChildScrollView(
              child: VehicleSystemsList(systems: systems),
            ),
          ),
          theme: dark ? AppTheme.dark() : AppTheme.light(),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        Color tagColor(VehicleSystemId id) => tester
            .widget<Text>(find.descendant(
              of: find.byKey(ValueKey('system-state-${id.name}')),
              matching: find.byType(Text),
            ))
            .style!
            .color!;

        // ضبط مرجعي: النظام الذي فُحص بلا أكواد وحده بالأخضر (النسخة
        // المقروءة من الأخضر في الوضع الداكن، انظر Palette.success).
        final green = dark ? Palette.dark.success : Palette.light.success;
        bool isGreen(Color? color) =>
            color == AppColors.success || color == AppColors.successOnDark;
        expect(find.text(SystemScanState.noFaults.label), findsOneWidget);
        expect(tagColor(VehicleSystemId.engine), green);

        for (final status in systems.skip(1)) {
          final tag =
              find.byKey(ValueKey('system-state-${status.system.name}'));
          expect(
            find.descendant(of: tag, matching: find.text(status.state.label)),
            findsOneWidget,
          );
          expect(
            find.descendant(
                of: tag, matching: find.text(SystemScanState.noFaults.label)),
            findsNothing,
          );
          expect(isGreen(tagColor(status.system)), isFalse);

          final tile = find.byKey(ValueKey('system-${status.system.name}'));
          for (final icon in tester.widgetList<Icon>(
              find.descendant(of: tile, matching: find.byType(Icon)))) {
            expect(isGreen(icon.color), isFalse);
          }
          for (final text in tester.widgetList<Text>(
              find.descendant(of: tile, matching: find.byType(Text)))) {
            expect(isGreen(text.style?.color), isFalse);
          }
        }

        await _tearDown(tester, controller);
      });
    }
  });

  testWidgets('VehicleSystemsScreen قبل أي فحص: كل الأنظمة «لم يُفحص»',
      (tester) async {
    _setPhoneSize(tester, height: 6000);
    final controller = AppController(bleService: _FakeBle());
    await tester.pumpWidget(_app(controller, const VehicleSystemsScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text(SystemScanState.notScanned.label),
        findsNWidgets(VehicleSystemId.values.length));
    expect(find.text(SystemScanState.noFaults.label), findsNothing);
    expect(find.text('فتح الفحص الشامل'), findsOneWidget);

    await _tearDown(tester, controller);
  });

  testWidgets('DeviceManagementScreen غير متصل يُعرض بلا فيض عند عرض 360',
      (tester) async {
    _setPhoneSize(tester);
    final controller = AppController(bleService: _FakeBle());
    await tester.pumpWidget(_app(controller, const DeviceManagementScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('اتصال Bluetooth'), findsOneWidget);
    expect(
        _elevatedWithLabel(tester, 'لا يوجد جهاز سابق لإعادة الاتصال')
            .onPressed,
        isNull);

    await _scrollThrough(tester);
    expect(find.text('اتصل بالجهاز لقراءة حالته.'), findsOneWidget);
    expect(find.text('إحصاءات الرابط'), findsOneWidget);
    // حُذفت البطاقة بطلب المالك (2026-12-28).
    expect(find.text('سجل الاتصال الأخير'), findsNothing);

    await _tearDown(tester, controller);
  });
}
