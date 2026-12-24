/// PA-12: كل فحص محفوظ يحمل حالة لمبة قُرئت في الفحص نفسه ومن السيارة نفسها.
library;

import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/dtc_analysis_service.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _on = '41 01 81 07 65 04';
const _off = '41 01 00 07 65 00';

class _Device extends BleObdService {
  _Device({this.legacy = false});

  final bool legacy;
  final states = StreamController<ObdConnectionStatus>.broadcast();

  /// رد 0101، أو null لجهاز لا يجيب عنه.
  String? lamp = _on;
  String codes = '7E8 04 43 01 03 01';

  /// يؤخر رد اللمبة حتى يكتمل.
  Completer<void>? holdLamp;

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
    if (const ['OBD 0101', 'OBDH 0101', '0101'].contains(name)) {
      final reply = lamp;
      await holdLamp?.future;
      if (reply == null) throw TimeoutException('0101');
      return name.startsWith('OBDH') ? '7E8 06 $reply' : reply;
    }
    return switch (name) {
      'PROTO?' => 'DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)',
      'OBDH 0100' => '7E8 06 41 00 BE 3F A8 10',
      'OBDH 03' => codes,
      '03' => codes.substring(7),
      'OBDH 07' => '7E8 02 47 00',
      'OBDH 0A' => '7E8 02 4A 00',
      'OBD 0100' => '41 00 1E 18 00 00',
      _ when name.startsWith('OBD 01') =>
        '41 0C 0B B8 0D 00 05 5A 04 32 06 90 07 90',
      _ => 'NO DATA',
    };
  }

  @override
  Future<void> dispose() => states.close();
}

Vehicle _car(String id) => Vehicle(
    id: id,
    vin: id == 'A' ? '1G1JC5444R7252367' : '1HGCM82633A004352',
    vehicleName: id,
    createdAt: DateTime.utc(2026, 11),
    updatedAt: DateTime.utc(2026, 11));

Future<void> _settle([int milliseconds = 60]) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppController app;
  late _Device device;

  Future<void> open({bool legacy = false}) async {
    SharedPreferences.setMockInitialValues({});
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
    app.selectVehicle(_car('A'));
    device.states.add(ObdConnectionStatus.connected);
    await _settle();
    await app.monitoringSettings.load();
    await _settle();
  }

  /// فحص تلقائي مكتمل: يُؤجَّل ما دام رقم الهيكل يُقرأ، فيُعاد حتى يكتمل.
  Future<void> autoScan() async {
    final done = app.monitor.scansCompleted;
    for (var i = 0; i < 200 && app.monitor.scansCompleted == done; i++) {
      await app.monitor.dtcTick();
      await _settle(10);
    }
  }

  /// آخر فحص محفوظ للمركبة [id].
  Future<DiagnosticScanSession> saved(String id) async {
    await _settle();
    final scans = [...await app.healthRepository.getScans('vehicle:$id')]
      ..sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
    return scans.last;
  }

  for (final legacy in [false, true]) {
    group(legacy ? 'فيرموير v1' : 'فيرموير v2', () {
      test('اختيار سيارة أخرى لا يعرض لمبة السابقة، وفحصها بلمبتها', () async {
        await open(legacy: legacy);
        await app.readDtc();
        expect((await saved('A')).milOn, isTrue);
        expect(app.lastMilStatus!.milOn, isTrue);

        app.selectVehicle(_car('B'));
        expect(app.lastMilStatus, isNull);
        device
          ..codes = '7E8 02 43 00'
          ..lamp = _off;
        await app.readDtc();
        final b = await saved('B');
        expect(b.milOn, isFalse);
        expect(b.dtcCount, 0);
        expect((await saved('A')).milOn, isTrue);
      });

      test('أول فحص يحمل لمبته، ولمبة تغيّرت بين فحصين تُحفظ كما قُرئت',
          () async {
        await open(legacy: legacy);
        await app.readDtc();
        final first = await saved('A');
        expect((first.milOn, first.dtcCount), (true, 1));
        device
          ..codes = '7E8 02 43 00'
          ..lamp = _off;
        await app.readDtc();
        expect((await saved('A')).milOn, isFalse);
      });

      test('لمبة لم تُقرأ تُحفظ غير معروفة، والأكواد تُحفظ', () async {
        await open(legacy: legacy);
        await app.readDtc();
        await _settle();
        device.lamp = null;
        await app.readDtc();
        final scan = await saved('A');
        expect(scan.dtcCodes, ['P0301']);
        expect(scan.milOn, isNull);
        expect(scan.dtcCount, isNull);
        expect(scan.readinessIncomplete, isEmpty);
      });
    });
  }

  test('رد لمبة وصل بعد تغيير السيارة لا يُنسب للجديدة', () async {
    await open();
    final hold = device.holdLamp = Completer<void>();
    final reading = app.readDtc();
    await _settle();
    expect(app.dtcCodes, ['P0301'], reason: 'الأكواد لا تنتظر اللمبة');
    app.selectVehicle(_car('B'));
    hold.complete();
    await reading;
    await _settle();
    expect(app.lastMilStatus, isNull);
    expect(await app.healthRepository.getScans('vehicle:B'), isEmpty);
  });

  test('الفحص التلقائي يقرأ اللمبة ولا يحفظ قراءة سابقة', () async {
    await open();
    device
      ..codes = '7E8 02 43 00'
      ..lamp = _off;
    await app.readDtc();
    expect((await saved('A')).milOn, isFalse);
    device
      ..codes = '7E8 04 43 01 03 01'
      ..lamp = _on;
    await autoScan();
    final scan = await saved('A');
    expect(scan.dtcCodes, ['P0301']);
    expect(scan.milOn, isTrue);
    expect(app.buildReportData()!.milStatus!.milOn, isTrue);

    device
      ..codes = '7E8 06 43 02 03 01 04 20'
      ..lamp = null;
    await autoScan();
    expect((await saved('A')).dtcCodes, containsAll(['P0301', 'P0420']));
    expect((await saved('A')).milOn, isNull);
    expect(app.buildReportData()!.milStatus, isNull);
  });

  test('فحص شامل بلا رد عن اللمبة لا يأخذ لمبة فحص سابق', () async {
    await open();
    await app.readDtc();
    expect((await saved('A')).milOn, isTrue);
    device.lamp = null;
    final result = await app.runComprehensiveScan();
    expect(result!.faultsRead, isTrue);
    expect(result.milOn, isNull);
    final scan = await saved('A');
    expect(scan.mode, ScanMode.comprehensive);
    expect(scan.milOn, isNull);
    expect(app.buildReportData()!.milStatus, isNull);

    device.lamp = _off;
    await app.runComprehensiveScan();
    expect((await saved('A')).milOn, isFalse);
    expect(app.buildReportData()!.milStatus!.milOn, isFalse);
  });

  test('تعديلات وقود السيارة السابقة لا تبقى للجديدة', () async {
    await open();
    app.toggleLive(true);
    await app.monitor.sensorTick();
    await _settle();
    expect(app.liveStft, isNotNull);
    app.selectVehicle(_car('B'));
    expect(app.liveStft, isNull);
    expect(app.liveLtft, isNull);
  });
}
