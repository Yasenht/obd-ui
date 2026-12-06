import 'dart:async';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/maintenance_plan_store.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/obd_protocol.dart';
import 'package:drive_scope/screens/diagnostic_common.dart';
import 'package:drive_scope/services/diagnostic_scan_service.dart';
import 'package:drive_scope/services/maintenance_center_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// جهاز وهمي للاختبار فقط: ردود مكتوبة مسبقاً بصيغة فيرموير v2.
/// ليست بيانات مركبة حقيقية.
class _Device extends BleObdService {
  _Device(this.responses, {this.v2 = true});

  final Map<String, String> responses;
  final bool v2;
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  Future<void> requestPermissions() async {}
  @override
  FirmwareInfo? get firmwareInfo => v2 ? _v2 : null;

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    sent.add(command);
    return responses[command.trim()] ?? 'NO DATA';
  }

  @override
  Future<void> dispose() => states.close();
}

final FirmwareInfo _v2 = FirmwareInfo.parseVersion(
        'FW=telelogger 5.2.1;BLEP=2;BUILD=Dec 5 2026')!
    .withCapabilities('BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;'
        'OBDMODES=01,02,03,05,06,07,09,0A;UDS=1901,1902,22');

/// رد 0902 متعدد الإطارات (صيغة ISO-TP كما في obd_protocol_test).
const _vin0902 =
    '0: 49 02 01 57 56 57 5A 5A\n1: 38 5A 57 31 32 33 34 35 36 37 38 39 30 31 32 33 34';

/// 0x001C3F4A / 10 = 185121.0 كم.
const _odometerA6 = '41 A6 00 1C 3F 4A';

Future<AppController> _connected(_Device device) async {
  final controller = AppController(bleService: device)..startServices();
  device.states.add(ObdConnectionStatus.connected);
  await Future<void>.delayed(Duration.zero);
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('DiagnosticScanService — قراءات مفردة', () {
    test('VIN من ECU مباشرة (0902) عند غياب النسخة المخزّنة', () async {
      final service = DiagnosticScanService(_Device({'OBD 0902': _vin0902}));
      final result = await service.readVinFromEcu();
      expect(result.vin, 'WVWZZ8ZW123456789');
      expect(result.error, isNull);
    });

    test('VIN: سبب الفشل محدد (غير مدعوم / لا اتصال بالمركبة / فيرموير قديم)',
        () async {
      expect((await DiagnosticScanService(_Device({})).readVinFromEcu()).error,
          ObdErrorKind.unsupportedPid);
      expect(
          (await DiagnosticScanService(_Device({'OBD 0902': 'ERR:NO_OBD'}))
                  .readVinFromEcu())
              .error,
          ObdErrorKind.obdConnection);
      final v1 = _Device({'OBD 0902': _vin0902}, v2: false);
      expect((await DiagnosticScanService(v1).readVinFromEcu()).error,
          ObdErrorKind.firmwareCompatibility);
      expect(v1.sent, isEmpty);
    });

    test('العداد من PID 01A6 فقط، بلا بديل تقديري', () async {
      final device =
          _Device({'OBD 01A6': _odometerA6, 'OBD 0131': '41 31 00 2A'});
      final result = await DiagnosticScanService(device).readOdometer();
      expect(result.km, 185121.0);
      expect(result.error, isNull);
      expect(device.sent, ['OBD 01A6']); // لا يُطلب PID 31 أبداً

      final unsupported = _Device({'OBD 0131': '41 31 00 2A'});
      final none = await DiagnosticScanService(unsupported).readOdometer();
      expect(none.km, isNull);
      expect(none.error, ObdErrorKind.unsupportedPid);
      expect(unsupported.sent, ['OBD 01A6']);

      final old = await DiagnosticScanService(
              _Device({'OBD 01A6': _odometerA6}, v2: false))
          .readOdometer();
      expect(old.error, ObdErrorKind.firmwareCompatibility);
    });
  });

  group('AppController — زر VIN وزر العداد في إضافة مركبة', () {
    test('VIN: "N/A" المخزّن ثم طلب 0902 من السيارة', () async {
      final device = _Device({'VIN': 'N/A', 'OBD 0902': _vin0902});
      final controller = await _connected(device);
      expect(await controller.readVinForRegistration(), 'WVWZZ8ZW123456789');
      expect(controller.lastVehicleReadError, isNull);
      expect(device.sent, ['VIN\r', 'OBD 0902']);
      expect(controller.busy, isFalse);
      controller.dispose();
    });

    test('VIN: النسخة المخزّنة الصالحة تكفي دون طلب من السيارة', () async {
      final device = _Device({'VIN': '1HGCM82633A004352'});
      final controller = await _connected(device);
      expect(await controller.readVinForRegistration(), '1HGCM82633A004352');
      expect(device.sent, ['VIN\r']);
      controller.dispose();
    });

    test('VIN: أسباب الفشل تصل للواجهة', () async {
      final notConnected = AppController(bleService: _Device({}))
        ..startServices();
      expect(await notConnected.readVinForRegistration(), isNull);
      expect(
          notConnected.lastVehicleReadError, ObdErrorKind.bluetoothConnection);
      notConnected.dispose();

      final noEcu =
          await _connected(_Device({'VIN': 'N/A', 'OBD 0902': 'ERR:NO_OBD'}));
      expect(await noEcu.readVinForRegistration(), isNull);
      expect(noEcu.lastVehicleReadError, ObdErrorKind.obdConnection);
      noEcu.dispose();

      final unsupported = await _connected(_Device({'VIN': 'N/A'}));
      expect(await unsupported.readVinForRegistration(), isNull);
      expect(unsupported.lastVehicleReadError, ObdErrorKind.unsupportedPid);
      unsupported.dispose();

      // فيرموير v1: لا طلب مباشر؛ "N/A" لا يعني أن السيارة لا توفره.
      final legacy = await _connected(_Device({'VIN': 'N/A'}, v2: false));
      expect(await legacy.readVinForRegistration(), isNull);
      expect(legacy.lastVehicleReadError, ObdErrorKind.firmwareCompatibility);
      legacy.dispose();
    });

    test('العداد: قراءة من السيارة أو سبب واضح', () async {
      final ok = await _connected(_Device({'OBD 01A6': _odometerA6}));
      expect(await ok.readOdometerFromVehicle(), 185121.0);
      expect(ok.lastVehicleReadError, isNull);
      ok.dispose();

      final unsupported = await _connected(_Device({}));
      expect(await unsupported.readOdometerFromVehicle(), isNull);
      expect(unsupported.lastVehicleReadError, ObdErrorKind.unsupportedPid);
      unsupported.dispose();
    });

    test('حفظ العداد لمركبة سُجّلت للتو دون تغيير المركبة المعروضة', () async {
      final controller = AppController(bleService: _Device({}))
        ..startServices();
      final before = controller.maintenanceCenter.vehicleId;
      final reading = OdometerReading(
        km: 185121,
        source: OdometerSource.ecu,
        recordedAt: DateTime.utc(2026, 12, 6, 9),
        note: 'PID 01A6',
      );
      expect(await controller.recordVehicleOdometer('77', reading), isTrue);
      expect(controller.maintenanceCenter.vehicleId, before);

      final check = MaintenanceCenterController(store: MaintenancePlanStore());
      await check.load('vehicle:77');
      expect(check.currentOdometer?.km, 185121);
      expect(check.currentOdometer?.source, OdometerSource.ecu);
      check.dispose();
      controller.dispose();
    });
  });

  test('رسائل الفشل تشرح السبب والخطوة التالية', () {
    expect(
        vehicleReadFailureMessage(
            ObdErrorKind.bluetoothConnection, VehicleReadTarget.vin),
        contains('البلوتوث'));
    expect(
        vehicleReadFailureMessage(
            ObdErrorKind.obdConnection, VehicleReadTarget.vin),
        contains('مفتاح السيارة'));
    expect(
        vehicleReadFailureMessage(
            ObdErrorKind.unsupportedPid, VehicleReadTarget.vin),
        contains('استمارة'));
    expect(
        vehicleReadFailureMessage(
            ObdErrorKind.unsupportedPid, VehicleReadTarget.odometer),
        contains('لوحة العدادات'));
    for (final kind in [...ObdErrorKind.values, null]) {
      for (final target in VehicleReadTarget.values) {
        expect(vehicleReadFailureMessage(kind, target), isNotEmpty);
      }
    }
  });

  test('parseLocalizedNumber يقبل الأرقام العربية والفواصل', () {
    expect(parseLocalizedNumber('١٨٥٬١٢١'), 185121);
    expect(parseLocalizedNumber('185,121.5'), 185121.5);
    expect(parseLocalizedNumber('۱۲۳٫۴'), 123.4);
    expect(parseLocalizedNumber(''), isNull);
    expect(parseLocalizedNumber('abc'), isNull);
  });
}
