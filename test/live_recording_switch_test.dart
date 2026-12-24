/// PA-14: تغيير المركبة أثناء التسجيل كان يمسح كل تسجيلاتها المحفوظة.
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
import 'package:drive_scope/services/vehicle_management_api.dart';
import 'package:drive_scope/vehicle_details_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Device extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  bool engineOn = true;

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
    final name = command.replaceAll('\r', '').trim();
    if (name == 'OBD 0100') return '41 00 18 18 00 00';
    if (name.startsWith('OBD 01')) {
      return '41 0C ${engineOn ? '0B B8' : '00 00'} 0D 00 05 5A 04 32';
    }
    return 'NO DATA';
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

String _key(String id) => 'live_recordings_v1.vehicle:$id';

List<Map<String, dynamic>> _saved(String id, int count) => [
      for (var i = 1; i <= count; i++)
        {'id': '$id-$i', 'vehicleId': 'vehicle:$id'}
    ];

Future<List<String>> _stored(String id) async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(_key(id));
  if (raw == null) return const [];
  return [for (final item in jsonDecode(raw) as List) '${item['id']}'];
}

Future<void> _settle([int milliseconds = 60]) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppController app;

  Future<void> open(Map<String, int> saved, {bool engineOn = true}) async {
    SharedPreferences.setMockInitialValues({
      for (final MapEntry(key: id, value: count) in saved.entries)
        _key(id): jsonEncode(_saved(id, count)),
    });
    final client = MockClient((request) async => request.method == 'DELETE'
        ? http.Response('', 204)
        : http.Response(
            jsonEncode({
              'status': true,
              'data': request.url.path.endsWith('/notifications') ? [] : null
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'}));
    final device = _Device()..engineOn = engineOn;
    app = AppController(
      bleService: device,
      vehicleDetailsRepository: VehicleDetailsRepository(
          api: HttpVehicleManagementApi(
              baseUrl: 'https://api.test/api', client: client)),
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: RemoteHealthRecordRepository(client: client),
      healthBackendApi: HealthBackendApi(
          baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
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
    // المراقبة تبدأ بعد قراءة رقم الهيكل؛ وقت ثابت لا يكفي على جهاز مشغول.
    for (var i = 0; i < 200 && !app.monitor.running; i++) {
      await _settle(10);
    }
  }

  Future<void> record() async {
    app.startLiveRecording();
    expect(app.liveRecording, isTrue);
    await app.monitor.sensorTick();
    await _settle();
    expect(app.liveRecordedSampleCount, greaterThan(0));
  }

  test('تغيير المركبة أثناء التسجيل يحفظ الجديد ويبقي القديم', () async {
    await open({'A': 2, 'B': 1});
    await record();
    app.selectVehicle(_car('B'));
    await _settle(100);

    final a = await _stored('A');
    expect(a, hasLength(3));
    expect(a.first, startsWith('rec-'));
    expect(a.skip(1), ['A-1', 'A-2']);
    expect(await _stored('B'), ['B-1']);
    expect(app.liveRecordings.map((r) => r['id']), ['B-1']);

    app.selectVehicle(_car('A'));
    await _settle();
    expect(app.liveRecordings.map((r) => r['id']), a);
  });

  test('إغلاق المركبة أثناء التسجيل يبقي تسجيلاتها', () async {
    await open({'A': 2});
    await record();
    app.deselectVehicle();
    await _settle(100);
    expect(await _stored('A'), hasLength(3));
  });

  test('إيقاف عادي: الأحدث أولاً، والحد 20', () async {
    await open({'A': 20});
    await record();
    final done = await app.stopLiveRecording();
    final a = await _stored('A');
    expect(a, hasLength(20));
    expect(a.first, done!['id']);
    expect(a.last, 'A-19');
    expect(app.liveRecordings.map((r) => r['id']), a);
  });

  test('تنقل سريع بين مركبتين لا يخلط قائمتيهما', () async {
    await open({'A': 2, 'B': 1});
    app.selectVehicle(_car('B'));
    app.selectVehicle(_car('A'));
    app.selectVehicle(_car('B'));
    await _settle(100);
    expect(app.liveRecordings.map((r) => r['id']), ['B-1']);
  });

  test('حذف المركبة أثناء التسجيل لا يعيد تسجيلاتها', () async {
    // محرك متوقف: لا رحلة جارية تمنع الحذف.
    await open({'A': 2}, engineOn: false);
    await record();
    expect(await app.deleteVehicle('A'), VehicleDeletion.deleted);
    await _settle(100);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(_key('A')), isFalse);
    expect(app.outbox.items.where((i) => i.vehicleId == 'vehicle:A'), isEmpty);
  });

  test('حذف تحليل محفوظ ثم تغيير المركبة فوراً يبقي بقية تحليلاتها', () async {
    await open({});
    const key = 'multi_analysis_v1.vehicle:A';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        key,
        jsonEncode([
          for (final id in ['an-1', 'an-2'])
            {'analysisId': id, 'status': 'completed', 'summary': id}
        ]));
    app.selectVehicle(_car('B'));
    app.selectVehicle(_car('A'));
    await _settle();
    expect(app.multiAnalysisHistory, hasLength(2));

    final deletion =
        app.deleteCachedMultiAnalysis(app.multiAnalysisHistory.first);
    app.selectVehicle(_car('B'));
    await deletion;
    final left = jsonDecode(prefs.getString(key)!) as List;
    expect(left.map((item) => (item as Map)['analysisId']), ['an-2']);
  });
}
