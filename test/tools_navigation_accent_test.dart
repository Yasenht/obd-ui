// أدوات الرئيسية، شاشة كل الأدوات، تبويب «الأدوات»، ولون الإبراز
// (TOOLS_NAVIGATION_AND_ACCENT_COLOR_ENHANCEMENTS.md).
import 'dart:convert';
import 'dart:math' as math;

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/all_tools_screen.dart';
import 'package:drive_scope/screens/diagnostic_scanner_screen.dart';
import 'package:drive_scope/screens/home_widgets/home_quick_tools.dart';
import 'package:drive_scope/screens/home_widgets/vehicle_overview.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/screens/faults_screen.dart';
import 'package:drive_scope/screens/health_screen.dart';
import 'package:drive_scope/screens/trips_screen.dart';
import 'package:drive_scope/screens/virtual_garage_screen.dart';
import 'package:drive_scope/theme/app_colors.dart';
import 'package:drive_scope/theme/app_theme.dart';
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

double _luminance(Color c) {
  double f(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

/// نسبة تباين WCAG 2.x.
double _contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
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
    Size size = const Size(390, 1600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final remote = _emptyRemote();
    final controller = AppController(
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: remote,
    );
    final now = DateTime.utc(2026);
    controller.selectVehicle(Vehicle(
      id: 'veh_t',
      vin: 'KMHEC41BBBA229520',
      vehicleName: 'بوي',
      make: 'Hyundai',
      model: 'Sonata',
      year: 2011,
      createdAt: now,
      updatedAt: now,
    ));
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

  NavigationBar navBar(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar));

  testWidgets(
      'home shows exactly three tools in order: scan, maintenance, trips',
      (tester) async {
    final (controller, remote) = await setup(tester);
    final section = find.byType(HomeQuickToolsSection);
    await tester.ensureVisible(section);
    await frames(tester);
    final cards =
        find.descendant(of: section, matching: find.byType(QuickToolCard));
    expect(cards, findsNWidgets(3));
    final ids = [
      for (final card in tester.widgetList<QuickToolCard>(cards)) card.tool.id
    ];
    expect(ids, [
      AppToolIds.comprehensiveScan,
      AppToolIds.maintenanceCenter,
      AppToolIds.trips,
    ]);
    expect(find.byType(ComprehensiveScanToolCard), findsOneWidget);
    expect(find.byType(MaintenanceCenterToolCard), findsOneWidget);
    expect(find.byType(TripsToolCard), findsOneWidget);
    // RTL: الأول في اليمين.
    final xs = [
      for (final e in cards.evaluate())
        tester.getCenter(find.byWidget(e.widget)).dx
    ];
    expect(xs[0], greaterThan(xs[1]));
    expect(xs[1], greaterThan(xs[2]));
    // لا أدوات أخرى في القسم.
    expect(find.descendant(of: section, matching: find.text('البيانات الحية')),
        findsNothing);
    expect(find.byKey(const ValueKey('view-all-tools-button')), findsOneWidget);

    // بطاقة «الفحص الشامل» تفتح شاشته الموجودة.
    await tester.tap(find.byType(ComprehensiveScanToolCard));
    await frames(tester);
    expect(find.byType(DiagnosticScannerScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  testWidgets(
      'View More and the Tools tab open the same AllToolsScreen with all 15 '
      'tools', (tester) async {
    final (controller, remote) = await setup(tester);
    expect(find.text('الأدوات'), findsWidgets);
    await tester
        .ensureVisible(find.byKey(const ValueKey('view-all-tools-button')));
    await frames(tester);
    await tester.tap(find.byKey(const ValueKey('view-all-tools-button')));
    await frames(tester);
    expect(navBar(tester).selectedIndex, kToolsTabIndex);
    expect(find.byType(AllToolsScreen), findsOneWidget);
    final items = find.byWidgetPredicate((w) =>
        w is Directionality &&
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('tool-grid-item:'));
    expect(items, findsNWidgets(15));

    // التبويب نفسه من الشريط: نفس الشاشة (نسخة واحدة في الشجرة).
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('الرئيسية')));
    await frames(tester);
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('الأدوات')));
    await frames(tester);
    expect(navBar(tester).selectedIndex, kToolsTabIndex);
    expect(find.byType(AllToolsScreen, skipOffstage: false), findsOneWidget);

    // «الرحلات» من الشبكة تفتح شاشتها الموجودة.
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('tool-grid-item:trips')),
        matching: find.text('الرحلات')));
    await frames(tester);
    expect(find.byType(TripsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  testWidgets('bottom bar: Home, Tools, Driving mode, Ask AI, Settings',
      (tester) async {
    final (controller, remote) = await setup(tester);
    final labels = [
      for (final d in navBar(tester).destinations)
        (d as NavigationDestination).label
    ];
    expect(labels, [
      'الرئيسية',
      'الأدوات',
      'وضع القيادة',
      'اسأل AI',
      'الإعدادات',
    ]);
    expect(labels[kDriveTabIndex], 'وضع القيادة');
    expect(labels[kToolsTabIndex], 'الأدوات');
    expect(find.byKey(const ValueKey('header-history-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-ai-conversation-bar')),
        findsOneWidget);
    await teardown(tester, controller, remote);
  });

  testWidgets(
      'all 15 tools build their screens (only «عرض سياراتي» added, '
      '2026-12-21)', (tester) async {
    final (controller, remote) = await setup(tester);
    final context = tester.element(find.byType(HomeQuickToolsSection));
    final tools = appTools(context);
    expect(tools, hasLength(15));
    expect(tools.map((t) => t.id).toSet(), hasLength(15));
    expect(tools.last.id, AppToolIds.myCarsViewer);
    final types = [for (final tool in tools) tool.builder().runtimeType];
    expect(types.toSet(), hasLength(15));
    await teardown(tester, controller, remote);
  });

  testWidgets(
      'narrow 320pt: five tabs show only the selected label; no overflow',
      (tester) async {
    final (controller, remote) =
        await setup(tester, size: const Size(320, 640), mode: ThemeMode.dark);
    expect(navBar(tester).labelBehavior,
        NavigationDestinationLabelBehavior.onlyShowSelected);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  testWidgets('English LTR labels for the tab, section and View More',
      (tester) async {
    final (controller, remote) =
        await setup(tester, locale: const Locale('en'));
    expect(
        find.descendant(
            of: find.byType(NavigationBar), matching: find.text('Tools')),
        findsOneWidget);
    expect(navBar(tester).labelBehavior,
        NavigationDestinationLabelBehavior.alwaysShow);
    await tester
        .ensureVisible(find.byKey(const ValueKey('view-all-tools-button')));
    expect(find.text('View More'), findsWidgets);
    expect(find.text('Comprehensive Scan'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  testWidgets('tool buttons use the accent #FFD369 with a dark icon',
      (tester) async {
    final (controller, remote) = await setup(tester);
    bool yellowBox(Widget w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration! as BoxDecoration).color == const Color(0xFFFFD369);

    // أدوات الرئيسية: مربع الأيقونة أصفر.
    final quick = find.byKey(const ValueKey('quick-tool:trips'));
    expect(
        find.descendant(of: quick, matching: find.byWidgetPredicate(yellowBox)),
        findsOneWidget);

    // «عرض المزيد» معبّأ بالأصفر ونصه داكن.
    final viewAll = tester.widget<FilledButton>(
        find.byKey(const ValueKey('view-all-tools-button')));
    expect(viewAll.style?.backgroundColor?.resolve({}), AppAccentColor.base);
    expect(viewAll.style?.foregroundColor?.resolve({}),
        AppAccentColor.light.onAccentColor);

    // شبكة كل الأدوات: كل أداة بمربع أصفر.
    await tester
        .ensureVisible(find.byKey(const ValueKey('view-all-tools-button')));
    await frames(tester);
    await tester.tap(find.byKey(const ValueKey('view-all-tools-button')));
    await frames(tester);
    final grid = find.byType(ToolsHub);
    expect(
        find.descendant(of: grid, matching: find.byWidgetPredicate(yellowBox)),
        findsNWidgets(15));
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  group('AppAccentColor', () {
    test('centralized tokens drive the action components in both themes', () {
      for (final (theme, accent) in [
        (AppTheme.light(), AppAccentColor.light),
        (AppTheme.dark(), AppAccentColor.dark),
      ]) {
        final filled = theme.filledButtonTheme.style!;
        expect(filled.backgroundColor!.resolve({}), accent.accentColor);
        expect(filled.foregroundColor!.resolve({}), accent.onAccentColor);
        final elevated = theme.elevatedButtonTheme.style!;
        expect(elevated.backgroundColor!.resolve({}), accent.accentColor);
        expect(elevated.backgroundColor!.resolve({WidgetState.pressed}),
            accent.accentPressedColor);
        expect(elevated.backgroundColor!.resolve({WidgetState.disabled}),
            accent.accentDisabledColor);
        expect(theme.navigationBarTheme.indicatorColor,
            accent.accentContainerColor);
        expect(theme.switchTheme.trackColor!.resolve({WidgetState.selected}),
            accent.accentControlColor);
        expect(theme.floatingActionButtonTheme.backgroundColor,
            accent.accentColor);
        // اللون الأساسي للهوية لم يُستبدل.
        expect(
            theme.colorScheme.primary,
            theme.brightness == Brightness.dark
                ? AppColors.oliveLight
                : AppColors.olive);
      }
      expect(AppAccentColor.base, const Color(0xFFFFD369));
    });

    test('semantic status colors are unchanged', () {
      expect(AppColors.error, const Color(0xFFB84A4A));
      expect(AppColors.warning, const Color(0xFF9A6414));
      expect(AppColors.success, const Color(0xFF3A7D5C));
      expect(AppColors.errorOnDark, const Color(0xFFF08A8A));
      expect(AppColors.warningOnDark, const Color(0xFFE8B464));
      expect(AppColors.successOnDark, const Color(0xFF7CC9A0));
      expect(AppTheme.light().colorScheme.error, AppColors.error);
    });

    test('WCAG contrast of accent pairs', () {
      const light = AppAccentColor.light;
      const dark = AppAccentColor.dark;
      // نص فوق التعبئة (AA نص عادي).
      expect(_contrast(light.onAccentColor, light.accentColor),
          greaterThanOrEqualTo(4.5));
      // نص/أيقونة الإبراز فوق الخلفيات.
      expect(_contrast(light.accentForegroundColor, AppColors.lightCard),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(light.accentForegroundColor, AppColors.lightBackground),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(dark.accentForegroundColor, AppColors.darkBackground),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(dark.accentForegroundColor, AppColors.darkCard),
          greaterThanOrEqualTo(4.5));
      // الأيقونة المختارة فوق مؤشر التنقل (≥ 3:1 لغير النص).
      expect(_contrast(light.accentForegroundColor, light.accentContainerColor),
          greaterThanOrEqualTo(3));
      expect(_contrast(dark.accentForegroundColor, dark.accentContainerColor),
          greaterThanOrEqualTo(3));
      // عناصر التحكم المختارة مقابل السطح، ورمزها فوقها.
      expect(_contrast(light.accentControlColor, AppColors.lightCard),
          greaterThanOrEqualTo(3));
      expect(_contrast(light.onAccentControlColor, light.accentControlColor),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(dark.accentControlColor, AppColors.darkCard),
          greaterThanOrEqualTo(3));
      expect(_contrast(dark.onAccentControlColor, dark.accentControlColor),
          greaterThanOrEqualTo(4.5));
    });
  });

  testWidgets('Faults and Health open from Tools, and back returns to Tools',
      (tester) async {
    final (controller, remote) = await setup(tester);
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('الأدوات')));
    await frames(tester);
    for (final (id, screen) in [
      (AppToolIds.faults, FaultsScreen),
      (AppToolIds.health, HealthScreen),
    ]) {
      await tester.tap(find.byKey(ValueKey('tool-grid-item:$id')));
      await frames(tester);
      expect(find.byType(screen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await frames(tester);
      expect(find.byType(screen), findsNothing);
      expect(navBar(tester).selectedIndex, kToolsTabIndex);
    }
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  testWidgets(
      'driving mode is built on its first visit only, and back goes Home',
      (tester) async {
    final (controller, remote) = await setup(tester);
    expect(find.byType(VirtualGarageScreen, skipOffstage: false), findsNothing);
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('وضع القيادة')));
    await frames(tester);
    expect(find.byType(VirtualGarageScreen), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(navBar(tester).selectedIndex, kHomeTabIndex);
    // يبقى حياً مخفياً: لا يضيع تعديل لم يُحفظ.
    expect(
        find.byType(VirtualGarageScreen, skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets(
        'Tools start from the left in the requested order '
        '(${locale.languageCode})', (tester) async {
      final (controller, remote) = await setup(tester, locale: locale);
      final rtl = locale.languageCode == 'ar';
      await tester.tap(find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(rtl ? 'الأدوات' : 'Tools')));
      await frames(tester);
      const order = [
        'ai_assistant',
        AppToolIds.maintenanceCenter,
        'live_data',
        'vehicle_systems',
        AppToolIds.comprehensiveScan,
        'reports',
        AppToolIds.health,
        AppToolIds.trips,
        'baseline',
      ];
      final tiles = [
        for (final id in order)
          find.byKey(ValueKey('tool-grid-item:$id'), skipOffstage: false),
      ];
      expect(tester.getTopLeft(tiles.first).dx, lessThan(40));
      for (var i = 1; i < tiles.length; i++) {
        final before = tester.getTopLeft(tiles[i - 1]);
        final at = tester.getTopLeft(tiles[i]);
        // يمين السابقة في الصف نفسه، أو أول الصف التالي.
        expect(at.dy > before.dy || at.dx > before.dx, isTrue,
            reason: order[i]);
        expect(at.dy, greaterThanOrEqualTo(before.dy), reason: order[i]);
      }
      // النص داخل البلاطة باتجاه لغته.
      expect(
          Directionality.of(tester.element(find.descendant(
              of: tiles.first,
              matching: find.text(rtl ? 'اسأل AI' : 'Ask AI')))),
          rtl ? TextDirection.rtl : TextDirection.ltr);
      expect(tester.takeException(), isNull);
      await teardown(tester, controller, remote);
    });
  }
}
