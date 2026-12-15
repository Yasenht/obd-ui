// واجهة المساعد الذكي على عرض هاتف (360) مع خادم محاكى (MockClient).
// كل ردود الخادم هنا محاكاة للاختبار فقط.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_controller_assistant.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/assistant_navigation.dart';
import 'package:drive_scope/screens/vehicle_assistant_screen.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/vehicle_assistant_controller.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/assistant_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBle extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];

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
      CommandPriority priority = CommandPriority.normal}) async {
    sent.add(command);
    return 'NO DATA';
  }

  @override
  Future<void> dispose() => states.close();
}

const _v1 = 'vehicle:veh-1';

typedef _Handler = FutureOr<http.StreamedResponse> Function(
    http.BaseRequest request, String body);

class _Server {
  _Server(this.handler);
  _Handler handler;
  final requests = <http.BaseRequest>[];
  final bodies = <String>[];
  http.Client get client => MockClient.streaming((request, stream) async {
        final body = utf8.decode(await stream.toBytes());
        requests.add(request);
        bodies.add(body);
        return handler(request, body);
      });
}

http.StreamedResponse _json(Object? data, {int status = 200}) =>
    http.StreamedResponse(
      Stream<List<int>>.value(
          utf8.encode(jsonEncode({'status': true, 'data': data}))),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

http.StreamedResponse _status(int status) =>
    http.StreamedResponse(const Stream<List<int>>.empty(), status);

List<int> _event(String name, Object data) =>
    utf8.encode('event: $name\ndata: ${jsonEncode(data)}\n\n');

bool _is(http.BaseRequest r, String method, String suffix) =>
    r.method == method && r.url.path.endsWith(suffix);

/// رد منظّم كامل (محاكاة): أقسام، مكوّنات، مصادر، إجراءات، حدود.
Map<String, dynamic> _richAnswer(String id, {String language = 'ar'}) => {
      'id': id,
      'role': 'assistant',
      'vehicleId': _v1,
      'conversationId': 'c-1',
      'status': 'completed',
      'createdAt': '2026-12-03T10:00:00Z',
      'content': language == 'en'
          ? '## Likely causes\n- Intake air leak\n\n| Sensor | Value |\n|---|---|\n| LTFT | 12 % |'
          : '## الأسباب المحتملة\n- تسرب هواء بعد حساس MAF\n- ضعف ضغط الوقود\n\n'
              '| الحساس | القيمة |\n|---|---|\n| LTFT | 12 % |',
      'severity': 'medium',
      'confidenceLevel': 'moderate',
      'dataSufficiency': 'insufficient',
      'dataAsOf': '2026-12-01T08:00:00Z',
      'sections': [
        {'kind': 'possible_cause', 'text': 'قد يرتبط العطل P0171 بتسرب هواء.'},
        {'kind': 'general_knowledge', 'text': 'معلومة عامة عن أنظمة الوقود.'},
      ],
      'components': {
        'dtcs': [
          {
            'code': 'P0171',
            'severity': 'medium',
            'state': 'confirmed',
            'title': 'خليط فقير'
          }
        ],
        'sensors': [
          {
            'parameter': 'ltft_pct',
            'label': 'LTFT',
            'value': 12,
            'unit': '%',
            'status': 'abnormal',
            'isLive': false
          }
        ],
      },
      'sources': [
        {
          'type': 'sensor_reading',
          'sensorKey': 'ltft_pct',
          'label': 'قراءات LTFT',
          'collectedAt': '2026-12-01T08:00:00Z'
        },
        {
          'type': 'diagnostic_session',
          'id': 'scan-9',
          'vehicleId': 'vehicle:other',
          'label': 'جلسة لمركبة أخرى'
        },
      ],
      'suggestedActions': [
        {'type': 'CLEAR_DTC', 'label': 'امسح الأكواد'},
        {'type': 'VIEW_HEALTH_BASELINE', 'label': 'افتح خط الأساس'},
      ],
      'followUpQuestions': ['أي حساس أفحص أولاً؟'],
      'limitations': ['لا توجد قراءات ضغط وقود مسجّلة.'],
      'recommendedTests': ['اختبار دخان لكشف تسرب الهواء'],
    };

_Handler _server({String language = 'ar', StreamController<List<int>>? body}) =>
    (request, sent) {
      if (_is(request, 'POST', '/assistant/conversations')) {
        return _json({'id': 'c-1', 'vehicleId': _v1, 'title': 'سؤال'});
      }
      if (_is(request, 'POST', '/messages/stream')) {
        if (body != null) {
          return http.StreamedResponse(body.stream, 200,
              headers: {'content-type': 'text/event-stream'});
        }
        final id = (jsonDecode(sent) as Map)['requestId'];
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable([
            _event('ack', {
              'requestId': id,
              'userMessageId': 'm-1',
              'assistantMessageId': 'm-2',
            }),
            _event('message', {
              'requestId': id,
              'message': _richAnswer('m-2', language: language),
            }),
            _event('done', {'requestId': id}),
          ]),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }
      if (_is(request, 'POST', '/feedback')) return _json(null);
      if (_is(request, 'POST', '/cancel')) {
        return _json({'requestId': 'x', 'status': 'cancelled'});
      }
      if (request.url.path.contains('/assistant/conversations') &&
          request.method == 'GET') {
        return _status(404);
      }
      return _status(404);
    };

Future<(AppController, _Server)> _setup(WidgetTester tester,
    {bool withVehicle = true,
    String language = 'ar',
    StreamController<List<int>>? body}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final server = _Server(_server(language: language, body: body));
  late AppController controller;
  await tester.runAsync(() async {
    controller = AppController(
      bleService: _FakeBle(),
      healthRepository: LocalHealthRecordRepository(),
      healthBackendApi: HealthBackendApi(
        client: server.client,
        baseUrl: 'https://api.example.test/api',
        sleep: (_) async {},
      ),
    );
    if (withVehicle) {
      final at = DateTime.utc(2026, 11, 1);
      controller.selectVehicle(Vehicle(
        id: 'veh-1',
        vin: '1HGCM82633A004352',
        vehicleName: 'سيارة الاختبار',
        createdAt: at,
        updatedAt: at,
      ));
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  return (controller, server);
}

Widget _app(AppController controller, Widget home, {String language = 'ar'}) =>
    AppScope(
      controller: controller,
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: Locale(language),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection:
              language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        ),
        home: home,
      ),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tearDown(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
  controller.dispose();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('no registered vehicle → vehicle-not-selected state',
      (tester) async {
    final (controller, server) = await _setup(tester, withVehicle: false);
    await tester.pumpWidget(_app(controller, const VehicleAssistantScreen()));
    await _settle(tester);
    expect(find.text('لم تُختر مركبة'), findsOneWidget);
    expect(server.requests.where((r) => r.url.path.contains('/assistant')),
        isEmpty);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller);
  });

  testWidgets(
      'home: overview without invented values, local suggestions, '
      'backend-unavailable state', (tester) async {
    final (controller, _) = await _setup(tester);
    await tester.pumpWidget(_app(controller, const VehicleAssistantScreen()));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(tester);
    expect(find.text('المساعد الذكي للمركبة'), findsOneWidget);
    expect(find.text('سيارة الاختبار'), findsWidgets);
    // لا درجة ولا أعطال مخترعة.
    expect(find.text('غير متاح'), findsWidgets);
    expect(find.text('لم تُقرأ'), findsOneWidget);
    expect(find.text('غير متصل'), findsOneWidget);
    // اقتراحات محلية عامة (لا بيانات بعد) والخادم غير منشور.
    expect(find.text('ما المشكلة الحالية في مركبتي؟'), findsOneWidget);
    expect(find.text('مقترحة من بيانات مركبتك على هذا الجهاز'), findsOneWidget);
    await tester.scrollUntilVisible(
        find.text('خدمة المساعد غير متاحة على الخادم بعد'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('خدمة المساعد غير متاحة على الخادم بعد'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller);
  });

  testWidgets(
      'conversation: RTL answer with table, sections, cards, evidence, '
      'unsupported action, insufficient data, feedback', (tester) async {
    final (controller, server) = await _setup(tester);
    await tester
        .pumpWidget(_app(controller, const AssistantConversationScreen()));
    await _settle(tester);
    expect(find.text('اسأل عن حالة مركبتك'), findsOneWidget);
    // الجهاز غير متصل: تنبيه البيانات الحية غير المتاحة.
    expect(find.text('البيانات الحية غير متاحة'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'لماذا زاد استهلاك الوقود؟');
    await tester.tap(find.byTooltip('إرسال'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(tester);

    final sent = jsonDecode(server.bodies.firstWhere(
        (b) => b.contains('requestId') && b.contains('message'))) as Map;
    expect(sent['vehicleId'], _v1);
    expect((sent['liveData'] as Map)['available'], isFalse);
    expect((sent['liveData'] as Map)['reason'], contains('غير متصل'));

    // فقاعة السؤال قد تكون خارج الشاشة بعد التمرير التلقائي إلى الرد.
    expect(controller.assistant.messages.first.content,
        'لماذا زاد استهلاك الوقود؟');
    Finder all(String text) => find.text(text, skipOffstage: false);
    Finder some(String text) => find.textContaining(text, skipOffstage: false);
    // الافتراضي مختصر: الخلاصة وبطاقة العطل والتنبيه فقط.
    expect(all('الأسباب المحتملة'), findsOneWidget);
    expect(all('P0171'), findsWidgets);
    expect(all('البيانات غير كافية'), findsOneWidget);
    expect(some('معرفة عامة'), findsNothing);
    expect(some('اختبار دخان لكشف تسرب الهواء'), findsNothing);

    // «التفاصيل والأدلة» وكل ما أسفلها مخفي حتى يطلبه المستخدم.
    expect(all('التفاصيل والأدلة'), findsNothing);
    expect(all('إجراءات مقترحة'), findsNothing);
    expect(all('أي حساس أفحص أولاً؟'), findsNothing);
    expect(all('الخطورة: متوسط'), findsNothing);
    expect(find.byTooltip('نسخ', skipOffstage: false), findsNothing);
    await tester.ensureVisible(find.text('إظهار المزيد'));
    await tester.pump();
    await tester.tap(find.text('إظهار المزيد'));
    await _settle(tester);
    expect(all('إظهار أقل'), findsOneWidget);
    expect(all('إظهار المزيد'), findsNothing);
    expect(all('إجراءات مقترحة'), findsOneWidget);
    expect(all('أي حساس أفحص أولاً؟'), findsOneWidget);
    expect(find.byTooltip('نسخ', skipOffstage: false), findsOneWidget);
    expect(some('معرفة عامة'), findsNothing, reason: 'الأدلة لها زرها');

    await tester.ensureVisible(find.text('التفاصيل والأدلة'));
    await tester.pump();
    await tester.tap(find.text('التفاصيل والأدلة'));
    await _settle(tester);
    expect(find.byType(Table, skipOffstage: false), findsOneWidget);
    expect(some('سبب محتمل — غير مؤكد'), findsOneWidget);
    expect(some('معرفة عامة'), findsOneWidget);
    expect(all('P0171'), findsWidgets);
    expect(all('البيانات غير كافية'), findsOneWidget);
    expect(some('اختبار دخان لكشف تسرب الهواء'), findsOneWidget);
    expect(some('لا توجد قراءات ضغط وقود مسجّلة.'), findsOneWidget);
    expect(all('الخطورة: متوسط'), findsOneWidget);
    expect(all('كفاية الأدلة: غير كافية'), findsOneWidget);
    // إجراء خارج قائمة السماح يُعرض كغير مدعوم ولا يُنفَّذ.
    expect(some('إجراء غير مدعوم — لم يُنفَّذ'), findsOneWidget);
    expect(
        find.widgetWithText(OutlinedButton, 'افتح خط الأساس',
            skipOffstage: false),
        findsOneWidget);
    // مصدر لمركبة أخرى لا يُفتح.
    expect(all('جلسة لمركبة أخرى'), findsOneWidget);
    expect(all('يخص مركبة أخرى — لن يُفتح'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // تقييم الرد.
    await tester.ensureVisible(find.byTooltip('مفيد'));
    await tester.pump();
    await tester.tap(find.byTooltip('مفيد'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await _settle(tester);
    final feedback = server.requests.where((r) => _is(r, 'POST', '/feedback'));
    expect(feedback.single.url.path, contains('/messages/m-2/feedback'));
    expect(find.text('شكراً، أُرسل التقييم'), findsOneWidget);

    // دليل حساس ← مخطط قراءاته (من السجل المحلي؛ لا قراءات = رسالة واضحة).
    await tester.ensureVisible(find.text('قراءات LTFT'));
    await tester.pump();
    await tester.tap(find.text('قراءات LTFT'));
    await _settle(tester);
    expect(find.text('تعديل وقود طويل المدى'), findsOneWidget);
    expect(find.text('غير متاح على هذا الجهاز'), findsWidgets);
    Navigator.of(tester.element(find.text('تعديل وقود طويل المدى'))).pop();
    await _settle(tester);

    // إجراء مسموح ← الشاشة الموجودة (خط الأساس).
    await tester
        .ensureVisible(find.widgetWithText(OutlinedButton, 'افتح خط الأساس'));
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, 'افتح خط الأساس'));
    await _settle(tester);
    expect(find.text('خط الأساس الصحي'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller);
  });

  testWidgets('زر الإرسال: أيقونة واضحة، ثم «جارٍ الإرسال» حتى يستلم الخادم',
      (tester) async {
    final accepted = Completer<void>();
    final body = StreamController<List<int>>();
    final (controller, server) = await _setup(tester, body: body);
    final inner = server.handler;
    server.handler = (request, sent) async {
      if (_is(request, 'POST', '/messages/stream')) await accepted.future;
      return inner(request, sent);
    };
    await tester
        .pumpWidget(_app(controller, const AssistantConversationScreen()));
    await _settle(tester);

    final button = find.byKey(const ValueKey('assistant-send-button'));
    final fill = tester.widget<Material>(button).color!;
    final icon = tester.widget<Icon>(
        find.descendant(of: button, matching: find.byType(Icon)));
    expect(icon.icon, Icons.send_rounded);
    final a = fill.computeLuminance(), b = icon.color!.computeLuminance();
    expect((math.max(a, b) + .05) / (math.min(a, b) + .05), greaterThan(4.5));

    await tester.enterText(find.byType(TextField), 'هل حرارة المحرك طبيعية؟');
    await tester.tap(button);
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await _settle(tester);
    final label =
        find.descendant(of: button, matching: find.text('جارٍ الإرسال…'));
    expect(label, findsOneWidget);
    expect(
        find.descendant(
            of: button, matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);
    expect(find.text('الاتصال بالخادم…'), findsNothing,
        reason: 'لا يتكرر المعنى فوق الزر');
    expect(find.byTooltip('إيقاف'), findsOneWidget);

    await tester.runAsync(() async {
      accepted.complete();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      body.add(
          _event('ack', {'userMessageId': 'm-1', 'assistantMessageId': 'm-2'}));
      body.add(_event('delta', {'seq': 1, 'text': 'الحرارة ضمن '}));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await _settle(tester);
    expect(label, findsNothing);
    expect(find.text('كتابة الإجابة…'), findsWidgets);
    await tester.tap(button);
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await _settle(tester);
    expect(find.byTooltip('إرسال'), findsOneWidget);
    unawaited(body.close());
    await _tearDown(tester, controller);
  });

  testWidgets('زر «جارٍ الإرسال» لا يفيض على شاشة ضيقة وخط كبير',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final locale in const [Locale('ar'), Locale('en')]) {
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Row(children: [
            const SizedBox(width: 48),
            const Expanded(child: TextField()),
            AssistantSendButton(
              sending: true,
              phase: AssistantRequestPhase.connecting,
              onSend: () {},
              onStop: () {},
            ),
          ]),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(90));
    }
  });

  testWidgets('streaming shows partial text and the stop button cancels',
      (tester) async {
    final body = StreamController<List<int>>();
    final (controller, server) = await _setup(tester, body: body);
    await tester
        .pumpWidget(_app(controller, const AssistantConversationScreen()));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'هل حرارة المحرك طبيعية؟');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      body.add(
          _event('ack', {'userMessageId': 'm-1', 'assistantMessageId': 'm-2'}));
      body.add(_event('delta', {'seq': 1, 'text': 'الحرارة ضمن '}));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await _settle(tester);
    expect(find.textContaining('الحرارة ضمن'), findsOneWidget);
    expect(find.byTooltip('إيقاف'), findsOneWidget);
    expect(find.text('كتابة الإجابة…'), findsWidgets);

    await tester.tap(find.byTooltip('إيقاف'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await _settle(tester);
    expect(find.text('أُلغي الطلب'), findsOneWidget);
    expect(find.byTooltip('إرسال'), findsOneWidget);
    expect(server.requests.any((r) => r.url.path.endsWith('/cancel')), isTrue);
    // لا انتظار لـ close داخل منطقة الوقت الوهمي (يتعلق دون pump).
    unawaited(body.close());
    await _tearDown(tester, controller);
  });

  testWidgets('attachments are visible and removable before sending',
      (tester) async {
    final (controller, server) = await _setup(tester);
    controller.assistant.prepare(
      source: 'dtc_details',
      attachments: const [
        AssistantAttachment(
            type: AssistantAttachmentType.dtc,
            id: 'P0300',
            vehicleId: _v1,
            label: 'P0300'),
        AssistantAttachment(
            type: AssistantAttachmentType.diagnosticSession,
            id: 'scan-1',
            vehicleId: _v1,
            label: 'جلسة فحص 2026-12-01'),
      ],
      prompt: 'اشرح هذا العطل باستخدام السجل التشخيصي لمركبتي.',
    );
    await tester
        .pumpWidget(_app(controller, const AssistantConversationScreen()));
    await _settle(tester);
    expect(find.widgetWithText(InputChip, 'P0300'), findsOneWidget);
    expect(
        find.widgetWithText(InputChip, 'جلسة فحص 2026-12-01'), findsOneWidget);
    expect(find.text('اشرح هذا العطل باستخدام السجل التشخيصي لمركبتي.'),
        findsOneWidget);
    // حذف مرفق قبل الإرسال.
    await tester.tap(find.descendant(
        of: find.widgetWithText(InputChip, 'جلسة فحص 2026-12-01'),
        matching: find.byIcon(Icons.close_rounded)));
    await tester.pump();
    expect(find.widgetWithText(InputChip, 'جلسة فحص 2026-12-01'), findsNothing);
    await tester.tap(find.byTooltip('إرسال'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(tester);
    final sent = jsonDecode(
        server.bodies.firstWhere((b) => b.contains('faultReferences'))) as Map;
    final context = sent['context'] as Map;
    expect(context['source'], 'dtc_details');
    expect(context['faultReferences'], [
      {'code': 'P0300'}
    ]);
    expect(context['diagnosticSessionIds'], isEmpty);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller);
  });

  testWidgets('English UI and LTR answer', (tester) async {
    final (controller, _) = await _setup(tester, language: 'en');
    await tester.pumpWidget(
        _app(controller, const AssistantConversationScreen(), language: 'en'));
    await _settle(tester);
    expect(find.text('Ask about your vehicle'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Why is fuel use higher?');
    await tester.tap(find.byTooltip('Send'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await _settle(tester);
    final heading =
        tester.widget<Text>(find.text('Likely causes', skipOffstage: false));
    expect(heading.textDirection, TextDirection.ltr);
    await tester.ensureVisible(find.text('Show more'));
    await tester.pump();
    await tester.tap(find.text('Show more'));
    await _settle(tester);
    expect(find.textContaining('Unsupported action', skipOffstage: false),
        findsOneWidget);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller);
  });

  testWidgets('long conversation renders with "load older" and no overflow',
      (tester) async {
    final (controller, server) = await _setup(tester);
    server.handler = (request, _) {
      if (_is(request, 'GET', '/conversations/c-1')) {
        return _json({'id': 'c-1', 'vehicleId': _v1, 'title': 'محادثة طويلة'});
      }
      if (_is(request, 'GET', '/messages')) {
        return _json({
          'results': [
            for (var i = 50; i > 0; i--)
              {
                'id': 'm-$i',
                'role': i.isEven ? 'assistant' : 'user',
                'vehicleId': _v1,
                'conversationId': 'c-1',
                'status': 'completed',
                'content': i.isEven
                    ? '${'نص طويل جداً لرد المساعد ' * 30}\n\n- بند P0300'
                    : 'سؤال رقم $i',
              },
          ],
          'totalCount': 120,
        });
      }
      return _status(404);
    };
    await tester.runAsync(() => controller.assistant.openConversation('c-1'));
    await tester
        .pumpWidget(_app(controller, const AssistantConversationScreen()));
    await _settle(tester);
    expect(find.text('محادثة طويلة'), findsOneWidget);
    expect(controller.assistant.messages.length, 50);
    expect(controller.assistant.messagesHasMore, isTrue);
    await tester.drag(find.byType(ListView).first, const Offset(0, 30000));
    await _settle(tester);
    expect(find.text('تحميل رسائل أقدم'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller);
  });

  testWidgets('AppController switches the assistant with the active vehicle',
      (tester) async {
    final (controller, _) = await _setup(tester);
    final assistant = controller.assistant;
    expect(assistant.vehicleId, _v1);
    expect(assistant.vehicleLabel, 'سيارة الاختبار');
    assistant.addAttachment(const AssistantAttachment(
        type: AssistantAttachmentType.dtc,
        id: 'P0300',
        vehicleId: _v1,
        label: 'P0300'));
    expect(assistant.attachments, hasLength(1));
    await tester.runAsync(() async {
      final at = DateTime.utc(2026, 11, 2);
      controller.selectVehicle(Vehicle(
        id: 'veh-2',
        vin: '2HGCM82633A004352',
        vehicleName: 'السيارة الثانية',
        createdAt: at,
        updatedAt: at,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    expect(assistant.vehicleId, 'vehicle:veh-2');
    expect(assistant.attachments, isEmpty);
    expect(assistant.messages, isEmpty);
    expect(controller.assistantVehicleId, 'vehicle:veh-2');
    await _tearDown(tester, controller);
  });

  testWidgets('a live snapshot never sends an OBD command', (tester) async {
    final (controller, _) = await _setup(tester);
    final ble = controller.bleService as _FakeBle;
    ble.sent.clear();
    expect(controller.assistantLiveSnapshot('ar'), isNull); // غير متصل
    expect(
        controller.assistantLiveUnavailableReason('ar'), contains('غير متصل'));
    expect(ble.sent, isEmpty);
    await _tearDown(tester, controller);
  });

  group('action and evidence validation', () {
    testWidgets('allowlist, parameters and vehicle ownership', (tester) async {
      final (controller, _) = await _setup(tester);
      AssistantActionCheck check(Map<String, dynamic> json) =>
          checkAssistantAction(controller, AssistantAction.fromJson(json)!);

      expect(AssistantActionType.parse('CLEAR_DTC'), isNull);
      expect(check({'type': 'CLEAR_DTC', 'label': 'x'}).allowed, isFalse);
      expect(
          check({'type': 'SEND_ECU_COMMAND', 'label': 'x'}).allowed, isFalse);
      // كود غير موجود في سجلات المركبة.
      expect(
          check({'type': 'VIEW_DTC_DETAILS', 'label': 'x', 'targetId': 'P0300'})
              .allowed,
          isFalse);
      expect(
          check({
            'type': 'VIEW_DTC_DETAILS',
            'label': 'x',
            'targetId': 'DROP TABLE'
          }).allowed,
          isFalse);
      // بدء فحص: الحماية الحالية (لا اتصال) ترفضه.
      final scan = check({'type': 'START_DIAGNOSTIC_SCAN', 'label': 'x'});
      expect(scan.allowed, isFalse);
      expect(scan.reason, controller.diagnoseBlockReason);
      // ما ينشئ بيانات يتطلب تأكيداً ولا يُنفَّذ تلقائياً.
      final add = check({'type': 'ADD_MAINTENANCE_RECORD', 'label': 'x'});
      expect(add.allowed, isTrue);
      expect(add.confirmation, isNotNull);
      expect(
          check({
            'type': 'COMPARE_DIAGNOSTIC_SESSIONS',
            'label': 'x',
            'targetIds': ['a']
          }).allowed,
          isFalse);
      expect(
          check({
            'type': 'OPEN_NOTIFICATION',
            'label': 'x',
            'targetId': 'n-unknown'
          }).allowed,
          isFalse);
      expect(
          check({
            'type': 'VIEW_LIVE_DATA',
            'label': 'x',
            'params': {'sensorKey': '../etc'}
          }).allowed,
          isFalse);
      expect(check({'type': 'VIEW_HEALTH_BASELINE', 'label': 'x'}).allowed,
          isTrue);

      expect(
        assistantSourceBlockReason(
            controller,
            const AssistantSource(
                rawType: 'dtc',
                type: AssistantSourceType.dtc,
                code: 'P0300',
                vehicleId: 'vehicle:other')),
        isNotNull,
      );
      expect(
        assistantSourceBlockReason(
            controller,
            const AssistantSource(
                rawType: 'dtc', type: AssistantSourceType.dtc, code: 'P0300')),
        isNull,
      );
      expect(
        assistantSourceBlockReason(
            controller, const AssistantSource(rawType: 'mystery')),
        isNotNull,
      );
      await _tearDown(tester, controller);
    });
  });
}
