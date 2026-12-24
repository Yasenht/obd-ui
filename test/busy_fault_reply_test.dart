/// PA-01: رد «مشغول» لا يغلق تنبيهاً ولا يؤكد مسح الأكواد.
library;

import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Dev extends BleObdService {
  Dev(this.responses);
  final Map<String, String> responses;
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];
  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  FirmwareInfo? get firmwareInfo =>
      FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!.withCapabilities(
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
    final n = command.replaceAll('\r', '').trim();
    sent.add(n);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    final known = responses[n];
    if (known != null) return known;
    if (n == 'OBD 0100') return '41 00 18 18 00 00';
    if (n.startsWith('OBD 01')) return '41 0C 0B B8 0D 00 05 5A 04 32';
    return 'NO DATA';
  }

  @override
  Future<void> dispose() => states.close();
}

const vinA = '1G1JC5444R7252367';
const vinB = '1HGCM82633A004352';
Vehicle car(String id, String vin) {
  final now = DateTime.utc(2026, 11, 1);
  return Vehicle(
      id: id, vin: vin, vehicleName: id, createdAt: now, updatedAt: now);
}

final requests = <http.Request>[];
Future<void> settle([int ms = 40]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

Future<AppController> connected(Dev device) async {
  requests.clear();
  final client = MockClient((request) async {
    requests.add(request);
    return http.Response(jsonEncode({'status': true, 'data': null}), 200,
        headers: {'content-type': 'application/json; charset=utf-8'});
  });
  final c = AppController(
    bleService: device,
    healthRepository: LocalHealthRecordRepository(),
    remoteHealthRepository: RemoteHealthRecordRepository(client: client),
    healthBackendApi: HealthBackendApi(
        baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
    systemNotifier: NoopSystemNotifier(),
    backgroundHost: NoopBackgroundMonitorHost(supported: true),
    vehicleImageFiles: MemoryImageFileStore(),
  )..startServices();
  c.selectVehicle(car('A', vinA));
  device.states.add(ObdConnectionStatus.connected);
  await settle();
  await c.monitoringSettings.load();
  await settle();
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('ردّا انشغال متتاليان في الفحص التلقائي لا يغلقان تنبيه P0217',
      () async {
    final d = Dev({
      'VIN': vinA,
      'OBDH 03': '7E8 04 43 01 02 17',
      'OBDH 07': '7E8 02 47 00',
      'OBDH 0A': '7E8 02 4A 00',
    });
    final c = await connected(d);
    // يُؤجَّل الفحص التلقائي ما دام رقم الهيكل يُقرأ: يُعاد حتى يكتمل واحد.
    for (var i = 0; i < 200 && c.monitor.scansCompleted == 0; i++) {
      await c.monitor.dtcTick();
      await settle(10);
    }
    await settle();
    expect(c.notificationCenter.activeCritical(), hasLength(1));
    d.responses['OBDH 03'] = '7E8 03 7F 03 21';
    await c.monitor.dtcTick();
    await c.monitor.dtcTick();
    await settle();
    final n = c.notificationCenter.notifications
        .firstWhere((n) => n.dtcCode == 'P0217');
    printOnFailure('codes=${c.dtcCodes} resolved=${n.isResolved} '
        'note=${n.resolutionNote}');
    expect(n.isResolved, isFalse);
    expect(c.dtcCodes, ['P0217']);
    c.dispose();
  });

  test('رد الانشغال بعد أمر المسح ليس «مُسحت»', () async {
    final d = Dev({
      'VIN': vinA,
      'DTCCLR': 'OK',
      'OBD 010D': '41 0D 00',
      'OBDH 03': '7E8 03 7F 03 21',
      'OBDH 07': '7E8 03 7F 07 21',
      'OBDH 0A': '7E8 03 7F 0A 11',
    });
    final c = await connected(d);
    final r = await c.clearFaultCodes();
    printOnFailure('result=$r error=${c.error}');
    expect('$r', isNot(contains('cleared')));
    c.dispose();
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('الفحص الشامل: كود من وحدة وانشغال أخرى يبقيان الأكواد السابقة',
      () async {
    final d = Dev({
      'VIN': vinA,
      'OBDH 0100': '7E8 06 41 00 BE 3F A8 10\n7E9 06 41 00 80 00 00 00',
      'OBDH 03': '7E8 04 43 01 03 01\n7E9 04 43 01 07 00',
      'OBDH 07': '7E8 02 47 00',
      'OBDH 0A': '7E8 02 4A 00',
    });
    final c = await connected(d);
    await c.readDtc();
    expect(c.dtcCodes, containsAll(<String>['P0301', 'P0700']));
    d.responses['OBDH 03'] = '7E8 04 43 01 02 17\n7E9 03 7F 03 21';
    final result = await c.runComprehensiveScan();
    expect(result!.faultsRead, isFalse);
    expect(c.dtcCodes, containsAll(<String>['P0217', 'P0301', 'P0700']));
    c.dispose();
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('الفحص الشامل: رفض كامل لا يمسح القائمة ويُظهر السبب', () async {
    final d = Dev({
      'VIN': vinA,
      'OBDH 0100': '7E8 06 41 00 BE 3F A8 10',
      'OBDH 03': '7E8 04 43 01 03 01',
      'OBDH 07': '7E8 02 47 00',
      'OBDH 0A': '7E8 02 4A 00',
    });
    final c = await connected(d);
    await c.readDtc();
    d.responses['OBDH 03'] = '7E8 03 7F 03 22';
    await c.runComprehensiveScan();
    expect(c.dtcCodes, ['P0301']);
    expect(c.error, isNotNull);
    await c.readDtc();
    expect(c.dtcCodes, ['P0301']);
    expect(c.error, contains('رفضت'));
    c.dispose();
  }, timeout: const Timeout(Duration(seconds: 40)));
}
