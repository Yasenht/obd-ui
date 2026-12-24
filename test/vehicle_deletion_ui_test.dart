// «سياراتي» في ورقة اختيار المركبة، ونافذة الحذف، ورسالة بلوغ الحد.
import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/trip_route_storage.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/home_screen.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:drive_scope/services/vehicle_management_api.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/vehicle_details_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_account_server.dart';
import 'support/vehicle_catalog_fixture.dart';

Vehicle _car(int n) => Vehicle(
      id: 'veh_$n',
      vin: '1HGCM82633A${'$n'.padLeft(6, '0')}',
      vehicleName: 'سيارة رقم $n',
      make: 'Toyota',
      model: 'Camry',
      year: 2015,
      createdAt: DateTime.utc(2026, 11, 1),
      updatedAt: DateTime.utc(2026, 11, 1),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('ar'));

  late List<Vehicle> cars;
  late AppController app;
  late List<http.Request> deletes;

  /// ردود بديلة: null = السلوك الطبيعي.
  http.Response? Function()? onDelete;
  http.Response? Function()? onList;
  Completer<void>? hold;

  Future<http.Response> server(http.Request request) async {
    final query = request.url.queryParameters;
    switch (request.method) {
      case 'DELETE':
        deletes.add(request);
        await hold?.future;
        if (onDelete?.call() case final reply?) return reply;
        final id = request.url.pathSegments.lastWhere((s) => s.isNotEmpty);
        cars.removeWhere((car) => car.id == id);
        return http.Response('', 204);
      case 'POST':
        return FakeAccountServer.fail(403, 'VEHICLE_LIMIT_REACHED');
    }
    if (query['owned'] == 'true') {
      if (onList?.call() case final reply?) return reply;
      final from = int.parse(query['offset']!);
      return FakeAccountServer.ok({
        'totalCount': cars.length,
        'results': [
          for (final car in cars.skip(from).take(int.parse(query['limit']!)))
            car.toJson()
        ],
      });
    }
    final text = query['search'] ?? query['vin'] ?? '';
    final found = [
      for (final car in [...cars, _car(900)])
        if (car.vehicleName.contains(text)) car.toJson()
    ];
    return FakeAccountServer.ok({'totalCount': found.length, 'results': found});
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> open(WidgetTester tester,
      {double scale = 1,
      Size size = const Size(390, 844),
      ThemeMode mode = ThemeMode.light}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    app = AppController(
      vehicleCatalog: VehicleCatalog.withData(fixtureCatalog()),
      vehicleDetailsRepository: VehicleDetailsRepository(
          api: HttpVehicleManagementApi(
              baseUrl: testBase, client: MockClient(server))),
      tripRouteStorage: MemoryTripRouteStorage(),
      vehicleImageFiles: MemoryImageFileStore(),
      apiClient: MockClient((_) async => http.Response('{}', 503)),
    );
    app.selectVehicle(_car(1));
    await tester.pumpWidget(AppScope(
      controller: app,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
                onPressed: () => unawaited(pickRegisteredVehicle(context)),
                child: const Text('افتح')),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await settle(tester);
  }

  Future<void> askDelete(WidgetTester tester, int n) async {
    final menu = find.byKey(ValueKey('vehicle-menu:veh_$n'));
    await tester.ensureVisible(menu);
    await tester.pump();
    await tester.tap(menu);
    await settle(tester);
    await tester.tap(find.text('حذف السيارة'));
    await settle(tester);
  }

  Future<void> done(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
    app.dispose();
  }

  final confirm = find.byKey(const ValueKey('vehicle-delete-confirm'));
  final failure = find.byKey(const ValueKey('vehicle-delete-failure'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cars = [_car(1), _car(2)];
    deletes = [];
    onDelete = null;
    onList = null;
    hold = null;
  });

  testWidgets('سياراتي تظهر بلا بحث، والمفتوحة معلَّمة', (tester) async {
    await open(tester);
    expect(find.text('سياراتي'), findsOneWidget);
    expect(find.text('سيارة رقم 2'), findsOneWidget);
    expect(find.textContaining('المفتوحة الآن'), findsOneWidget);
    expect(
        tester
            .getSize(find.byKey(const ValueKey('vehicle-menu:veh_1')))
            .shortestSide,
        greaterThanOrEqualTo(48));
    await done(tester);
  });

  testWidgets('الإلغاء لا يرسل شيئاً', (tester) async {
    await open(tester);
    await askDelete(tester, 1);
    expect(find.text('حذف سيارة رقم 1؟'), findsOneWidget);
    expect(find.text('لا يمكن التراجع عن الحذف.'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await settle(tester);
    expect(deletes, isEmpty);
    expect(find.text('سيارة رقم 1'), findsOneWidget);
    await done(tester);
  });

  testWidgets('الحذف: طلب واحد، ولا إغلاق أثناءه، ثم تختفي السيارة',
      (tester) async {
    await open(tester);
    await askDelete(tester, 1);
    hold = Completer<void>();
    await tester.tap(confirm);
    await tester.pump();
    await tester.tap(confirm, warnIfMissed: false);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(confirm, findsOneWidget);
    expect(deletes, hasLength(1));
    hold!.complete();
    await settle(tester);
    expect(confirm, findsNothing);
    expect(find.text('حُذفت سيارة رقم 1.'), findsOneWidget);
    expect(find.text('سيارة رقم 1'), findsNothing);
    expect(find.text('سيارة رقم 2'), findsOneWidget);
    expect(app.vehicleDetails, isNull);
    await done(tester);
  });

  testWidgets('الرفض يُشرح والنافذة تبقى، ثم تنجح الإعادة', (tester) async {
    await open(tester);
    await askDelete(tester, 2);
    for (final (reply, text) in [
      (FakeAccountServer.fail(409, 'VEHICLE_IN_FLEET'), 'في أسطول'),
      (FakeAccountServer.fail(403, 'FORBIDDEN'), 'إلا مالكها'),
      (http.Response('{"status":false}', 404), 'غير متاح على الخادم بعد'),
      (FakeAccountServer.fail(500, 'INTERNAL_ERROR'), 'لم يكتمل الحذف'),
    ]) {
      onDelete = () => reply;
      await tester.tap(confirm);
      await settle(tester);
      expect(failure, findsOneWidget);
      expect(tester.widget<Text>(failure).data, contains(text));
    }
    onDelete = null;
    await tester.tap(confirm);
    await settle(tester);
    expect(find.text('سيارة رقم 2'), findsNothing);
    expect(app.vehicleDetails?.id, 'veh_1');
    await done(tester);
  });

  testWidgets('خادم أقدم: البحث وحده كما كان، بلا زر حذف', (tester) async {
    onList = () => http.Response(jsonEncode({'status': false}), 400);
    await open(tester);
    expect(find.text('سياراتي'), findsNothing);
    expect(
        find.text('أدخل اسماً أو رقم هيكل للبحث عن المركبات.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'رقم 2');
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(find.text('سيارة رقم 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('vehicle-menu:veh_2')), findsNothing);
    await done(tester);
  });

  testWidgets('انقطاع عند التحميل: رسالة وإعادة محاولة', (tester) async {
    onList = () => throw http.ClientException('offline');
    await open(tester);
    expect(find.textContaining('تعذر تحميل سياراتك'), findsOneWidget);
    onList = null;
    await tester.tap(find.text('إعادة المحاولة'));
    await settle(tester);
    expect(find.text('سياراتي'), findsOneWidget);
    await done(tester);
  });

  testWidgets('البحث: زر الحذف لسياراتي فقط لا لسيارة غيري', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'سيارة');
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(find.byKey(const ValueKey('vehicle-menu:veh_2')), findsOneWidget);
    expect(find.text('سيارة رقم 900'), findsOneWidget);
    expect(find.byKey(const ValueKey('vehicle-menu:veh_900')), findsNothing);
    await done(tester);
  });

  testWidgets('أكثر من صفحة: عرض المزيد بلا تكرار', (tester) async {
    cars = [for (var i = 1; i <= 60; i++) _car(i)];
    await open(tester);
    expect(find.byType(ListTile), findsNWidgets(50));
    await tester.ensureVisible(find.text('عرض المزيد'));
    await tester.pump();
    await tester.tap(find.text('عرض المزيد'));
    await settle(tester);
    expect(find.byType(ListTile), findsNWidgets(60));
    expect(find.text('عرض المزيد'), findsNothing);
    await done(tester);
  });

  testWidgets('بلوغ الحد: يحذف سيارة ثم يعود إلى ما كتبه', (tester) async {
    await open(tester);
    await tester.tap(find.text('إضافة مركبة جديدة'));
    await settle(tester);
    final vin = find.widgetWithText(TextField, 'قراءة من الجهاز أو إدخال يدوي');
    await tester.ensureVisible(vin);
    await tester.enterText(vin, 'WVWZZZ1JZ3W386752');
    unawaited(app.saveVehicleDetails(
        name: 'جديدة', vin: 'WVWZZZ1JZ3W386752', vinSource: 'manual'));
    await settle(tester);
    expect(find.textContaining('بلغت الحد الأقصى'), findsOneWidget);

    await tester.ensureVisible(find.text('عرض سياراتي'));
    await tester.pump();
    await tester.tap(find.text('عرض سياراتي'));
    await settle(tester);
    await askDelete(tester, 2);
    await tester.tap(confirm);
    await settle(tester);

    await tester.ensureVisible(find.text('متابعة إضافة المركبة'));
    await tester.pump();
    await tester.tap(find.text('متابعة إضافة المركبة'));
    await settle(tester);
    expect(find.widgetWithText(TextField, 'WVWZZZ1JZ3W386752'), findsOneWidget);
    expect(find.textContaining('بلغت الحد الأقصى'), findsNothing);
    await done(tester);
  });

  testWidgets('شاشة صغيرة وخط كبير ووضع داكن: بلا تجاوز', (tester) async {
    await open(tester,
        scale: 1.6, size: const Size(320, 640), mode: ThemeMode.dark);
    await askDelete(tester, 2);
    onDelete = () => FakeAccountServer.fail(409, 'VEHICLE_IN_FLEET');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await settle(tester);
    expect(failure, findsOneWidget);
    await done(tester);
  });
}
