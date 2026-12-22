import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/monitoring.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// جهاز OBD وهمي (محاكاة برمجية فقط) بردود قابلة للتغيير أثناء الاختبار.
class _FakeDevice extends BleObdService {
  _FakeDevice(this.responses, {this.firmware});

  final Map<String, String> responses;
  final FirmwareInfo? firmware;
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];
  final priorities = <String, CommandPriority>{};

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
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
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async =>
      DeviceRuntimeStatus(receivedAt: DateTime.utc(2026), obdReady: obdReady);
  bool obdReady = true;
  void Function(String command)? onCommand;

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final normalized = command.replaceAll('\r', '').trim();
    sent.add(normalized);
    onCommand?.call(normalized);
    priorities[normalized] = priority;
    final known = responses[normalized];
    if (known != null) return known;
    // ECU يرد (فيرموير v2): اكتشاف PIDs المدعومة (04، 05، 0C، 0D) وقيم
    // Mode 01 صالحة — حتى يتحقق "التواصل مع المركبة" لا البلوتوث وحده.
    if (ecuResponds && firmware != null) {
      if (normalized == 'OBD 0100') return '41 00 18 18 00 00';
      if (normalized.startsWith('OBD 01')) {
        return '41 0C 0B B8 0D 00 05 5A 04 32';
      }
    }
    return 'NO DATA';
  }

  /// المركبة ترد على طلبات البيانات الحية.
  bool ecuResponds = true;

  @override
  Future<void> dispose() => states.close();
}

const _vin = '1G1JC5444R7252367';
const _vin2 = '1HGCM82633A004352';

FirmwareInfo _v2() => FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!
    .withCapabilities('BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;'
        'OBDMODES=01,02,03,05,06,07,09,0A');

Vehicle _vehicle(String id, String vin, String name) {
  final now = DateTime.utc(2026, 11, 1);
  return Vehicle(
      id: id, vin: vin, vehicleName: name, createdAt: now, updatedAt: now);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late List<http.Request> requests;
  late NoopSystemNotifier notifier;
  late NoopBackgroundMonitorHost host;

  Future<AppController> connected(_FakeDevice device) async {
    requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response(jsonEncode({'status': true, 'data': null}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    notifier = NoopSystemNotifier();
    host = NoopBackgroundMonitorHost(supported: true);
    final controller = AppController(
      bleService: device,
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: RemoteHealthRecordRepository(client: client),
      healthBackendApi: HealthBackendApi(
          baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
      systemNotifier: notifier,
      backgroundHost: host,
      vehicleImageFiles: MemoryImageFileStore(),
    )..startServices();
    controller.selectVehicle(_vehicle('veh_1', _vin, 'Family car'));
    device.states.add(ObdConnectionStatus.connected);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await controller.monitoringSettings.load();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    return controller;
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  test('auto-scan: critical fault alerts locally, records once, resolves',
      () async {
    final device =
        _FakeDevice({'OBDH 03': '7E8 04 43 01 02 17'}, firmware: _v2());
    final controller = await connected(device);
    expect(controller.monitor.running, isTrue);
    expect(controller.monitoringStatus.status, MonitoringStatus.active);

    await controller.monitor.dtcTick();
    await settle();

    // تنبيه حرج محلي فوري (لا انتظار لتحليل الخادم) مع النظام والعداد.
    final critical = controller.notificationCenter
        .activeCritical(vehicleId: 'vehicle:veh_1');
    expect(critical.single.dtcCode, 'P0217');
    expect(critical.single.system, 'نظام تبريد المحرك');
    expect(critical.single.recommendation, isNotNull);
    expect(notifier.shown.single.critical, isTrue);
    expect(notifier.shown.single.sticky, isTrue);
    // قراءة الأكواد بأولوية منخفضة كي لا تعطّل أوامر المستخدم.
    expect(device.priorities['OBDH 03'], CommandPriority.low);
    expect(controller.dtcCodes, ['P0217']);

    await controller.loadHealthData();
    bool auto(s) => s.details?['trigger'] == 'automatic';
    expect(controller.healthScans.where(auto), hasLength(1));

    // فحوصات بلا تغيير: لا سجلات مكررة.
    await controller.monitor.dtcTick();
    await controller.monitor.dtcTick();
    await settle();
    await controller.loadHealthData();
    expect(controller.healthScans.where(auto), hasLength(1));
    expect(controller.monitor.scansCompleted, 3);

    // الكود اختفى: الحرج يُحل ويُزال إشعار النظام، ويُسجَّل التغيير.
    device.responses['OBDH 03'] = '7E8 02 43 00';
    await controller.monitor.dtcTick();
    await settle();
    // DS-22: غياب واحد لا يكفي، والتأكيد في الفحص التالي.
    expect(controller.notificationCenter.activeCritical(), hasLength(1));
    await controller.monitor.dtcTick();
    await settle();
    expect(controller.notificationCenter.activeCritical(), isEmpty);
    expect(controller.notificationCenter.byId(critical.single.id)!.isResolved,
        isTrue);
    expect(notifier.cancelled, contains(critical.single.id));
    await controller.loadHealthData();
    expect(controller.healthScans.where(auto), hasLength(2));

    // قراءة فقط: لا مسح ولا برمجة.
    expect(device.sent, isNot(contains('DTCCLR')));
    expect(device.sent, isNot(contains('04')));

    // السجل والتنبيه أُرسلا للخادم عبر صندوق الإرسال.
    await controller.syncPendingSubmissions();
    expect(
        requests.any(
            (r) => r.method == 'POST' && r.url.path.endsWith('/notifications')),
        isTrue);
    controller.dispose();
  });

  // DS-22: وضع لم يُقرأ كان يُعلن زوال أعطاله ثم عودتها.
  group('قراءة ناقصة لا تعني زوال العطل', () {
    Future<(AppController, _FakeDevice)> withPending() async {
      final device = _FakeDevice({
        'OBDH 03': '7E8 04 43 01 03 01',
        'OBDH 07': '7E8 04 47 01 01 71',
        'OBDH 0A': '7E8 02 4A 00',
      }, firmware: _v2());
      final controller = await connected(device);
      await controller.monitor.dtcTick();
      await settle();
      expect(controller.dtcCodes, containsAll(<String>['P0301', 'P0171']));
      return (controller, device);
    }

    Future<int> autoScans(AppController c) async {
      await c.loadHealthData();
      return c.healthScans
          .where((s) => s.details?['trigger'] == 'automatic')
          .length;
    }

    VehicleNotification alert(AppController c) =>
        c.notificationCenter.notifications
            .firstWhere((n) => n.dtcCode == 'P0171');

    test('الفحص التلقائي: لا «زال» ولا «عاد» ولا جلسات زائدة', () async {
      final (controller, device) = await withPending();
      final alerts = controller.notificationCenter.notifications.length;
      device.responses['OBDH 07'] = 'ERR:TIMEOUT';
      for (var i = 0; i < 3; i++) {
        await controller.monitor.dtcTick();
      }
      device.responses['OBDH 07'] = '7E8 04 47 01 01 71';
      await controller.monitor.dtcTick();
      await settle();
      expect(controller.dtcCodes, containsAll(<String>['P0301', 'P0171']));
      expect(alert(controller).isResolved, isFalse);
      expect(controller.notificationCenter.notifications, hasLength(alerts));
      expect(await autoScans(controller), 1);
      final record =
          controller.healthDtcRecords.firstWhere((r) => r.code == 'P0171');
      expect(record.activeInLatestScan, isTrue);
      expect(record.reappearanceCount, 0);
      controller.dispose();
    });

    test('عطل جديد أثناء القراءة الناقصة: ينبّه فوراً ويبقى السابق', () async {
      final (controller, device) = await withPending();
      device.responses
        ..['OBDH 07'] = 'ERR:TIMEOUT'
        ..['OBDH 03'] = '7E8 06 43 02 03 01 02 17';
      await controller.monitor.dtcTick();
      await settle();
      expect(controller.notificationCenter.activeCritical().single.dtcCode,
          'P0217');
      expect(controller.dtcCodes,
          containsAll(<String>['P0301', 'P0217', 'P0171']));
      await controller.loadHealthData();
      expect(
          controller.healthDtcRecords
              .firstWhere((r) => r.code == 'P0171')
              .activeInLatestScan,
          isTrue);
      controller.dispose();
    });

    test('زر القراءة والفحص الشامل: المعلّق الذي لم يُقرأ يبقى', () async {
      final (controller, device) = await withPending();
      device.responses['OBDH 07'] = 'ERR:TIMEOUT';
      await controller.readDtc();
      expect(controller.dtcCodes, containsAll(<String>['P0301', 'P0171']));
      device.responses['OBDH 0100'] = '7E8 06 41 00 BE 3F A8 10';
      final result = await controller.runComprehensiveScan();
      expect(result!.faultsRead, isTrue);
      expect(result.unreadStates.map((s) => s.name), ['pending']);
      expect(controller.dtcCodes, containsAll(<String>['P0301', 'P0171']));
      // رد فعلي «لا معلّقة»: يزول فوراً بطلب المستخدم.
      device.responses['OBDH 07'] = '7E8 02 47 00';
      await controller.readDtc();
      expect(controller.dtcCodes, ['P0301']);
      controller.dispose();
    });

    test('مسح المستخدم لا ينتظر تأكيداً', () async {
      final (controller, device) = await withPending();
      device.responses
        ..['DTCCLR'] = 'OK'
        ..['OBDH 03'] = '7E8 02 43 00'
        ..['OBDH 07'] = '7E8 02 47 00';
      await controller.clearFaultCodes();
      expect(controller.dtcCodes, isEmpty);
      await controller.monitor.dtcTick();
      await settle();
      expect(controller.dtcCodes, isEmpty);
      expect(alert(controller).isResolved, isTrue);
      controller.dispose();
    });
  });

  // DS-17: رد "OK" يعني استلام الطلب فقط، لا نجاح المسح.
  group('مسح الأكواد يُتأكد منه بالقراءة', () {
    const none = {
      'OBDH 03': '7E8 02 43 00',
      'OBDH 07': '7E8 02 47 00',
      'OBDH 0A': '7E8 02 4A 00',
    };

    Future<(AppController, _FakeDevice)> withFault() async {
      final device = _FakeDevice({
        ...none,
        'OBDH 03': '7E8 04 43 01 03 01',
        'OBD 010D': '41 0D 00',
        'DTCCLR': 'OK',
      }, firmware: _v2());
      final controller = await connected(device);
      controller.clearCheckDelays =
          List.filled(3, const Duration(milliseconds: 1));
      await controller.readDtc();
      expect(controller.dtcCodes, ['P0301']);
      device.sent.clear();
      return (controller, device);
    }

    Future<bool> recordedClear(AppController controller) async =>
        (await controller.healthRepository.getDtcRecords('vehicle:veh_1'))
            .any((r) => r.manuallyClearedAt != null);

    test('اختفت الأكواد: تأكد المسح وسُجّل', () async {
      final (controller, device) = await withFault();
      device.onCommand = (c) {
        if (c == 'DTCCLR') device.responses.addAll(none);
      };
      expect(await controller.clearFaultCodes(), DtcClearOutcome.cleared);
      expect(controller.dtcCodes, isEmpty);
      expect(controller.codesClearedAt, isNotNull);
      expect(await recordedClear(controller), isTrue);
      expect(controller.clearingCodes, isFalse);
      expect(controller.busy, isFalse);
      controller.dispose();
    });

    test('الجهاز نفّذ المسح متأخراً: قراءة ثانية تكشفه', () async {
      final (controller, device) = await withFault();
      var reads = 0;
      device.onCommand = (c) {
        if (c == 'OBDH 03' && ++reads == 2) device.responses.addAll(none);
      };
      expect(await controller.clearFaultCodes(), DtcClearOutcome.cleared);
      expect(reads, 2);
      controller.dispose();
    });

    test('السيارة رفضت: الكود باقٍ ولا يُسجَّل مسح', () async {
      final (controller, device) = await withFault();
      expect(await controller.clearFaultCodes(), DtcClearOutcome.stillPresent);
      expect(controller.dtcCodes, ['P0301']);
      expect(controller.codesClearedAt, isNull);
      expect(await recordedClear(controller), isFalse);
      expect(device.sent.where((c) => c == 'DTCCLR'), hasLength(1));
      controller.dispose();
    });

    test('الأكواد الدائمة تبقى ظاهرة بعد مسح ناجح', () async {
      final (controller, device) = await withFault();
      device.onCommand = (c) {
        if (c == 'DTCCLR') {
          device.responses
            ..addAll(none)
            ..['OBDH 0A'] = '7E8 04 4A 01 03 01';
        }
      };
      expect(await controller.clearFaultCodes(), DtcClearOutcome.cleared);
      expect(controller.scannedDtcs.single.state, DtcState.permanent);
      controller.dispose();
    });

    test('لا رد بعد المسح: لم يتأكد، والقائمة السابقة باقية', () async {
      final (controller, device) = await withFault();
      device.onCommand = (c) {
        if (c == 'DTCCLR') device.responses['OBDH 03'] = 'ERR:TIMEOUT';
      };
      expect(await controller.clearFaultCodes(), DtcClearOutcome.unverified);
      expect(controller.dtcCodes, ['P0301']);
      expect(await recordedClear(controller), isFalse);
      controller.dispose();
    });

    test('فيرموير 5.4.0: رفض السيارة يُشرح، ولا تتغير الأكواد', () async {
      final (controller, device) = await withFault();
      device.responses['DTCCLR'] = 'ERR:REFUSED';
      expect(await controller.clearFaultCodes(), isNull);
      expect(controller.error, contains('رفضت السيارة'));
      expect(controller.dtcCodes, ['P0301']);
      expect(await recordedClear(controller), isFalse);
      controller.dispose();
    });

    test('فيرموير 5.4.0: رد غير واضح تحسمه القراءة', () async {
      final (controller, device) = await withFault();
      device.responses['DTCCLR'] = 'ERR:TIMEOUT';
      expect(await controller.clearFaultCodes(), DtcClearOutcome.stillPresent);
      device.onCommand = (c) {
        if (c == 'DTCCLR') {
          device.responses
            ..addAll(none)
            ..['DTCCLR'] = 'ERR:TIMEOUT';
        }
      };
      expect(await controller.clearFaultCodes(), DtcClearOutcome.cleared);
      expect(controller.dtcCodes, isEmpty);
      controller.dispose();
    });

    test('اتصال السيارة غير جاهز أو هي تتحرك: لا يُرسل المسح', () async {
      final (controller, device) = await withFault();
      device.obdReady = false;
      expect(await controller.clearFaultCodes(), isNull);
      expect(controller.error, contains('غير جاهز'));
      device
        ..obdReady = true
        ..responses['OBD 010D'] = '41 0D 14';
      expect(await controller.clearFaultCodes(), isNull);
      expect(controller.error, contains('20 km/h'));
      expect(device.sent, isNot(contains('DTCCLR')));
      controller.dispose();
    });

    test('انقطع الاتصال بعد الإرسال: لا تُنسب نتيجة', () async {
      final (controller, device) = await withFault();
      controller.clearCheckDelays = const [Duration(milliseconds: 40)];
      device.onCommand = (c) {
        if (c == 'DTCCLR') {
          scheduleMicrotask(
              () => Future<void>.delayed(const Duration(milliseconds: 10), () {
                    device.states.add(ObdConnectionStatus.disconnected);
                  }));
        }
      };
      expect(await controller.clearFaultCodes(), DtcClearOutcome.unverified);
      expect(await recordedClear(controller), isFalse);
      controller.dispose();
    });
  });

  test('pending → confirmed raises a status-change alert', () async {
    final device = _FakeDevice({
      'OBDH 03': '7E8 02 43 00',
      'OBDH 07': '7E8 04 47 01 01 71',
    }, firmware: _v2());
    final controller = await connected(device);
    await controller.monitor.dtcTick();
    await settle();
    expect(
        controller.notificationCenter.notifications.where((n) =>
            n.dtcCode == 'P0171' && n.type == VehicleNotificationType.newFault),
        hasLength(1));

    device.responses
      ..['OBDH 03'] = '7E8 04 43 01 01 71'
      ..remove('OBDH 07');
    await controller.monitor.dtcTick();
    await settle();
    final status = controller.notificationCenter.notifications
        .where((n) => n.type == VehicleNotificationType.faultStatusChanged);
    expect(status.single.dtcCode, 'P0171');
    controller.dispose();
  });

  test('disconnection suspends monitoring; reconnection resumes', () async {
    final device = _FakeDevice({}, firmware: _v2());
    final controller = await connected(device);
    expect(controller.monitor.running, isTrue);
    device.states.add(ObdConnectionStatus.disconnected);
    await settle();
    expect(controller.monitor.running, isFalse);
    expect(controller.monitoringStatus.status,
        MonitoringStatus.bluetoothDisconnected);
    device.states.add(ObdConnectionStatus.connected);
    await settle();
    expect(controller.monitor.running, isTrue);
    controller.dispose();
  });

  test('sensor monitoring alerts without the live screen (legacy fw)',
      () async {
    final device = _FakeDevice({
      '0105': '41 05 A1', // 121°م
      '010C': '41 0C 0B B8', // 750 د/د
      '010D': '41 0D 00',
      'BATT': '12.6',
    });
    final controller = await connected(device);
    // الجمع بدأ تلقائياً بعد الاتصال — بلا فتح شاشة البيانات الحية.
    expect(controller.liveEnabled, isTrue);
    for (var i = 0; i < 2; i++) {
      await controller.monitor.sensorTick();
    }
    await settle();
    final alert = controller.notificationCenter
        .activeCritical(vehicleId: 'vehicle:veh_1')
        .single;
    expect(alert.dedupeKey, 'sensor:coolant_critical');
    expect(alert.sensorValue, 121);
    expect(controller.liveCoolant, 121);
    expect(controller.monitor.lastSensorAt, isNotNull);

    // الحالة نفسها لا تتكرر مع كل قراءة.
    for (var i = 0; i < 6; i++) {
      await controller.monitor.sensorTick();
    }
    await settle();
    expect(
        controller.notificationCenter.notifications
            .where((n) => n.conditionKey == 'coolant'),
        hasLength(1));
    controller.dispose();
  });

  test('alerts and scans stay with their own vehicle', () async {
    final device =
        _FakeDevice({'OBDH 03': '7E8 04 43 01 02 17'}, firmware: _v2());
    final controller = await connected(device);
    await controller.monitor.dtcTick();
    await settle();
    expect(
        controller.notificationCenter
            .activeCritical(vehicleId: 'vehicle:veh_1'),
        hasLength(1));

    controller.selectVehicle(_vehicle('veh_2', _vin2, 'Work van'));
    device.responses['OBDH 03'] = '7E8 02 43 00';
    await settle();
    expect(controller.monitor.vehicleKey, 'vehicle:veh_2');
    expect(
        controller.notificationCenter
            .activeCritical(vehicleId: 'vehicle:veh_2'),
        isEmpty);
    await controller.monitor.dtcTick();
    await settle();
    // اختفاء الكود في المركبة الثانية لا يحل حرج المركبة الأولى.
    expect(
        controller.notificationCenter
            .activeCritical(vehicleId: 'vehicle:veh_1'),
        hasLength(1));
    expect(controller.vehicleLabels,
        {'vehicle:veh_1': 'Family car', 'vehicle:veh_2': 'Work van'});
    controller.dispose();
  });

  test('background service follows preferences and reports honestly', () async {
    final device = _FakeDevice({}, firmware: _v2());
    final controller = await connected(device);
    await settle();
    expect(host.running, isTrue);
    expect(host.texts.first, contains('المراقبة نشطة'));

    controller.onAppLifecycleChanged(AppLifecycleState.paused);
    expect(controller.monitoringStatus.status, MonitoringStatus.active,
        reason: 'the foreground service keeps it running');

    await controller.updateMonitoringPreferences(controller
        .monitoringSettings.preferences
        .copyWith(backgroundMonitoring: false));
    await settle();
    expect(host.running, isFalse);
    expect(controller.monitoringStatus.status,
        MonitoringStatus.backgroundUnavailable);
    controller.onAppLifecycleChanged(AppLifecycleState.resumed);
    expect(controller.monitoringStatus.status, MonitoringStatus.active);
    controller.dispose();
  });

  test('DS-38: توفير البطارية لا يعمل والتطبيق مفتوح أو المحرك يعمل', () async {
    final device = _FakeDevice({}, firmware: _v2());
    final controller = await connected(device);
    await controller.monitor.sensorTick();
    controller.onAppLifecycleChanged(AppLifecycleState.paused);
    expect(controller.liveRpm, greaterThan(0));
    expect(controller.batterySaving, isFalse);
    expect(
        controller.liveRefreshInterval, lessThan(const Duration(seconds: 15)));
    controller.dispose();
  });

  test('DS-38: المحرك متوقف في الخلفية: فترات أطول وإشعار يوضح ذلك', () async {
    final device = _FakeDevice({}, firmware: _v2());
    final controller = await connected(device);
    controller.onAppLifecycleChanged(AppLifecycleState.paused);
    final now = DateTime.now();
    for (var ago = 180; ago >= 0; ago -= 15) {
      controller.engineIdle
          .update(now.subtract(Duration(seconds: ago)), rpm: 0, speed: 0);
    }
    expect(controller.batterySaving, isTrue);
    expect(controller.liveRefreshInterval, const Duration(seconds: 15));
    await controller.monitor.dtcTick();
    await settle();
    expect(host.texts.last, contains('توفير البطارية: المحرك متوقف'));
    expect(
        controller.monitor.nextDtcScanAt!
            .difference(DateTime.now().toUtc())
            .inMinutes,
        greaterThanOrEqualTo(9));

    // فتح التطبيق يعيد السرعة الكاملة فوراً.
    controller.onAppLifecycleChanged(AppLifecycleState.resumed);
    await settle();
    expect(controller.batterySaving, isFalse);
    expect(
        controller.monitor.nextDtcScanAt!
            .difference(DateTime.now().toUtc())
            .inSeconds,
        lessThanOrEqualTo(60));
    expect(host.texts.last, contains('المراقبة نشطة'));
    controller.dispose();
  });

  test('user thresholds apply per vehicle and are synced', () async {
    final device = _FakeDevice({}, firmware: _v2());
    final controller = await connected(device);
    final saved = await controller.setActiveVehicleThresholds(
        controller.activeVehicleThresholds.$1.copyWith(lowFuelPct: 25));
    expect(saved, isTrue);
    expect(controller.activeVehicleThresholds.$1.lowFuelPct, 25);
    expect(controller.activeVehicleThresholds.$2, ThresholdSource.user);
    await controller.syncPendingSubmissions();
    final put = requests.lastWhere(
        (r) => r.method == 'PUT' && r.url.path.endsWith('/alert-thresholds'));
    expect(jsonDecode(put.body)['userThresholds']['lowFuelPct'], 25);
    controller.dispose();
  });

  test('tapping a system notification opens it; ack button acknowledges',
      () async {
    final device =
        _FakeDevice({'OBDH 03': '7E8 04 43 01 02 17'}, firmware: _v2());
    final controller = await connected(device);
    await controller.monitor.dtcTick();
    await settle();
    final id = controller.notificationCenter.activeCritical().single.id;
    final opened = <String>[];
    final sub = controller.notificationOpenRequests.listen(opened.add);
    notifier.tapController.add(SystemNotificationTap(id));
    await settle();
    expect(opened, [id]);
    expect(controller.notificationCenter.byId(id)!.read, isTrue);
    notifier.tapController.add(SystemNotificationTap(id,
        action: SystemNotificationTap.actionAcknowledge));
    await settle();
    expect(controller.notificationCenter.activeCritical(), isEmpty);
    await sub.cancel();
    controller.dispose();
  });
}
