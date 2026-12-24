import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/screens/home_screen.dart';
import 'package:drive_scope/screens/home_widgets/smart_welcome_back_card.dart';
import 'package:drive_scope/screens/maintenance_center_screen.dart';
import 'package:drive_scope/services/user_last_active_tracker.dart';
import 'package:drive_scope/services/welcome_back_message_service.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _cardKey = ValueKey('smart-welcome-back-card');

void main() {
  setUpAll(() => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('UserLastActiveTracker', () {
    late DateTime now;
    UserLastActiveTracker tracker() => UserLastActiveTracker(clock: () => now);
    setUp(() => now = DateTime.utc(2026, 12, 1, 9));

    test('أول تشغيل: لا رسالة', () async {
      final t = tracker();
      await t.onForeground();
      expect(t.pendingReturn, isNull);
      expect(t.lastActiveAt, now);
    });

    test('أقل من 48 ساعة لا، و48 ساعة نعم', () async {
      final t = tracker();
      await t.onForeground();
      now = now.add(const Duration(hours: 47, minutes: 59));
      await t.onForeground();
      expect(t.pendingReturn, isNull);
      await t.onBackground();
      now = now.add(const Duration(hours: 48));
      await t.onForeground();
      expect(t.pendingReturn!.inactiveFor, const Duration(hours: 48));
    });

    test('المدة تبقى بعد إغلاق التطبيق، والرسالة لا تتكرر', () async {
      await tracker().onForeground();
      now = now.add(const Duration(days: 3));
      final second = tracker();
      await second.onForeground();
      expect(second.pendingReturn, isNotNull);
      // إعادة تشغيل فورية: نفس فترة الغياب لا تُعرض مرتين.
      final third = tracker();
      await third.onForeground();
      expect(third.pendingReturn, isNull);
      // غياب جديد: رسالة بصياغة أخرى.
      now = now.add(const Duration(days: 3));
      final fourth = tracker();
      await fourth.onForeground();
      expect(
          fourth.pendingReturn!.variation, second.pendingReturn!.variation + 1);
    });

    test('الإغلاق يزيلها وتبديل التطبيقات لا يعيدها', () async {
      final t = tracker();
      await t.onForeground();
      now = now.add(const Duration(days: 2));
      await t.onForeground();
      t.dismissReturn();
      await t.onBackground();
      now = now.add(const Duration(minutes: 5));
      await t.onForeground();
      expect(t.pendingReturn, isNull);
    });

    test('اللمس نشاط ويُحفظ على فترات', () async {
      final t = tracker();
      await t.onForeground();
      now = now.add(const Duration(hours: 40));
      t.recordInteraction();
      await t.onBackground();
      now = now.add(const Duration(hours: 40));
      await t.onForeground();
      expect(t.pendingReturn, isNull);
    });

    test('رجوع ساعة الجهاز للخلف لا يُظهر رسالة', () async {
      final t = tracker();
      await t.onForeground();
      now = now.subtract(const Duration(days: 10));
      await t.onForeground();
      expect(t.pendingReturn, isNull);
    });

    test('المدة قابلة للضبط من مكان واحد', () async {
      expect(WelcomeBackPolicy.inactivityThreshold, const Duration(hours: 48));
      final t = UserLastActiveTracker(
          clock: () => now, threshold: const Duration(hours: 1));
      await t.onForeground();
      now = now.add(const Duration(hours: 1));
      await t.onForeground();
      expect(t.pendingReturn, isNotNull);
    });
  });

  test('المراقبة ودورة الحياة: الخلفية ليست نشاطاً', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    var now = DateTime.utc(2026, 12, 1);
    final controller =
        AppController(userActivity: UserLastActiveTracker(clock: () => now));
    controller.onAppLifecycleChanged(AppLifecycleState.resumed);
    await pumpEventQueue();
    controller.onAppLifecycleChanged(AppLifecycleState.paused);
    await pumpEventQueue();
    final left = controller.userActivity.lastActiveAt;
    now = now.add(const Duration(days: 3));
    // مراقبة في الخلفية: لا شيء يحدّث النشاط.
    controller.onAppLifecycleChanged(AppLifecycleState.hidden);
    controller.notifyListeners();
    await pumpEventQueue();
    expect(controller.userActivity.lastActiveAt, left);
    controller.onAppLifecycleChanged(AppLifecycleState.inactive);
    controller.onAppLifecycleChanged(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(controller.userActivity.pendingReturn!.inactiveFor,
        const Duration(days: 3));
    controller.dispose();
  });

  group('WelcomeBackMessageService', () {
    const service = WelcomeBackMessageService();
    final odometer = OdometerReading(
        km: 129204,
        source: OdometerSource.manual,
        recordedAt: DateTime.utc(2026));

    WelcomeBackContext ctx({
      Duration inactive = const Duration(days: 2),
      int variation = 0,
      String? user,
      String? vehicle = 'كامري',
      bool noOdometer = false,
      bool automatic = false,
      double trips = 0,
      double pending = 0,
      int overdue = 0,
      int upcoming = 0,
      bool specsMissing = false,
    }) =>
        WelcomeBackContext(
          inactiveFor: inactive,
          variation: variation,
          userName: user,
          vehicleName: vehicle,
          odometer: noOdometer ? null : odometer,
          automaticOdometer: automatic,
          recordedTripKm: trips,
          pendingTripKm: pending,
          overdueMaintenance: overdue,
          upcomingMaintenance: upcoming,
          vehicleSpecsMissing: specsMissing,
        );

    test('السيناريو من حالة المركبة الفعلية', () {
      WelcomeBackScenario of(WelcomeBackContext c) => service.scenarioOf(c);
      expect(of(ctx(vehicle: null)), WelcomeBackScenario.noVehicle);
      expect(of(ctx(overdue: 1, upcoming: 2)),
          WelcomeBackScenario.overdueMaintenance);
      expect(of(ctx(upcoming: 1)), WelcomeBackScenario.upcomingMaintenance);
      expect(of(ctx(noOdometer: true)), WelcomeBackScenario.missingOdometer);
      expect(of(ctx(automatic: true)), WelcomeBackScenario.automaticOdometer);
      expect(of(ctx(inactive: const Duration(days: 7))),
          WelcomeBackScenario.longAbsence);
      expect(of(ctx(specsMissing: true)), WelcomeBackScenario.missingSpecs);
      expect(of(ctx()), WelcomeBackScenario.general);
    });

    test('لا تُذكر صيانة غير موجودة', () {
      for (final english in [true, false]) {
        for (var i = 0; i < 6; i++) {
          final body = service
              .compose(ctx(variation: i, automatic: true), english: english)
              .body;
          expect(body, isNot(contains('فات موعدها')));
          expect(body, isNot(contains('overdue')));
        }
      }
    });

    test('لا تطلب تحديث العداد حين يتحدّث تلقائياً', () {
      for (final overdue in [0, 2]) {
        for (var i = 0; i < 4; i++) {
          final message = service.compose(
              ctx(automatic: true, overdue: overdue, variation: i, trips: 35.7),
              english: false);
          expect(message.asksForOdometer, isFalse);
          expect(message.body, isNot(contains('حدّث عداد')));
        }
      }
      final auto =
          service.compose(ctx(automatic: true, trips: 35.7), english: false);
      expect(auto.body, contains('36 كم'));
      expect(service.compose(ctx(), english: false).asksForOdometer, isTrue);
    });

    test('صياغات متعددة، واسم المستخدم والمركبة عند توفرهما', () {
      final titles = {
        for (var i = 0; i < 6; i++)
          service.compose(ctx(variation: i), english: false).title
      };
      expect(titles.length, greaterThanOrEqualTo(3));
      expect(titles, contains('خيرك غايب؟ اشتقنالك!'));
      final bodies = {
        for (var i = 0; i < 6; i++)
          service.compose(ctx(variation: i), english: false).body
      };
      expect(bodies.length, greaterThanOrEqualTo(2));
      expect(bodies.every((b) => b.contains('كامري')), isTrue);
      expect(service.compose(ctx(user: 'علي'), english: false).title,
          contains('علي'));
      expect(service.compose(ctx(), english: true).title,
          "Welcome back! We've missed you.");
    });

    test('لا قراءة: يذكر الرحلات المنتظرة فقط إن وُجدت', () {
      expect(
          service
              .compose(ctx(noOdometer: true, pending: 12), english: false)
              .body,
          contains('12 كم'));
      expect(service.compose(ctx(noOdometer: true), english: false).body,
          isNot(contains('تستنى')));
    });
  });

  group('SmartWelcomeBackCard', () {
    late DateTime now;
    late UserLastActiveTracker activity;
    late AppController controller;

    Vehicle camry() => Vehicle(
          id: 'veh_1',
          vin: '4T1BF1FK5CU123456',
          vehicleName: 'سيارة العائلة',
          make: 'Toyota',
          model: 'Camry',
          year: 2019,
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );

    Future<void> pumpHome(
      WidgetTester tester, {
      bool english = false,
      ThemeMode mode = ThemeMode.light,
      bool reduced = false,
      double textScale = 1,
      bool vehicle = true,
    }) async {
      now = DateTime.utc(2026, 12, 1);
      activity = UserLastActiveTracker(clock: () => now);
      controller = AppController(
        userActivity: activity,
        remoteHealthRepository:
            RemoteHealthRecordRepository(client: MockClient((request) async {
          return http.Response(
              jsonEncode({
                'status': true,
                'data': {'results': []}
              }),
              200);
        })),
      );
      if (vehicle) controller.selectVehicle(camry());
      await tester.pumpWidget(AppScope(
        controller: controller,
        child: MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          locale: Locale(english ? 'en' : 'ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                disableAnimations: reduced,
                textScaler: TextScaler.linear(textScale)),
            child: Directionality(
              textDirection: english ? TextDirection.ltr : TextDirection.rtl,
              child: child!,
            ),
          ),
          home: const HomeScreen(),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 700));
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    Future<void> comeBack(WidgetTester tester,
        {Duration after = const Duration(days: 2)}) async {
      await activity.onForeground();
      await activity.onBackground();
      now = now.add(after);
      await activity.onForeground();
      await settle(tester);
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 11));
      controller.dispose();
    }

    testWidgets('لا تظهر قبل 48 ساعة، وتظهر بعدها فوق بطاقة المركبة',
        (tester) async {
      await pumpHome(tester);
      await comeBack(tester, after: const Duration(hours: 47));
      expect(find.byKey(_cardKey), findsNothing);
      expect(tester.getSize(find.byType(SmartWelcomeBackCard)).height, 0);
      await comeBack(tester);
      expect(find.byKey(_cardKey), findsOneWidget);
      expect(
          find.byKey(const ValueKey('welcome-back-odometer')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('welcome-back-vehicle')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('«لاحقاً» تطويها ولا تعود', (tester) async {
      await pumpHome(tester);
      await comeBack(tester);
      await tester.tap(find.text('لاحقاً'));
      await settle(tester);
      expect(find.byKey(_cardKey), findsNothing);
      expect(activity.pendingReturn, isNull);
      now = now.add(const Duration(minutes: 10));
      await activity.onForeground();
      await settle(tester);
      expect(find.byKey(_cardKey), findsNothing);
      await finish(tester);
    });

    testWidgets('«تحديث العداد» يفتح الحوار الموجود في مركز الصيانة',
        (tester) async {
      await pumpHome(tester);
      await comeBack(tester);
      await tester.tap(find.text('تحديث العداد'));
      await settle(tester);
      await settle(tester);
      expect(find.byType(MaintenanceCenterScreen), findsOneWidget);
      expect(find.widgetWithText(TextField, 'قراءة العداد الحالية'),
          findsOneWidget);
      await finish(tester);
    });

    testWidgets('«بيانات السيارة» تفتح محرر المواصفات الموجود', (tester) async {
      await pumpHome(tester);
      await comeBack(tester);
      await tester.tap(find.text('بيانات السيارة'));
      await settle(tester);
      expect(find.text('مواصفات المركبة'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('تتنحى لتحذير حرج وتعود بعد حله', (tester) async {
      await pumpHome(tester);
      await comeBack(tester);
      expect(find.byKey(_cardKey), findsOneWidget);
      await controller.notificationCenter.post(VehicleNotification(
        id: 'c1',
        vehicleId: 'vehicle:veh_1',
        type: VehicleNotificationType.criticalFault,
        severity: NotificationSeverity.critical,
        title: 'عطل حرج',
        body: 'x',
        createdAt: DateTime.now().toUtc(),
        dedupeKey: 'crit',
        origin: NotificationOrigin.local,
      ));
      controller.notifyListeners();
      await settle(tester);
      expect(find.byKey(_cardKey), findsNothing);
      expect(activity.pendingReturn, isNotNull);
      await controller.notificationCenter
          .resolveCondition('vehicle:veh_1', dedupeKey: 'crit');
      controller.notifyListeners();
      await settle(tester);
      expect(find.byKey(_cardKey), findsOneWidget);
      await finish(tester);
    });

    testWidgets('بلا مركبة: ترحيب بلا أزرار مركبة', (tester) async {
      await pumpHome(tester, vehicle: false);
      await comeBack(tester);
      expect(find.byKey(_cardKey), findsOneWidget);
      expect(find.byKey(const ValueKey('welcome-back-odometer')), findsNothing);
      expect(find.byKey(const ValueKey('welcome-back-later')), findsOneWidget);
      await finish(tester);
    });

    testWidgets('تقليل الحركة: تظهر وتختفي فوراً', (tester) async {
      await pumpHome(tester, reduced: true);
      await activity.onForeground();
      now = now.add(const Duration(days: 3));
      await activity.onForeground();
      await tester.pump();
      await tester.pump();
      final full = tester.getSize(find.byKey(_cardKey)).height;
      expect(tester.getSize(find.byType(SmartWelcomeBackCard)).height,
          greaterThanOrEqualTo(full));
      await tester.tap(find.text('لاحقاً'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(_cardKey), findsNothing);
      await finish(tester);
    });

    for (final english in [false, true]) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('تخطيط بلا تجاوز: ${english ? 'LTR' : 'RTL'} ${mode.name}',
            (tester) async {
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          for (final (size, scale) in const [
            (Size(320, 640), 1.0),
            (Size(390, 844), 1.6),
            (Size(1024, 768), 1.0),
          ]) {
            tester.view.physicalSize = size;
            await pumpHome(tester,
                english: english, mode: mode, textScale: scale);
            await comeBack(tester);
            expect(find.byKey(_cardKey), findsOneWidget);
            expect(tester.takeException(), isNull, reason: '$size x$scale');
            // العنوان في بداية السطر و«لاحقاً» في نهايته حسب الاتجاه.
            final later = tester
                .getCenter(find.byKey(const ValueKey('welcome-back-later')));
            final card = tester.getRect(find.byKey(_cardKey));
            expect(later.dx < card.center.dx, !english);
            for (final key in ['odometer', 'vehicle', 'later']) {
              expect(
                  tester
                      .getSize(find.byKey(ValueKey('welcome-back-$key')))
                      .height,
                  greaterThanOrEqualTo(44));
            }
            await finish(tester);
            SharedPreferences.setMockInitialValues({});
          }
        });
      }
    }
  });
}
