// دوّار نظرة المركبة في الرئيسية (HOME_SCREEN_VEHICLE_OVERVIEW_CAROUSEL.md).
// جهاز BLE وهمي بمسار فيرموير v1 (ردود ثابتة) — لا عتاد حقيقي هنا.
import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/models/maintenance_plan.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/home_widgets/vehicle_overview_carousel.dart';
import 'package:drive_scope/screens/live_data_screen.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/screens/maintenance_center_screen.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/screens/home_widgets/vehicle_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// فيرموير v1: RPM/السرعة/الحرارة/البطارية بردود ثابتة.
class _LegacyDevice extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final responses = <String, String>{
    '010C\r': '41 0C 1A F8', // 1726 RPM
    '010D\r': '41 0D 00',
    '0105\r': '41 05 5A',
    'BATT\r': '12.64',
  };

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
  FirmwareInfo? get firmwareInfo => const FirmwareInfo.legacy();
  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final response = responses[command];
    if (response == null) throw StateError('NO DATA');
    return response;
  }

  @override
  Future<void> dispose() => states.close();
}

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

Vehicle _vehicle(String id, String name) {
  final now = DateTime.utc(2026);
  return Vehicle(
    id: id,
    vin: id == 'veh_a' ? 'KMHEC41BBBA229520' : '4T1BF1FK5CU123456',
    vehicleName: name,
    make: 'Hyundai',
    model: 'Sonata',
    year: 2011,
    createdAt: now,
    updatedAt: now,
  );
}

/// صفحات الدوّار نفسه (بطاقة المركبة فوقه لها صفحاتها: المجسّم والصورة).
Finder _carouselPages() => find.descendant(
    of: find.byType(VehicleOverviewCarousel), matching: find.byType(PageView));

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(AppController, _LegacyDevice, RemoteHealthRecordRepository)> setup(
    WidgetTester tester, {
    Locale locale = const Locale('ar'),
    ThemeMode mode = ThemeMode.light,
    Size size = const Size(390, 2000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final device = _LegacyDevice();
    final remote = _emptyRemote();
    final controller = AppController(
      bleService: device,
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: remote,
    )..startServices();
    controller.selectVehicle(_vehicle('veh_a', 'بوي'));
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
    return (controller, device, remote);
  }

  Future<void> teardown(WidgetTester tester, AppController controller,
      RemoteHealthRecordRepository remote) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    controller.dispose();
    remote.dispose();
  }

  /// إطارات متتالية كما على الجهاز: الصفحة تستقر، ثم تُقاس، ثم يتحرك
  /// ارتفاع الدوّار إليها (كل خطوة تحتاج إطاراً).
  Future<void> frames(WidgetTester tester, {int count = 12}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> goToPage(WidgetTester tester, int index) async {
    await tester.tap(find.byKey(ValueKey('carousel-indicator-$index')));
    await tester.pump();
    await frames(tester);
  }

  Future<void> seedMaintenance(
      WidgetTester tester, AppController controller, String vehicleKey) async {
    // مخزن الصيانة في الذاكرة (SharedPreferences الوهمي): انتظار مباشر.
    await (() async {
      final center = controller.maintenanceCenter;
      await center.load(vehicleKey);
      await center.recordOdometer(OdometerReading(
        km: 103500,
        source: OdometerSource.manual,
        recordedAt: DateTime.now().toUtc(),
      ));
      for (final item in const [
        // متأخر: 95000 + 5000 = 100000 < 103500.
        MaintenancePlanItem(
            id: 'filter',
            vehicleId: '',
            category: MaintenanceCategory.oilFilter,
            intervalKm: 5000,
            lastServiceKm: 95000),
        // قريب: يتبقى 500 كم من 10000.
        MaintenancePlanItem(
            id: 'air',
            vehicleId: '',
            category: MaintenanceCategory.airFilter,
            intervalKm: 10000,
            lastServiceKm: 94000),
        // ضمن الموعد: يتبقى 1500 كم.
        MaintenancePlanItem(
            id: 'oil',
            vehicleId: '',
            category: MaintenanceCategory.engineOil,
            intervalKm: 5000,
            lastServiceKm: 100000),
        // بلا آخر صيانة: غير معروف — لا يُعدّ سليماً.
        MaintenancePlanItem(
            id: 'cabin',
            vehicleId: '',
            category: MaintenanceCategory.cabinAirFilter,
            intervalKm: 15000),
      ]) {
        await center.addItem(item);
      }
    })();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets(
      'carousel sits below the vehicle card; three pages in order; '
      'connection details row is gone', (tester) async {
    final (controller, _, remote) = await setup(tester);

    expect(find.byType(VehicleOverviewCarousel), findsOneWidget);
    expect(tester.getTopLeft(find.byType(VehicleOverviewCarousel)).dy,
        greaterThan(tester.getBottomLeft(find.byType(VehicleHeroImage)).dy));

    // الصفحة 1: لا مفضلة بعد — حالة فارغة مع زر البيانات الحية.
    expect(find.byType(FavoriteGaugesEmptyState), findsOneWidget);
    expect(find.text('لا مقاييس مفضلة بعد'), findsOneWidget);

    // الصفحة 2: بطاقة حالة المركبة كما هي، بلا «تفاصيل الاتصال والفحص».
    await goToPage(tester, 1);
    expect(find.text('حالة المركبة'), findsWidgets);
    expect(find.text('الأعطال'), findsWidgets);
    expect(find.text('تفاصيل الاتصال والفحص'), findsNothing);

    // الصفحة 3: الصيانة.
    await goToPage(tester, 2);
    expect(find.byType(ViewMoreMaintenanceButton), findsOneWidget);
    expect(tester.takeException(), isNull);

    // السحب أفقياً (RTL: الصفحة السابقة إلى اليسار) يعود للصفحة 2.
    await tester.fling(_carouselPages(), const Offset(-300, 0), 1200);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final page = tester.widget<PageView>(_carouselPages()).controller!.page!;
    expect(page.round(), 1);
    expect(tester.takeException(), isNull);

    await teardown(tester, controller, remote);
  });

  testWidgets('empty favorites: OpenLiveDataButton opens Live Data',
      (tester) async {
    final (controller, _, remote) = await setup(tester);
    await tester.tap(find.byKey(const ValueKey('open-live-data-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LiveDataScreen), findsOneWidget);
    await teardown(tester, controller, remote);
  });

  testWidgets(
      'favorite gauges: live reading, removal, and "last reading" after '
      'disconnect (never shown as live)', (tester) async {
    final (controller, device, remote) = await setup(tester);
    await controller.toggleFavoriteLive(HealthSensorKeys.rpm);
    device.states.add(ObdConnectionStatus.connected);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(seconds: 6));

    expect(find.byType(FavoriteSensorGaugeCard), findsOneWidget);
    expect(find.text('1726'), findsWidgets);
    expect(find.text('تحديث مباشر'), findsOneWidget);
    expect(find.text('آخر قراءة'), findsNothing);

    // انقطاع: القراءة تبقى لكن معلّمة «آخر قراءة»، والحالة ليست مباشرة.
    device.states.add(ObdConnectionStatus.disconnected);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('آخر قراءة'), findsOneWidget);
    expect(find.text('تحديث مباشر'), findsNothing);
    expect(find.textContaining('لا جمع حي الآن'), findsOneWidget);

    // إزالة من المفضلة بالنجمة: تعود الحالة الفارغة تلقائياً.
    await tester.tap(find.byTooltip('إزالة من المفضلة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(FavoriteSensorGaugeCard), findsNothing);
    expect(find.byType(FavoriteGaugesEmptyState), findsOneWidget);
    expect(controller.favoriteLiveKeys, isEmpty);
    expect(tester.takeException(), isNull);

    await teardown(tester, controller, remote);
  });

  testWidgets(
      'maintenance page: categories from the Maintenance Center, unknown '
      'is not healthy, priority order, View More opens the center',
      (tester) async {
    final (controller, _, remote) = await setup(tester);
    await seedMaintenance(tester, controller, 'vehicle:veh_a');
    await goToPage(tester, 2);

    String countOf(Type summary) => tester
        .widget<Semantics>(find
            .descendant(
                of: find.byType(summary), matching: find.byType(Semantics))
            .first)
        .properties
        .label!;
    expect(countOf(OverdueMaintenanceSummary), endsWith(': 1'));
    expect(countOf(UpcomingMaintenanceSummary), endsWith(': 1'));
    expect(countOf(HealthyMaintenanceSummary), endsWith(': 1'));
    expect(find.textContaining('بلا بيانات كافية — لا تُعدّ سليمة'),
        findsOneWidget);

    // الأهم الآن: المتأخر أولاً ثم القريب.
    final cards = find.byType(MaintenanceItemCard);
    expect(cards, findsNWidgets(2));
    final first = tester.widget<MaintenanceItemCard>(cards.at(0));
    final second = tester.widget<MaintenanceItemCard>(cards.at(1));
    expect(first.status.state, MaintenanceDueState.overdue);
    expect(second.status.state, MaintenanceDueState.upcoming);
    expect(find.textContaining('متأخر 3,500 كم'), findsOneWidget);

    await tester
        .tap(find.byKey(const ValueKey('view-more-maintenance-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MaintenanceCenterScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    await teardown(tester, controller, remote);
  });

  testWidgets('vehicle switch: no stale maintenance from the previous vehicle',
      (tester) async {
    final (controller, _, remote) = await setup(tester);
    await seedMaintenance(tester, controller, 'vehicle:veh_a');
    await goToPage(tester, 2);
    expect(find.byType(MaintenanceItemCard), findsNWidgets(2));

    controller.selectVehicle(_vehicle('veh_b', 'العائلة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(MaintenanceItemCard), findsNothing);
    expect(tester.takeException(), isNull);

    await teardown(tester, controller, remote);
  });

  testWidgets('English LTR labels and dark 320pt phone render without overflow',
      (tester) async {
    final (controller, _, remote) = await setup(tester,
        locale: const Locale('en'),
        mode: ThemeMode.dark,
        size: const Size(320, 2000));
    await seedMaintenance(tester, controller, 'vehicle:veh_a');
    expect(find.text('Favorite gauges'), findsOneWidget);
    expect(find.text('Choose favorite gauges'), findsOneWidget);
    for (final page in [1, 2]) {
      await goToPage(tester, page);
      expect(tester.takeException(), isNull);
    }
    // «View More» الخاص بالصيانة (الرئيسية فيها أيضاً زر الأدوات).
    expect(
        find.descendant(
            of: find.byType(ViewMoreMaintenanceButton),
            matching: find.text('View More')),
        findsOneWidget);
    expect(find.text('Needs action'), findsOneWidget);
    expect(find.textContaining('km overdue'), findsOneWidget);
    await teardown(tester, controller, remote);
  });

  testWidgets('reduced motion: indicator jumps without page animation',
      (tester) async {
    final (controller, _, remote) = await setup(tester);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('carousel-indicator-2')));
    await tester.pump();
    final page = tester.widget<PageView>(_carouselPages()).controller!.page!;
    expect(page, 2);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  for (final (locale, size, mode) in const [
    (Locale('ar'), Size(390, 2000), ThemeMode.light),
    (Locale('ar'), Size(320, 2000), ThemeMode.dark),
    (Locale('en'), Size(320, 2000), ThemeMode.light),
  ]) {
    testWidgets(
        'switch above the cards names the pages and follows the drag '
        '(${locale.languageCode} ${size.width.toInt()})', (tester) async {
      final (controller, _, remote) =
          await setup(tester, locale: locale, size: size, mode: mode);
      final rtl = locale.languageCode == 'ar';
      final bar = find.byType(VehicleOverviewPageIndicator);
      expect(tester.getBottomLeft(bar).dy,
          lessThanOrEqualTo(tester.getTopLeft(_carouselPages()).dy));
      expect(tester.getSize(bar).height, greaterThanOrEqualTo(48));
      for (final label in rtl
          ? const ['المقاييس', 'حالة المركبة', 'الصيانة']
          : const ['Gauges', 'Status', 'Maintenance']) {
        expect(find.descendant(of: bar, matching: find.text(label)),
            findsOneWidget);
      }
      double thumb() => tester
          .getCenter(find.descendant(
              of: bar, matching: find.byType(FractionallySizedBox)))
          .dx;
      double tab(int i) =>
          tester.getCenter(find.byKey(ValueKey('carousel-indicator-$i'))).dx;

      expect(thumb(), closeTo(tab(0), 1));
      // العربية: القسم الأول يميناً.
      expect(tab(0), rtl ? greaterThan(tab(2)) : lessThan(tab(2)));

      // أثناء السحب: الكبسولة بين القسمين لا تنتظر نهايته.
      final drag =
          await tester.startGesture(tester.getCenter(_carouselPages()));
      for (var i = 0; i < 6; i++) {
        await drag.moveBy(Offset(rtl ? 25 : -25, 0));
        await tester.pump();
      }
      expect((thumb() - tab(0)).abs(), greaterThan(10));
      expect((thumb() - tab(1)).abs(), greaterThan(10));
      await drag.up();
      await frames(tester);

      await goToPage(tester, 2);
      expect(thumb(), closeTo(tab(2), 1));
      expect(tester.widget<PageView>(_carouselPages()).controller!.page, 2);
      expect(tester.takeException(), isNull);
      await teardown(tester, controller, remote);
    });
  }
}
