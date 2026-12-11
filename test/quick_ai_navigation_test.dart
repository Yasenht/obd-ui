// شريط «اسأل عن سيارتك…» وتبويب المساعد والسجل في الترويسة وصورة المركبة
// (HOME_SCREEN_AI_AND_NAVIGATION_ENHANCEMENTS.md). لا عتاد ولا خادم حقيقي.
import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/history_screen.dart';
import 'package:drive_scope/screens/home_widgets/quick_ai_bar.dart';
import 'package:drive_scope/screens/home_widgets/vehicle_card.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/screens/vehicle_assistant_screen.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/vehicle_image_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

RemoteHealthRecordRepository _emptyRemote() =>
    RemoteHealthRecordRepository(client: MockClient((request) async {
      if (request.url.path.endsWith('/profile')) {
        return http.Response('', 404);
      }
      return http.Response(
          jsonEncode({
            'status': true,
            'data': {'results': []}
          }),
          200);
    }));

Vehicle _sonata() {
  final now = DateTime.utc(2026);
  return Vehicle(
    id: 'veh_q',
    vin: 'KMHEC41BBBA229520',
    vehicleName: 'بوي',
    make: 'Hyundai',
    model: 'Sonata',
    year: 2011,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(AppController, RemoteHealthRecordRepository)> setup(
    WidgetTester tester, {
    Locale locale = const Locale('ar'),
    ThemeMode mode = ThemeMode.light,
    Size size = const Size(390, 844),
    bool withVehicle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final remote = _emptyRemote();
    final controller = AppController(
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: remote,
    );
    if (withVehicle) controller.selectVehicle(_sonata());
    final rtl = locale.languageCode == 'ar';
    await tester.pumpWidget(AppScope(
      controller: controller,
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        locale: locale,
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const MainShell(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 700));
    return (controller, remote);
  }

  Future<void> teardown(WidgetTester tester, AppController controller,
      RemoteHealthRecordRepository remote) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    controller.dispose();
    remote.dispose();
  }

  Future<void> frames(WidgetTester tester, {int count = 10}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Finder bar() => find.byKey(const ValueKey('quick-ai-conversation-bar'));

  testWidgets(
      'quick bar sits directly above the navigation bar and stays fixed '
      'while home scrolls', (tester) async {
    final (controller, remote) = await setup(tester);
    expect(find.text('اسأل عن سيارتك...'), findsOneWidget);
    final nav = tester.getRect(find.byType(NavigationBar));
    final before = tester.getRect(bar());
    expect(before.bottom, lessThanOrEqualTo(nav.top));
    expect(nav.top - before.bottom, lessThan(16));

    // التمرير لا يحرّك الشريط، والمحتوى لا يمتد تحته.
    final list = find.byType(Scrollable).first;
    final listRect = tester.getRect(list);
    expect(listRect.bottom, lessThanOrEqualTo(before.top));
    await tester.drag(list, const Offset(0, -400));
    await frames(tester);
    expect(tester.getRect(bar()), before);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  testWidgets(
      'tapping the bar opens the existing assistant conversation for the '
      'selected vehicle, then focuses the composer', (tester) async {
    final (controller, remote) = await setup(tester);
    expect(controller.assistant.hasVehicle, isTrue);
    await tester.tap(bar());
    // الإطار الأول للمسار الجديد يُبنى خارج الشاشة (قياس Hero) — إطارات.
    await frames(tester);
    expect(find.byType(AssistantConversationScreen), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused, isNotNull);
    expect(
        find.descendant(
            of: find.byType(AssistantConversationScreen),
            matching: find.byWidget(focused!.widget)),
        findsOneWidget);
    // نفس شاشة المساعد الموجودة: لا شاشة محادثة ثانية.
    expect(find.byType(VehicleAssistantScreen), findsNothing);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  testWidgets('no vehicle: the bar opens the AI tab (select-a-vehicle state)',
      (tester) async {
    final (controller, remote) = await setup(tester, withVehicle: false);
    await tester
        .tap(find.byKey(const ValueKey('quick-ai-conversation-button')));
    await frames(tester);
    expect(find.byType(AssistantConversationScreen), findsNothing);
    expect(find.byType(VehicleAssistantScreen), findsOneWidget);
    final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(navBar.selectedIndex, kAssistantTabIndex);
    await teardown(tester, controller, remote);
  });

  testWidgets(
      'AI tab replaces History, is built lazily, and back returns to home',
      (tester) async {
    final (controller, remote) = await setup(tester);
    Finder navLabel(String text) => find.descendant(
        of: find.byType(NavigationBar), matching: find.text(text));
    expect(navLabel('المساعد الذكي'), findsOneWidget);
    expect(navLabel('السجل'), findsNothing);
    // لا يُبنى قبل الزيارة الأولى (لا طلبات للخادم عند الإقلاع).
    expect(
        find.byType(VehicleAssistantScreen, skipOffstage: false), findsNothing);

    await tester.tap(navLabel('المساعد الذكي'));
    await frames(tester);
    expect(find.byType(VehicleAssistantScreen), findsOneWidget);
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        kAssistantTabIndex);

    // زر الرجوع في تبويب غير الرئيسية يعيد للرئيسية.
    final popped = await tester.binding.handlePopRoute();
    expect(popped, isTrue);
    await frames(tester);
    expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0);
    expect(find.byType(QuickAIConversationBar), findsOneWidget);
    await teardown(tester, controller, remote);
  });

  testWidgets('HeaderHistoryButton opens the existing History screen',
      (tester) async {
    final (controller, remote) = await setup(tester);
    await tester.tap(find.byKey(const ValueKey('header-history-button')));
    await frames(tester);
    expect(find.byType(HistoryScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(HistoryScreen))).pop();
    await frames(tester);
    expect(find.byType(HistoryScreen), findsNothing);
    await teardown(tester, controller, remote);
  });

  testWidgets('hero image uses the responsive 3:2 height, larger than before',
      (tester) async {
    final (controller, remote) = await setup(tester);
    await frames(tester);
    final rect = tester.getRect(find.byType(VehicleImageCard));
    final expected = VehicleHeroImageContainer.heightFor(rect.width, 844);
    expect(rect.height, closeTo(expected, .5));
    expect(rect.height, greaterThan(rect.width * .56));
    expect(find.byKey(const ValueKey('hero-switch-vehicle')), findsOneWidget);
    expect(find.byKey(const ValueKey('hero-edit-image')), findsOneWidget);
    expect(VehicleHeroImageContainer.heightFor(712, 1133), 380);
    expect(VehicleHeroImageContainer.heightFor(288, 568),
        VehicleHeroImageContainer.minHeight);
    await teardown(tester, controller, remote);
  });

  testWidgets('English LTR labels; dark 320pt has no overflow in header/bar',
      (tester) async {
    final (controller, remote) = await setup(tester,
        locale: const Locale('en'),
        mode: ThemeMode.dark,
        size: const Size(320, 640));
    await frames(tester);
    expect(find.text('Ask about your vehicle...'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('AI Assistant')),
        findsOneWidget);
    expect(find.byTooltip('History'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });
}
