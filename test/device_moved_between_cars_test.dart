/// PA-11: جهاز واحد لعدة سيارات: كل قراءة تُنسب إلى السيارة الموصول بها.
library;

import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/dtc_analysis_service.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:drive_scope/widgets/fleet/fleet_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _vinA = '1G1JC5444R7252367';
const _vinB = '1HGCM82633A004352';

class _Device extends BleObdService {
  _Device({this.legacy = false});

  final bool legacy;
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];
  bool _linked = false;

  /// رقم هيكل السيارة الموصول بها الجهاز، أو null لسيارة لا توفره.
  String? carVin = _vinA;

  /// ما حفظه الجهاز عند إقلاعه، إن اختلف عن السيارة.
  String? cachedVin;

  /// هل المفتاح مشغّل وتجيب السيارة؟
  bool ignition = true;

  /// الرد الأول لأمر VIN وحده يحمل [cachedVin].
  bool garbleOnce = false;

  /// يؤخر رد رقم الهيكل حتى يكتمل.
  Completer<void>? holdVin;

  Future<void> link(bool connected) async {
    _linked = connected;
    states.add(connected
        ? ObdConnectionStatus.connected
        : ObdConnectionStatus.disconnected);
    await _settle(150);
  }

  int get vinReads => sent.where((c) => c == 'VIN' || c == 'OBD 0902').length;

  @override
  BluetoothDevice? get connectedDevice =>
      _linked ? BluetoothDevice.fromId('AA:BB:CC:DD:EE:01') : null;
  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  FirmwareInfo? get firmwareInfo => legacy
      ? null
      : FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!
          .withCapabilities(
              'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;'
              'OBDMODES=01,02,03,05,06,07,09,0A');
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async =>
      DeviceRuntimeStatus(receivedAt: DateTime.utc(2026), obdReady: true);

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final name = command.replaceAll('\r', '').trim();
    sent.add(name);
    if (name == 'VIN') {
      final reply = cachedVin ?? (ignition ? carVin : null) ?? 'N/A';
      if (garbleOnce) cachedVin = null;
      await holdVin?.future;
      return reply;
    }
    if (!ignition) return 'NO DATA';
    return switch (name) {
      'OBD 0902' when carVin != null => '49 02 01 '
            '${[
          for (final c in carVin!.codeUnits) c.toRadixString(16)
        ].join(' ')}',
      'PROTO?' => 'DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)',
      'OBDH 0100' => '7E8 06 41 00 BE 3F A8 10',
      'OBDH 03' => '7E8 04 43 01 03 01',
      '03' => '43 01 03 01',
      'OBDH 07' => '7E8 02 47 00',
      'OBDH 0A' => '7E8 02 4A 00',
      'OBD 0100' || '0100' => '41 00 18 18 00 00',
      'OBD 0902' => 'NO DATA',
      _ when name.startsWith('OBD 01') => '41 0C 0B B8 0D 00 05 5A 04 32',
      _ => 'NO DATA',
    };
  }

  @override
  Future<void> dispose() => states.close();
}

Vehicle _car(String id) => Vehicle(
    id: id,
    vin: id == 'A' ? _vinA : _vinB,
    vehicleName: id,
    createdAt: DateTime.utc(2026, 11),
    updatedAt: DateTime.utc(2026, 11));

Future<void> _settle([int milliseconds = 60]) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppController app;
  late _Device device;

  Future<void> open({bool legacy = false, String? select = 'A'}) async {
    final client = MockClient((request) async => http.Response(
        jsonEncode({
          'status': true,
          'data': request.url.path.endsWith('/notifications') ? [] : null
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'}));
    device = _Device(legacy: legacy);
    app = AppController(
      bleService: device,
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: RemoteHealthRecordRepository(client: client),
      healthBackendApi: HealthBackendApi(
          baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
      dtcAnalysisService: DtcAnalysisService(
          clientFactory: () =>
              MockClient((_) async => http.Response('{}', 503))),
      systemNotifier: NoopSystemNotifier(),
      backgroundHost: NoopBackgroundMonitorHost(supported: true),
      vehicleImageFiles: MemoryImageFileStore(),
    )..startServices();
    addTearDown(app.dispose);
    if (select != null) app.selectVehicle(_car(select));
    await app.monitoringSettings.load();
    await _settle();
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<int> scans(String id) async {
    await _settle();
    return (await app.healthRepository.getScans('vehicle:$id')).length;
  }

  for (final legacy in [false, true]) {
    group(legacy ? 'فيرموير v1' : 'فيرموير v2', () {
      test('نُقل إلى ب واختيرت ب: تُفحص ب', () async {
        await open(legacy: legacy);
        await device.link(true);
        expect(app.vin, _vinA);
        await device.link(false);
        expect(app.vin, isNull);

        device.carVin = _vinB;
        app.selectVehicle(_car('B'));
        await device.link(true);
        expect(app.vin, _vinB);
        expect(app.vinMismatch, isFalse);
        expect(await app.readDtc(), isNotNull);
        expect(await scans('B'), 1);
        expect(await scans('A'), 0);
      });

      test('نُقل إلى ب وبقيت أ مختارة: لا يُحفظ شيء باسم أ', () async {
        await open(legacy: legacy);
        await device.link(true);
        await device.link(false);
        device.carVin = _vinB;
        await device.link(true);
        expect(app.vinMismatch, isTrue);
        expect(app.monitor.running, isFalse);
        expect(app.liveEnabled, isFalse);
        expect(await app.readDtc(), isNull);
        expect(app.error, contains('لا يطابق'));
        expect(await scans('A'), 0);

        // اختيار السيارة الصحيحة يكفي، بلا فصل.
        app.selectVehicle(_car('B'));
        await _settle();
        expect(app.vinMismatch, isFalse);
        expect(app.monitor.running, isTrue);
        expect(await app.readDtc(), isNotNull);
      });

      test('يُقرأ الرقم مرة واحدة لكل اتصال', () async {
        await open(legacy: legacy);
        await device.link(true);
        final reads = device.vinReads;
        expect(reads, 1);
        await app.readDtc();
        await app.monitor.sensorTick();
        app.selectVehicle(_car('A'));
        await _settle();
        expect(device.vinReads, reads);
      });
    });
  }

  test('لا قراءة ولا رحلة قبل معرفة السيارة، وأمر المستخدم ينتظر', () async {
    await open();
    final hold = device.holdVin = Completer<void>();
    device.carVin = _vinB;
    await device.link(true);
    expect(app.monitor.running, isFalse);
    final read = app.readDtc();
    await _settle();
    expect(device.sent.where((c) => c.startsWith('OBDH')), isEmpty);
    hold.complete();
    expect(await read, isNull);
    expect(app.vinMismatch, isTrue);
    expect(app.tripLog.activeTrip, isNull);
  });

  test('المفتاح مطفأ عند الاتصال: تُعرف السيارة عند أول رد منها', () async {
    await open();
    device
      ..carVin = _vinB
      ..ignition = false;
    await device.link(true);
    expect(app.vin, isNull);
    expect(app.vinMismatch, isFalse);
    device.ignition = true;
    // يتجاوز مهلة 15 ثانية بين محاولات الجمع من سيارة صامتة.
    app
      ..toggleLive(false)
      ..toggleLive(true);
    await app.monitor.sensorTick();
    await _settle();
    expect(app.vinMismatch, isTrue);
    expect(app.liveRpm, isNull);
    expect(app.tripLog.activeTrip, isNull);
  });

  test('نسخة الجهاز القديمة لا تغلب رقم السيارة نفسها', () async {
    await open();
    device.cachedVin = _vinB;
    await device.link(true);
    expect(app.vin, _vinA);
    expect(app.vinMismatch, isFalse);
  });

  test('انقطاع أثناء قراءة الرقم: رد الاتصال السابق يُهمل', () async {
    await open();
    final hold = device.holdVin = Completer<void>();
    await device.link(true);
    await device.link(false);
    device
      ..holdVin = null
      ..carVin = _vinB;
    app.selectVehicle(_car('B'));
    await device.link(true);
    hold.complete();
    await _settle();
    expect(app.vin, _vinB);
    expect(app.vinMismatch, isFalse);
  });

  group('سيارة لا توفر رقم الهيكل', () {
    test('سيارة واحدة قديمة: تعمل بلا سؤال، ولا يتكرر الطلب', () async {
      await open();
      device.carVin = null;
      await device.link(true);
      expect(app.viewOnly, isFalse);
      expect(app.monitor.running, isTrue);
      final reads = device.vinReads;
      expect(await app.readDtc(), isNotNull);
      await app.monitor.sensorTick();
      expect(device.vinReads, reads);
    });

    test('كان الجهاز يقرأ رقم أ ولم يعد يصله: يُسأل المستخدم', () async {
      await open();
      await device.link(true);
      await device.link(false);
      device.carVin = null;
      await device.link(true);
      expect(app.viewOnly, isTrue);
      expect(app.deviceMayHaveMoved, isTrue);
      expect(app.monitor.running, isFalse);
      expect(await app.readDtc(), isNull);

      // أكد أنها أ: يعمل، ولا يُسأل في كل اتصال.
      await app.confirmDeviceInVehicle();
      expect(await app.readDtc(), isNotNull);
      await device.link(false);
      await device.link(true);
      expect(app.viewOnly, isFalse);
    });

    test('أو يختار السيارة القديمة', () async {
      await open();
      await device.link(true);
      await device.link(false);
      device.carVin = null;
      await device.link(true);
      expect(app.viewOnly, isTrue);
      app.selectVehicle(_car('B'));
      await _settle();
      expect(app.viewOnly, isFalse);
      expect(await app.readDtc(), isNotNull);
      expect(await scans('B'), 1);
      expect(await scans('A'), 0);
    });

    test('المفتاح مطفأ ليس دليلاً على سيارة أخرى', () async {
      await open();
      await device.link(true);
      await device.link(false);
      device.ignition = false;
      await device.link(true);
      expect(app.viewOnly, isFalse);
      device.ignition = true;
      // يتجاوز مهلة 15 ثانية بين محاولات الجمع من سيارة صامتة.
      app
        ..toggleLive(false)
        ..toggleLive(true);
      await app.monitor.sensorTick();
      await _settle();
      expect(app.vin, _vinA);
      expect(app.viewOnly, isFalse);
      expect(app.liveRpm, isNotNull);
    });
  });

  test('رد تالف واحد لا يمنع الفحص', () async {
    await open();
    device
      ..cachedVin = _vinB
      ..carVin = null;
    device.garbleOnce = true;
    await device.link(true);
    device.cachedVin = null;
    expect(app.vinMismatch, isFalse);
  });

  test('فحص شامل كشف سيارة أخرى: لا يُعرض ولا يُحفظ باسم المختارة', () async {
    await open();
    device.ignition = false;
    await device.link(true);
    device
      ..ignition = true
      ..carVin = _vinB;
    await app.runComprehensiveScan();
    expect(app.vinMismatch, isTrue);
    expect(app.lastScanResult, isNull);
    expect(app.dtcCodes, isEmpty);
    expect(await scans('A'), 0);
  });

  testWidgets('البطاقة تسأل عن السيارة، والتأكيد يكفي', (tester) async {
    await tester.runAsync(() async {
      await open();
      await device.link(true);
      await device.link(false);
      device.carVin = null;
      await device.link(true);
    });
    await tester.pumpWidget(AppScope(
      controller: app,
      child: const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(body: ViewOnlyNotice())),
    ));
    expect(find.text('هل الجهاز في هذه السيارة؟'), findsOneWidget);
    expect(find.text('عرض فقط'), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('confirm-device-here')));
      await _settle();
    });
    await tester.pump();
    expect(app.viewOnly, isFalse);
    expect(app.canDiagnose, isTrue);
    expect(find.text('هل الجهاز في هذه السيارة؟'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('ربط الجهاز بسيارة لا يتغيّر عند عدم التطابق', () async {
    await open();
    await device.link(true);
    await device.link(false);
    app.selectVehicle(_car('B'));
    await _settle();
    await device.link(true);
    expect(app.vinMismatch, isTrue);
    final map = jsonDecode((await SharedPreferences.getInstance())
        .getString('device_vehicle_map_v1')!) as Map;
    expect((map.values.single as Map)['id'], 'A');
  });
}
