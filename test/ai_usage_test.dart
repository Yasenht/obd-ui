// رصيد الذكاء الاصطناعي: القراءة، والتجدد، والعرض، ورسائل انتهاء الحد.
// كل الأرقام هنا يعيدها خادم محاكى: التطبيق لا يحمل حداً مكتوباً.
import 'dart:async';
import 'dart:io';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/ai_usage_controller.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/controllers/auth_controller.dart';
import 'package:drive_scope/data/account_storage.dart';
import 'package:drive_scope/models/ai_usage.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/ai_analysis_screen.dart';
import 'package:drive_scope/screens/auth/account_screen.dart';
import 'package:drive_scope/screens/fault_details_screen.dart';
import 'package:drive_scope/screens/vehicle_assistant_screen.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/session_http_client.dart';
import 'package:drive_scope/services/vehicle_assistant_controller.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/ai_usage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_account_server.dart';

class _Ble extends BleObdService {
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
  Future<void> dispose() => states.close();
}

Map<String, dynamic> meter(int limit, int used, DateTime resetsAt,
        {int? remaining}) =>
    {
      'limit': limit,
      'used': used,
      'remaining': remaining ?? limit - used,
      'resetsAt': resetsAt.toUtc().toIso8601String(),
    };

Map<String, dynamic> usageJson({
  int analyses = 12,
  int assistant = 35,
  int fleet = 0,
  int? fleetRemaining,
  bool available = true,
  DateTime? resetsAt,
}) {
  final at = resetsAt ?? DateTime.now().add(const Duration(hours: 3));
  return {
    'analyses': meter(40, analyses, at),
    'assistant': meter(200, assistant, at),
    'fleetAssistant': meter(30, fleet, at, remaining: fleetRemaining),
    'available': available,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('ar'));

  group('قراءة الرد', () {
    test('العقد كما في TASK-008', () {
      final usage = AiUsage.fromJson(usageJson())!;
      expect(usage.analyses!.remaining, 28);
      expect(usage.assistant!.used, 35);
      expect(usage.available, isTrue);
      expect(usage.analyses!.low, isFalse);
    });

    test('العداد المتجاوز لا يعطي متبقياً سالباً', () {
      final value = AiMeter.fromJson(
          meter(40, 57, DateTime.utc(2026, 12, 23), remaining: -17))!;
      expect((value.used, value.remaining), (40, 0));
      expect(value.exhausted, isTrue);
    });

    test('منخفض عند 10% بالضبط وليس قبلها', () {
      final at = DateTime.utc(2026, 12, 23);
      expect(AiMeter.fromJson(meter(200, 180, at))!.low, isTrue);
      expect(AiMeter.fromJson(meter(200, 179, at))!.low, isFalse);
    });

    test('حد صفر = متوقف، بلا قسمة على صفر', () {
      final value = AiMeter.fromJson(meter(0, 0, DateTime.utc(2026)))!;
      expect((value.exhausted, value.fraction), (true, 1.0));
    });

    test('رد ناقص أو غير مفهوم لا يرمي', () {
      for (final bad in <Object?>[
        null,
        'x',
        <String, dynamic>{},
        {'analyses': 5},
        {
          'analyses': {'limit': '40', 'used': 1, 'resetsAt': 'x'}
        },
        {
          'analyses': {'limit': 40, 'used': 1, 'resetsAt': 'غير تاريخ'}
        },
      ]) {
        expect(AiUsage.fromJson(bad), isNull, reason: '$bad');
      }
      final json = usageJson()..remove('assistant');
      expect(AiUsage.fromJson(json)!.analyses!.limit, 40);
    });

    test('الحد العام يوقف مساعد الأسطول قبل حده', () {
      final tight = AiUsage.fromJson(
          usageJson(assistant: 195, fleet: 4, fleetRemaining: 5))!;
      expect(tight.meter(AiUse.fleetAssistant)!.limit, 200);
      final wide = AiUsage.fromJson(usageJson(fleet: 4))!;
      expect(wide.meter(AiUse.fleetAssistant)!.limit, 30);
    });
  });

  group('النصوص', () {
    const ar = AiUsageStrings(false);
    const en = AiUsageStrings(true);
    final now = DateTime(2026, 12, 22, 22, 40);

    test('الموعد بتوقيت الهاتف، اليوم أو غداً', () {
      expect(ar.moment(DateTime(2026, 12, 23, 2), now), 'غداً 2:00 ص');
      expect(ar.moment(DateTime(2026, 12, 23, 2), DateTime(2026, 12, 23, 1)),
          'اليوم 2:00 ص');
      // الوقت العالمي يُحوَّل، أياً كانت منطقة الجهاز.
      expect(ar.clock(DateTime(2026, 12, 22, 14, 5).toUtc()), '2:05 م');
      expect(ar.clock(DateTime(2026, 12, 22)), '12:00 ص');
      expect(en.moment(DateTime(2026, 12, 23, 2), now), 'tomorrow at 2:00 AM');
    });

    test('المدة بتمييز العدد', () {
      expect(ar.after(const Duration(hours: 3, minutes: 20)),
          'بعد 3 ساعات و20 دقيقة');
      expect(ar.after(const Duration(hours: 2)), 'بعد ساعتين');
      expect(ar.after(const Duration(hours: 1, minutes: 1)), 'بعد ساعة ودقيقة');
      expect(ar.after(const Duration(hours: 11, minutes: 5)),
          'بعد 11 ساعة و5 دقائق');
      expect(ar.after(const Duration(seconds: 5)), 'بعد دقيقة');
      expect(en.after(const Duration(hours: 3, minutes: 20)), 'in 3 h 20 min');
    });

    test('المتبقي بتمييز العدد', () {
      String m(int n) => ar.leftOf(AiUse.assistant, n);
      expect([
        m(1),
        m(2),
        m(5),
        m(15),
        m(100),
        m(165),
        m(103)
      ], [
        'متبقٍ رسالة واحدة',
        'متبقٍ رسالتان',
        'متبقٍ 5 رسائل',
        'متبقٍ 15 رسالة',
        'متبقٍ 100 رسالة',
        'متبقٍ 165 رسالة',
        'متبقٍ 103 رسائل',
      ]);
      expect(ar.leftOf(AiUse.analyses, 28), 'متبقٍ 28 تحليلاً');
      expect(en.leftOf(AiUse.analyses, 1), '1 analysis left');
    });
  });

  group('المتحكم', () {
    late DateTime now;
    late int calls;
    late Future<http.Response> Function() reply;
    var signedIn = true;

    AiUsageController create() => AiUsageController(
          api: HealthBackendApi(
              baseUrl: testBase,
              client: MockClient((request) {
                expect(request.url.path, '/api/ai/usage');
                calls++;
                return reply();
              })),
          enabled: () => signedIn,
          clock: () => now,
        );

    setUp(() {
      now = DateTime.utc(2026, 12, 22, 20);
      calls = 0;
      signedIn = true;
      reply = () async =>
          FakeAccountServer.ok(usageJson(resetsAt: DateTime.utc(2026, 12, 23)));
    });

    test('بلا دخول لا يُرسل شيء', () async {
      signedIn = false;
      final usage = create();
      await usage.refresh();
      expect((calls, usage.usage), (0, null));
    });

    test('خادم أقدم (404): لا أرقام، ولا سؤال بعد كل استخدام', () async {
      reply = () async => http.Response('Not Found', 404);
      final usage = create();
      await usage.refresh();
      usage.used();
      await pumpEventQueue();
      expect((calls, usage.usage), (1, null));
    });

    test('انقطاع عابر يبقي آخر أرقام', () async {
      final usage = create();
      await usage.refresh();
      reply = () async => throw http.ClientException('offline');
      await usage.refresh();
      expect(usage.usage!.analyses!.remaining, 28);
    });

    test('الأرقام تنتهي عند التجدد', () async {
      final usage = create();
      await usage.refresh();
      now = DateTime.utc(2026, 12, 23);
      expect(usage.usage, isNull);
      expect(usage.expired, isTrue);
    });

    test('استخدام أثناء الجلب يعيده مرة واحدة', () async {
      final gate = Completer<void>();
      reply = () async {
        await gate.future;
        return FakeAccountServer.ok(
            usageJson(analyses: calls, resetsAt: DateTime.utc(2026, 12, 23)));
      };
      final usage = create();
      final first = usage.refresh();
      unawaited(usage.refresh());
      unawaited(usage.refresh());
      gate.complete();
      await first;
      expect(calls, 2);
      expect(usage.usage!.analyses!.used, 2);
    });

    test('الرفض يُنسب إلى الحد اليومي حين يكون هو السبب فقط', () async {
      final usage = create();
      await usage.refresh();
      // بقي رصيد: 429 من الحد القصير.
      expect(usage.blocked(AiUse.analyses, AiRefusal.limit), isFalse);
      reply = () async => FakeAccountServer.ok(
          usageJson(analyses: 40, resetsAt: DateTime.utc(2026, 12, 23)));
      await usage.refresh();
      expect(usage.blocked(AiUse.analyses, AiRefusal.limit), isTrue);
      expect(usage.blocked(AiUse.analyses, AiRefusal.service), isFalse);
      expect(usage.blocked(AiUse.analyses, null), isFalse);
      expect(usage.blocked(AiUse.assistant, AiRefusal.limit), isFalse);
      reply = () async => FakeAccountServer.ok(
          usageJson(available: false, resetsAt: DateTime.utc(2026, 12, 23)));
      await usage.refresh();
      expect(usage.blocked(AiUse.analyses, AiRefusal.service), isTrue);
    });

    test('الإغلاق أثناء الجلب لا يرمي', () async {
      final usage = create();
      final running = usage.refresh();
      usage.dispose();
      await running;
    });
  });

  test('رفض يطول ساعات لا يُعاد تلقائياً', () async {
    var calls = 0;
    final api = HealthBackendApi(
      baseUrl: testBase,
      sleep: (_) async {},
      client: MockClient((_) async {
        calls++;
        return FakeAccountServer.fail(429, 'RATE_LIMITED',
            headers: {'retry-after': '12000'});
      }),
    );
    await expectLater(
        api.request('GET', 'x'), throwsA(isA<HealthApiException>()));
    expect(calls, 1);
  });

  group('الشاشات', () {
    late FakeAccountServer server;
    late AuthController auth;
    late AppController app;
    Map<String, dynamic>? usage;
    http.Response Function()? analyze;

    Future<void> start(WidgetTester tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      AccountStorage.reset();
      SharedPreferences.setMockInitialValues({});
      final user = FakeUser('u1', 'owner', 'Long-Enough-1');
      server = FakeAccountServer(users: [user])
        ..route = (request, _) async {
          final path = request.url.path;
          if (path.endsWith('/ai/usage') && usage != null) {
            return FakeAccountServer.ok(usage);
          }
          if (path.endsWith('/analyze/dtc')) return analyze?.call();
          if (request.method == 'POST' &&
              path.endsWith('/assistant/conversations')) {
            return FakeAccountServer.ok(
                {'id': 'c-1', 'vehicleId': 'vehicle:veh-1', 'title': 'سؤال'});
          }
          if (path.contains('/messages')) return analyze?.call();
          return null;
        };
      SessionHttpClient client(AuthController auth) => SessionHttpClient(
          credentials: auth,
          accountId: auth.account?.id,
          baseUrl: testBase,
          inner: server.client());
      auth = AuthController(
        store: MemorySessionStore(),
        publicApi: HealthBackendApi(
            baseUrl: testBase, client: server.client(), maxRetries: 0),
        protectedApi: (auth) => HealthBackendApi(
            baseUrl: testBase, maxRetries: 0, client: client(auth)),
      );
      await tester.runAsync(() async {
        await AccountStorage.keys.cipher();
        await auth.restore();
        await auth.login(username: user.username, password: user.password);
      });
      app = AppController(
        auth: auth,
        bleService: _Ble(),
        storage: AccountStorage(auth.activeAccountId,
            baseDirectory: () async =>
                Directory('${Directory.systemTemp.path}/no-such-account-data')),
        healthBackendApi: HealthBackendApi(
            baseUrl: testBase, client: client(auth), maxRetries: 0),
        apiClient: client(auth),
      );
      final at = DateTime.utc(2026, 11, 1);
      await tester.runAsync(() async {
        app.selectVehicle(Vehicle(
          id: 'veh-1',
          vin: '1HGCM82633A004352',
          vehicleName: 'سيارة الاختبار',
          createdAt: at,
          updatedAt: at,
        ));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 120));
      }
    }

    Future<void> show(WidgetTester tester, Widget screen,
        {double textScale = 1,
        Size size = const Size(390, 844),
        ThemeMode mode = ThemeMode.light}) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AppScope(
        controller: app,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!),
          home: screen,
        ),
      ));
      await settle(tester);
    }

    Future<void> done(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      app.dispose();
      auth.dispose();
    }

    setUp(() {
      usage = usageJson();
      analyze = null;
    });

    testWidgets('الحساب: ما استُخدم وما تبقى ومتى يتجدد', (tester) async {
      usage = usageJson(assistant: 185);
      await start(tester);
      await show(tester, AccountScreen(app: app));
      for (final text in [
        'استخدام الذكاء الاصطناعي',
        'تحليل الأعطال',
        'متبقٍ 28',
        'استخدمت 12 من 40',
        'رسائل المساعد',
        'متبقٍ 15',
        'استخدمت 185 من 200',
        'النتائج المحفوظة لا تُحسب.',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.textContaining('يتجدد'), findsOneWidget);
      expect(find.text('رسائل مساعد الأسطول'), findsNothing);
      await done(tester);
    });

    testWidgets('خادم أقدم: لا بطاقة ولا سطر ولا خطأ', (tester) async {
      usage = null;
      await start(tester);
      await show(tester, AccountScreen(app: app));
      expect(find.byKey(const ValueKey('ai-usage-card')), findsNothing);
      expect(find.byKey(const ValueKey('account-password')), findsOneWidget);
      await show(tester, const VehicleAssistantScreen());
      expect(find.byKey(const ValueKey('ai-usage-line')), findsNothing);
      await done(tester);
    });

    testWidgets('المساعد: السطر يفتح التفاصيل', (tester) async {
      await start(tester);
      await show(tester, const VehicleAssistantScreen());
      expect(find.text('متبقٍ 165 رسالة'), findsOneWidget);
      final line = find.byKey(const ValueKey('ai-usage-line'));
      expect(tester.getSize(line).height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(line);
      await tester.tap(line);
      await settle(tester);
      expect(find.byKey(const ValueKey('ai-usage-card')), findsOneWidget);
      await done(tester);
    });

    testWidgets('التحليل الذكي: سطر التحليلات', (tester) async {
      await start(tester);
      await show(tester, const AiAnalysisScreen());
      expect(find.text('متبقٍ 28 تحليلاً'), findsOneWidget);
      await done(tester);
    });

    testWidgets('المحادثة: لا تنبيه حتى يبقى 10%', (tester) async {
      await start(tester);
      await show(tester, const AssistantConversationScreen());
      final low = find.byKey(const ValueKey('ai-usage-low'));
      expect(low, findsNothing);
      usage = usageJson(assistant: 185);
      await tester.runAsync(app.aiUsage.refresh);
      await settle(tester);
      expect(low, findsOneWidget);
      expect(find.textContaining('متبقٍ 15 رسالة حتى'), findsOneWidget);
      await done(tester);
    });

    testWidgets('رسالة رُفضت لانتهاء الحد: سبب واحد وبلا «طلبات كثيرة»',
        (tester) async {
      analyze = () => FakeAccountServer.fail(429, 'RATE_LIMITED',
          headers: {'retry-after': '12000'});
      await start(tester);
      await show(tester, const AssistantConversationScreen());
      usage = usageJson(assistant: 200);
      await tester.enterText(find.byType(TextField), 'سؤال');
      await tester.tap(find.byTooltip('إرسال'));
      await settle(tester);
      expect(app.assistant.sendIssue?.kind, AssistantIssueKind.rateLimited);
      expect(find.text('انتهت رسائل اليوم'), findsOneWidget);
      expect(find.text('طلبات كثيرة'), findsNothing);
      await done(tester);
    });

    testWidgets('الحد القصير يبقى «طلبات كثيرة»', (tester) async {
      analyze = () => FakeAccountServer.fail(429, 'RATE_LIMITED');
      await start(tester);
      await show(tester, const AssistantConversationScreen());
      await tester.enterText(find.byType(TextField), 'سؤال');
      await tester.tap(find.byTooltip('إرسال'));
      await settle(tester);
      expect(find.text('طلبات كثيرة'), findsOneWidget);
      expect(find.byKey(const ValueKey('ai-limit-notice')), findsNothing);
      await done(tester);
    });

    testWidgets('تحليل كود: الحد، ثم توقف الخدمة، ثم انشغال عادي',
        (tester) async {
      analyze = () => FakeAccountServer.fail(429, 'RATE_LIMITED');
      usage = usageJson(analyses: 40);
      await start(tester);
      await show(tester, const FaultDetailsScreen(code: 'P0171'));
      final scroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('ai-limit-notice')), 200,
          scrollable: scroll);
      expect(find.text('انتهت تحليلات اليوم'), findsOneWidget);
      expect(find.textContaining('استخدمت 40 من 40'), findsOneWidget);
      expect(find.textContaining('خدمة التحليل مشغولة'), findsNothing);

      analyze = () => FakeAccountServer.fail(503, 'ANALYSIS_UNAVAILABLE');
      usage = usageJson(available: false);
      await tester.pumpWidget(const SizedBox());
      await show(tester, const FaultDetailsScreen(code: 'P0171'));
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('ai-limit-notice')), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('خدمة الذكاء الاصطناعي متوقفة مؤقتاً'), findsOneWidget);
      expect(find.textContaining('رصيدك لم ينتهِ'), findsOneWidget);

      analyze = () => FakeAccountServer.fail(429, 'RATE_LIMITED');
      usage = usageJson();
      await tester.pumpWidget(const SizedBox());
      await show(tester, const FaultDetailsScreen(code: 'P0171'));
      expect(find.byKey(const ValueKey('ai-limit-notice')), findsNothing);
      await done(tester);
    });

    testWidgets('أكواد الفحص: المتحكم يحفظ سبب الرفض ويمسحه', (tester) async {
      analyze = () => FakeAccountServer.fail(429, 'RATE_LIMITED');
      usage = usageJson(analyses: 40);
      await start(tester);
      await tester.runAsync(() async {
        app.analyzeDtcCodes(['P0171'], force: true);
        for (var i = 0; i < 100 && app.dtcAnalysisLoading; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(app.dtcAnalysisError, isNotNull);
      expect(app.dtcAnalysisRefusal, AiRefusal.limit);
      expect(
          app.aiUsage.blocked(AiUse.analyses, app.dtcAnalysisRefusal), isTrue);
      app.deselectVehicle();
      expect(app.dtcAnalysisRefusal, isNull);
      await done(tester);
    });

    testWidgets('أرقام انتهى يومها تُجلب من جديد وحدها', (tester) async {
      usage = usageJson(
          resetsAt: DateTime.now().add(const Duration(milliseconds: 900)));
      await start(tester);
      await show(tester, AccountScreen(app: app));
      usage = usageJson(analyses: 0);
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1000)));
      await tester.pump(const Duration(seconds: 31));
      await settle(tester);
      expect(find.text('متبقٍ 40'), findsOneWidget);
      await done(tester);
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('320 بكسل ونص 1.6: بلا فيض، تباين ولمس ($mode)',
          (tester) async {
        final handle = tester.ensureSemantics();
        await start(tester);
        for (final value in [
          usageJson(analyses: 40, assistant: 185),
          usageJson(available: false),
        ]) {
          usage = value;
          await tester.pumpWidget(const SizedBox());
          await show(
              tester,
              Scaffold(
                body: ListView(children: [
                  AiUsageLine(controller: app.aiUsage, use: AiUse.analyses),
                  AiUsageLine(controller: app.aiUsage, use: AiUse.assistant),
                  AiUsageCard(controller: app.aiUsage, fleet: true),
                ]),
              ),
              textScale: 1.6,
              size: const Size(320, 1400),
              mode: mode);
          expect(find.byKey(const ValueKey('ai-usage-card')), findsOneWidget);
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          expect(tester.takeException(), isNull);
        }
        handle.dispose();
        await done(tester);
      });
    }

    testWidgets('المحادثة مع لوحة المفاتيح على شاشة صغيرة وحد منتهٍ',
        (tester) async {
      usage = usageJson(assistant: 200);
      await start(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      await show(tester, const AssistantConversationScreen(),
          textScale: 1.6, size: const Size(320, 640));
      expect(find.textContaining('انتهت رسائل اليوم'), findsOneWidget);
      expect(tester.getBottomLeft(find.byType(TextField)).dy,
          lessThanOrEqualTo(640 - 250));
      await done(tester);
    });
  });
}
