import 'package:drive_scope/data/trip_store.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/screens/trips_screen.dart';
import 'package:drive_scope/services/trip_log_controller.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

final DateTime t0 = DateTime.utc(2026, 11, 20, 8);
const String vehicle = 'vehicle:7';

Widget host(TripLogController controller) => MaterialApp(
      theme: AppTheme.light(),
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
      home: TripsScreen(controller: controller, vehicleLabel: 'تويوتا كامري'),
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('بلا مركبة تظهر حالة "لم تُختر مركبة" وحدود التسجيل',
      (tester) async {
    final controller = TripLogController(store: TripStore());
    await controller.load(null);
    await tester.pumpWidget(host(controller));
    await tester.pump();

    expect(find.text('سجل الرحلات'), findsOneWidget);
    expect(find.text('لم تُختر مركبة'), findsOneWidget);
    // شرح التسجيل انتقل من أسفل الصفحة إلى زر المعلومات في الشريط.
    expect(find.textContaining('يبدأ التسجيل تلقائياً'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('page-info:trips')));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الرحلات'), findsOneWidget);
    expect(find.textContaining('يبدأ التسجيل تلقائياً عند اتصال الهاتف'),
        findsOneWidget);
    controller.dispose();
  });

  testWidgets('رحلة انقطع اتصالها تظهر مكتملة بلا شرح فوق القراءات', (tester) async {
    final store = TripStore();
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await store.saveTrip(TripSummary(
      id: 'p1',
      vehicleId: vehicle,
      startedAt: t0,
      endedAt: t0.add(const Duration(minutes: 10)),
      endReason: TripEndReason.connectionLost,
      durationSeconds: 600,
      distanceKm: 4.2,
      distanceCoverageRatio: 0.8,
      maxSpeedKph: 70,
      averageSpeedKph: 30,
      fuelEstimateL: 0.3,
      fuelEstimateMethod: TripMethods.mafStoichGasoline,
      fuelCoverageRatio: 0.8,
      sampleCount: 100,
      gapCount: 1,
      coverageRatio: 0.8,
      completeness: TripCompleteness.partial,
      completenessReasons: const ['انتهى التسجيل: انقطع الاتصال بالجهاز.'],
    ));
    final controller = TripLogController(store: store);
    await controller.load(vehicle);
    await tester.pumpWidget(host(controller));
    await tester.pump();

    expect(find.text('رحلة مكتملة'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('رحلة جزئية'), findsNothing);
    expect(find.textContaining('انتهى التسجيل'), findsNothing);
    expect(find.text('لا توجد رحلة جارية'), findsOneWidget);
    expect(find.text('تسجيل تلقائي للرحلات'), findsNothing);
    expect(find.byType(Switch), findsNothing);

    await tester.tap(find.text('رحلة مكتملة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('انتهى التسجيل'), findsNothing);
    expect(
        find.text(TripCompleteness.complete.explanation), findsNothing);
    expect(find.text('الوقت'), findsOneWidget);
    expect(find.text('الوقود المستهلك'), findsOneWidget);
    expect(find.text('غير متاح'), findsWidgets);
    expect(find.text('تقدير'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('بطاقة الرحلة الجارية وإنهاؤها', (tester) async {
    final controller = TripLogController(store: TripStore(), clock: () => t0);
    await controller.load(vehicle);
    await tester.pumpWidget(host(controller));
    await tester.pump();
    expect(find.text('لا توجد رحلات بعد'), findsOneWidget);

    await tester.tap(find.text('بدء رحلة يدوياً'));
    await tester.pump();
    expect(find.text('جارٍ تسجيل رحلة'), findsOneWidget);

    for (var s = 0; s <= 5; s++) {
      controller.onLiveSample(LiveSample(
        at: t0.add(Duration(seconds: s)),
        values: <String, num>{
          HealthSensorKeys.speed: 72,
          HealthSensorKeys.rpm: 2000,
        },
      ));
    }
    await tester.pump();
    expect(find.text('72 كم/س'), findsOneWidget);

    final stopped = controller.stopTrip();
    await tester.pump();
    expect((await stopped)!.completeness, TripCompleteness.insufficient);
    await tester.pump();
    expect(find.text('جارٍ تسجيل رحلة'), findsNothing);
    expect(find.text('بيانات غير كافية'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
