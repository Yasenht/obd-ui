import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/device_management_screen.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// يفتح «عرض المزيد» في بطاقة المركبة (السنة والهيكل والمواصفات والسجلات).
Future<void> _openCardDetails(WidgetTester tester) async {
  final more = find.byKey(const ValueKey('vehicle-card-more'));
  // وسط الشاشة: بعيداً عن شريط التطبيق العلوي.
  await Scrollable.ensureVisible(tester.element(more), alignment: .5);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(
      find.descendant(of: more, matching: find.byType(InkWell)).first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  RemoteHealthRecordRepository emptyRepository() =>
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

  Future<void> pumpHome(WidgetTester tester, AppController controller,
      {ThemeMode mode = ThemeMode.light}) async {
    await tester.pumpWidget(AppScope(
      controller: controller,
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const MainShell(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 700));
  }

  Vehicle camry() {
    final now = DateTime.utc(2026);
    return Vehicle(
      id: 'veh_1',
      vin: '4T1BF1FK5CU123456',
      vehicleName: 'سيارة العائلة',
      make: 'Toyota',
      model: 'Camry',
      year: 2019,
      createdAt: now,
      updatedAt: now,
    );
  }

  testWidgets('removed sections are gone; connect button reaches the device',
      (tester) async {
    final controller = AppController();
    await pumpHome(tester, controller);

    // بطاقة الترحيب المدمجة: عنوان + شرح + زر «الاتصال بالجهاز».
    expect(find.text('مرحباً بك في DriveScope'), findsOneWidget);
    expect(find.text('صِل جهاز التشخيص لقراءة بيانات مركبتك.'), findsOneWidget);
    expect(
        find.widgetWithText(FilledButton, 'الاتصال بالجهاز'), findsOneWidget);

    // قسم الاتصال بالبلوتوث.
    expect(find.text('الاتصال بجهاز التشخيص'), findsNothing);
    expect(find.text('البحث عن الأجهزة القريبة'), findsNothing);
    // قسم البيانات الحية (أداة «البيانات الحية» في الأدوات تبقى).
    expect(find.text('القراءة الحية عبر BLE'), findsNothing);
    expect(
        find.text('قراءة مباشرة من الجهاز عبر BLE (كل 5 ثوانٍ)'), findsNothing);
    // قسم الفحص السريع، ولا زر للصفحة المؤقتة المحذوفة.
    expect(find.text('الفحص السريع'), findsNothing);
    expect(find.byTooltip('مؤقت'), findsNothing);

    // بلا مركبة: حالة فارغة واضحة مع زر الاختيار.
    expect(find.text('لم يتم اختيار مركبة'), findsOneWidget);
    expect(find.byTooltip('اختيار مركبة'), findsOneWidget);

    // بلا جهاز معروف: «الاتصال بالجهاز» يفتح إدارة الجهاز (سير الاقتران).
    await tester.tap(find.widgetWithText(FilledButton, 'الاتصال بالجهاز'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(DeviceManagementScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(DeviceManagementScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // ورابط «إدارة الأجهزة» يفتحها أيضاً.
    await tester.tap(find.text('إدارة الأجهزة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(DeviceManagementScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('vehicle card shows header, image, year, VIN and odometer source',
      (tester) async {
    final repository = emptyRepository();
    final controller = AppController(remoteHealthRepository: repository);
    controller.selectVehicle(camry());
    await pumpHome(tester, controller);

    // الهوية فوق الصورة: الاسم المخصص بارز + الشركة والموديل تحته.
    expect(find.text('سيارة العائلة'), findsOneWidget);
    expect(find.text('Toyota Camry'), findsOneWidget);
    // زرّا الصورة: تبديل المركبة وتعديل الصورة.
    expect(find.byTooltip('تغيير المركبة'), findsOneWidget);
    expect(find.byTooltip('تعديل صورة المركبة'), findsOneWidget);
    // المعلومات: العداد ظاهر والباقي خلف «عرض المزيد».
    expect(find.text('2019'), findsNothing);
    await _openCardDetails(tester);
    expect(find.text('2019'), findsOneWidget);
    expect(find.text('4T1BF1FK5CU123456'), findsOneWidget);
    expect(find.byTooltip('نسخ رقم الهيكل'), findsOneWidget);
    // لا قراءة عداد بعد: لا قيمة مختلقة.
    expect(find.text('غير متوفر • أضف قراءة'), findsOneWidget);

    // قراءة من ECU.
    await tester.runAsync(() async {
      await controller.maintenanceCenter.load('vehicle:veh_1');
      await controller.maintenanceCenter.recordOdometer(OdometerReading(
        km: 123456,
        source: OdometerSource.ecu,
        recordedAt: DateTime.utc(2026, 3, 1),
      ));
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('123,456 كم'), findsOneWidget);
    expect(find.text('ECU'), findsOneWidget);

    // قراءة يدوية لاحقة تُميَّز بمصدرها.
    await tester.runAsync(() => controller.maintenanceCenter.recordOdometer(
          OdometerReading(
            km: 124000,
            source: OdometerSource.manual,
            recordedAt: DateTime.utc(2026, 3, 5),
          ),
        ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('124,000 كم'), findsOneWidget);
    expect(find.text('يدوي'), findsOneWidget);

    // التقدير يظهر بعلامة «≈» وشارة «تقديري».
    await tester.runAsync(() => controller.maintenanceCenter.recordOdometer(
          OdometerReading(
            km: 125500,
            source: OdometerSource.estimated,
            recordedAt: DateTime.utc(2026, 3, 9),
          ),
        ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('≈ 125,500 كم'), findsOneWidget);
    expect(find.text('تقديري'), findsOneWidget);

    // اختصار سجل الصحة ما زال متاحاً.
    expect(find.text('سجل الصحة'), findsOneWidget);
    expect(find.text('سجل التشخيص'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    controller.dispose();
    repository.dispose();
  });

  testWidgets('vehicle card renders in dark mode and on a narrow phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = emptyRepository();
    final controller = AppController(remoteHealthRepository: repository);
    controller.selectVehicle(camry());
    await pumpHome(tester, controller, mode: ThemeMode.dark);

    expect(tester.takeException(), isNull);
    expect(find.text('Toyota Camry'), findsOneWidget);
    await _openCardDetails(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('4T1BF1FK5CU123456'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    controller.dispose();
    repository.dispose();
  });

  testWidgets('unsupported legacy selection can still be cleared from home',
      (tester) async {
    final controller = AppController();
    await controller.setVehicle(make: 'Toyota');
    // 1993: ما قبل OBD-II (قاعدة الدعم تبدأ من 1996 منذ إصلاح DS-02).
    await controller.setVehicle(model: 'Corolla', year: 1993);
    expect(controller.vehicleUnsupported, isTrue);
    await pumpHome(tester, controller);

    expect(find.text('المركبة المختارة غير مدعومة للفحص'), findsOneWidget);
    await tester.tap(find.text('مسح الاختيار'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(controller.vehicleUnsupported, isFalse);
    expect(find.text('المركبة المختارة غير مدعومة للفحص'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
      'add-vehicle form: VIN and odometer read buttons explain failures; '
      'odometer can be typed manually', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final controller = AppController();
    await pumpHome(tester, controller);

    await tester.tap(find.text('اختيار أو إضافة مركبة'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('إضافة مركبة جديدة'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // VIN: the phone is not connected to the device -> a specific reason,
    // not the old generic "could not read" text.
    await tester.tap(find.text('قراءة VIN من الجهاز'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('غير متصل بجهاز التشخيص عبر البلوتوث'),
        findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // odometer: new optional field + read button
    final odometer = find.byKey(const ValueKey('registration-odometer'));
    await tester.ensureVisible(odometer);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('عداد المسافة (اختياري)'), findsOneWidget);
    final readButton = find.byKey(const ValueKey('registration-read-odometer'));
    expect(readButton, findsOneWidget);
    await tester.tap(readButton);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('أو أدخل قراءة العداد يدوياً'), findsOneWidget);

    // manual entry (Arabic-Indic digits are accepted)
    await tester.enterText(odometer, '١٨٥٠٠٠');
    await tester.pump();
    expect(find.text('١٨٥٠٠٠'), findsOneWidget);
    expect(parseLocalizedNumber('١٨٥٠٠٠'), 185000);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    controller.dispose();
  });
}
