// بطاقات الأعطال على الشاشة + سلوك المتحكم (التكرار، الحرج، انقطاع الخدمة).
import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/dtc_analysis.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/fault_details_screen.dart';
import 'package:drive_scope/screens/faults_screen.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/dtc_analysis_service.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/ai_assistant_response_renderer.dart';
import 'package:drive_scope/widgets/assistant_markdown.dart';
import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/widgets/diagnostic_fault_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDevice extends BleObdService {
  _FakeDevice([this.responses = const {}]);
  final Map<String, String> responses;
  final states = StreamController<ObdConnectionStatus>.broadcast();

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  FirmwareInfo? get firmwareInfo =>
      FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!.withCapabilities(
          'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;'
          'OBDMODES=01,02,03,05,06,07,09,0A');
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async =>
      DeviceRuntimeStatus(receivedAt: DateTime.utc(2026), obdReady: true);
  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final known = responses[command.replaceAll('\r', '').trim()];
    return known ?? 'NO DATA';
  }

  @override
  Future<void> dispose() => states.close();
}

ScannedDtc _dtc(String code, DtcState state, [String ecu = '7E8']) =>
    ScannedDtc(code: code, state: state, sourceMode: '03', ecuId: ecu);

/// متحكم بقائمة أعطال ثابتة (بيانات اختبار فقط).
class _Faults extends AppController {
  _Faults(this.dtcs, {this.analysis, this.failure, this.pending = false})
      : super(bleService: _FakeDevice());

  final List<ScannedDtc> dtcs;
  final DtcAnalysisResult? analysis;
  final String? failure;
  final bool pending;

  @override
  bool get hasReadDtc => true;
  @override
  List<String> get dtcCodes => {for (final d in dtcs) d.code}.toList();
  @override
  List<ScannedDtc> get scannedDtcs => dtcs;
  @override
  DtcAnalysisResult? get dtcAnalysis => analysis;
  @override
  String? get dtcAnalysisError => failure;
  @override
  bool get dtcAnalysisLoading => pending;
}

DtcAnalysisResult _analysis(List<Map<String, dynamic>> faults) =>
    DtcAnalysisResult.fromJson({
      'success': true,
      'status': 'faults_detected',
      'title': 'تم اكتشاف أعطال',
      'description': 'وصف عام.',
      'faults': faults,
    });

const _long = 'يشير هذا الكود إلى أن الخليط فقير في البنك الأول. قد يسبب ذلك '
    'ضعفاً في العزم. ويجب الانتباه إلى أمور كثيرة أخرى لا حاجة لعرضها هنا '
    'لأنها تطيل البطاقة بلا فائدة. وهذه جملة رابعة.';

final _p0171 = <String, dynamic>{
  'code': 'P0171',
  'title': 'خليط الوقود فقير (البنك 1)',
  'nameEn': 'System Too Lean (Bank 1)',
  'meaning': _long,
  'description': 'وصف كامل من الخدمة.',
  'system': 'نظام الوقود',
  'severity': 'medium',
  'severityPercentage': 55,
  'confidence': 0.8,
  'possibleCauses': ['تسرب هواء', 'حساس MAF', 'مضخة الوقود', 'بخاخ'],
  'diagnosticSteps': ['افحص خراطيم السحب.', 'قِس ضغط الوقود.'],
  'solutions': ['استبدال حساس MAF'],
};

Widget _app(AppController controller, Widget home,
        {String language = 'ar', bool dark = false}) =>
    AppScope(
      controller: controller,
      child: MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        locale: Locale(language),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      ),
    );

void _size(WidgetTester tester, {double width = 360, double height = 4000}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _end(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 12));
  controller.dispose();
}

Finder _inCard(int index, Finder matching) => find.descendant(
    of: find.byType(DiagnosticFaultCard).at(index), matching: matching);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('faults screen', () {
    testWidgets('one concise card with every identifier; full data on request',
        (tester) async {
      _size(tester);
      final controller = _Faults([_dtc('P0171', DtcState.stored)],
          analysis: _analysis([_p0171]));
      await tester.pumpWidget(_app(controller, const FaultsScreen()));
      await _settle(tester);

      expect(find.byType(DiagnosticFaultCard), findsOneWidget);
      for (final type in [
        FaultCodeHeader,
        FaultSeverityBadge,
        FaultStatusBadge,
        FaultBriefDescription,
        FaultLikelyCauses,
        SuspectedComponentSection,
        FaultRecommendedAction,
        FaultRepairRecommendation,
        FaultDetailsExpandButton,
      ]) {
        expect(_inCard(0, find.byType(type)), findsOneWidget, reason: '$type');
      }
      expect(find.text('خليط الوقود فقير (البنك 1)'), findsOneWidget);
      expect(find.text('تحذير'), findsOneWidget);
      expect(find.text('ECU 7E8'), findsOneWidget);
      // جملتان فقط وسببان فقط، بلا مقدمة عامة.
      expect(
          find.text('الخليط فقير في البنك الأول. قد يسبب ذلك ضعفاً في العزم.'),
          findsOneWidget);
      expect(find.textContaining('تسرب هواء؛ حساس MAF', findRichText: true),
          findsOneWidget);
      expect(
          find.textContaining('مضخة الوقود', findRichText: true), findsNothing);
      expect(find.textContaining('افحص خراطيم السحب.', findRichText: true),
          findsOneWidget);
      // الاستبدال مشروط دائماً.
      expect(
          find.textContaining('استبدال حساس MAF — فقط بعد أن يؤكد الفحص تلفه',
              findRichText: true),
          findsOneWidget);
      // النص الكامل محفوظ خلف التفاصيل.
      expect(
          find.textContaining('جملة رابعة', findRichText: true), findsNothing);
      await tester.tap(find.text('تفاصيل تقنية'));
      await _settle(tester);
      expect(find.textContaining('جملة رابعة', findRichText: true),
          findsOneWidget);
      expect(find.textContaining('نظام الوقود', findRichText: true),
          findsOneWidget);
      expect(find.textContaining('80%', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _end(tester, controller);
    });

    testWidgets('shows the faults only: no freeze frame, clearing or PDF card',
        (tester) async {
      _size(tester, height: 6000);
      final controller = _Faults([_dtc('P0171', DtcState.stored)],
          analysis: _analysis([_p0171]));
      await tester.pumpWidget(_app(controller, const FaultsScreen()));
      await _settle(tester);
      expect(find.text('تم اكتشاف أعطال'), findsOneWidget);
      expect(
          find.byTooltip('فحص جديد (يتطلب الاتصال بالجهاز)'), findsOneWidget);
      expect(find.text('اسأل AI'), findsWidgets);
      expect(find.byType(DiagnosticFaultCard), findsOneWidget);
      expect(find.textContaining('إطار التجميد'), findsNothing);
      expect(find.textContaining('مسح'), findsNothing);
      expect(find.textContaining('PDF'), findsNothing);
      await _end(tester, controller);
    });

    testWidgets(
        'same code in two ECUs is two cards; statuses never set the severity',
        (tester) async {
      _size(tester, height: 8000);
      final controller = _Faults([
        _dtc('P0420', DtcState.permanent),
        _dtc('P0171', DtcState.stored),
        _dtc('P0171', DtcState.pending),
        _dtc('P0171', DtcState.stored, '7E9'),
        _dtc('P0217', DtcState.stored),
        _dtc('P1234', DtcState.confirmed),
      ]);
      await tester.pumpWidget(_app(controller, const FaultsScreen()));
      await _settle(tester);

      expect(find.byType(DiagnosticFaultCard), findsNWidgets(5));
      final cards = tester
          .widgetList<DiagnosticFaultCard>(find.byType(DiagnosticFaultCard))
          .map((card) => card.insight.observation.id)
          .toList();
      // الحرج أولاً، وبقية الترتيب بالخطورة ثم ترتيب الفحص.
      expect(cards.first, 'P0217|7E8');
      expect(cards, containsAll(['P0171|7E8', 'P0171|7E9']));
      expect(cards.last, 'P1234|7E8');
      expect(_inCard(0, find.text('حرج')), findsOneWidget);
      expect(find.byType(RelatedFaultsSummary), findsOneWidget);
      // الدائم «معلومة» لأن P0420 منخفض الخطورة — الحالة ليست خطورة.
      final permanent = cards.indexOf('P0420|7E8');
      expect(_inCard(permanent, find.text('معلومة')), findsOneWidget);
      expect(_inCard(permanent, find.text('دائم')), findsOneWidget);
      final both = cards.indexOf('P0171|7E8');
      expect(_inCard(both, find.byType(FaultStatusBadge)), findsNWidgets(2));
      expect(_inCard(4, find.text('خاص بالصانع')), findsOneWidget);
      expect(_inCard(4, find.byType(SuspectedComponentSection)), findsNothing);
      expect(tester.takeException(), isNull);
      await _end(tester, controller);
    });

    testWidgets('related faults add a summary and keep both cards',
        (tester) async {
      _size(tester, height: 6000);
      final controller = _Faults([
        _dtc('P0171', DtcState.stored),
        _dtc('P0174', DtcState.stored),
      ]);
      await tester.pumpWidget(_app(controller, const FaultsScreen()));
      await _settle(tester);
      expect(find.text('قد تكون أعطالاً مرتبطة'), findsOneWidget);
      expect(find.text('ارتباط محتمل غير مؤكد'), findsOneWidget);
      expect(find.byType(DiagnosticFaultCard), findsNWidgets(2));
      await _end(tester, controller);
    });

    testWidgets('AI unavailable: codes and guidance stay, clearly labelled',
        (tester) async {
      _size(tester, height: 6000);
      final controller = _Faults([_dtc('P0171', DtcState.stored)],
          failure: 'تعذر تحليل الأكواد (HTTP 503).');
      await tester.pumpWidget(_app(controller, const FaultsScreen()));
      await _settle(tester);
      expect(find.byType(DiagnosticFaultCard), findsOneWidget);
      expect(find.text('التحليل الذكي غير متاح مؤقتاً — المعروض إرشاد مبدئي.'),
          findsOneWidget);
      expect(_inCard(0, find.byType(FaultRecommendedAction)), findsOneWidget);
      await _end(tester, controller);
    });

    testWidgets('loading keeps the card usable', (tester) async {
      _size(tester, height: 6000);
      final controller =
          _Faults([_dtc('P0171', DtcState.stored)], pending: true);
      await tester.pumpWidget(_app(controller, const FaultsScreen()));
      await _settle(tester);
      expect(find.text('إرشاد مبدئي — جارٍ التحليل الذكي…'), findsOneWidget);
      expect(_inCard(0, find.byType(FaultRecommendedAction)), findsOneWidget);
      await _end(tester, controller);
    });

    testWidgets('a card opens the details of its own ECU', (tester) async {
      _size(tester, height: 6000);
      final controller = _Faults([
        _dtc('P0420', DtcState.stored),
        _dtc('P0420', DtcState.stored, '7E9'),
      ],
          analysis: _analysis([
            {'code': 'P0420', 'module': '7E8', 'summary': 'من الوحدة الأولى.'},
            {'code': 'P0420', 'module': '7E9', 'summary': 'من الوحدة الثانية.'},
          ]));
      await tester.pumpWidget(_app(controller, const FaultsScreen()));
      await _settle(tester);
      await tester.tap(find.text('من الوحدة الثانية.'));
      await _settle(tester);
      expect(find.byType(FaultDetailsScreen), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(FaultDetailsScreen),
              matching: find.text('من الوحدة الثانية.')),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(FaultDetailsScreen),
              matching: find.text('من الوحدة الأولى.')),
          findsNothing);
      await _end(tester, controller);
    });
  });

  group('details screen', () {
    testWidgets('summary first; every original section is still there',
        (tester) async {
      _size(tester, height: 5000);
      final controller = _Faults([_dtc('P0171', DtcState.stored)],
          analysis: _analysis([_p0171]));
      await tester.pumpWidget(
          _app(controller, const FaultDetailsScreen(code: 'P0171')));
      await _settle(tester);
      expect(find.byType(DiagnosticFaultCard), findsOneWidget);
      // الترويسة لا تتكرر داخل البطاقة.
      expect(find.byType(FaultCodeHeader), findsNothing);
      for (final title in [
        'الشرح الكامل',
        'الأسباب المحتملة (4)',
        'خطوات التشخيص المقترحة (2)',
        'الحلول المقترحة (1)',
        'التفاصيل التقنية',
      ]) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      expect(find.textContaining('لا تعتمد على الكود وحده'), findsOneWidget);
      expect(find.text('مضخة الوقود'), findsNothing);
      await tester.tap(find.text('الأسباب المحتملة (4)'));
      await _settle(tester);
      expect(find.text('مضخة الوقود'), findsOneWidget);
      await tester.tap(find.text('الشرح الكامل'));
      await _settle(tester);
      expect(find.text(_long), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _end(tester, controller);
    });
  });

  group('layout', () {
    for (final (language, dark) in [
      ('ar', false),
      ('ar', true),
      ('en', false),
      ('en', true),
    ]) {
      testWidgets('320 pt, text ×1.6, $language, ${dark ? 'dark' : 'light'}',
          (tester) async {
        _size(tester, width: 320, height: 12000);
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final controller = _Faults([
          _dtc('P0217', DtcState.stored),
          _dtc('P0171', DtcState.permanent),
          _dtc('P0174', DtcState.pending, '7E9'),
          _dtc('P1234', DtcState.intermittent),
        ], analysis: _analysis([_p0171]));
        await tester.pumpWidget(_app(controller, const FaultsScreen(),
            language: language, dark: dark));
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.byType(DiagnosticFaultCard), findsNWidgets(4));
        if (language == 'en') {
          expect(find.text('Critical'), findsOneWidget);
          expect(find.text('System Too Lean (Bank 1)'), findsOneWidget);
          expect(find.textContaining('Next step', findRichText: true),
              findsNWidgets(4));
          expect(find.text('Manufacturer-specific'), findsOneWidget);
        }
        // كل عنصر داخل حدود بطاقته.
        for (var i = 0; i < 4; i++) {
          final card = tester.getRect(find.byType(DiagnosticFaultCard).at(i));
          for (final element in _inCard(i, find.byType(RichText)).evaluate()) {
            final rect = tester.getRect(find.byWidget(element.widget));
            expect(rect.left, greaterThanOrEqualTo(card.left - .5));
            expect(rect.right, lessThanOrEqualTo(card.right + .5));
          }
        }
        await _end(tester, controller);
      });
    }

    testWidgets('severity badge is readable without colour; touch target ok',
        (tester) async {
      _size(tester);
      final handle = tester.ensureSemantics();
      final controller = _Faults([_dtc('P0171', DtcState.stored)],
          analysis: _analysis([_p0171]));
      await tester.pumpWidget(_app(controller, const FaultsScreen()));
      await _settle(tester);
      expect(find.bySemanticsLabel(RegExp('الخطورة: تحذير')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('الحالة: مخزّن')), findsWidgets);
      expect(
          tester
              .getSize(find
                  .ancestor(
                      of: find.text('تفاصيل تقنية'),
                      matching: find.byType(InkWell))
                  .first)
              .height,
          greaterThanOrEqualTo(44));
      handle.dispose();
      await _end(tester, controller);
    });
  });

  group('assistant renderer', () {
    Future<void> pump(WidgetTester tester, AssistantMessage message,
        {AIResponseDetailMode mode = AIResponseDetailMode.concise}) async {
      _size(tester, height: 2000);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AIAssistantResponseRenderer(
            message: message,
            mode: mode,
            essential: const [Text('ظاهر')],
            details: const [Text('دليل')],
          ),
        ),
      ));
      await _settle(tester);
    }

    AssistantMessage message({FindingSeverity? severity}) => AssistantMessage(
          id: 'm',
          conversationId: 'c',
          vehicleId: 'vehicle:v',
          role: AssistantRole.assistant,
          status: AssistantMessageStatus.completed,
          content: 'الخلاصة.',
          severity: severity,
        );

    testWidgets('evidence is one tap away, then visible', (tester) async {
      await pump(tester, message());
      expect(find.byType(AssistantMarkdown), findsOneWidget);
      expect(find.text('ظاهر'), findsOneWidget);
      expect(find.text('دليل'), findsNothing);
      await tester.tap(find.byType(InkWell).first);
      await _settle(tester);
      expect(find.text('دليل'), findsOneWidget);
    });

    testWidgets('everything after the answer waits behind one button',
        (tester) async {
      _size(tester, height: 600);
      Widget page({FindingSeverity? severity}) => MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ListView.builder(
                itemCount: 40,
                itemBuilder: (_, index) => index == 0
                    ? AIAssistantResponseRenderer(
                        message: message(severity: severity),
                        essential: const [Text('ظاهر')],
                        details: const [Text('دليل')],
                        more: const [Text('أدوات')],
                      )
                    : const SizedBox(height: 200),
              ),
            ),
          );
      await tester.pumpWidget(page());
      expect(find.text('ظاهر'), findsOneWidget);
      expect(find.text('أدوات'), findsNothing);
      expect(find.text('Details and evidence'), findsNothing);
      await tester.tap(find.text('Show more'));
      await _settle(tester);
      expect(find.text('أدوات'), findsOneWidget);
      expect(find.text('Details and evidence'), findsOneWidget);
      expect(find.text('دليل'), findsNothing);

      // يبقى مفتوحاً بعد التمرير بعيداً والعودة.
      await tester.drag(find.byType(ListView), const Offset(0, -4000));
      await _settle(tester);
      expect(find.text('ظاهر', skipOffstage: false), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 4000));
      await _settle(tester);
      expect(find.text('أدوات'), findsOneWidget);
      await tester.tap(find.text('Show less'));
      await _settle(tester);
      expect(find.text('أدوات'), findsNothing);

      // الرد الحرج مفتوح من البداية.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(page(severity: FindingSeverity.critical));
      expect(find.text('أدوات'), findsOneWidget);
      expect(find.text('دليل'), findsOneWidget);
    });

    testWidgets('critical answers and explicit detail open by default',
        (tester) async {
      await pump(tester, message(severity: FindingSeverity.critical));
      expect(find.text('دليل'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await pump(tester, message(), mode: AIResponseDetailMode.detailed);
      expect(find.text('دليل'), findsOneWidget);
    });
  });

  group('controller', () {
    late List<Map<String, dynamic>> bodies;
    late NoopSystemNotifier notifier;
    Completer<void>? gate;
    var fail = false;
    var severity = 'low';

    Future<AppController> connected(_FakeDevice device) async {
      bodies = [];
      notifier = NoopSystemNotifier();
      final client = MockClient((_) async => http.Response(
          jsonEncode({'status': true, 'data': null}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'}));
      final controller = AppController(
        bleService: device,
        healthRepository: LocalHealthRecordRepository(),
        remoteHealthRepository: RemoteHealthRecordRepository(client: client),
        healthBackendApi: HealthBackendApi(
            baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
        systemNotifier: notifier,
        backgroundHost: NoopBackgroundMonitorHost(supported: true),
        vehicleImageFiles: MemoryImageFileStore(),
        dtcAnalysisService: DtcAnalysisService(
          clientFactory: () => MockClient((request) async {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            bodies.add(body);
            if (gate != null) await gate!.future;
            if (fail) return http.Response('{}', 503);
            return http.Response(
                jsonEncode({
                  'success': true,
                  'status': 'faults_detected',
                  'title': 't',
                  'description': 'd',
                  'faults': [
                    for (final code in body['codes'] as List)
                      {'code': code, 'severity': severity, 'summary': 's'}
                  ],
                }),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'});
          }),
        ),
      )..startServices();
      final at = DateTime.utc(2026, 11, 1);
      controller.selectVehicle(Vehicle(
          id: 'veh_1',
          vin: '1G1JC5444R7252367',
          vehicleName: 'Family car',
          createdAt: at,
          updatedAt: at));
      device.states.add(ObdConnectionStatus.connected);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await controller.monitoringSettings.load();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return controller;
    }

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 40));

    setUp(() {
      gate = null;
      fail = false;
      severity = 'low';
    });

    // PA-10: التنبيه «الحرج» يتبع قاعدة الشاشات: مؤكد فقط.
    for (final (mode, reply, alerts) in const [
      ('03', '7E8 04 43 01 01 71', 1),
      ('07', '7E8 04 47 01 01 71', 0),
    ]) {
      test('server-critical code read by mode $mode: $alerts critical alert',
          () async {
        severity = 'critical';
        final controller = await connected(
            _FakeDevice({'OBDH 03': '7E8 02 43 00', 'OBDH $mode': reply}));
        await controller.monitor.dtcTick();
        await settle();
        await controller.analyzeDtcCodes(['P0171'], force: true);
        await settle();
        expect(
            controller.dtcAnalysis!.faultForCode('P0171')!.isCritical, isTrue);
        expect(controller.scannedDtcs.single.code, 'P0171');
        expect(
            controller.notificationCenter
                .activeCritical(vehicleId: 'vehicle:veh_1'),
            hasLength(alerts));
        controller.dispose();
      });
    }

    test('automatic scans send evidence once and reuse it until it changes',
        () async {
      final responses = {'OBDH 03': '7E8 04 43 01 01 71'};
      final controller = await connected(_FakeDevice(responses));
      await controller.monitor.dtcTick();
      await settle();
      expect(bodies, hasLength(1));
      expect(bodies.single['trigger'], 'automatic_monitoring');
      expect(bodies.single['vehicleId'], 'vehicle:veh_1');
      final observation = (bodies.single['observations'] as List).single as Map;
      expect(observation['code'], 'P0171');
      expect(observation['statuses'], ['stored']);
      expect(jsonEncode(bodies.single), isNot(contains('1G1JC5444R7252367')));

      await controller.monitor.dtcTick();
      await controller.analyzeDtcCodes(['P0171']);
      await settle();
      expect(bodies, hasLength(1), reason: 'الأدلة نفسها');

      // إعادة التحليل الصريحة تُرسل دائماً.
      await controller.analyzeDtcCodes(['P0171'], force: true);
      expect(bodies, hasLength(2));

      // دليل جديد: كود إضافي.
      responses['OBDH 03'] = '7E8 06 43 02 01 71 03 00';
      await controller.monitor.dtcTick();
      await settle();
      expect(bodies, hasLength(3));
      expect(bodies.last['codes'], ['P0171', 'P0300']);
      controller.dispose();
    });

    test('concurrent requests for the same evidence share one call', () async {
      gate = Completer<void>();
      final controller = await connected(_FakeDevice());
      final both = Future.wait([
        controller.analyzeDtcCodes(['P0171']),
        controller.analyzeDtcCodes(['P0171']),
      ]);
      await settle();
      gate!.complete();
      await both;
      expect(bodies, hasLength(1));
      expect(controller.dtcAnalysis!.faultForCode('P0171'), isNotNull);
      controller.dispose();
    });

    test('an older slow answer never replaces a newer one', () async {
      final first = gate = Completer<void>();
      final controller = await connected(_FakeDevice());
      final slow = controller.analyzeDtcCodes(['P0171']);
      await settle();
      gate = null;
      await controller.analyzeDtcCodes(['P0171', 'P0420']);
      expect(controller.dtcAnalysis!.faults, hasLength(2));
      first.complete();
      await slow;
      expect(controller.dtcAnalysis!.faults, hasLength(2));
      expect(controller.dtcAnalysisLoading, isFalse);
      controller.dispose();
    });

    test('critical alert fires locally while the AI service is down', () async {
      fail = true;
      final controller =
          await connected(_FakeDevice({'OBDH 03': '7E8 04 43 01 02 17'}));
      await controller.monitor.dtcTick();
      await settle();
      expect(
          controller.notificationCenter
              .activeCritical(vehicleId: 'vehicle:veh_1')
              .single
              .dtcCode,
          'P0217');
      expect(notifier.shown.single.critical, isTrue);
      expect(controller.dtcAnalysisError, isNotNull);
      expect(controller.faultObservations.single.code, 'P0217');
      // فشل ثم نجاح: لا يمنع منع التكرار إعادة المحاولة.
      fail = false;
      await controller.analyzeDtcCodes(['P0217']);
      expect(controller.dtcAnalysis, isNotNull);
      expect(controller.dtcAnalysisError, isNull);
      controller.dispose();
    });
  });
}
