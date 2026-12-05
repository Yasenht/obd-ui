import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/screens/notifications_screen.dart';
import 'package:drive_scope/services/notification_center.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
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

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<NotificationCenter> seeded() async {
    final center = NotificationCenter();
    final now = DateTime.now().toUtc();
    await center.post(VehicleNotification(
      id: 'local-1',
      vehicleId: 'v1',
      type: VehicleNotificationType.newFault,
      severity: NotificationSeverity.medium,
      title: 'عطل جديد: P0301',
      body: 'ظهر الكود P0301 لأول مرة.',
      createdAt: now,
      dedupeKey: 'fault:new:P0301',
      origin: NotificationOrigin.local,
      link: const NotificationLink(
          kind: NotificationLinkKind.fault, ref: 'P0301'),
    ));
    await center.ingestBackend([
      {
        'id': 'srv-1',
        'vehicleId': 'v1',
        'type': 'baselineDeviation',
        'title': 'انحراف عن خط الأساس',
        'createdAt': now.subtract(const Duration(days: 1)).toIso8601String(),
      },
    ]);
    return center;
  }

  testWidgets('shows grouped list with origin chips; tap opens the link',
      (tester) async {
    final center = await seeded();
    NotificationLink? opened;
    await tester.pumpWidget(_app(NotificationsScreen(
      center: center,
      vehicleId: 'v1',
      onOpenLink: (link) => opened = link,
    )));
    await tester.pumpAndSettle();

    expect(find.text('اليوم'), findsOneWidget);
    expect(find.text('أمس'), findsOneWidget);
    expect(find.text('محلي'), findsOneWidget);
    expect(find.text('يتطلب تحليل الخادم'), findsOneWidget);
    expect(find.text('عرض العطل'), findsOneWidget);

    await tester.tap(find.text('عطل جديد: P0301'));
    await tester.pumpAndSettle();
    expect(opened,
        const NotificationLink(kind: NotificationLinkKind.fault, ref: 'P0301'));
    expect(center.unreadFor('v1'), 1);
    center.dispose();
  });

  testWidgets('swipe deletes; empty state appears', (tester) async {
    final center = NotificationCenter();
    await center.post(VehicleNotification(
      id: 'only',
      vehicleId: 'v1',
      type: VehicleNotificationType.maintenanceOverdue,
      severity: NotificationSeverity.medium,
      title: 'صيانة متأخرة: تغيير الزيت',
      body: '',
      createdAt: DateTime.now().toUtc(),
      dedupeKey: 'maint:oil:overdue',
      origin: NotificationOrigin.local,
    ));
    await tester.pumpWidget(_app(NotificationsScreen(center: center)));
    await tester.pumpAndSettle();

    await tester.drag(
        find.text('صيانة متأخرة: تغيير الزيت'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(center.notifications, isEmpty);
    expect(find.text('لا توجد تنبيهات'), findsOneWidget);
    center.dispose();
  });

  testWidgets('preferences sheet lists types by detection and toggles',
      (tester) async {
    final center = NotificationCenter();
    await center.load();
    await tester.pumpWidget(_app(NotificationsScreen(center: center)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('تفضيلات التنبيهات'));
    await tester.pumpAndSettle();
    expect(find.text('يُكتشف محلياً على الجهاز'), findsOneWidget);
    expect(find.textContaining('حد أمان عام: 112°م'), findsOneWidget);

    await tester.tap(find.text(VehicleNotificationType.newFault.label));
    await tester.pumpAndSettle();
    expect(center.isEnabled(VehicleNotificationType.newFault), isFalse);
    center.dispose();
  });

  testWidgets('phone width renders long content without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final center = NotificationCenter();
    await center.post(VehicleNotification(
      id: 'long',
      vehicleId: 'v1',
      type: VehicleNotificationType.chargingSystemSuspected,
      severity: NotificationSeverity.high,
      title: 'اشتباه في نظام الشحن مع عنوان طويل جداً لاختبار الالتفاف',
      body: 'أثناء دوران المحرك بقي الجهد 12.4 فولت في 3 قراءات متتالية. '
          'مصدر الجهد: جهد وحدة التحكم كما تُبلغ عنه ECU '
          '(control_voltage_v) — ليس قياساً مباشراً لأطراف البطارية.',
      createdAt: DateTime.now().toUtc(),
      dedupeKey: 'charging:low_running',
      origin: NotificationOrigin.local,
      link: const NotificationLink(
          kind: NotificationLinkKind.sensor, ref: 'control_voltage_v'),
    ));
    await tester.pumpWidget(_app(NotificationsScreen(
      center: center,
      onOpenLink: (_) {},
    )));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('تفضيلات التنبيهات'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    center.dispose();
  });

  testWidgets('bell badge shows unread count', (tester) async {
    final center = await seeded();
    await tester.pumpWidget(_app(Scaffold(
      appBar: AppBar(actions: [
        NotificationBellButton(center: center, onPressed: () {}),
      ]),
    )));
    await tester.pump();
    expect(find.text('2'), findsOneWidget);
    await center.markAllRead();
    await tester.pump();
    expect(find.text('2'), findsNothing);
    center.dispose();
  });
}
