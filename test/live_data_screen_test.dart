import 'dart:async';
import 'dart:math' as math;

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/live_data_screen.dart';
import 'package:drive_scope/services/drive_lock.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/live_gauge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// جهاز BLE وهمي: حالة الاتصال عبر [states]، وردود ثابتة لأوامر القراءة
/// الحية الأساسية (مسار فيرموير v1).
class _FakeDevice extends BleObdService {
  _FakeDevice({this.legacy = false});

  final bool legacy;
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final commands = <String>[];
  final responses = <String, String>{
    '010C\r': '41 0C 1A F8', // 1726 RPM
    '010D\r': '41 0D 00', // 0 km/h
    '0105\r': '41 05 5A', // 50 °C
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
  FirmwareInfo? get firmwareInfo => legacy ? const FirmwareInfo.legacy() : null;
  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    commands.add(command);
    final response = responses[command];
    if (response == null) throw StateError('NO DATA');
    return response;
  }

  @override
  Future<void> dispose() => states.close();
}

Widget _host(AppController controller, {DateTime Function()? clock}) =>
    AppScope(
      controller: controller,
      child: MaterialApp(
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
        home: LiveDataScreen(clock: clock),
      ),
    );

void _phoneViewport(WidgetTester tester, {double height = 800}) {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// اتصال + مركبة مسجّلة عبر مسار فيرموير v1 — القراءة الحية تبدأ تلقائياً
/// (لا زر "بدء القراءة الحية" بعد الآن: AUTOMATIC_LIVE_DATA §2).
Future<AppController> _startLegacyLive(
  WidgetTester tester, {
  DateTime Function()? clock,
  String? speed,
}) async {
  final device = _FakeDevice(legacy: true);
  if (speed != null) device.responses['010D\r'] = speed;
  final controller = AppController(bleService: device)..startServices();
  await tester.pumpWidget(_host(controller, clock: clock));
  device.states.add(ObdConnectionStatus.connected);
  await tester.pump();
  controller.selectVehicle(Vehicle(
    id: '7',
    vin: '1HGCM82633A004352',
    vehicleName: 'كامري',
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  ));
  await tester.pump();
  // الجمع بدأ تلقائياً بعد التواصل مع المركبة: لا حالة "متوقفة" ولا زر بدء.
  expect(find.text('القراءة الحية متوقفة'), findsNothing);
  expect(find.text('بدء القراءة الحية'), findsNothing);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  return controller;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('غير متصل: تظهر حالة عدم الاتصال بلا فيض عند عرض 360',
      (tester) async {
    _phoneViewport(tester);
    final device = _FakeDevice();
    final controller = AppController(bleService: device);
    await tester.pumpWidget(_host(controller));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('البيانات الحية'), findsOneWidget);
    expect(find.text('غير متصل بجهاز التشخيص'), findsOneWidget);
    expect(find.text('غير متصل'), findsOneWidget); // شريحة الاتصال
    expect(find.text('تسجيل'), findsOneWidget);
    // لا قيم مصطنعة: لا مفضلة ولا بطاقات حساسات قبل أي قراءة.
    expect(find.text('المفضلة'), findsNothing);
    expect(find.text('كل القراءات'), findsNothing);

    // زر التسجيل ومفتاح القراءة معطّلان قبل الاتصال.
    final record = tester.widget<OutlinedButton>(
      find.ancestor(
        of: find.text('تسجيل'),
        matching: find.byWidgetPredicate((w) => w is OutlinedButton),
      ),
    );
    expect(record.onPressed, isNull);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);

    await tester.scrollUntilVisible(find.text('لا توجد تسجيلات بعد'), 200);
    expect(find.text('لا توجد تسجيلات بعد'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('متصل بلا مركبة مسجّلة: يظهر السبب', (tester) async {
    _phoneViewport(tester);
    final device = _FakeDevice();
    final controller = AppController(bleService: device)..startServices();
    await tester.pumpWidget(_host(controller));
    device.states.add(ObdConnectionStatus.connected);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('لا توجد مركبة مسجّلة مختارة'), findsOneWidget);
    expect(find.text('يتواصل مع المركبة'), findsNothing);
    expect(find.text('غير معروف بعد'), findsOneWidget); // حالة التواصل
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
      'فيرموير v1: قيم حقيقية من الجهاز، مفضلة بمقياس، وورقة التفاصيل بلا فيض',
      (tester) async {
    _phoneViewport(tester, height: 3200);
    final controller = await _startLegacyLive(tester);

    expect(controller.liveEnabled, isTrue);
    expect(controller.liveValues, isNotEmpty);
    expect(find.textContaining('BLE v1'), findsOneWidget);
    expect(find.text('كل القراءات'), findsOneWidget);
    expect(find.text('دوران المحرك'), findsOneWidget);
    expect(find.text('1726 RPM'), findsOneWidget);
    // مصدر جهد البطارية: الجهاز، وليس ECU.
    expect(find.text('الجهاز'), findsOneWidget);
    expect(find.text('ECU'), findsNWidgets(3));
    expect(find.text('بيانات تاريخية غير كافية'), findsNWidgets(4));
    expect(tester.takeException(), isNull);

    // إضافة RPM إلى المفضلة → مقياس دائري.
    final rpmTile = find
        .ancestor(of: find.text('دوران المحرك'), matching: find.byType(InkWell))
        .first;
    await tester.tap(find.descendant(
      of: rpmTile,
      matching: find.byTooltip('إضافة إلى المفضلة'),
    ));
    await tester.pump();
    expect(controller.favoriteLiveKeys, contains('rpm'));
    expect(find.byType(LiveGauge), findsOneWidget);
    expect(find.text('دوران المحرك'), findsNWidgets(2));
    expect(tester.takeException(), isNull);

    // ورقة التفاصيل.
    await tester.tap(find.text('1726 RPM').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('المقارنة التاريخية'), findsOneWidget);
    expect(find.text('0x0C'), findsOneWidget);
    expect(find.text('وحدة التحكم في المركبة (ECU)'), findsOneWidget);
    expect(tester.takeException(), isNull);

    controller.toggleLive(false);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('أثناء الحركة: أربع قراءات كبيرة، والراكب يعيد القائمة',
      (tester) async {
    _phoneViewport(tester);
    final controller = await _startLegacyLive(tester, speed: '41 0D 3C');

    expect(controller.vehicleInMotion, isTrue);
    expect(controller.driveLocked, isTrue);
    expect(find.text('عرض مبسّط أثناء الحركة'), findsOneWidget);
    expect(find.text('كل القراءات'), findsNothing);
    expect(find.text('60'), findsOneWidget);
    expect(find.text('1726'), findsOneWidget);
    expect(find.text('12.6'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('drive-lock-passenger')));
    await tester.pump();
    expect(controller.driveLocked, isFalse);
    expect(find.text('عرض مبسّط أثناء الحركة'), findsNothing);

    // انقطاع الجمع: لا قفل على قيم قديمة.
    controller.setPassengerMode(false);
    expect(controller.driveLocked, isTrue);
    controller.toggleLive(false);
    await tester.pump(AppController.liveStaleAfter + DriveLock.release);
    expect(controller.driveLocked, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('القيم غير المحدّثة تُعلَّم "قديمة" ولا تُخفى', (tester) async {
    _phoneViewport(tester, height: 3200);
    final controller = await _startLegacyLive(
      tester,
      clock: () => DateTime.now().add(const Duration(seconds: 30)),
    );

    expect(controller.liveValues, hasLength(4));
    expect(find.text('قديمة'), findsNWidgets(4));
    expect(find.text('قيم قديمة'), findsOneWidget);
    expect(find.text('1726 RPM'), findsOneWidget);
    expect(find.text('خارج المجال الفيزيائي'), findsNothing);
    expect(tester.takeException(), isNull);

    controller.toggleLive(false);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('حالة الحساس وشذوذه ونطاقه المرجعي بلا فتح زر أو فيض',
      (tester) async {
    _phoneViewport(tester, height: 3200);
    final device = _FakeDevice(legacy: true);
    device.responses['0105\r'] = '41 05 A4'; // 124°م (محاكاة)
    // خادم وهمي: التنبيه يُرفع للسجل عبر صندوق الإرسال دون شبكة حقيقية.
    final controller = AppController(
      bleService: device,
      healthBackendApi: HealthBackendApi(
        client: MockClient((_) async => http.Response(
            '{"status":true,"data":null}', 200,
            headers: {'content-type': 'application/json'})),
      ),
    )..startServices();
    await tester.pumpWidget(_host(controller));
    device.states.add(ObdConnectionStatus.connected);
    await tester.pump();
    controller.selectVehicle(Vehicle(
      id: '9',
      vin: '1HGCM82633A004352',
      vehicleName: 'كامري',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    ));
    await tester.pump();
    await controller.monitor.sensorTick();
    await controller.monitor.sensorTick();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(controller.liveEnabled, isTrue);
    expect(find.text('المراقبة نشطة'), findsOneWidget);
    expect(find.text('حرج'), findsWidgets); // شريحة حالة الحساس
    expect(find.text('طبيعي'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('124 °C').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('النطاق المتوقع'), findsWidgets);
    expect(find.text('المرات المسجلة'), findsOneWidget);
    expect(find.text('عرض التنبيه'), findsOneWidget);
    expect(find.textContaining('لا تعني بالضرورة عطلاً'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  group('LiveGaugePainter', () {
    const start = LiveGaugePainter.startAngle;
    const sweep = LiveGaugePainter.sweepAngle;

    test('القيمة تُقصّ إلى طرفي القوس', () {
      expect(LiveGaugePainter.angleFor(-50, 0, 100), start);
      expect(LiveGaugePainter.angleFor(0, 0, 100), start);
      expect(LiveGaugePainter.angleFor(100, 0, 100), start + sweep);
      expect(LiveGaugePainter.angleFor(1e9, 0, 100), start + sweep);
      expect(
        LiveGaugePainter.angleFor(50, 0, 100),
        closeTo(start + sweep / 2, 1e-9),
      );
      expect(
        LiveGaugePainter.angleFor(-40, -40, 215),
        start,
      );
      expect(
        LiveGaugePainter.angleFor(87.5, -40, 215),
        closeTo(start + sweep * 0.5, 1e-9),
      );
    });

    test('مجال غير صالح يعيد بداية القوس', () {
      expect(LiveGaugePainter.fractionFor(5, 10, 10), 0);
      expect(LiveGaugePainter.fractionFor(5, 10, 0), 0);
      expect(LiveGaugePainter.fractionFor(5, double.nan, 10), 0);
      expect(LiveGaugePainter.fractionFor(double.nan, 0, 10), 0);
    });

    test('القوس 270° من أسفل اليسار مع عقارب الساعة', () {
      expect(start, closeTo(math.pi * 0.75, 1e-12));
      expect(sweep, closeTo(math.pi * 1.5, 1e-12));
    });
  });
}
