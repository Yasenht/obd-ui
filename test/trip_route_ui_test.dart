import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/trip_route_storage.dart';
import 'package:drive_scope/data/trip_store.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/trip_location.dart';
import 'package:drive_scope/screens/baseline_screen.dart';
import 'package:drive_scope/screens/health_screen.dart';
import 'package:drive_scope/screens/home_widgets/vehicle_overview.dart'
    show buildNotificationsScreen;
import 'package:drive_scope/screens/live_data_screen.dart';
import 'package:drive_scope/screens/maintenance_center_screen.dart';
import 'package:drive_scope/screens/monitoring_settings_screen.dart';
import 'package:drive_scope/screens/reports_center_screen.dart';
import 'package:drive_scope/screens/sync_status_screen.dart';
import 'package:drive_scope/screens/trip_details_cards.dart';
import 'package:drive_scope/screens/trip_route_screen.dart';
import 'package:drive_scope/screens/trips_screen.dart';
import 'package:drive_scope/screens/vehicle_systems_screen.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/page_information.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

const car = 'vehicle:7';
final t0 = DateTime.utc(2026, 12, 1, 8);

TripLocationPoint pt(int seconds, double lat, double lng) => TripLocationPoint(
    at: t0.add(Duration(seconds: seconds)), latitude: lat, longitude: lng);

/// مسار شرقاً ثم شمالاً، مع انقطاع قبل آخره (بيانات اختبار).
TripRoute sampleRoute({bool gap = true}) => TripRoute([
      pt(0, 20.000, 10.000),
      pt(5, 20.000, 10.001),
      pt(10, 20.000, 10.002),
      pt(15, 20.001, 10.002),
      pt(gap ? 200 : 20, gap ? 20.012 : 20.002, 10.002),
      pt(gap ? 205 : 25, gap ? 20.013 : 20.003, 10.002),
    ]);

TripSummary trip({
  TripRouteInfo? route,
  String id = 'trip-1',
  double? fuelUsed,
  double? fuelStart,
  double? fuelEnd,
  bool refuel = false,
  TripEndReason reason = TripEndReason.engineOff,
  TripCompleteness completeness = TripCompleteness.complete,
}) =>
    TripSummary(
      id: id,
      vehicleId: car,
      startedAt: t0,
      endedAt: t0.add(const Duration(minutes: 40)),
      durationSeconds: 2400,
      distanceKm: 35.7,
      distanceCoverageRatio: .95,
      averageSpeedKph: 53.6,
      maxSpeedKph: 96,
      odometerStartKm: 129204,
      odometerStartSource: 'manual',
      odometerEndKm: 129239.7,
      odometerEndSource: 'estimated',
      fuelUsedL: fuelUsed,
      fuelCoverageRatio: fuelUsed == null ? null : .95,
      fuelStartPct: fuelStart,
      fuelEndPct: fuelEnd,
      refuelDetected: refuel,
      route: route,
      gpsNote: TripMethods.gpsNotRecordedNote,
      endReason: reason,
      completeness: completeness,
    );

Widget app(
  Widget home, {
  AppController? controller,
  bool english = false,
  ThemeMode mode = ThemeMode.light,
  double textScale = 1,
  bool reduced = false,
}) {
  final material = MaterialApp(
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
          textScaler: TextScaler.linear(textScale), disableAnimations: reduced),
      child: Directionality(
        textDirection: english ? TextDirection.ltr : TextDirection.rtl,
        child: child!,
      ),
    ),
    home: home,
  );
  return controller == null
      ? material
      : AppScope(controller: controller, child: material);
}

AppController newController(MemoryTripRouteStorage routes) => AppController(
      tripRouteStorage: routes,
      remoteHealthRepository: RemoteHealthRecordRepository(
          client: MockClient((_) async => http.Response(
              jsonEncode({
                'status': true,
                'data': {'results': []}
              }),
              200))),
    );

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> finish(WidgetTester tester, [AppController? controller]) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 11));
  controller?.dispose();
}

void main() {
  setUpAll(() => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('TripRouteProjection', () {
    test('الشرق يميناً والشمال للأعلى، وكل النقاط داخل الشاشة', () {
      const size = Size(390, 600);
      final route = sampleRoute();
      final projection = TripRouteProjection(route, size);
      final first = projection.project(route.points[0]);
      expect(projection.project(route.points[2]).dx, greaterThan(first.dx));
      expect(projection.project(route.points.last).dy, lessThan(first.dy));
      for (final point in route.points) {
        expect(
            (Offset.zero & size).contains(projection.project(point)), isTrue);
      }
    });

    test('المقياس موحّد ويطابق المسافة على الأرض', () {
      final route = sampleRoute();
      final projection = TripRouteProjection(route, const Size(390, 600));
      final a = route.points.first, b = route.points.last;
      final pixels = (projection.project(a) - projection.project(b)).distance;
      expect(pixels * projection.metersPerPixel,
          closeTo(a.distanceTo(b), a.distanceTo(b) * .01));
    });

    test('مسار قصير جداً لا يُكبَّر بإفراط', () {
      final projection = TripRouteProjection(
          TripRoute([pt(0, 20, 10), pt(5, 20.00005, 10)]),
          const Size(390, 600));
      expect(projection.metersPerPixel, greaterThan(.3));
    });

    test('رقم المقياس 1/2/5', () {
      expect(niceScaleMeters(7), 5);
      expect(niceScaleMeters(130), 100);
      expect(niceScaleMeters(2500), 2000);
      expect(niceScaleMeters(0), 0);
    });
  });

  group('TripRouteScreen', () {
    testWidgets('البداية والنهاية والمسافة والانقطاع وزر المعلومات',
        (tester) async {
      await tester
          .pumpWidget(app(TripRouteScreen(trip: trip(), route: sampleRoute())));
      await settle(tester);
      expect(find.text('البداية'), findsOneWidget);
      expect(find.text('النهاية'), findsOneWidget);
      expect(find.text('35.7 كم'), findsOneWidget);
      expect(find.textContaining('المسار غير مكتمل'), findsOneWidget);
      // البداية غرب النهاية: إحداثيات مطلقة لا تنعكس بالعربية.
      final start = tester.getTopLeft(find.byType(TripStartMarker));
      final end = tester.getTopLeft(find.byType(TripEndMarker));
      expect(start.dx, lessThan(end.dx));
      await tester.tap(find.byKey(const ValueKey('page-info:tripRoute')));
      await settle(tester);
      expect(find.text('خريطة الشوارع'), findsOneWidget);
      expect(find.textContaining('openstreetmap.org/copyright'),
          findsOneWidget);
      await finish(tester);
    });

    for (final reduced in [false, true]) {
      testWidgets(
          'السحب ثم «عرض المسار كاملاً»${reduced ? ' (تقليل الحركة)' : ''}',
          (tester) async {
        await tester.pumpWidget(app(
            TripRouteScreen(trip: trip(), route: sampleRoute(gap: false)),
            reduced: reduced));
        await settle(tester);
        final dot = find.descendant(
            of: find.byType(TripStartMarker),
            matching: find.byIcon(Icons.trip_origin_rounded));
        final before = tester.getCenter(dot);
        await tester.drag(find.byType(InteractiveViewer), const Offset(60, 80));
        await settle(tester);
        expect((tester.getCenter(dot) - before).distance, greaterThan(40));
        await tester.tap(find.byKey(const ValueKey('fit-trip-route')));
        await settle(tester);
        expect((tester.getCenter(dot) - before).distance, lessThan(1));
        expect(find.textContaining('غير مكتمل'), findsNothing);
        await finish(tester);
      });
    }

    for (final (name, route) in [
      // البداية أسفل اليمين (حيث زر العرض الكامل)، والنهاية أعلى اليسار.
      ('طرفان متقابلان', TripRoute([pt(0, 20, 10.02), pt(60, 20.02, 10.01)])),
      // رحلة عادت إلى بدايتها.
      (
        'ذهاب وعودة',
        TripRoute([
          pt(0, 20, 10),
          pt(60, 20.01, 10.01),
          pt(120, 20.00001, 10.00001),
        ])
      ),
    ]) {
      testWidgets('العلامات داخل الخريطة وبعيدة عن الزر: $name',
          (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester
            .pumpWidget(app(TripRouteScreen(trip: trip(), route: route)));
        await settle(tester);
        final map = tester.getRect(find.byType(TripRouteMap));
        final fit =
            tester.getRect(find.byKey(const ValueKey('fit-trip-route')));
        final labels = [
          for (final text in ['البداية', 'النهاية'])
            tester.getRect(find.text(text)),
        ];
        for (final rect in labels) {
          expect(map.contains(rect.topLeft), isTrue, reason: '$rect');
          expect(map.contains(rect.bottomRight), isTrue, reason: '$rect');
          expect(rect.overlaps(fit), isFalse);
        }
        for (final icon in [Icons.trip_origin_rounded, Icons.flag_rounded]) {
          expect(tester.getRect(find.byIcon(icon)).overlaps(fit), isFalse);
        }
        expect(labels[0].overlaps(labels[1]), isFalse);
        await finish(tester);
      });
    }

    testWidgets('مسار محذوف أو ناقص: حالة واضحة', (tester) async {
      final controller = newController(MemoryTripRouteStorage());
      await tester.pumpWidget(
          app(TripRouteScreen(trip: trip()), controller: controller));
      await settle(tester);
      expect(find.text('لا مسار لهذه الرحلة'), findsOneWidget);
      expect(find.byType(TripRouteMap), findsNothing);
      await finish(tester, controller);
    });

    for (final english in [false, true]) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('بلا تجاوز: ${english ? 'LTR' : 'RTL'} ${mode.name}',
            (tester) async {
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          for (final (size, scale) in const [
            (Size(320, 640), 1.0),
            (Size(390, 844), 1.6),
            (Size(1024, 768), 1.0),
          ]) {
            tester.view.physicalSize = size;
            await tester.pumpWidget(app(
                TripRouteScreen(trip: trip(), route: sampleRoute()),
                english: english,
                mode: mode,
                textScale: scale));
            await settle(tester);
            expect(find.byType(TripRouteMap), findsOneWidget);
            expect(tester.takeException(), isNull, reason: '$size x$scale');
            await finish(tester);
          }
        });
      }
    }
  });

  group('تفاصيل الرحلة', () {
    Future<void> open(WidgetTester tester, TripSummary value,
        {AppController? controller}) async {
      tester.view.physicalSize = const Size(1200, 5200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
                onPressed: () => showTripDetails(context, value),
                child: const Text('open')),
          ),
        ),
        controller: controller,
      ));
      await tester.tap(find.text('open'));
      await settle(tester);
    }

    testWidgets('العداد والوقود واكتمال البيانات', (tester) async {
      final controller = newController(MemoryTripRouteStorage());
      await open(
          tester,
          trip(
            fuelUsed: 3,
            fuelStart: 65,
            fuelEnd: 60,
            route: const TripRouteInfo(pointCount: 40, gapCount: 1),
            reason: TripEndReason.connectionLost,
            completeness: TripCompleteness.partial,
          ),
          controller: controller);
      expect(find.byType(TripSummaryCard), findsOneWidget);
      expect(find.text('129204.0 كم'), findsOneWidget);
      expect(find.text('129239.7 كم'), findsOneWidget);
      expect(find.text('65%'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      expect(find.text('3.00 ل'), findsOneWidget);
      expect(find.text('8.4 ل/100 كم'), findsOneWidget);
      expect(find.text('حُفظ جزئياً'), findsOneWidget);
      expect(find.text('انقطع الاتصال بالجهاز'), findsWidgets);
      expect(find.text('غير مكتمل'), findsOneWidget);
      expect(find.text('محسوب من قراءات المركبة'), findsOneWidget);
      expect(find.text('متزامنة'), findsOneWidget);
      expect(
          tester
              .widget<FilledButton>(
                  find.byKey(const ValueKey('view-trip-route')))
              .onPressed,
          isNotNull);
      expect(tester.takeException(), isNull);
      await finish(tester, controller);
    });

    testWidgets('بلا مسار ولا وقود: حالات واضحة وزر معطّل', (tester) async {
      await open(tester, trip());
      expect(
          tester
              .widget<FilledButton>(
                  find.byKey(const ValueKey('view-trip-route')))
              .onPressed,
          isNull);
      expect(find.text(TripMethods.gpsNotRecordedNote), findsOneWidget);
      expect(find.text('غير مسجّل'), findsOneWidget);
      expect(find.text('غير متوفر'), findsOneWidget);
      expect(find.text('لم تُبلغ المركبة عن مستوى الخزان.'), findsNWidgets(2));
      await finish(tester);
    });

    testWidgets('«عرض المسار» يفتح مسار الرحلة نفسها', (tester) async {
      final routes = MemoryTripRouteStorage();
      await routes.append(car, 'trip-1', sampleRoute().points);
      await routes.append(car, 'trip-2', [pt(0, 1, 1)]);
      final controller = newController(routes);
      await open(
          tester, trip(route: const TripRouteInfo(pointCount: 6, gapCount: 1)),
          controller: controller);
      await tester.tap(find.byKey(const ValueKey('view-trip-route')));
      await settle(tester);
      expect(find.byType(TripRouteScreen), findsOneWidget);
      expect(
          tester
              .widget<TripRouteMap>(find.byType(TripRouteMap))
              .route
              .points
              .length,
          6);
      await finish(tester, controller);
    });

    testWidgets('تعبئة وقود أثناء الرحلة تُذكر', (tester) async {
      await open(tester, trip(fuelStart: 20, fuelEnd: 90, refuel: true));
      expect(find.textContaining('تعبئة وقود'), findsOneWidget);
      await finish(tester);
    });
  });

  group('موافقة تسجيل المسار', () {
    Future<AppController> pumpTrips(WidgetTester tester,
        {MemoryTripRouteStorage? routes, bool withRoute = false}) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (withRoute) {
        await TripStore().saveTrip(
            trip(route: const TripRouteInfo(pointCount: 6, gapCount: 0)));
      }
      final controller = newController(routes ?? MemoryTripRouteStorage());
      await controller.tripRoutes.load();
      await controller.tripLog.load(car);
      await tester.pumpWidget(app(TripsScreen(controller: controller.tripLog),
          controller: controller));
      await settle(tester);
      return controller;
    }

    testWidgets('متوقف افتراضياً، والتفعيل يتطلب موافقة', (tester) async {
      final controller = await pumpTrips(tester);
      expect(controller.tripRoutes.enabled, isFalse);
      await tester.tap(find.byKey(const ValueKey('trip-route-switch')));
      await settle(tester);
      expect(find.textContaining('ولا يُرسل إلى الخادم'), findsOneWidget);
      await tester.tap(find.text('ليس الآن'));
      await settle(tester);
      expect(controller.tripRoutes.enabled, isFalse);
      await tester.tap(find.byKey(const ValueKey('trip-route-switch')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('trip-route-consent')));
      await settle(tester);
      expect(controller.tripRoutes.enabled, isTrue);
      await tester.tap(find.byKey(const ValueKey('trip-route-switch')));
      await settle(tester);
      expect(controller.tripRoutes.enabled, isFalse);
      await finish(tester, controller);
    });

    testWidgets('حذف كل المسارات بتأكيد، والرحلات تبقى', (tester) async {
      final routes = MemoryTripRouteStorage();
      await routes.append(car, 'trip-1', sampleRoute().points);
      final controller =
          await pumpTrips(tester, routes: routes, withRoute: true);
      await tester.tap(find.byKey(const ValueKey('trip-route-delete-all')));
      await settle(tester);
      await tester.tap(find.text('إلغاء'));
      await settle(tester);
      expect(routes.files, isNotEmpty);
      await tester.tap(find.byKey(const ValueKey('trip-route-delete-all')));
      await settle(tester);
      await tester.tap(find.text('حذف المسارات'));
      await settle(tester);
      expect(routes.files, isEmpty);
      expect(controller.tripLog.trips, hasLength(1));
      await finish(tester, controller);
    });
  });

  group('معلومات الصفحات', () {
    test('لكل صفحة محتوى بالعربية والإنجليزية وبنفس العدد', () {
      for (final page in PageInfo.values) {
        final ar = PageOperationPolicyContent.of(page, english: false);
        final en = PageOperationPolicyContent.of(page, english: true);
        expect(ar, isNotEmpty, reason: page.name);
        expect(en.length, ar.length);
        for (var i = 0; i < ar.length; i++) {
          expect(en[i].items.length, ar[i].items.length);
          expect(en[i].title, isNot(ar[i].title));
          for (final text in en[i].items) {
            expect(RegExp(r'[؀-ۿ]').hasMatch(text), isFalse, reason: text);
          }
        }
      }
    });

    final screens = <PageInfo, Widget Function(AppController)>{
      PageInfo.baseline: (c) => BaselineScreen(controller: c.baseline),
      PageInfo.maintenance: (c) => MaintenanceCenterScreen(
          controller: c.maintenanceCenter, history: const []),
      PageInfo.health: (_) => const HealthScreen(),
      PageInfo.notifications: buildNotificationsScreen,
      PageInfo.monitoring: (_) => const MonitoringSettingsScreen(),
      PageInfo.liveData: (_) => const LiveDataScreen(),
      PageInfo.reports: (_) => const ReportsCenterScreen(),
      PageInfo.sync: (_) => const SyncStatusScreen(),
      PageInfo.vehicleSystems: (_) => const VehicleSystemsScreen(),
      PageInfo.trips: (c) => TripsScreen(controller: c.tripLog),
    };
    for (final entry in screens.entries) {
      testWidgets('${entry.key.name}: زر يسار الشريط يفتح محتوى صفحته',
          (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final controller = newController(MemoryTripRouteStorage());
        await tester
            .pumpWidget(app(entry.value(controller), controller: controller));
        await settle(tester);
        final button = find.byKey(ValueKey('page-info:${entry.key.name}'));
        expect(button, findsOneWidget);
        expect(tester.getCenter(button).dx, lessThan(195),
            reason: 'يسار الشريط بالعربية');
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        await tester.tap(button);
        await settle(tester);
        final section =
            PageOperationPolicyContent.of(entry.key, english: false).first;
        expect(find.text(section.items.first), findsWidgets);
        expect(tester.takeException(), isNull);
        await finish(tester, controller);
      });
    }

    testWidgets('محتوى طويل قابل للتمرير بخط مكبّر ووضع داكن', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(
        Scaffold(
            appBar: AppBar(actions: const [
          PageInformationButton(page: PageInfo.trips),
        ])),
        english: true,
        mode: ThemeMode.dark,
        textScale: 1.6,
      ));
      await tester.tap(find.byType(PageInformationButton));
      await settle(tester);
      await tester.drag(
          find.byType(SingleChildScrollView).last, const Offset(0, -3000));
      await settle(tester);
      expect(find.textContaining('Deleting a trip'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  });
}
