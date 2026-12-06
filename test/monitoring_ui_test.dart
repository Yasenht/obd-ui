import 'dart:typed_data';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/monitoring.dart';
import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/screens/monitoring_settings_screen.dart';
import 'package:drive_scope/screens/notifications_screen.dart';
import 'package:drive_scope/screens/vehicle_image_editor.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/notification_center.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:drive_scope/services/vehicle_image_processing.dart';
import 'package:drive_scope/services/vehicle_image_repository.dart';
import 'package:drive_scope/services/vehicle_image_service.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/vehicle_image_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget home) => MaterialApp(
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
      home: home,
    );

Uint8List _jpeg(int w, int h) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(20, 90, 160));
  return img.encodeJpg(image, quality: 85);
}

void main() {
  setUpAll(() async => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<NotificationCenter> seeded() async {
    final center = NotificationCenter();
    final now = DateTime.now().toUtc();
    VehicleNotification n(String id, String vehicle,
            VehicleNotificationType type, NotificationSeverity severity,
            {String? dtc, num? value, String? rec}) =>
        VehicleNotification(
          id: id,
          vehicleId: vehicle,
          type: type,
          severity: severity,
          title: 'عنوان $id',
          body: 'وصف $id',
          createdAt: now,
          dedupeKey: 'k:$id',
          origin: NotificationOrigin.local,
          conditionKey: 'c:$id',
          dtcCode: dtc,
          sensorValue: value,
          sensorUnit: value == null ? null : '°C',
          recommendation: rec,
          system: dtc == null ? null : 'نظام تبريد المحرك',
        );
    await center.postAll([
      n('crit', 'vehicle:1', VehicleNotificationType.criticalFault,
          NotificationSeverity.critical,
          dtc: 'P0217', rec: 'أوقف المركبة بأمان'),
      n('fuel', 'vehicle:1', VehicleNotificationType.lowFuel,
          NotificationSeverity.medium),
      n('temp', 'vehicle:1', VehicleNotificationType.highCoolantTemp,
          NotificationSeverity.high,
          value: 114),
      n('other', 'vehicle:2', VehicleNotificationType.maintenanceOverdue,
          NotificationSeverity.low),
    ]);
    return center;
  }

  testWidgets('critical panel stays on top until acknowledged', (tester) async {
    final center = await seeded();
    await tester.pumpWidget(_app(NotificationsScreen(
      center: center,
      vehicleId: 'vehicle:1',
      vehicleLabels: const {'vehicle:1': 'سيارة العائلة', 'vehicle:2': 'الشاحنة'},
      monitoringStatus:
          const MonitoringStatusResult(MonitoringStatus.active),
    )));
    await tester.pumpAndSettle();
    expect(find.text('تنبيه حرج نشط'), findsOneWidget);
    expect(find.text('المراقبة نشطة'), findsOneWidget);
    // تفاصيل البطاقة: الكود، النظام، القراءة، التوصية.
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('P0217'), 200, scrollable: list);
    expect(find.text('P0217'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('114 °C'), 200, scrollable: list);
    expect(find.text('114 °C'), findsOneWidget);
    await tester.drag(list, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(find.text('أوقف المركبة بأمان'), findsWidgets);
    // مركبة أخرى لا تظهر افتراضياً.
    expect(find.text('عنوان other'), findsNothing);

    await tester.tap(find.text('تم الاطلاع').first);
    await tester.pumpAndSettle();
    expect(find.text('تنبيه حرج نشط'), findsNothing);
    expect(center.activeCritical(), isEmpty);
    center.dispose();
  });

  testWidgets('filters by vehicle, severity, category and clear',
      (tester) async {
    final center = await seeded();
    await tester.pumpWidget(_app(NotificationsScreen(
      center: center,
      vehicleId: 'vehicle:1',
      vehicleLabels: const {'vehicle:1': 'سيارة العائلة', 'vehicle:2': 'الشاحنة'},
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('تصفية حسب المركبة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كل المركبات').last);
    await tester.pumpAndSettle();
    expect(find.text('عنوان other'), findsOneWidget);
    // اسم المركبة يظهر على البطاقات حين تشمل القائمة أكثر من مركبة.
    expect(find.text('الشاحنة'), findsWidgets);

    await tester.tap(find.byTooltip('تصفية حسب الفئة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الوقود').last);
    await tester.pumpAndSettle();
    expect(find.text('عنوان fuel'), findsOneWidget);
    expect(find.text('عنوان temp'), findsNothing);

    await tester.tap(find.byTooltip('مسح التصفية'));
    await tester.pumpAndSettle();
    expect(find.text('عنوان temp'), findsOneWidget);

    await tester.tap(find.byTooltip('تصفية حسب الخطورة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مرتفع').last);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5)); // إغلاق القائمة
    await tester.pumpAndSettle();
    expect(find.text('عنوان temp'), findsOneWidget);
    expect(find.text('عنوان fuel'), findsNothing);
    center.dispose();
  });

  testWidgets('monitoring settings render on a phone and save preferences',
      (tester) async {
    tester.view.physicalSize = const Size(375 * 3, 812 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final controller = AppController(
      systemNotifier: NoopSystemNotifier(),
      backgroundHost: NoopBackgroundMonitorHost(),
      vehicleImageFiles: MemoryImageFileStore(),
    );
    await controller.monitoringSettings.load();
    await tester.pumpWidget(AppScope(
        controller: controller, child: _app(const MonitoringSettingsScreen())));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('فحص الأعطال كل 60 ثانية'), findsOneWidget);
    expect(find.text('البلوتوث غير متصل'), findsOneWidget);

    await tester.tap(find.text('فحص الأعطال كل 60 ثانية'));
    await tester.pumpAndSettle();
    expect(controller.monitoringSettings.preferences.autoDtcScan, isFalse);

    await tester.scrollUntilVisible(find.text('لا مركبة مختارة'), 300);
    expect(find.text('لا مركبة مختارة'), findsOneWidget);
    expect(tester.takeException(), isNull);
    controller.dispose();
  });

  testWidgets('custom image has priority, shows badge and edit button',
      (tester) async {
    final repository = VehicleImageRepository(
      files: MemoryImageFileStore(),
      defaultImages: VehicleImageService(
          client: MockClient((_) async => http.Response('{}', 200))),
    );
    var edits = 0;
    await tester.runAsync(() async {
      await repository.saveCustom('vehicle:7',
          processVehicleImage(VehicleImageRequest(bytes: _jpeg(800, 450))));
    });
    await tester.pumpWidget(_app(Scaffold(
      body: VehicleImageCard(
        vehicleId: '7',
        make: 'Toyota',
        model: 'Corolla',
        year: 2018,
        repository: repository,
        onEdit: () => edits++,
      ),
    )));
    await tester.pump();
    expect(find.text('صورة مخصصة'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Image && w.image is ResizeImage),
        findsOneWidget);
    // لا زر "مصدر الصورة" لأن المعروض صورة المستخدم.
    expect(find.byTooltip('مصدر الصورة وترخيصها'), findsNothing);
    await tester.tap(find.byTooltip('تعديل صورة المركبة'));
    expect(edits, 1);

    await tester.runAsync(() => repository.restoreDefault('vehicle:7'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('صورة مخصصة'), findsNothing);
    repository.dispose();
  });

  testWidgets('crop screen previews then returns the processed image',
      (tester) async {
    ProcessedVehicleImage? result;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          result = await Navigator.of(context).push<ProcessedVehicleImage>(
              MaterialPageRoute(
                  builder: (_) => VehicleImageCropScreen(source: _jpeg(1200, 900))));
        },
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('قص صورة المركبة'), findsOneWidget);

    // التطبيع يعمل في isolate منفصل.
    for (var i = 0; i < 50 && find.byType(InteractiveViewer).evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('تدوير'));
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('قص ومعاينة'));
    for (var i = 0; i < 50 && find.text('استخدام هذه الصورة').evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('استخدام هذه الصورة'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.width, lessThanOrEqualTo(1280));
    expect(result!.width / result!.height, closeTo(16 / 9, 0.05));
  });
}
