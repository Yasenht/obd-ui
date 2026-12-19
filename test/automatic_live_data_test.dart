import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/body_signals.dart';
import 'package:drive_scope/models/monitoring.dart';
import 'package:drive_scope/models/sensor_anomaly.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/obd_protocol.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/body_signal_service.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:drive_scope/services/vehicle_motion_tracker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _hex(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();

/// ECU محاكى برمجياً: يعلن PIDs مدعومة ويرد على طلبات Mode 01 المفردة
/// بقيم قابلة للتغيير أثناء الاختبار (لا بيانات مركبة حقيقية).
class _SimulatedEcu extends BleObdService {
  _SimulatedEcu();

  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];
  final priorities = <String, CommandPriority>{};
  final responses = <String, String>{};

  /// PID → البايتات (بعد 41 XX). PID مُعلن بلا بايتات = يرد NO DATA.
  final pidBytes = <int, List<int>>{
    0x04: [64], // حمل 25٪
    0x05: [130], // 90°م
    0x0B: [35], // MAP 35 kPa
    0x0C: [0x0B, 0xB8], // 750 د/د
    0x0D: [0], // 0 كم/س
    0x33: [100], // بارومتر 100 kPa
  };
  Set<int> declared = {0x04, 0x05, 0x0B, 0x0C, 0x0D, 0x2F, 0x33};
  bool ecuResponds = true;
  Duration delay = Duration.zero;

  set coolant(int c) => pidBytes[0x05] = [c + 40];

  String _bitmap(int base) {
    var bits = 0;
    for (final pid in {...declared, 0x20, 0x40}) {
      if (pid > base && pid <= base + 32) bits |= 1 << (32 - (pid - base));
    }
    final bytes = [
      for (var i = 3; i >= 0; i--) _hex((bits >> (8 * i)) & 0xFF),
    ];
    return '41 ${_hex(base)} ${bytes.join(' ')}';
  }

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  /// 5.3.0: استقبال الأبواب والأضواء.
  bool bodySignals = false;

  @override
  FirmwareInfo? get firmwareInfo =>
      FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!.withCapabilities(
          'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS'
          '${bodySignals ? ',MON?' : ''};'
          'OBDMODES=01,02,03,05,06,07,09,0A');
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
    final c = command.replaceAll('\r', '').trim();
    sent.add(c);
    priorities[c] = priority;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final fixed = responses[c];
    if (fixed != null) return fixed;
    if (c == 'BATT') return '13.9';
    if (!ecuResponds) return 'NO DATA';
    if (c == 'OBD 0100') return _bitmap(0x00);
    if (c == 'OBD 0120') return _bitmap(0x20);
    if (c == 'OBD 0140') return _bitmap(0x40);
    final match = RegExp(r'^OBD 01([0-9A-F]{2})$').firstMatch(c);
    if (match != null) {
      final pid = int.parse(match.group(1)!, radix: 16);
      final bytes = pidBytes[pid];
      if (bytes == null) return 'NO DATA';
      return '41 ${_hex(pid)} ${bytes.map(_hex).join(' ')}';
    }
    return 'NO DATA';
  }

  int countOf(String command) => sent.where((c) => c == command).length;

  @override
  Future<void> dispose() => states.close();
}

Vehicle _vehicle(String id, String vin) {
  final now = DateTime.utc(2026, 11, 1);
  return Vehicle(
      id: id, vin: vin, vehicleName: 'car $id', createdAt: now, updatedAt: now);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<AppController> connect(_SimulatedEcu ecu) async {
    final client = MockClient((_) async => http.Response(
        jsonEncode({'status': true, 'data': null}), 200,
        headers: {'content-type': 'application/json; charset=utf-8'}));
    final controller = AppController(
      bleService: ecu,
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: RemoteHealthRecordRepository(client: client),
      healthBackendApi: HealthBackendApi(
          baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
      systemNotifier: NoopSystemNotifier(),
      backgroundHost: NoopBackgroundMonitorHost(),
      vehicleImageFiles: MemoryImageFileStore(),
    )..startServices();
    await controller.monitoringSettings.load();
    controller.selectVehicle(_vehicle('veh_1', '1G1JC5444R7252367'));
    ecu.states.add(ObdConnectionStatus.connected);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    return controller;
  }

  Future<void> ticks(AppController c, int n) async {
    for (var i = 0; i < n; i++) {
      await c.monitor.sensorTick();
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  test('collection starts by itself after ECU communication, no screen',
      () async {
    final ecu = _SimulatedEcu();
    final c = await connect(ecu);
    // لم يُستدعَ toggleLive ولا شاشة مفتوحة.
    expect(c.liveEnabled, isTrue);
    expect(c.ecuCommunicating, isTrue);
    expect(c.monitoringStatus.status, MonitoringStatus.active);
    expect(c.liveValue('coolant_c')?.value, 90);
    expect(ecu.priorities['OBD 0105'], CommandPriority.low,
        reason: 'collection never pre-empts user commands');

    await ticks(c, 5);
    final coolant = c.liveValue('coolant_c')!;
    expect(coolant.history.length, greaterThanOrEqualTo(5),
        reason: 'chart data accumulates before any screen opens');
    // قيمة محسوبة موسومة: MAP − البارومتر.
    final boost = c.liveValue(AppController.boostKey)!;
    expect(boost.value, -65);
    expect(boost.source, 'calculated');
    c.dispose();
  });

  test('a real door reaches Driving Mode inside the live data cycle', () async {
    SharedPreferences.setMockInitialValues({
      BodySignalService.storageKey:
          '{"vehicle:veh_1":{"doorFrontLeft":["680:1:1:1"]}}',
    });
    final ecu = _SimulatedEcu()
      ..bodySignals = true
      ..responses.addAll({
        'MON=0': 'OK',
        'MON+680': 'OK',
        'MONV?': 'N=1;AGE=50;ERR=NONE;680:2:4:1142:1142',
      });
    final c = await connect(ecu);
    await ticks(c, 2);
    bool listens(String command) => command.startsWith('MON');
    expect(ecu.sent.where(listens), isEmpty, reason: 'no screen shows it');
    expect(VehicleMotionSample.of(c).body, isNull);

    c.bodySignals.watch();
    await ticks(c, 1);
    expect(VehicleMotionSample.of(c).body, {BodySignal.doorFrontLeft: true});
    expect(c.liveValue('coolant_c')?.value, 90, reason: 'OBD data unaffected');

    ecu.states.add(ObdConnectionStatus.disconnected);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(VehicleMotionSample.of(c).body, isNull);
    c.bodySignals.unwatch();
    c.dispose();
  });

  test('older firmware is never sent a listening command', () async {
    SharedPreferences.setMockInitialValues({
      BodySignalService.storageKey:
          '{"vehicle:veh_1":{"doorFrontLeft":["680:1:1:1"]}}',
    });
    final ecu = _SimulatedEcu();
    final c = await connect(ecu);
    c.bodySignals.watch();
    await ticks(c, 3);
    expect(ecu.sent.where((command) => command.startsWith('MON')), isEmpty);
    c.dispose();
  });

  test('Bluetooth alone is not vehicle communication', () async {
    final ecu = _SimulatedEcu()..ecuResponds = false;
    final c = await connect(ecu);
    expect(c.liveEnabled, isTrue);
    expect(c.ecuCommunicating, isFalse);
    expect(c.monitoringStatus.status, MonitoringStatus.vehicleDisconnected);
    expect(c.liveError, contains('ستُعاد المحاولة'));
    expect(c.liveValues.where((v) => v.source == 'ecu'), isEmpty);
    // لا إعادة اكتشاف في كل دورة (يُعاد كل 15 ث).
    final probes = ecu.countOf('OBD 0100');
    await ticks(c, 4);
    expect(ecu.countOf('OBD 0100'), probes);
    c.dispose();
  });

  test('declared-but-silent PIDs are backed off, others keep flowing',
      () async {
    final ecu = _SimulatedEcu(); // 0x2F مُعلن ولا يرد
    final c = await connect(ecu);
    await ticks(c, 16);
    expect(c.livePausedPids, contains(0x2F));
    final asked = ecu.countOf('OBD 012F');
    await ticks(c, 12);
    expect(ecu.countOf('OBD 012F'), asked);
    expect(c.liveValue('coolant_c')!.count, greaterThan(20));
    c.dispose();
  });

  test('anomaly → one notification via the existing center, then recovery',
      () async {
    final ecu = _SimulatedEcu();
    final c = await connect(ecu);
    // قفزة 90→124 خلال ثانيتين غير معقولة فيزيائياً: أول قراءة تُعلَّق
    // وتتأكد في التالية، ثم قراءتان للحرج.
    ecu.coolant = 124;
    await ticks(c, 3);
    final alert = c.notificationCenter
        .activeCritical(vehicleId: 'vehicle:veh_1')
        .single;
    expect(alert.dedupeKey, 'sensor:coolant_critical');
    final details = alert.anomaly!;
    expect(details.sensorKey, 'coolant_c');
    expect(details.pid, 0x05);
    expect(details.previousValue, isNotNull);
    expect(details.operatingCondition, isNotNull);
    final record = c.anomalyTracker.openFor('vehicle:veh_1').single;
    expect(details.anomalyId, record.id);
    expect(c.sensorStatus('coolant_c', DateTime.now()), SensorStatus.critical);
    expect(c.notificationForAnomaly(record)?.id, alert.id);

    await ticks(c, 10); // الحالة مستمرة: لا تكرار
    expect(
        c.notificationCenter.notifications
            .where((n) => n.conditionKey == 'coolant'),
        hasLength(1));
    expect(c.anomalyTracker.recordsFor('vehicle:veh_1'), hasLength(1));

    ecu.coolant = 92;
    await ticks(c, 4);
    expect(c.notificationCenter.byId(alert.id)!.isResolved, isTrue);
    expect(record.status, SensorAnomalyStatus.recovered);
    expect(c.sensorStatus('coolant_c', DateTime.now()), SensorStatus.normal);
    c.dispose();
  });

  test('a DTC for the same condition does not ring twice', () async {
    final ecu = _SimulatedEcu()
      ..responses['OBDH 03'] = '7E8 04 43 01 02 17'; // P0217
    final c = await connect(ecu);
    // قفزة 90→124 خلال ثانيتين غير معقولة فيزيائياً: أول قراءة تُعلَّق
    // وتتأكد في التالية، ثم قراءتان للحرج.
    ecu.coolant = 124;
    await ticks(c, 3);
    expect(c.notificationCenter.activeCritical(), hasLength(1));
    await c.monitor.dtcTick();
    await ticks(c, 1);
    expect(
        c.notificationCenter.notifications.where((n) => n.dtcCode == 'P0217'),
        isEmpty,
        reason: 'same event: the sensor alert already covers it');
    expect(c.notificationCenter.activeCritical(), hasLength(1));
    final record = c.anomalyTracker.openFor('vehicle:veh_1').single;
    expect(record.relatedDtcs, contains('P0217'));
    c.dispose();
  });

  test('user pause is respected; resume collects immediately', () async {
    final ecu = _SimulatedEcu();
    final c = await connect(ecu);
    c.toggleLive(false);
    expect(c.liveEnabled, isFalse);
    expect(c.monitoringSettings.preferences.sensorMonitoring, isFalse);
    final before = ecu.countOf('OBD 0105');
    await ticks(c, 3);
    expect(ecu.countOf('OBD 0105'), before);
    c.toggleLive(true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(c.liveEnabled, isTrue);
    expect(ecu.countOf('OBD 0105'), greaterThan(before));
    c.dispose();
  });

  test('reconnection revalidates: an unresolved condition can recover',
      () async {
    final ecu = _SimulatedEcu();
    final c = await connect(ecu);
    // قفزة 90→124 خلال ثانيتين غير معقولة فيزيائياً: أول قراءة تُعلَّق
    // وتتأكد في التالية، ثم قراءتان للحرج.
    ecu.coolant = 124;
    await ticks(c, 3);
    final id = c.notificationCenter.activeCritical().single.id;
    ecu.states.add(ObdConnectionStatus.disconnected);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(c.liveEnabled, isFalse);
    expect(c.monitoringStatus.status, MonitoringStatus.bluetoothDisconnected);
    // القيم السابقة باقية للعرض (قديمة لاحقاً) ولا تُعدّ حية.
    expect(c.liveValue('coolant_c'), isNotNull);

    ecu.coolant = 91;
    ecu.states.add(ObdConnectionStatus.connected);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(c.liveEnabled, isTrue);
    await ticks(c, 3);
    expect(c.notificationCenter.byId(id)!.isResolved, isTrue);
    c.dispose();
  });

  test('switching vehicles isolates readings and anomalies', () async {
    final ecu = _SimulatedEcu();
    final c = await connect(ecu);
    // قفزة 90→124 خلال ثانيتين غير معقولة فيزيائياً: أول قراءة تُعلَّق
    // وتتأكد في التالية، ثم قراءتان للحرج.
    ecu.coolant = 124;
    await ticks(c, 3);
    expect(c.anomalyTracker.openFor('vehicle:veh_1'), hasLength(1));
    c.selectVehicle(_vehicle('veh_2', '1HGCM82633A004352'));
    ecu.coolant = 90;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(c.liveValue('coolant_c')?.value, 90,
        reason: 'previous vehicle readings were cleared');
    expect(c.anomalyTracker.openFor('vehicle:veh_2'), isEmpty);
    expect(c.sensorAnomalies('coolant_c'), isEmpty);
    expect(c.anomalyTracker.openFor('vehicle:veh_1'), hasLength(1));
    c.dispose();
  });

  test('continuous collection never makes user reads "busy"', () async {
    final ecu = _SimulatedEcu()
      ..responses['OBD 01A6'] = '41 A6 00 1C 3F 4A'
      ..delay = const Duration(milliseconds: 15);
    final c = await connect(ecu);
    final tick = c.monitor.sensorTick();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(c.liveFetching, isTrue);
    final km = await c.readOdometerFromVehicle();
    await tick;
    expect(c.lastVehicleReadError, isNot(ObdErrorKind.busy));
    expect(km, 185121.0);
    c.dispose();
  });
}
