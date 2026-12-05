// بطاقة الاتصال بالمركبة وكشف البروتوكول على عرض هاتف (360) بجهاز وهمي.
import 'dart:async';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/screens/vehicle_connection_card.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDevice extends BleObdService {
  _FakeDevice(this.responses, {required this.firmware});

  final Map<String, String> responses;
  final FirmwareInfo firmware;
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];
  ObdConnectionStatus link = ObdConnectionStatus.connected;

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  ObdConnectionStatus get currentStatus => link;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  FirmwareInfo? get firmwareInfo => firmware;
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async => null;

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final normalized = command.replaceAll('\r', '').trim();
    sent.add(normalized);
    return responses[normalized] ?? 'ERROR';
  }

  @override
  Future<void> dispose() => states.close();
}

FirmwareInfo _fw(String version, String extraCommands) =>
    FirmwareInfo.parseVersion('FW=telelogger $version;BLEP=2')!
        .withCapabilities('BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,'
            'OBDH,UDS$extraCommands');

const _detectionCommands =
    ',DET?,PROTOS?,DETLOG?,DETECT,OBDRESET,PROTO=,PROTOCLR,PHINT=';

const _protos = 'PROTOS=0:AUTO:-:0:AUTO:M,6:CAN11_500:CAN:500000:CAN:AM,'
    '7:CAN29_500:CAN:500000:CAN:AM,9:CAN11_250:CAN:250000:CAN:AM,'
    '8:CAN29_250:CAN:250000:CAN:AM,5:KWP_FAST:K:10400:FAST:AM,'
    '4:KWP_5BAUD:K:10400:5BAUD:AM,3:ISO9141:K:10400:5BAUD:AM,'
    '10:KW1281:K:0:5BAUD@01:MX;NOTSUP=J1850_PWM,J1850_VPW';

const _detFailed = 'DET=FAILED;MODE=FULL;ROUND=2;STEP=8;STEPS=8;TRY=-;'
    'PASS=-;T=0;ARES=TIMEOUT;ECU=0;ACTIVE=-;AUTO=0;BITS=0;SEL=AUTO;CACHED=-;'
    'HINT=-;LAST=TIMEOUT;LASTMS=59670;FAILS=2;NEXT=60000;PID00=-;V=12.1;'
    'DESC=-';

const _detRunning = 'DET=RUNNING;MODE=USER_FULL;ROUND=3;STEP=4;STEPS=8;'
    'TRY=4;PASS=STD;T=9120;ARES=TIMEOUT;ECU=0;ACTIVE=-;AUTO=0;BITS=0;'
    'SEL=AUTO;CACHED=-;HINT=-;LAST=TIMEOUT;LASTMS=59670;FAILS=2;NEXT=-1;'
    'PID00=-;V=12.1;DESC=-';

const _detIso = 'DET=OK;MODE=FULL;ROUND=2;STEP=7;STEPS=8;TRY=-;PASS=-;T=0;'
    'ARES=OK;ECU=1;ACTIVE=3;AUTO=0;BITS=0;SEL=AUTO;CACHED=3;HINT=-;LAST=OK;'
    'LASTMS=31280;FAILS=1;NEXT=-1;PID00=BE3EB811;V=12.3;DESC=ISO 9141-2';

Widget _host(AppController controller) => AppScope(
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
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: VehicleConnectionCard(),
          ),
        ),
      ),
    );

Future<(AppController, _FakeDevice)> _pump(
    WidgetTester tester, Map<String, String> responses,
    {FirmwareInfo? firmware}) async {
  tester.view.physicalSize = const Size(360, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final device = _FakeDevice(responses,
      firmware: firmware ?? _fw('5.2.0', _detectionCommands));
  final controller = AppController(bleService: device)..startServices();
  await tester.pumpWidget(_host(controller));
  device.states.add(ObdConnectionStatus.connected);
  await device.loadProtocolCatalog();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return (controller, device);
}

Future<void> _tearDown(
    WidgetTester tester, AppController controller, _FakeDevice device) async {
  await tester.pumpWidget(const SizedBox.shrink());
  device.link = ObdConnectionStatus.disconnected;
  // يترك مؤقت الاستطلاع يلغي نفسه وينهي أي تحديث مؤجل
  await tester.pump(const Duration(seconds: 3));
  controller.dispose();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('no ECU response: reason, advice and tools, without overflow',
      (tester) async {
    final (controller, device) = await _pump(tester, {
      'PROTOS?': _protos,
      'DET?': _detFailed,
      'DETECT FULL': 'OK',
      'PROTOCLR': 'OK',
    });
    expect(find.text('لا رد من وحدة التحكم'), findsOneWidget);
    expect(find.text('متصل بوحدة تحكم المركبة'), findsNothing);
    expect(find.text('آخر محاولة: انتهت المهلة دون رد من ECU'), findsOneWidget);
    expect(find.textContaining('المفتاح على وضع التشغيل'), findsOneWidget);
    expect(find.text('بعد 60 ث'), findsOneWidget);
    expect(find.textContaining('J1850'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('إعادة الكشف الكامل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(device.sent, contains('DETECT FULL'));

    await tester.tap(find.text('مسح البروتوكول المحفوظ'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('مسح البروتوكول المحفوظ؟'), findsOneWidget);
    await tester.tap(find.text('مسح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(device.sent, contains('PROTOCLR'));

    await tester.tap(find.text('البروتوكولات المدعومة (8)'));
    await tester.pump();
    expect(find.text('تجريبي — غير متحقق منه'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller, device);
  });

  testWidgets('detection in progress shows the protocol being tried',
      (tester) async {
    final (controller, device) = await _pump(tester, {
      'PROTOS?': _protos,
      'DET?': _detRunning,
    });
    expect(find.text('جارٍ كشف بروتوكول المركبة'), findsOneWidget);
    expect(find.textContaining('الخطوة 4 من 8'), findsOneWidget);
    expect(find.textContaining('KWP2000 تهيئة 5-baud'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller, device);
  });

  testWidgets('connected over K-Line shows the detected protocol',
      (tester) async {
    final (controller, device) = await _pump(tester, {
      'PROTOS?': _protos,
      'DET?': _detIso,
    });
    expect(find.text('متصل بوحدة تحكم المركبة'), findsOneWidget);
    expect(find.text('ISO 9141-2 (K-Line)'), findsWidgets);
    expect(find.text('K-Line'), findsOneWidget);
    expect(find.text('17 PID مدعوم (01-20)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller, device);
  });

  testWidgets('firmware 5.1.0 asks for the update and sends nothing new',
      (tester) async {
    final (controller, device) =
        await _pump(tester, {}, firmware: _fw('5.1.0', ''));
    expect(find.text('أدوات كشف البروتوكول غير متاحة'), findsOneWidget);
    expect(find.text('إعادة محاولة الاتصال'), findsNothing);
    expect(device.sent, isEmpty);
    expect(tester.takeException(), isNull);
    await _tearDown(tester, controller, device);
  });
}
