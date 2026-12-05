import 'package:drive_scope/data/maintenance_plan_store.dart';
import 'package:drive_scope/models/maintenance_plan.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/screens/maintenance_center_screen.dart';
import 'package:drive_scope/services/maintenance_center_controller.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  final now = DateTime.utc(2026, 12, 1, 10);

  Widget app(MaintenanceCenterController controller,
      {List<MaintenanceRecord> history = const []}) {
    return MaterialApp(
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
      home: MaintenanceCenterScreen(
        controller: controller,
        history: history,
        vehicleLabel: 'تويوتا كامري 2020',
      ),
    );
  }

  testWidgets('بدون مركبة تظهر حالة فراغ', (tester) async {
    final controller = MaintenanceCenterController(
      store: MaintenancePlanStore(),
      clock: () => now,
    );
    await tester.pumpWidget(app(controller));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد مركبة محددة'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('خطة فارغة ثم إضافة البنود الافتراضية بعد التأكيد',
      (tester) async {
    final controller = MaintenanceCenterController(
      store: MaintenancePlanStore(),
      clock: () => now,
    );
    await tester.runAsync(() => controller.load('vehicle:42'));
    await tester.pumpWidget(app(controller));
    await tester.pumpAndSettle();

    expect(find.text('لا توجد خطة صيانة بعد'), findsOneWidget);
    expect(find.text('لا توجد سجلات صيانة بعد'), findsOneWidget);

    await tester.tap(find.text('إضافة البنود الافتراضية العامة'));
    await tester.pumpAndSettle();
    expect(find.text('إضافة البنود الافتراضية العامة؟'), findsOneWidget);
    await tester.tap(find.text('إضافة وتعديلها لاحقاً'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(controller.items, hasLength(MaintenanceCategory.defaultSet.length));
    expect(find.text('جدول الصيانة الكامل'), findsOneWidget);
    expect(find.text('بيانات غير كافية'), findsWidgets);
    controller.dispose();
  });

  testWidgets('يعرض العداد والمتأخر والتقدم وسجل الصيانة', (tester) async {
    final controller = MaintenanceCenterController(
      store: MaintenancePlanStore(),
      clock: () => now,
    );
    await tester.runAsync(() async {
      await controller.load('vehicle:42');
      await controller.recordOdometer(OdometerReading(
        km: 103500,
        source: OdometerSource.ecu,
        recordedAt: now,
      ));
      await controller.addItem(const MaintenancePlanItem(
        id: 'oil',
        vehicleId: '',
        category: MaintenanceCategory.engineOil,
        intervalKm: 5000,
        lastServiceKm: 100000,
      ));
      await controller.addItem(const MaintenancePlanItem(
        id: 'filter',
        vehicleId: '',
        category: MaintenanceCategory.oilFilter,
        intervalKm: 5000,
        lastServiceKm: 95000,
      ));
    });

    final history = [
      MaintenanceRecord(
        id: 'm1',
        vehicleId: 'vehicle:42',
        type: MaintenanceType.maintenance,
        title: 'تغيير زيت المحرك',
        performedAt: DateTime.utc(2026, 6, 1, 9),
        createdAt: DateTime.utc(2026, 6, 1, 9),
        odometerKm: 100000,
      ),
    ];
    await tester.pumpWidget(app(controller, history: history));
    await tester.pumpAndSettle();

    expect(find.text('103,500 كم'), findsOneWidget);
    expect(find.text(OdometerSource.ecu.label), findsOneWidget);
    expect(find.text('مستحق أو متأخر'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsWidgets);

    await tester.scrollUntilVisible(find.text('تغيير زيت المحرك'), 300);
    expect(find.text('تغيير زيت المحرك'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('الحوارات تُفتح وتعمل: إضافة بند، تسجيل صيانة، تحديث العداد',
      (tester) async {
    final logged = <String>[];
    final controller = MaintenanceCenterController(
      store: MaintenancePlanStore(),
      clock: () => now,
      onServiceLogged: (item, km, at, notes) async => logged.add(item.id),
    );
    await tester.runAsync(() async {
      await controller.load('vehicle:42');
      await controller.recordOdometer(OdometerReading(
        km: 103500,
        source: OdometerSource.ecu,
        recordedAt: now,
      ));
    });
    await tester.pumpWidget(app(controller));
    await tester.pumpAndSettle();

    // إضافة بند عبر الحوار (الفئة الأولى المتاحة بقيمها المقترحة).
    await tester.tap(find.byTooltip('إضافة بند صيانة'));
    await tester.pumpAndSettle();
    expect(find.text('إضافة بند صيانة'), findsWidgets);
    await tester.enterText(
        find.widgetWithText(TextField, 'عداد آخر صيانة'), '100000');
    await tester.tap(find.text('حفظ'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(controller.items, hasLength(1));
    expect(controller.items.single.category, MaintenanceCategory.engineOil);
    expect(controller.items.single.lastServiceKm, 100000);
    expect(controller.statuses.single.remainingKm, 1500);

    // تسجيل الصيانة بالقيمة المعبّأة من العداد.
    // شريط ملخص الحالة أعلى الخطة يدفع البطاقة للأسفل: نمرّر إليها أولاً.
    await tester.ensureVisible(find.text('تسجيل صيانة').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل صيانة').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('مُعبّأة من آخر قراءة'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'تسجيل'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(logged, [controller.items.single.id]);
    expect(controller.items.single.lastServiceKm, 103500);
    expect(
        controller.items.single.lastServiceOdometerSource, OdometerSource.ecu);

    // تحديث العداد يدوياً (بطاقة العداد في أعلى القائمة).
    await tester.scrollUntilVisible(find.text('تحديث يدوي'), -300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديث يدوي'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '١٠٤٠٠٠');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(controller.currentOdometer?.km, 104000);
    expect(controller.currentOdometerSource, OdometerSource.manual);
    controller.dispose();
  });
}
