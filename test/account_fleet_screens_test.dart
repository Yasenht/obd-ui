// شاشات الحساب والأسطول ضد خادم الاختبار: المسارات، والأخطاء، والتخطيط.
import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:drive_scope/widgets/auth/vehicle_claim_notice.dart';
import 'package:drive_scope/services/vehicle_claim_service.dart';
import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/controllers/auth_controller.dart';
import 'package:drive_scope/data/account_storage.dart';
import 'package:drive_scope/models/credential_rules.dart';
import 'package:drive_scope/models/fleet.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/all_tools_screen.dart';
import 'package:drive_scope/screens/auth/account_gate.dart';
import 'package:drive_scope/screens/auth/account_screen.dart';
import 'package:drive_scope/screens/auth/auth_flow_screen.dart';
import 'package:drive_scope/screens/fleet/fleet_alerts_screen.dart';
import 'package:drive_scope/screens/fleet/fleet_form_screen.dart';
import 'package:drive_scope/screens/fleet/fleet_home_screen.dart';
import 'package:drive_scope/screens/fleet/fleet_map_screen.dart';
import 'package:drive_scope/screens/fleet/fleet_members_screen.dart';
import 'package:drive_scope/screens/fleet/fleet_reports_screen.dart';
import 'package:drive_scope/screens/fleet/fleet_settings_screen.dart';
import 'package:drive_scope/screens/fleet/fleet_vehicles_screen.dart';
import 'package:drive_scope/screens/fleet/vehicle_assignment_screen.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/session_http_client.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/fleet/fleet_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_account_server.dart';

const _vin = '1HGCM82633A004352';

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

String _ago(Duration d) => DateTime.now().toUtc().subtract(d).toIso8601String();

Map<String, dynamic> _vehicle(String id, String name,
        [Map<String, dynamic> extra = const {}]) =>
    {
      'vehicle': {
        '_id': id,
        'vin': _vin,
        'vehicle_name': name,
        'make': 'Toyota',
        'model': 'Hilux',
        'year': 2020,
      },
      'plate': '5-123456',
      ...extra,
    };

Map<String, dynamic> _invitation({bool emailed = false}) => {
      'code': 'K7QM-4TXP-9W',
      'expiresAt': DateTime(2026, 12, 25, 14, 30).toUtc().toIso8601String(),
      'emailed': emailed,
    };

/// أسطول كامل كما يعيده الخادم المقترح.
Future<http.Response?> fleetRoute(http.Request request, FakeUser? user) async {
  final path = request.url.path.replaceFirst('/api/fleets/f1', '');
  Map<String, dynamic> list(List<Object?> items) =>
      {'results': items, 'totalCount': items.length};
  return switch ((request.method, path)) {
    ('GET', '') => FakeAccountServer.ok({
        'id': 'f1',
        'name': 'أسطول التوصيل السريع',
        'organization': 'شركة النقل',
        'businessType': 'delivery',
        'status': 'active',
        'version': 3,
      }),
    ('GET', '/overview') => FakeAccountServer.ok({
        'totalVehicles': 12,
        'connectedVehicles': 5,
        'movingVehicles': 3,
        'stationaryVehicles': 2,
        'unavailableVehicles': 7,
        'criticalVehicles': 1,
        'maintenanceDueVehicles': 2,
        'maintenanceOverdueVehicles': 1,
        'totalDistanceKm': 125430,
        'totalTrips': 842,
        'totalDrivers': 9,
        'averageHealthScore': 78,
        'scoredVehicles': 8,
        'generatedAt': _ago(const Duration(seconds: 10)),
      }),
    ('GET', '/vehicles') => FakeAccountServer.ok(list([
        _vehicle('v1', 'شاحنة التوصيل الكبيرة رقم واحد', {
          'activeFaults': 2,
          'criticalFaults': 1,
          'healthScore': 41,
          'odometerKm': 182450,
          'fuelPercent': 35,
          'motion': 'moving',
          'lastDataAt': _ago(const Duration(seconds: 20)),
          'nextMaintenance': {'title': 'تغيير الزيت', 'dueKm': 185000},
          'drivers': [
            {'memberId': 'm1', 'displayName': 'أحمد السائق'}
          ],
          'location': {
            'lat': 32.88,
            'lng': 13.19,
            'at': _ago(const Duration(seconds: 20)),
            'speedKmh': 48,
            'heading': 90
          },
        }),
        _vehicle('v2', 'هايلوكس', {
          'activeFaults': 0,
          'healthScore': 92,
          'lastDataAt': _ago(const Duration(days: 3)),
          'location': {
            'lat': 32.80,
            'lng': 13.10,
            'at': _ago(const Duration(days: 3))
          },
        }),
        _vehicle('v3', 'بلا بيانات'),
      ])),
    ('GET', '/members') => FakeAccountServer.ok(list([
        {
          'memberId': 'm1',
          'username': 'ahmed',
          'displayName': 'أحمد السائق',
          'role': 'driver',
          'status': 'active',
          'permissions': ['vehicle.view', 'live.view'],
          'vehicleIds': ['v1'],
          'lastActiveAt': _ago(const Duration(hours: 2)),
        },
        {
          'memberId': 'm2',
          'username': 'sara',
          'displayName': 'سارة',
          'role': 'manager',
          'status': 'suspended',
          'permissions': <String>[],
          'allVehicles': true,
        },
      ])),
    ('GET', '/assignments') => FakeAccountServer.ok(list([
        {
          'id': 'a1',
          'vehicleId': 'v1',
          'vehicleName': 'شاحنة التوصيل',
          'memberId': 'm1',
          'memberName': 'أحمد السائق',
          'startsAt': _ago(const Duration(days: 9)),
        }
      ])),
    ('GET', '/alerts') => FakeAccountServer.ok([
        {
          'id': 'n1',
          'vehicleId': 'vehicle:v1',
          'type': 'newFault',
          'severity': 'critical',
          'title': 'عطل حرج P0300',
          'body': 'اختلال في الاحتراق',
          'createdAt': _ago(const Duration(minutes: 5)),
          'dedupeKey': 'P0300',
        }
      ]),
    ('GET', '/reports/summary') => FakeAccountServer.ok({
        'vehicles': [
          {
            'vehicleId': 'v1',
            'name': 'شاحنة التوصيل',
            'distanceKm': 1200,
            'fuelLiters': 130,
            'trips': 60,
            'healthScore': 41,
            'activeFaults': 2,
            'repeatedFaults': ['P0300', 'P0171'],
            'maintenanceCost': 350,
          },
          {'vehicleId': 'v2', 'name': 'هايلوكس', 'distanceKm': 300},
        ],
        'drivers': [
          {'displayName': 'أحمد السائق', 'trips': 60, 'distanceKm': 1200}
        ],
        'currency': 'LYD',
        'generatedAt': _ago(Duration.zero),
      }),
    ('GET', '/audit') => FakeAccountServer.ok(list([
        {
          'id': 'x1',
          'action': 'member.create',
          'at': _ago(const Duration(hours: 1)),
          'result': 'success',
          'actorName': 'المالك',
          'targetName': 'أحمد',
        }
      ])),
    ('POST', '/members') => FakeAccountServer.ok({
        'memberId': 'm3',
        'username': 'new',
        'role': 'driver',
        'status': 'pending_activation',
        'permissions': <String>[],
        'invitation': _invitation(),
      }, 201),
    ('POST', '/members/m1/reset-access') =>
      FakeAccountServer.ok({'invitation': _invitation(emailed: true)}),
    ('POST', '/members/m2/reset-access') =>
      FakeAccountServer.ok({'invitation': null}),
    _ => null,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAccountServer server;
  late AuthController auth;
  late AppController app;
  late _Ble ble;

  setUpAll(() => initializeDateFormatting('ar'));

  Future<void> start(WidgetTester tester,
      {FakeUser? user, List<FakeUser> others = const []}) async {
    FlutterSecureStorage.setMockInitialValues({});
    AccountStorage.reset();
    SharedPreferences.setMockInitialValues({});
    server = FakeAccountServer(users: [if (user != null) user, ...others])
      ..route = fleetRoute;
    auth = AuthController(
      store: MemorySessionStore(),
      publicApi: HealthBackendApi(
          baseUrl: testBase, client: server.client(), maxRetries: 0),
      protectedApi: (auth) => HealthBackendApi(
          baseUrl: testBase,
          maxRetries: 0,
          client: SessionHttpClient(
              credentials: auth,
              accountId: auth.account?.id,
              baseUrl: testBase,
              inner: server.client())),
    )
      // الترحيب له اختباره (welcome_screen_test): هنا فُتح من قبل.
      ..welcomeOpened = true;
    await tester.runAsync(() async {
      await AccountStorage.keys.cipher();
      await auth.restore();
      if (user != null) {
        await auth.login(username: user.username, password: user.password);
      }
    });
    final client = SessionHttpClient(
        credentials: auth,
        accountId: auth.activeAccountId,
        baseUrl: testBase,
        inner: server.client());
    ble = _Ble();
    app = AppController(
      auth: auth,
      bleService: ble,
      storage: AccountStorage(auth.activeAccountId,
          baseDirectory: () async =>
              Directory('${Directory.systemTemp.path}/no-such-account-data')),
      healthBackendApi:
          HealthBackendApi(baseUrl: testBase, client: client, maxRetries: 0),
      apiClient: client,
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> show(WidgetTester tester, Widget screen,
      {String language = 'ar',
      double textScale = 1,
      Size size = const Size(390, 844),
      ThemeMode mode = ThemeMode.light}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AppScope(
      controller: app,
      child: MaterialApp(
        locale: Locale(language),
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

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    // حركة إظهار الحقل المركَّز تنتهي قبل التمرير إلى الهدف.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(finder);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> type(WidgetTester tester, String key, String text) async {
    final finder = find.descendant(
        of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));
    await tester.ensureVisible(finder);
    await tester.enterText(finder, text);
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    app.dispose();
    auth.dispose();
  }

  FakeUser owner() => FakeUser('u1', 'owner', 'Long-Enough-1',
      memberships: [membershipJson('f1', name: 'أسطول التوصيل السريع')]);

  group('الحساب', () {
    testWidgets('إنشاء حساب ← رمز ← دخول', (tester) async {
      await start(tester);
      await show(tester, AuthFlowScreen(auth: auth, onClose: () {}));
      await tap(tester, 'login-register');
      await tap(tester, 'register-submit');
      expect(find.text('هذا الحقل مطلوب'), findsWidgets);
      expect(find.text('يلزم قبول الشروط لإنشاء الحساب.'), findsOneWidget);
      expect(server.requests.where((r) => r.method == 'POST'), isEmpty,
          reason: 'لا طلب بنموذج ناقص');

      await type(tester, 'register-username', 'salma');
      await type(tester, 'register-email', 'salma@example.test');
      await tester.enterText(
          find.byWidgetPredicate(
              (w) => w is TextField && w.keyboardType == TextInputType.phone),
          '0912345678');
      await type(tester, 'register-password', 'green river stone');
      await type(tester, 'register-confirm', 'green river stonE');
      expect(find.text('كلمتا المرور غير متطابقتين'), findsOneWidget);
      await type(tester, 'register-confirm', 'green river stone');
      await tap(tester, 'register-accept');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.text('اسم المستخدم متاح'), findsOneWidget);
      await tap(tester, 'register-submit');

      expect(find.text('أدخل رمز التحقق'), findsOneWidget);
      expect(find.textContaining('y•••@example.test', findRichText: true),
          findsOneWidget);
      final resend =
          tester.widget<TextButton>(find.byKey(const ValueKey('otp-resend')));
      expect(resend.onPressed, isNull, reason: 'مهلة إعادة الإرسال');
      await tester.enterText(find.byKey(const ValueKey('otp-input')), '000000');
      await settle(tester);
      expect(find.textContaining('بقيت 4 محاولات'), findsOneWidget);
      // لصق رسالة كاملة بأرقام عربية.
      await tester.enterText(
          find.byKey(const ValueKey('otp-input')), 'رمزك: ٥٨٣ ٩٢١');
      await settle(tester);
      expect(find.textContaining('تم تأكيد بريدك'), findsOneWidget);
      await type(tester, 'login-password', 'green river stone');
      await tap(tester, 'login-submit');
      expect(auth.signedIn, isTrue);
      await done(tester);
    });

    testWidgets('اسم مستخدم مأخوذ: الخطأ عند الحقل والنموذج باقٍ',
        (tester) async {
      await start(tester, others: [FakeUser('u5', 'salma', 'x')]);
      await show(tester, AuthFlowScreen(auth: auth, onClose: () {}));
      await tap(tester, 'login-register');
      await type(tester, 'register-username', 'salma');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.text('اسم المستخدم مستخدم'), findsOneWidget);
      await done(tester);
    });

    testWidgets('كلمة خاطئة: رسالة عامة وحقل فارغ', (tester) async {
      await start(tester, others: [owner()]);
      await show(tester, AuthFlowScreen(auth: auth, onClose: () {}));
      await type(tester, 'login-username', 'owner');
      await type(tester, 'login-password', 'wrong');
      await tap(tester, 'login-submit');
      expect(
          find.text('اسم المستخدم أو كلمة المرور غير صحيحة.'), findsOneWidget);
      expect(find.text('wrong'), findsNothing);
      await done(tester);
    });

    testWidgets('خادم نائم: انتظار معلن، لا خطأ، ثم يكتمل الدخول',
        (tester) async {
      await start(tester, others: [owner()]);
      server.asleep = Completer<void>();
      await show(tester, AuthFlowScreen(auth: auth, onClose: () {}));
      expect(find.textContaining('جارٍ الاتصال بالخادم'), findsNothing,
          reason: 'قبل 3 ثوانٍ لا داعي لرسالة');
      await type(tester, 'login-username', 'owner');
      await type(tester, 'login-password', owner().password);
      await tap(tester, 'login-submit');
      await tester.pump(const Duration(seconds: 40));
      await settle(tester);
      expect(find.textContaining('جارٍ الاتصال بالخادم'), findsOneWidget);
      expect(find.textContaining('تعذّر الاتصال'), findsNothing);
      expect(server.requests.where((r) => r.method == 'POST'), isEmpty);
      server.asleep!.complete();
      await settle(tester);
      expect(auth.signedIn, isTrue);
      await done(tester);
    });

    testWidgets('محاولات كثيرة: الزر معطّل حتى تنقضي مدة الخادم',
        (tester) async {
      await start(tester);
      final busy = AuthController(
        store: MemorySessionStore(),
        publicApi: HealthBackendApi(
            baseUrl: testBase,
            maxRetries: 0,
            client: MockClient((request) async => request.method == 'GET'
                ? http.Response('{}', 200)
                : FakeAccountServer.fail(429, 'RATE_LIMITED',
                    headers: {'retry-after': '90'}))),
      );
      await tester.runAsync(busy.restore);
      await show(tester, AuthFlowScreen(auth: busy, onClose: () {}));
      await type(tester, 'login-username', 'owner');
      await type(tester, 'login-password', 'secret-secret');
      await tap(tester, 'login-submit');
      final button = find.descendant(
          of: find.byKey(const ValueKey('login-submit')),
          matching: find.byType(FilledButton));
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(find.textContaining('أعد المحاولة بعد \u20661:'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      busy.dispose();
      await done(tester);
    });

    testWidgets('كلمة المرور الحالية خاطئة: الخطأ عند حقلها', (tester) async {
      await start(tester, user: owner());
      await show(tester, ChangePasswordScreen(auth: auth));
      await type(tester, 'password-current', 'not-my-password');
      await type(tester, 'password-new', 'blue-lamp-stone-4');
      await type(tester, 'password-confirm', 'blue-lamp-stone-4');
      await tap(tester, 'password-save');
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('password-current')),
              matching: find.text('كلمة المرور الحالية غير صحيحة.')),
          findsOneWidget);
      await done(tester);
    });

    testWidgets('سيارات الهاتف: تُختار بالاسم، وسيارة غريبة غير مختارة',
        (tester) async {
      await start(tester, user: owner());
      FlutterSecureStorage.setMockInitialValues({});
      AccountStorage.reset();
      SharedPreferences.setMockInitialValues({
        'selected_vehicle_v1': jsonEncode({
          'id': 'mine',
          'name': 'سيارتي',
          'vin': _vin,
          'vinSource': 'manual'
        }),
        'vehicle_health_v1.profile_index': jsonEncode([
          {
            'id': 'vehicle:other',
            'displayName': 'سيارة من البحث',
            'vin': '1HGCM82633A004353',
            'createdAt': '2026-12-01T00:00:00Z',
            'updatedAt': '2026-12-01T00:00:00Z',
          }
        ]),
      });
      await show(
          tester,
          Builder(
              builder: (context) => TextButton(
                  key: const ValueKey('open'),
                  onPressed: () => AccountGate.afterOpen(context, app),
                  child: const Text('فتح'))));
      await tap(tester, 'open');
      bool checked(String id) => tester
          .widget<CheckboxListTile>(find.byKey(ValueKey('device-car-$id')))
          .value!;
      expect(find.text('سيارتي'), findsOneWidget);
      expect(checked('mine'), isTrue);
      expect(checked('other'), isFalse);
      await tap(tester, 'device-data-move');
      expect(app.vehicleClaims.isPending('vehicle:mine'), isTrue);
      expect(app.vehicleClaims.of('other'), isNull);
      await done(tester);
    });

    testWidgets('بلا حساب والخادم يتطلبه: تنبيه بزر الدخول، لا فشل صامت',
        (tester) async {
      await start(tester);
      server.route =
          (_, __) async => FakeAccountServer.fail(401, 'UNAUTHENTICATED');
      await show(
          tester, const Scaffold(body: Column(children: [SignInNotice()])));
      expect(find.byKey(const ValueKey('sign-in-notice')), findsNothing);
      await tester.runAsync(() async {
        try {
          await app.healthBackend
              .request('GET', 'health/vehicles/vehicle%3Av1/odometer');
        } on HealthApiException {
          // مرفوض كما يجب.
        }
      });
      await settle(tester);
      await tap(tester, 'sign-in-notice-open');
      expect(find.byKey(const ValueKey('login-submit')), findsOneWidget);
      expect(server.requests.any((r) => r.headers.containsKey('Authorization')),
          isFalse);
      await done(tester);
    });

    testWidgets('ملاحظة الربط: تظهر للسيارة المعروضة وتُغلق', (tester) async {
      await start(tester, user: owner());
      app.selectVehicle(Vehicle(
          id: 'mine',
          vin: _vin,
          vehicleName: 'سيارتي',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now()));
      await tester.runAsync(() => app.vehicleClaims.add([
            const VehicleClaim(
                id: 'mine',
                vin: _vin,
                name: 'سيارتي',
                state: VehicleClaimState.linked),
          ]));
      await show(tester,
          const Scaffold(body: Column(children: [VehicleClaimNotice()])),
          size: const Size(320, 640), textScale: 1.6);
      expect(find.textContaining('قيد المراجعة'), findsOneWidget);
      await tap(tester, 'vehicle-claim-dismiss');
      expect(find.byKey(const ValueKey('vehicle-claim-notice')), findsNothing);
      await done(tester);
    });

    testWidgets('حساب يديره أسطول لا يُسأل عن سيارات الهاتف', (tester) async {
      await start(tester, user: FakeUser('d1', 'driver', 'p', managed: true));
      FlutterSecureStorage.setMockInitialValues({});
      AccountStorage.reset();
      SharedPreferences.setMockInitialValues({
        'selected_vehicle_v1': jsonEncode({'id': 'mine', 'vin': _vin})
      });
      await show(
          tester,
          Builder(
              builder: (context) => TextButton(
                  key: const ValueKey('open'),
                  onPressed: () => AccountGate.afterOpen(context, app),
                  child: const Text('فتح'))));
      await tap(tester, 'open');
      expect(find.byType(AlertDialog), findsNothing);
      await done(tester);
    });

    testWidgets('الخادم الحالي بلا حسابات: رسالة صادقة لا عطل', (tester) async {
      await start(tester);
      // كل مسار غير معروف = 404 بلا رمز، كالخادم الحالي.
      final bare = AuthController(
        store: MemorySessionStore(),
        publicApi: HealthBackendApi(
            baseUrl: testBase, maxRetries: 0, client: _Missing()),
      );
      await tester.runAsync(bare.restore);
      await show(tester, AuthFlowScreen(auth: bare, onClose: () {}));
      await type(tester, 'login-username', 'owner');
      await type(tester, 'login-password', 'secret-secret');
      await tap(tester, 'login-submit');
      expect(
          find.textContaining('الحسابات غير متاحة على الخادم'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      bare.dispose();
      await done(tester);
    });

    testWidgets('استعادة كلمة المرور حتى الدخول بالجديدة', (tester) async {
      await start(tester, others: [owner()]);
      await show(tester, AuthFlowScreen(auth: auth, onClose: () {}));
      await tap(tester, 'login-forgot');
      await type(tester, 'recover-identifier', 'owner');
      await tap(tester, 'recover-submit');
      expect(find.textContaining('إن كان الحساب موجوداً', findRichText: true),
          findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('otp-input')), '583921');
      await settle(tester);
      await type(tester, 'password-new', 'short');
      await type(tester, 'password-confirm', 'short');
      await tap(tester, 'password-save');
      expect(find.text('10 أحرف على الأقل'), findsOneWidget);
      await type(tester, 'password-new', 'blue-lamp-stone-4');
      await type(tester, 'password-confirm', 'blue-lamp-stone-4');
      await tap(tester, 'password-save');
      expect(find.textContaining('تم تغيير كلمة المرور'), findsOneWidget);
      expect(server.users['owner']!.password, 'blue-lamp-stone-4');
      await done(tester);
    });

    testWidgets('لدي دعوة: من شاشة الدخول إلى التطبيق بكلمة السائق',
        (tester) async {
      await start(tester, others: [
        FakeUser('d1', 'driver.sami', 'unknown',
            managed: true, mustChange: true)
      ]);
      server.invitations!['driver.sami'] = 'K7QM4TXP9W';
      await show(tester, const AccountGate(child: Text('التطبيق')));
      await tap(tester, 'login-invitation');
      final before = server.requests.length;
      await type(tester, 'invitation-code', 'K7QM');
      await tap(tester, 'invitation-submit');
      expect(find.text('الرمز 10 أحرف وأرقام'), findsOneWidget);
      expect(find.text('هذا الحقل مطلوب'), findsWidgets);
      expect(server.requests, hasLength(before), reason: 'نموذج ناقص لا يُرسل');

      await type(tester, 'invitation-username', 'Driver.Sami');
      await type(tester, 'invitation-code', 'K7QM-4TXP-9V');
      await type(tester, 'invitation-password', 'my-own-lamp-77');
      await type(tester, 'invitation-confirm', 'my-own-lamp-77');
      await tap(tester, 'invitation-submit');
      final refused = find.textContaining('الدعوة غير صحيحة أو انتهت');
      expect(refused, findsOneWidget);
      // يكتبه كما يشاء: حروف صغيرة ومسافات.
      await type(tester, 'invitation-code', 'k7qm 4txp 9w');
      expect(refused, findsNothing);
      await tap(tester, 'invitation-submit');
      expect(find.text('التطبيق'), findsOneWidget);
      expect(server.users['driver.sami']!.password, 'my-own-lamp-77');
      expect(server.requests.where((r) => r.url.path.endsWith('/accept')),
          hasLength(2));
      await done(tester);
    });

    testWidgets('لدي دعوة والخادم بلا دعوات: رسالة صادقة', (tester) async {
      await start(tester);
      server.invitations = null;
      server.route =
          (_, __) async => http.Response('{"messages":[{"message":"x"}]}', 404);
      await show(tester, InvitationScreen(auth: auth, onBack: () {}));
      await type(tester, 'invitation-username', 'driver.sami');
      await type(tester, 'invitation-code', 'K7QM-4TXP-9W');
      await type(tester, 'invitation-password', 'my-own-lamp-77');
      await type(tester, 'invitation-confirm', 'my-own-lamp-77');
      await tap(tester, 'invitation-submit');
      expect(auth.account, isNull);
      expect(find.byType(InvitationScreen), findsOneWidget);
      await done(tester);
    });

    testWidgets('كلمة مؤقتة: البوابة تغلق التطبيق حتى تُغيَّر', (tester) async {
      await start(tester,
          user: FakeUser('d1', 'driver', 'Temp-Pass-2345',
              managed: true, mustChange: true));
      await show(tester, const AccountGate(child: Text('التطبيق')));
      expect(find.text('التطبيق'), findsNothing);
      expect(find.text('اختر كلمة مرورك'), findsOneWidget);
      await type(tester, 'password-current', 'Temp-Pass-2345');
      await type(tester, 'password-new', 'Temp-Pass-2345');
      await type(tester, 'password-confirm', 'Temp-Pass-2345');
      await tap(tester, 'password-save');
      expect(find.text('اختر كلمة مختلفة عن الحالية'), findsOneWidget);
      await type(tester, 'password-new', 'my-own-lamp-77');
      await type(tester, 'password-confirm', 'my-own-lamp-77');
      await tap(tester, 'password-save');
      expect(find.text('التطبيق'), findsOneWidget);
      await done(tester);
    });

    testWidgets('البوابة: إلزامية افتراضياً، واختيارية بالإعداد فقط',
        (tester) async {
      await start(tester);
      expect(kAuthRequired, isTrue);
      await show(
          tester, const AccountGate(required: false, child: Text('التطبيق')));
      expect(find.text('التطبيق'), findsOneWidget);
      await show(tester, const AccountGate(child: Text('التطبيق')));
      expect(find.text('التطبيق'), findsNothing);
      expect(find.byKey(const ValueKey('login-submit')), findsOneWidget);
      expect(find.byTooltip('رجوع'), findsNothing);
      await done(tester);
    });

    testWidgets('من استعمل التطبيق قبل الحساب: يُطمأن أن بياناته باقية',
        (tester) async {
      await start(tester);
      await show(tester, const AccountGate(child: Text('التطبيق')));
      expect(find.textContaining('لا تحذف التطبيق'), findsNothing);
      FlutterSecureStorage.setMockInitialValues({});
      AccountStorage.reset();
      SharedPreferences.setMockInitialValues({
        'selected_vehicle_v1': jsonEncode({'id': 'mine', 'vin': _vin})
      });
      await tester.pumpWidget(const SizedBox());
      await show(tester, const AccountGate(child: Text('التطبيق')),
          size: const Size(320, 640), textScale: 1.6);
      expect(find.textContaining('لا تحذف التطبيق'), findsOneWidget);
      await done(tester);
    });

    testWidgets('الحساب: الخروج يذكر ما لم يُرسل', (tester) async {
      await start(tester, user: owner());
      await show(tester, AccountScreen(app: app));
      expect(find.textContaining('@owner'), findsOneWidget);
      await tap(tester, 'account-logout');
      expect(find.text('تسجيل الخروج؟'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'تسجيل الخروج'));
      await settle(tester);
      expect(auth.signedIn, isFalse);
      await done(tester);
    });

    testWidgets('الخروج يسأل عن بيانات الهاتف، والافتراضي الإبقاء',
        (tester) async {
      await start(tester, user: FakeUser('u1', 'new', 'Long-Enough-1'));
      // أصغر شاشة وأكبر خط: لا فيض.
      await show(tester, AccountScreen(app: app),
          size: const Size(320, 640), textScale: 1.6, mode: ThemeMode.dark);
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('account-logout')), 200,
          scrollable: find.byType(Scrollable).first);
      await tap(tester, 'account-logout');
      final box = find.byKey(const ValueKey('logout-erase'));
      expect(tester.widget<CheckboxListTile>(box).value, isFalse);
      expect(find.textContaining('لا تعود'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await settle(tester);
      expect(auth.signedIn, isTrue);

      await tap(tester, 'account-logout');
      await tap(tester, 'logout-erase');
      expect(tester.takeException(), isNull);
      await tap(tester, 'logout-confirm');
      expect(auth.signedIn, isFalse);
      expect(auth.takeErase('u1'), isTrue);
      await done(tester);
    });

    testWidgets('حذف الحساب: كلمة خاطئة تبقى في النافذة، والصحيحة تحذف',
        (tester) async {
      await start(tester, user: FakeUser('u1', 'new', 'Long-Enough-1'));
      await show(tester, AccountScreen(app: app));
      await tap(tester, 'account-delete');
      expect(find.textContaining('لا يمكن التراجع'), findsOneWidget);
      final confirm = find.byKey(const ValueKey('delete-confirm'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull,
          reason: 'لا حذف بلا كلمة مرور');
      await type(tester, 'delete-password', 'wrong');
      await tap(tester, 'delete-confirm');
      expect(find.text('كلمة المرور الحالية غير صحيحة.'), findsOneWidget);
      expect(auth.signedIn, isTrue);

      await type(tester, 'delete-password', 'Long-Enough-1');
      await tap(tester, 'delete-confirm');
      expect(auth.signOutReason, SignOutReason.deleted);
      expect(server.users, isEmpty);
      await done(tester);
    });

    testWidgets('حذف الحساب: يقول الحقيقة إن لم يتوفر أو كان مالك أسطول',
        (tester) async {
      await start(tester, user: owner());
      final password = server.users.values.first.password;
      // أصغر شاشة وأكبر خط والوضع الداكن: لا فيض أيضاً.
      await show(tester, AccountScreen(app: app),
          size: const Size(320, 640), textScale: 1.6, mode: ThemeMode.dark);
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('account-delete')), 200,
          scrollable: find.byType(Scrollable).first);
      await tap(tester, 'account-delete');
      await type(tester, 'delete-password', password);
      await tap(tester, 'delete-confirm');
      expect(find.textContaining('أنت مالك أسطول'), findsOneWidget);
      server.supportsDeletion = false;
      await tap(tester, 'delete-confirm');
      expect(find.textContaining('لم يُحذف شيء'), findsOneWidget);
      expect(auth.signedIn, isTrue);
      expect(tester.takeException(), isNull);
      await done(tester);
    });
  });

  group('الأسطول', () {
    testWidgets('بلا دخول ثم بلا أسطول: ماذا يفعل المستخدم', (tester) async {
      await start(tester);
      await show(tester, const FleetHomeScreen());
      expect(find.text('أسطولك في حسابك'), findsOneWidget);
      await done(tester);
      await start(tester, user: FakeUser('u1', 'new', 'Long-Enough-1'));
      await show(tester, const FleetHomeScreen());
      expect(find.text('لا أسطول بعد'), findsOneWidget);
      await tap(tester, 'fleet-home-action');
      await tap(tester, 'fleet-save');
      expect(find.text('هذا الحقل مطلوب'), findsOneWidget);
      await done(tester);
    });

    testWidgets('اللوحة: أرقام الخادم، والناقص «لا بيانات»', (tester) async {
      await start(tester, user: owner());
      await show(tester, const FleetHomeScreen());
      expect(find.text('125,430 كم'), findsOneWidget);
      expect(find.text('لا بيانات'), findsOneWidget,
          reason: 'الوقود لم يرسله الخادم');
      expect(
          find.textContaining('من 8 سيارة مُقيَّمة من أصل 12'), findsOneWidget);
      expect(find.byKey(const ValueKey('fleet-attention-v1')), findsOneWidget);
      expect(find.byKey(const ValueKey('fleet-attention-v3')), findsNothing);
      await done(tester);
    });

    testWidgets('السائق يرى ما يخصه فقط', (tester) async {
      await start(tester,
          user: FakeUser('d1', 'driver', 'Long-Enough-1',
              managed: true,
              canCreate: false,
              memberships: [
                membershipJson('f1', role: 'driver', vehicles: [
                  'v1'
                ], permissions: [
                  'vehicle.view', 'live.view', 'trips.record', //
                ]),
              ]));
      await show(tester, const FleetHomeScreen());
      expect(find.text('سياراتي'), findsOneWidget);
      for (final hidden in [
        'members', 'assignments', 'reports', 'map', 'alerts', 'assistant', //
      ]) {
        expect(find.byKey(ValueKey('fleet-section-$hidden')), findsNothing,
            reason: hidden);
      }
      expect(server.requests.map((r) => r.url.path),
          isNot(contains('/api/fleets/f1/overview')),
          reason: 'لا طلب لما لا يملكه');

      // الأدوات الموجودة: ما لا يملكه معطّل مع السبب.
      app.selectVehicle(Vehicle(
          id: 'v1',
          vin: _vin,
          vehicleName: 'x',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026)));
      await show(tester, const AllToolsScreen());
      expect(find.text('بلا صلاحية'), findsWidgets);
      await show(
          tester,
          const PermissionGate(
              permission: FleetPermission.clearDtc, child: Text('سري')));
      expect(find.text('سري'), findsNothing);
      expect(find.byKey(const ValueKey('permission-locked')), findsOneWidget);
      await done(tester);
    });

    testWidgets('سحب السيارة يغلقها في التطبيق وحده', (tester) async {
      final driver = FakeUser('d1', 'driver', 'Long-Enough-1',
          managed: true,
          memberships: [
            membershipJson('f1', role: 'driver', vehicles: ['v1', 'v2'])
          ]);
      await start(tester, user: driver);
      await show(tester, const SizedBox());
      await tester.runAsync(() async {
        app.startServices();
        app.selectVehicle(Vehicle(
            id: 'v1',
            vin: _vin,
            vehicleName: 'x',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026)));
        await pumpEventQueue();
        driver.memberships = [
          membershipJson('f1', role: 'driver', vehicles: ['v2'])
        ];
        await auth.refreshAccount();
        await pumpEventQueue();
      });
      expect(app.vehicleDetails, isNull);
      await done(tester);
    });

    testWidgets('فتح سيارة من القائمة يجعلها المعروضة بوضع عرض فقط',
        (tester) async {
      await start(tester, user: owner());
      await show(tester, FleetVehiclesScreen(app: app, fleet: app.fleet!));
      expect(find.text('عطل حرج'), findsWidgets);
      expect(find.text('منقطعة'), findsWidgets);
      await tap(tester, 'fleet-vehicle-v2');
      expect(app.vehicleDetails!.id, 'v2');
      expect(app.viewOnly, isTrue);
      await done(tester);
    });

    testWidgets('إنشاء سائق: رمز دعوة بدل كلمة مرور يعرفها المدير',
        (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      await start(tester, user: owner());
      await show(tester, DriverAccountScreen(fleet: app.fleet!));
      await type(tester, 'member-name', 'خالد');
      await type(tester, 'member-username', 'khaled');
      await tester.enterText(
          find.byWidgetPredicate(
              (w) => w is TextField && w.keyboardType == TextInputType.phone),
          '0912345678');
      await tap(tester, 'member-create');
      final request =
          server.requests.lastWhere((r) => r.method == 'POST') as http.Request;
      expect(request.body, contains('"role":"driver"'));
      expect(request.body, isNot(contains('dtc.clear')),
          reason: 'الحساس لا يُمنح افتراضياً');
      expect(request.body, contains('"allVehicles":false'));
      expect(request.body.toLowerCase(), isNot(contains('password')));
      expect(find.text('سلّم الدعوة للسائق'), findsOneWidget);
      expect(find.text('K7QM-4TXP-9W'), findsOneWidget);
      expect(find.text('صالح حتى الجمعة 25 ديسمبر، 14:30'), findsOneWidget);
      expect(find.textContaining('بريد السائق'), findsNothing,
          reason: 'لم يُرسل بريد، فلا يُقال إنه أُرسل');
      await tap(tester, 'invitation-copy');
      expect(copied, allOf(contains('khaled'), contains('K7QM-4TXP-9W')));
      await tap(tester, 'invitation-done');
      await done(tester);
    });

    testWidgets('رمز جديد لعضو: يُعرض، والموقوف يُقال إنه بلا رمز',
        (tester) async {
      await start(tester, user: owner());
      await show(tester, FleetMembersScreen(fleet: app.fleet!));
      Future<void> reset(int index) async {
        await tester.tap(find.byType(PopupMenuButton<VoidCallback>).at(index));
        await settle(tester);
        await tester.tap(find.text('رمز دعوة جديد'));
        await settle(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'رمز دعوة جديد'));
        await settle(tester);
      }

      await reset(0);
      expect(find.text('K7QM-4TXP-9W'), findsOneWidget);
      expect(find.text('ahmed'), findsWidgets);
      expect(find.text('أُرسل الرمز أيضاً إلى بريد السائق.'), findsOneWidget);
      await tap(tester, 'invitation-done');
      await reset(1);
      expect(
          find.textContaining('لم يصدر رمز لأن الحساب موقوف'), findsOneWidget);
      await done(tester);
    });

    testWidgets('خادم أقدم من الدعوات: يُقال بوضوح ولا يُنشأ حساب',
        (tester) async {
      await start(tester, user: owner());
      server.route = (_, __) async =>
          FakeAccountServer.fail(422, 'REQUIRED', field: 'temporaryPassword');
      await show(tester, DriverAccountScreen(fleet: app.fleet!));
      await type(tester, 'member-name', 'خالد');
      await type(tester, 'member-username', 'khaled');
      await tester.enterText(
          find.byWidgetPredicate(
              (w) => w is TextField && w.keyboardType == TextInputType.phone),
          '0912345678');
      await tap(tester, 'member-create');
      expect(find.textContaining('الدعوات غير متاحة على الخادم بعد'),
          findsOneWidget);
      await done(tester);
    });

    testWidgets('«كل السيارات» لا تبقى حين يصير الدور سائقاً', (tester) async {
      await start(tester, user: owner());
      await show(tester, DriverAccountScreen(fleet: app.fleet!));
      await tap(tester, 'role-manager');
      await tap(tester, 'access-all-vehicles');
      await tap(tester, 'role-driver');
      await type(tester, 'member-name', 'خالد');
      await type(tester, 'member-username', 'khaled');
      await tester.enterText(
          find.byWidgetPredicate(
              (w) => w is TextField && w.keyboardType == TextInputType.phone),
          '0912345678');
      await tap(tester, 'member-create');
      final request =
          server.requests.lastWhere((r) => r.method == 'POST') as http.Request;
      expect(request.body, contains('"allVehicles":false'));
      await tap(tester, 'invitation-done');
      await done(tester);
    });

    testWidgets('خطأ لحقل لا يعرضه النموذج يظهر كرسالة', (tester) async {
      await start(tester, user: owner());
      server.route = (_, __) async =>
          FakeAccountServer.fail(422, 'VEHICLE_NOT_OWNED', field: 'vehicleIds');
      await show(tester, DriverAccountScreen(fleet: app.fleet!));
      await type(tester, 'member-name', 'خالد');
      await type(tester, 'member-username', 'khaled');
      await tester.enterText(
          find.byWidgetPredicate(
              (w) => w is TextField && w.keyboardType == TextInputType.phone),
          '0912345678');
      await tap(tester, 'member-create');
      expect(find.text('هذه السيارة ليست مسجّلة باسمك.'), findsOneWidget);
      await done(tester);
    });

    testWidgets('منح صلاحية حساسة يسأل أولاً', (tester) async {
      await start(tester, user: owner());
      await tester.runAsync(app.fleet!.loadMembers);
      await show(
          tester,
          FleetPermissionsScreen(
              fleet: app.fleet!, member: app.fleet!.members.data!.items.first));
      await tester.tap(find.text('التشخيص'));
      await settle(tester);
      await tap(tester, 'permission-clearDtc');
      final before = server.requests.length;
      await tap(tester, 'permissions-save');
      expect(find.text('منح صلاحيات حساسة؟'), findsOneWidget);
      expect(server.requests, hasLength(before));
      await done(tester);
    });

    testWidgets('الخريطة: مباشر وقديم بشكلين مختلفين', (tester) async {
      await start(tester, user: owner());
      await show(tester, FleetMapScreen(app: app, fleet: app.fleet!));
      expect(find.byKey(const ValueKey('map-v1')), findsOneWidget);
      expect(find.byIcon(Icons.navigation_rounded), findsOneWidget);
      expect(find.byIcon(Icons.history_rounded), findsOneWidget);
      expect(find.textContaining('بلا موقع: 1'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('map-v2')));
      await settle(tester);
      expect(find.textContaining('موقع قديم'), findsOneWidget);
      await done(tester);
    });

    testWidgets('التقرير: المقارنة تستثني ما بلا قياس وتذكره', (tester) async {
      await start(tester, user: owner());
      await show(tester, FleetReportsScreen(fleet: app.fleet!));
      expect(find.text('1,200 كم'), findsOneWidget);
      await tap(tester, 'compare-consumption');
      expect(find.text('10.8 لتر/100 كم'), findsOneWidget);
      expect(find.text('بلا هذا القياس: 1'), findsOneWidget);
      expect(find.text('P0171'), findsOneWidget);
      await done(tester);
    });

    testWidgets('خادم بلا أسطول: يُقال بوضوح', (tester) async {
      await start(tester, user: owner());
      server.route = null;
      await show(tester, const FleetHomeScreen());
      expect(find.text('غير متاحة على الخادم بعد'), findsOneWidget);
      expect(find.textContaining('لا أعطال حرجة'), findsNothing,
          reason: 'لا طمأنة بلا بيانات');
      await done(tester);
    });
  });

  group('لا فيض', () {
    final screens = <String, Widget Function()>{
      'login': () => AuthFlowScreen(auth: auth, onClose: () {}),
      'register': () => RegistrationScreen(auth: auth, onBack: () {}),
      'invitation': () => InvitationScreen(auth: auth, onBack: () {}),
      'invitation-code': () => Scaffold(
          body: InvitationSheet(
              username: 'a.very.long.driver.username.x',
              invitation: FleetInvitation(
                  code: 'WWWW-WWWW-WW',
                  expiresAt: DateTime(2026, 12, 25, 14, 30),
                  emailed: true))),
      'account': () => AccountScreen(app: app),
      'sessions': () => SessionManagementScreen(auth: auth),
      'dashboard': () => const FleetHomeScreen(),
      'vehicles': () => FleetVehiclesScreen(app: app, fleet: app.fleet!),
      'form': () => FleetFormScreen(fleet: app.fleet!),
      'members': () => FleetMembersScreen(fleet: app.fleet!),
      'driver': () => DriverAccountScreen(fleet: app.fleet!),
      'assignments': () => VehicleAssignmentScreen(fleet: app.fleet!),
      'map': () => FleetMapScreen(app: app, fleet: app.fleet!),
      'alerts': () => FleetAlertsScreen(app: app, fleet: app.fleet!),
      'reports': () => FleetReportsScreen(fleet: app.fleet!),
      'settings': () => FleetSettingsScreen(app: app, fleet: app.fleet!),
      'audit': () => FleetAuditScreen(fleet: app.fleet!),
    };
    for (final MapEntry(key: name, value: build) in screens.entries) {
      testWidgets(name, (tester) async {
        await start(tester, user: owner());
        for (final (language, scale, size, mode) in [
          ('ar', 1.6, const Size(320, 640), ThemeMode.light),
          ('en', 1.6, const Size(320, 640), ThemeMode.dark),
          ('ar', 1.0, const Size(1024, 768), ThemeMode.dark),
        ]) {
          await show(tester, build(),
              language: language, textScale: scale, size: size, mode: mode);
          final problem = tester.takeException();
          expect(problem, isNull,
              reason: '$name $language $size\n'
                  '${problem is FlutterError ? problem.toStringDeep() : problem is Error ? problem.stackTrace : problem}');
          // أسفل القائمة أيضاً.
          final lists = find.byType(Scrollable);
          if (lists.evaluate().isNotEmpty) {
            await tester.drag(lists.first, const Offset(0, -600),
                warnIfMissed: false);
            await settle(tester);
            expect(tester.takeException(), isNull,
                reason: '$name $language $size scrolled');
          }
          await tester.pumpWidget(const SizedBox());
          await settle(tester);
        }
        await done(tester);
      });
    }
  });

  test('مُنسّق الرمز يقبل ستة أرقام فقط', () {
    expect(CredentialRules.latinDigits('٥٨٣۹۲۱'), '583921');
    expect(CredentialRules.otpLength, 6);
    expect(const TextEditingValue(text: 'x').text, 'x');
  });
}

class _Missing extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(
          Stream.value('{"status":false,"messages":[{"message":"Not Found"}]}'
              .codeUnits),
          404);
}
