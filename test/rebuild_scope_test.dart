// DS-23: كل تحديث كان يعيد بناء جذر التطبيق والتبويبات المخفية معه.
import 'dart:async';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/main.dart';
import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/screens/device_management_screen.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Ble extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final logs = StreamController<String>.broadcast();

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => logs.stream;
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
}

/// يعدّ مرات بنائه، ويعرض قيمة من المتحكم.
class _Probe extends StatelessWidget {
  const _Probe(this.builds);
  final List<int> builds;

  @override
  Widget build(BuildContext context) {
    builds.add(context.controller.dtcCodes.length);
    return Text('error: ${context.controller.error}');
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester, AppController controller) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
    controller.dispose();
    await tester.pump(const Duration(seconds: 20));
  }

  testWidgets('المخفي لا يُبنى مع التحديثات، ويظهر بالقيمة الحالية',
      (tester) async {
    final controller = AppController();
    final builds = <int>[];
    final probe = _Probe(builds);
    Widget app(bool visible) => AppScope(
          controller: controller,
          child: MaterialApp(
            home: TickerMode(
              enabled: visible,
              child: VisibleAppScope(child: probe),
            ),
          ),
        );
    await tester.pumpWidget(app(true));
    expect(builds, hasLength(1));
    controller.clearError();
    await tester.pump();
    expect(builds, hasLength(2), reason: 'الظاهر يتابع كل تحديث');

    await tester.pumpWidget(app(false));
    final hidden = builds.length;
    for (var i = 0; i < 5; i++) {
      controller.clearError();
      await tester.pump();
    }
    await controller.readBattery();
    await tester.pump();
    expect(builds, hasLength(hidden));

    await tester.pumpWidget(app(true));
    expect(find.textContaining('اتصل بجهاز BLE أولاً'), findsOneWidget,
        reason: 'ما تغيّر أثناء الاختفاء يظهر فوراً');
    await close(tester, controller);
  });

  testWidgets('رسائل الرابط لا توقظ التطبيق، وإحصاءاته تتابعها', (tester) async {
    final ble = _Ble();
    final controller = AppController(bleService: ble)..startServices();
    await settle(tester);
    await tester.binding.setSurfaceSize(const Size(800, 6000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(AppScope(
      controller: controller,
      child: const MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl, child: DeviceManagementScreen()),
      ),
    ));
    await settle(tester);
    var notified = 0;
    void count() => notified++;
    controller.addListener(count);
    for (var i = 1; i <= 20; i++) {
      ble.stats.commandsSent = 7000 + i;
      ble.logs.add('BLE RX $i');
      await tester.pump(const Duration(milliseconds: 100));
    }
    await settle(tester);
    expect(notified, 0);
    expect(find.text('7020'), findsOneWidget);
    // «سجل الاتصال الأخير» حُذف: لا تظهر الرسائل الخام.
    expect(find.textContaining('BLE RX'), findsNothing);
    controller.removeListener(count);
    await close(tester, controller);
  });

  group('التطبيق كاملاً', () {
    Future<AppController> open(WidgetTester tester) async {
      final controller = AppController(bleService: _Ble());
      await controller.loadPreferences();
      await tester.pumpWidget(
          AppScope(controller: controller, child: const ObdScannerApp()));
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(find.byType(MainShell), findsOneWidget);
      return controller;
    }

    MaterialApp root(WidgetTester tester) =>
        tester.widget<MaterialApp>(find.byType(MaterialApp));

    testWidgets('الجذر يُبنى عند تغيّر المظهر فقط', (tester) async {
      final controller = await open(tester);
      final before = root(tester);
      for (var i = 0; i < 5; i++) {
        controller.clearError();
        await tester.pump();
      }
      expect(root(tester), same(before));
      await controller.setThemeMode(ThemeMode.dark);
      await settle(tester);
      expect(root(tester).themeMode, ThemeMode.dark);
      await close(tester, controller);
    });

    testWidgets('ما تغيّر وتبويب آخر مفتوح يظهر عند العودة للرئيسية',
        (tester) async {
      const notice = 'المركبة المختارة غير مدعومة للفحص';
      final controller = await open(tester);
      final shell = tester.state<MainShellState>(find.byType(MainShell));
      expect(find.text(notice), findsNothing);
      shell.selectTab(4);
      await settle(tester);
      await controller.setVehicle(
          make: 'Toyota', model: 'Corolla', year: 1990);
      await settle(tester);
      expect(find.text(notice, skipOffstage: false), findsNothing,
          reason: 'المخفي لم يُبنَ بعد');
      shell.selectTab(kHomeTabIndex);
      await settle(tester);
      expect(find.text(notice), findsOneWidget);
      await controller.clearVehicle();
      await settle(tester);
      expect(find.text(notice), findsNothing);
      await close(tester, controller);
    });

    testWidgets('شاشة مفتوحة فوق الهيكل: يعود بالقيم الحالية', (tester) async {
      const notice = 'المركبة المختارة غير مدعومة للفحص';
      final controller = await open(tester);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(navigator.push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold())));
      await settle(tester);
      await controller.setVehicle(
          make: 'Toyota', model: 'Corolla', year: 1990);
      await settle(tester);
      navigator.pop();
      await settle(tester);
      expect(find.text(notice), findsOneWidget);
      await close(tester, controller);
    });

    testWidgets('التنبيه الحرج يظهر من أي تبويب', (tester) async {
      final controller = await open(tester);
      tester.state<MainShellState>(find.byType(MainShell)).selectTab(4);
      await settle(tester);
      await controller.notificationCenter.post(VehicleNotification(
        id: 'n1',
        dedupeKey: 'n1',
        origin: NotificationOrigin.local,
        vehicleId: controller.healthVehicleId ?? 'vehicle:1',
        type: VehicleNotificationType.criticalFault,
        severity: NotificationSeverity.critical,
        title: 'عطل حرج للاختبار',
        body: '',
        createdAt: DateTime.now().toUtc(),
      ));
      await settle(tester);
      expect(find.byType(MaterialBanner), findsOneWidget);
      await close(tester, controller);
    });
  });
}
