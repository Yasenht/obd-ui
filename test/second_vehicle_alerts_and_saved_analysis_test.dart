/// PA-22: تنبيهات الخادم تُطلب لكل سيارة من آخر مزامنة لها هي.
/// PA-25: كل تحليل دُفع من الحصة اليومية يُحفظ مع فحصه.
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
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Device extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final responses = <String, String>{
    'PROTO?': 'DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)',
    'OBDH 0100': '7E8 06 41 00 BE 3F A8 10',
    'OBD 0100': '41 00 18 18 00 00',
    'OBDH 03': '7E8 04 43 01 03 01',
    'OBDH 07': '7E8 02 47 00',
    'OBDH 0A': '7E8 02 4A 00',
  };

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  bool legacy = false;

  @override
  Future<void> connect(BluetoothDevice device) async =>
      states.add(ObdConnectionStatus.connected);
  @override
  bool get firmwareUncertain => false;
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
          CommandPriority priority = CommandPriority.normal}) async =>
      responses[command.replaceAll('\r', '').trim()] ?? 'NO DATA';

  @override
  Future<void> dispose() => states.close();
}

Vehicle _car(String id) => Vehicle(
    id: id,
    vin: id == 'A' ? '1G1JC5444R7252367' : '1HGCM82633A004352',
    vehicleName: id,
    createdAt: DateTime.utc(2026, 11),
    updatedAt: DateTime.utc(2026, 11));

Future<void> _settle([int milliseconds = 80]) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppController app;
  late _Device device;
  late List<Uri> asked;
  late bool notificationsFail;
  late String title;
  late int analysisStatus;
  List<Map<String, dynamic>> served = const [];
  Completer<void>? holdNotifications;

  Future<http.Response> analyze(http.Request request) async {
    if (analysisStatus != 200) return http.Response('{}', analysisStatus);
    final codes = RegExp('[PBCU][0-3][0-9A-F]{3}')
        .allMatches(request.body)
        .map((m) => m[0]!)
        .toSet();
    return http.Response(
        jsonEncode({
          'status': true,
          'data': {
            'status': 'faults_found',
            'title': title,
            'description': 'd',
            'codes': codes.toList(),
            'totalFaults': codes.length,
            'analyzedCount': codes.length,
            'failedCount': 0,
            'relatedFaults': <Object>[],
            'faults': [
              for (final code in codes)
                {
                  'code': code,
                  'observationId': '$code|7E8',
                  'success': true,
                  'title': title,
                  'summary': 's',
                  'severity': 'medium',
                  'likelyCauses': ['x'],
                }
            ],
          }
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'});
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    asked = [];
    served = const [];
    holdNotifications = null;
    notificationsFail = false;
    title = 'أول';
    analysisStatus = 200;
    final client = MockClient((request) async {
      final notifications = request.url.path.endsWith('/notifications');
      if (notifications && request.method == 'GET') {
        asked.add(request.url);
        final reply = served;
        await holdNotifications?.future;
        if (notificationsFail) return http.Response('{}', 500);
        return http.Response(jsonEncode({'status': true, 'data': reply}), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response(
          jsonEncode({'status': true, 'data': notifications ? [] : null}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    device = _Device();
    app = AppController(
      bleService: device,
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: RemoteHealthRecordRepository(client: client),
      healthBackendApi: HealthBackendApi(
          baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
      dtcAnalysisService:
          DtcAnalysisService(clientFactory: () => MockClient(analyze)),
      systemNotifier: NoopSystemNotifier(),
      backgroundHost: NoopBackgroundMonitorHost(supported: true),
      vehicleImageFiles: MemoryImageFileStore(),
    )..startServices();
    app.selectVehicle(_car('A'));
    await app.monitoringSettings.load();
    await _settle();
  });
  tearDown(() => app.dispose());

  String? since(String id) => asked
      .lastWhere((uri) => Uri.decodeComponent(uri.path).contains('vehicle:$id'))
      .queryParameters['since'];

  group('PA-22', () {
    test('السيارة الثانية من البداية، والعودة للأولى من مزامنتها', () async {
      expect(since('A'), isNull);
      app.selectVehicle(_car('B'));
      await _settle();
      expect(since('B'), isNull);
      app.selectVehicle(_car('A'));
      await _settle();
      expect(since('A'), isNotNull);
    });

    test('تنبيه أُنشئ أثناء الطلب يدخل في الطلب التالي', () async {
      final hold = holdNotifications = Completer<void>();
      final start = DateTime.now().toUtc();
      final refresh = app.refreshBackendNotifications();
      await _settle();
      hold.complete();
      await refresh;
      await app.refreshBackendNotifications();
      final next = DateTime.parse(since('A')!);
      expect(next.difference(start).inMilliseconds, lessThan(60));
    });

    test('طلب فشل لا يقدّم وقت المزامنة', () async {
      notificationsFail = true;
      await app.refreshBackendNotifications();
      final failed = since('A');
      expect(failed, isNotNull);
      notificationsFail = false;
      await app.refreshBackendNotifications();
      expect(since('A'), failed);
    });
  });

  group('PA-25', () {
    Future<void> connect() async {
      device.states.add(ObdConnectionStatus.connected);
      await _settle();
    }

    Future<DiagnosticScanSession> saved() async {
      await _settle(200);
      final scans = [...await app.healthRepository.getScans('vehicle:A')]
        ..sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
      return scans.last;
    }

    List<String> analyzed(DiagnosticScanSession scan) => [
          for (final fault in (scan.dtcAnalysis?['faults'] as List?) ?? [])
            '${(fault as Map)['code']}'
        ];

    for (final (name, mode, reply) in [
      ('مخزّن فقط', '07', '7E8 02 47 00'),
      ('مخزّن ومعلّق', '07', '7E8 04 47 01 01 71'),
      ('مخزّن ودائم', '0A', '7E8 04 4A 01 01 71'),
    ]) {
      test('$name: التحليل محفوظ مع الفحص', () async {
        device.responses['OBDH $mode'] = reply;
        await connect();
        await app.readDtc();
        final scan = await saved();
        expect(app.dtcAnalysis, isNotNull);
        expect(analyzed(scan), unorderedEquals(app.dtcCodes));
      });
    }

    test('معلّق وحده: التحليل محفوظ', () async {
      device.responses
        ..['OBDH 03'] = '7E8 02 43 00'
        ..['OBDH 07'] = '7E8 04 47 01 01 71';
      await connect();
      await app.readDtc();
      expect(analyzed(await saved()), ['P0171']);
    });

    test('الفحص الشامل مع كود معلّق: التحليل محفوظ', () async {
      device.responses['OBDH 07'] = '7E8 04 47 01 01 71';
      await connect();
      await app.runComprehensiveScan();
      final scan = await saved();
      expect(scan.mode, ScanMode.comprehensive);
      expect(analyzed(scan), unorderedEquals(['P0301', 'P0171']));
    });

    test('إعادة التحليل من الشاشة تُحفظ مع الفحص نفسه', () async {
      device.responses['OBDH 07'] = '7E8 04 47 01 01 71';
      await connect();
      analysisStatus = 500;
      await app.readDtc();
      final before = await saved();
      expect(before.dtcAnalysis, isNull);

      analysisStatus = 200;
      await app.analyzeDtcCodes(app.dtcCodes, force: true);
      final after = await saved();
      expect(after.id, before.id);
      expect(analyzed(after), unorderedEquals(['P0301', 'P0171']));

      title = 'ثانٍ';
      await app.analyzeDtcCodes(app.dtcCodes, force: true);
      expect(jsonEncode((await saved()).dtcAnalysis), contains('ثانٍ'));
    });

    test('فحص فشل بعده: إعادة التحليل تُحفظ مع الفحص المعروض', () async {
      await connect();
      await app.readDtc();
      final shown = await saved();
      final replies = Map.of(device.responses);
      device.responses.clear();
      await app.runComprehensiveScan();
      device.responses.addAll(replies);
      expect(app.dtcCodes, ['P0301']);
      title = 'ثانٍ';
      await app.analyzeDtcCodes(app.dtcCodes, force: true);
      await _settle();
      final scans = await app.healthRepository.getScans('vehicle:A');
      expect(jsonEncode(scans.firstWhere((s) => s.id == shown.id).dtcAnalysis),
          contains('ثانٍ'));
    });

    test('أول فحص مع جهاز قديم: التحليل محفوظ', () async {
      device
        ..legacy = true
        ..responses['03'] = '43 01 03 01';
      await app.connect(DiscoveredObdDevice(
          result: ScanResult(
              device: BluetoothDevice.fromId('AA:BB:CC:DD:EE:02'),
              advertisementData: AdvertisementData(
                  advName: 'OBD',
                  txPowerLevel: null,
                  appearance: null,
                  connectable: true,
                  manufacturerData: const {},
                  serviceData: const {},
                  serviceUuids: const []),
              rssi: -50,
              timeStamp: DateTime.utc(2026))));
      await _settle(1800);
      final scan = await saved();
      expect(scan.mode, ScanMode.firstConnection);
      expect(analyzed(scan), ['P0301']);
    });

    test('تحليل جزء من الأكواد لا يحل محل تحليل الفحص كله', () async {
      device.responses['OBDH 07'] = '7E8 04 47 01 01 71';
      await connect();
      await app.readDtc();
      await saved();
      await app.analyzeDtcCodes(['P0301'], force: true);
      expect(analyzed(await saved()), unorderedEquals(['P0301', 'P0171']));
    });

    test('إعادة التحليل بعد اختيار سيارة أخرى لا تمس سجل الأولى', () async {
      await connect();
      await app.readDtc();
      final before = jsonEncode((await saved()).dtcAnalysis);
      app.selectVehicle(_car('B'));
      title = 'ثانٍ';
      await app.analyzeDtcCodes(['P0301'], force: true);
      expect(jsonEncode((await saved()).dtcAnalysis), before);
      expect(await app.healthRepository.getScans('vehicle:B'), isEmpty);
    });
  });
}
