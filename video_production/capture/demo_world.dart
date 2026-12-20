// "عالم العرض" لفيديو driveScop: مركبة افتراضية + جهاز Freematics افتراضي +
// خادم وهمي + بيانات تاريخية مزروعة. كل القيم هنا **بيانات توضيحية** وليست
// قراءات مركبة حقيقية، ولا تحتوي أي بيانات شخصية أو مفاتيح API.
//
// يُستخدم فقط من اختبارات الالتقاط في video_production/capture — لا يمس
// شيفرة التطبيق في lib/.

import 'dart:async';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/history_repository.dart';
import 'package:drive_scope/models.dart' show InspectionRecord;
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/trip_route_storage.dart';
import 'package:drive_scope/data/trip_store.dart';
import 'package:drive_scope/models/trip_location.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/dtc_analysis.dart';
import 'package:drive_scope/models/dtc_analysis_context.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/dtc_analysis_service.dart';
import 'package:drive_scope/services/body_signal_service.dart';
import 'package:drive_scope/models/body_signals.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:drive_scope/services/vehicle_management_api.dart';
import 'package:drive_scope/vehicle_details_repository.dart';
import 'package:flutter/painting.dart' show Rect;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
// ignore: implementation_imports
import 'package:printing/src/interface.dart';

// ---------------------------------------------------------------------------
// المركبة التوضيحية
// ---------------------------------------------------------------------------

/// رقم هيكل توضيحي (صيغة صالحة، ليس لمركبة حقيقية معروفة).
const demoVin = '4T1B11HK5KU123456';
const demoVehicleServerId = '6750a1c2e4b0d1f2a3b4c5d6';
const demoVehicleName = 'سيارة العائلة';
const demoHealthId = 'vehicle:$demoVehicleServerId';
const demoMake = 'Toyota';
const demoModel = 'Camry';
const demoYear = 2019;

/// عداد المسافة التوضيحي (PID A6): 103,513 كم.
const demoOdometerKm = 103513;

String _hex(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();

// ---------------------------------------------------------------------------
// جهاز Freematics ONE+ Model B افتراضي (BLE) + وحدات تحكم افتراضية
// ---------------------------------------------------------------------------

class DemoBtDevice extends BluetoothDevice {
  DemoBtDevice(String id, this.name) : super(remoteId: DeviceIdentifier(id));
  final String name;
  @override
  String get platformName => name;
  @override
  String get advName => name;
}

ScanResult _scanResult(DemoBtDevice d, int rssi, {bool freematics = false}) => ScanResult(
      device: d,
      advertisementData: AdvertisementData(
        advName: d.name,
        txPowerLevel: null,
        appearance: null,
        connectable: true,
        manufacturerData: const {},
        serviceData: const {},
        serviceUuids: freematics ? [Guid('abf0')] : const [],
      ),
      rssi: rssi,
      timeStamp: DateTime.now(),
    );

/// مراحل كشف البروتوكول التي يعرضها الجهاز الافتراضي عبر DET?.
enum DemoDetection { running2, running4, running6, connected }

class VirtualFreematics extends BleObdService {
  VirtualFreematics();

  final freematics = DemoBtDevice('C8:2B:96:4F:1A:7E', 'Freematics ONE+ Model B');
  final _others = [
    DemoBtDevice('5C:F3:70:12:9B:04', 'Car Audio BT'),
    DemoBtDevice('A4:C1:38:6D:22:E9', 'Smart Band 7'),
  ];

  final _status = StreamController<ObdConnectionStatus>.broadcast();
  final _scan = StreamController<List<DiscoveredObdDevice>>.broadcast();
  ObdConnectionStatus _current = ObdConnectionStatus.disconnected;
  BluetoothDevice? _device;
  DateTime? _connectedAt;
  bool _fwKnown = false;
  final sent = <String>[];

  /// تأخير اصطناعي لكل أمر فحص (ليظهر تقدم الفحص بشكل واقعي).
  Duration scanDelay = Duration.zero;
  DemoDetection detection = DemoDetection.connected;

  /// هل تحمل وحدات التحكم أكواد أعطال؟ (false = مركبة سليمة قبل ظهور الأعطال).
  bool dtcsPresent = true;

  /// هل يرد ECU بقراءة العداد (PID A6)؟ false في فصل سجل العداد، حتى تبقى
  /// القراءة المؤكدة المزروعة مرجعاً وتُضاف إليها الرحلات اللاحقة.
  bool reportsOdometer = true;

  /// ردود بديلة لأوامر بعينها (لإظهار فحص جزئي أو VIN مختلف في فيديو
  /// حالات الفحص الشامل). تُقرأ قبل الردود الثابتة.
  final Map<String, String> overrides = {};

  /// الجهاز متصل بالهاتف لكنه لا يتواصل مع المركبة (المفتاح مطفأ):
  /// STAT? يرد OBD=0;STBY=1 فيتوقف الفحص الشامل في خطوته الأولى.
  bool obdLinkDown = false;

  /// تأخير لأوامر Mode 01 المفردة (لقطة الحساسات في آخر الفحص)، ليمكن إلغاء
  /// الفحص بعد خطوة Mode 06 في فيديو حالات الفحص الشامل.
  Duration mode01Delay = Duration.zero;
  static const _noDtc = {
    'OBDH 0101': '7E8 06 41 01 00 07 65 00\n7E9 06 41 01 00 00 00 00\n7EA 06 41 01 00 00 00 00',
    'OBDH 03': '7E8 02 43 00\n7E9 02 43 00\n7EA 02 43 00',
    'OBDH 07': '7E8 02 47 00\n7E9 02 47 00\n7EA 02 47 00',
    'OBDH 0A': '7E8 02 4A 00\n7E9 02 4A 00\n7EA 02 4A 00',
  };

  // ---- قيم حية قابلة للتغيير أثناء الالتقاط ----
  double rpm = 780;
  double speed = 0;
  double coolant = 89;
  double load = 23;
  double fuel = 38;
  double ctrlVolts = 14.1;
  double battVolts = 14.1;
  double throttle = 15.3;
  double iat = 31;
  double maf = 3.6;
  double stft = 1.6;
  double ltft = 6.3;
  double timing = 9.5;
  double map = 33;
  double ambient = 27;
  double oilTemp = 92;
  bool engineRunning = true;

  /// PIDs التي تعلن وحدة المحرك دعمها.
  final Set<int> ecmPids = {
    0x01, 0x03, 0x04, 0x05, 0x06, 0x07, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x10,
    0x11, 0x13, 0x15, 0x1C, 0x1F, 0x21, 0x2F, 0x30, 0x31, 0x33, 0x42, 0x46,
    0x5C, 0xA6,
  };

  List<int>? pidBytes(int pid) {
    int b(num v) => v.round().clamp(0, 255);
    switch (pid) {
      case 0x01: return [0x84, 0x07, 0x65, 0x04];
      case 0x03: return [0x02, 0x00];
      case 0x04: return [b(load * 255 / 100)];
      case 0x05: return [b(coolant + 40)];
      case 0x06: return [b(stft * 1.28 + 128)];
      case 0x07: return [b(ltft * 1.28 + 128)];
      case 0x0B: return [b(map)];
      case 0x0C: final v = (rpm * 4).round(); return [(v >> 8) & 0xFF, v & 0xFF];
      case 0x0D: return [b(speed)];
      case 0x0E: return [b((timing + 64) * 2)];
      case 0x0F: return [b(iat + 40)];
      case 0x10: final v = (maf * 100).round(); return [(v >> 8) & 0xFF, v & 0xFF];
      case 0x11: return [b(throttle * 255 / 100)];
      case 0x13: return [0x33];
      case 0x15: return [0x5A, 0x80];
      case 0x1C: return [0x06];
      case 0x1F: return [0x03, 0x84];
      case 0x21: return [0x00, 0x54];
      case 0x2F: return [b(fuel * 255 / 100)];
      case 0x30: return [0x0C];
      case 0x31: return [0x01, 0xF4];
      case 0x33: return [101];
      case 0x42: final v = (ctrlVolts * 1000).round(); return [(v >> 8) & 0xFF, v & 0xFF];
      case 0x46: return [b(ambient + 40)];
      case 0x5C: return [b(oilTemp + 40)];
      case 0xA6:
        if (!reportsOdometer) return null;
        final v = demoOdometerKm * 10 + 2;
        return [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];
    }
    return null;
  }

  String _bitmap(Set<int> pids, int base) {
    var bits = 0;
    final all = {...pids};
    // سلسلة PIDs الدعم 20/40/60/80/A0 حتى نصل إلى A6.
    final maxPid = pids.reduce((a, c) => a > c ? a : c);
    for (var s = 0x20; s < maxPid; s += 0x20) {
      all.add(s);
    }
    for (final pid in all) {
      if (pid > base && pid <= base + 32) bits |= 1 << (32 - (pid - base));
    }
    return [for (var i = 3; i >= 0; i--) _hex((bits >> (8 * i)) & 0xFF)].join(' ');
  }

  static const _detConnected = 'DET=OK;MODE=BOOT;ROUND=1;STEP=8;STEPS=8;TRY=-;PASS=-;'
      'T=0;ARES=OK;ECU=1;ACTIVE=6;AUTO=1;BITS=11;SEL=AUTO;CACHED=6;HINT=-;'
      'LAST=OK;LASTMS=1840;FAILS=0;NEXT=-1;PID00=BE3FA813;V=14.1;'
      'DESC=AUTO ISO 15765-4 (CAN 11/500)';
  static String _detRunning(int step) => 'DET=RUNNING;MODE=FULL;ROUND=1;STEP=$step;STEPS=8;TRY=$step;'
      'PASS=STD;T=${step * 2300};ARES=TIMEOUT;ECU=0;ACTIVE=-;AUTO=0;BITS=0;SEL=AUTO;'
      'CACHED=-;HINT=-;LAST=UNABLE;LASTMS=0;FAILS=0;NEXT=-1;PID00=-;V=14.1;DESC=-';
  static const _protos = 'PROTOS=0:AUTO:-:0:AUTO:M,6:CAN11_500:CAN:500000:CAN:AM,'
      '7:CAN29_500:CAN:500000:CAN:AM,9:CAN11_250:CAN:250000:CAN:AM,'
      '8:CAN29_250:CAN:250000:CAN:AM,5:KWP_FAST:K:10400:FAST:AM,'
      '4:KWP_5BAUD:K:10400:5BAUD:AM,3:ISO9141:K:10400:5BAUD:AM,'
      '10:KW1281:K:0:5BAUD@01:MX;NOTSUP=J1850_PWM,J1850_VPW';
  static const _detLog = 'DETLOG=0-3;NEXT=3;NOW=9400\n'
      '#0,T=1000,R=1,K=A,P=0,PS=AUTO,Q=0100,RES=OK,PR=1,RT=85,D=690,X=1/0,'
      'RX=41 00 BE 3F A8 13\n'
      '#1,T=1000,R=1,K=E,P=6,M=BOOT,RES=OK,N=1,D=695,V=14.1,'
      'RX=AUTO ISO 15765-4 (CAN 11/500)\n'
      '#2,T=1800,R=1,K=V,P=6,Q=0902,RES=OK,PR=1,RT=120,D=140,X=1/0,RX=VIN OK';

  String get _stat => '${obdLinkDown ? 'OBD=0;STBY=1' : 'OBD=1;STBY=0'};GPS=1;MEMS=1;STOR=1;V=${battVolts.toStringAsFixed(1)};'
      'UP=5400000;OBDERR=0;OBDTO=1;VIN=1;DET=OK;PROTO=6';

  final Map<String, String> _scanResponses = {
    'PROTO?': 'DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)',
    'OBDH 0101': '7E8 06 41 01 84 07 65 04\n7E9 06 41 01 81 00 00 00\n7EA 06 41 01 82 00 00 00',
    // P0301 + P0420 (المحرك) ، P0700 (ناقل الحركة)، C0035 (ABS) + B0001 (الوسائد الهوائية)
    'OBDH 03': '7E8 06 43 02 03 01 04 20\n7E9 04 43 01 07 00\n7EA 06 43 02 40 35 80 01',
    'OBDH 07': '7E8 04 47 01 01 71\n7E9 02 47 00\n7EA 02 47 00',
    'OBDH 0A': '7E8 04 4A 01 03 01\n7E9 02 4A 00\n7EA 02 4A 00',
    'OBDH 020200': '7E8 05 42 02 00 03 01',
    'OBDH 020000': '7E8 07 42 00 00 98 18 00 00',
    'OBDH 020100': '7E8 07 42 01 00 84 07 65 04',
    'OBDH 020400': '7E8 04 42 04 00 7A',
    'OBDH 020500': '7E8 04 42 05 00 83',
    'OBDH 020C00': '7E8 05 42 0C 00 21 98',
    'OBDH 020D00': '7E8 04 42 0D 00 40',
    'OBDH 090A': '7E8 10 17 49 0A 01 45 43 4D\n7E8 21 00 2D 45 6E 67 69 6E\n'
        '7E8 22 65 43 6F 6E 74 72 6F\n7E8 23 6C 00 00 00 00 00 00',
    'OBD 0131': '41 31 01 F4',
    'OBD 0130': '41 30 0C',
    'OBD 0121': '41 21 00 54',
    'OBD 0600': '46 00 C0 00 00 01',
    'OBD 0620': '46 20 80 00 00 00',
    'OBDH 0601': '7E8 10 0A 46 01 01 0A 0B 54\n7E8 21 00 00 FF FF 00 00 00',
    'OBDH 0621': '7E8 10 0A 46 21 80 01 00 32\n7E8 21 00 64 01 F4 00 00 00',
    'VIN': demoVin,
    'OBD 0902': 'VIN=$demoVin',
    'DETECT': 'OK', 'DETECT FULL': 'OK', 'OBDRESET': 'OK', 'PROTOCLR': 'OK',
    'PROTO=6': 'OK', 'PHINT=6': 'OK',
  };

  // ---- واجهة BleObdService ----
  @override
  Stream<ObdConnectionStatus> get status => _status.stream;
  @override
  ObdConnectionStatus get currentStatus => _current;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => _scan.stream;
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  FirmwareInfo? get firmwareInfo => _fwKnown
      ? FirmwareInfo.parseVersion('FW=telelogger 5.2.1;BLEP=2;BUILD=Dec 5 2026')!.withCapabilities(
          'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS,DET?,PROTOS?,DETLOG?,'
          'DETECT,OBDRESET,PROTO=,PROTOCLR,PHINT=;OBDMODES=01,02,03,06,07,09,0A;UDS=1901,1902,22')
      : null;
  @override
  DeviceRuntimeStatus? get deviceStatus =>
      _current == ObdConnectionStatus.connected ? DeviceRuntimeStatus.parse(_stat, DateTime.now()) : null;
  @override
  BluetoothAdapterState get adapterState => BluetoothAdapterState.on;
  @override
  BluetoothDevice? get connectedDevice => _device;
  @override
  DateTime? get connectedAt => _connectedAt;
  @override
  String? get lastDeviceName => _device == null ? null : freematics.name;
  @override
  int? get mtu => _current == ObdConnectionStatus.connected ? 247 : null;

  void _set(ObdConnectionStatus s) {
    _current = s;
    if (!_status.isClosed) _status.add(s);
  }

  @override
  Future<void> requestPermissions() async {}
  /// آخر جهاز معروف (لحالة «تعذّر الاتصال» في بطاقة الترحيب).
  String? lastIdOverride;
  @override
  String? get lastDeviceId => lastIdOverride ?? (_device == null ? null : freematics.remoteId.str);
  @override
  Future<bool> reconnectToLastDevice() async {
    if (lastIdOverride == null) return false;
    _set(ObdConnectionStatus.connecting);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    _set(ObdConnectionStatus.error);
    return false;
  }
  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async => deviceStatus;

  @override
  Future<void> scan({Duration timeout = const Duration(seconds: 10), int minRssi = -85}) async {
    // البحث أثناء الاتصال لا يقطع الاتصال القائم (كالجهاز الحقيقي).
    final wasConnected = _current == ObdConnectionStatus.connected;
    if (!wasConnected) _set(ObdConnectionStatus.scanning);
    _scan.add(const []);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    _scan.add([DiscoveredObdDevice(result: _scanResult(freematics, -58, freematics: true))]);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _scan.add([
      DiscoveredObdDevice(result: _scanResult(freematics, -57, freematics: true)),
      DiscoveredObdDevice(result: _scanResult(_others[0], -71)),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    _scan.add([
      DiscoveredObdDevice(result: _scanResult(freematics, -56, freematics: true)),
      DiscoveredObdDevice(result: _scanResult(_others[0], -70)),
      DiscoveredObdDevice(result: _scanResult(_others[1], -79)),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (_current == ObdConnectionStatus.scanning) _set(ObdConnectionStatus.disconnected);
  }

  @override
  Future<void> stopScan() async {
    if (_current == ObdConnectionStatus.scanning) _set(ObdConnectionStatus.disconnected);
  }

  @override
  Future<void> connect(BluetoothDevice device) async {
    _set(ObdConnectionStatus.connecting);
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    _device = device;
    _connectedAt = DateTime.now();
    _set(ObdConnectionStatus.connected);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _fwKnown = true;
    _set(ObdConnectionStatus.connected);
  }

  /// اتصال فوري (لفصول الفيديو التي تبدأ والجهاز متصل).
  void connectNow() {
    _device = freematics;
    _connectedAt = DateTime.now().subtract(const Duration(minutes: 3));
    _fwKnown = true;
    _set(ObdConnectionStatus.connected);
  }

  @override
  Future<void> disconnect() async {
    _device = null;
    _set(ObdConnectionStatus.disconnected);
  }

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final c = command.replaceAll('\r', '').trim();
    sent.add(c);
    stats.commandsSent++;
    if (_current != ObdConnectionStatus.connected) return 'ERR:NO_OBD';
    if (c == 'STAT?') return _stat;
    if (c == 'BATT') return battVolts.toStringAsFixed(2);
    if (c == 'DET?') {
      switch (detection) {
        case DemoDetection.running2: return _detRunning(2);
        case DemoDetection.running4: return _detRunning(4);
        case DemoDetection.running6: return _detRunning(6);
        case DemoDetection.connected: return _detConnected;
      }
    }
    if (c == 'PROTOS?') return _protos;
    if (c.startsWith('DETLOG?')) return _detLog;
    final forced = overrides[c];
    if (forced != null) {
      if (scanDelay > Duration.zero && c.startsWith('OBDH')) await Future<void>.delayed(scanDelay);
      return forced;
    }
    final fixed = (!dtcsPresent ? _noDtc[c] : null) ?? _scanResponses[c];
    if (fixed != null) {
      if (scanDelay > Duration.zero && c.startsWith('OBDH')) await Future<void>.delayed(scanDelay);
      return fixed;
    }
    // اكتشاف PIDs المدعومة
    final bitmap = RegExp(r'^OBD(H?) 01(00|20|40|60|80|A0)$').firstMatch(c);
    if (bitmap != null) {
      final base = int.parse(bitmap.group(2)!, radix: 16);
      final header = bitmap.group(1) == 'H';
      if (scanDelay > Duration.zero && header) await Future<void>.delayed(scanDelay);
      final ecm = '41 ${_hex(base)} ${_bitmap(ecmPids, base)}';
      if (!header) return ecm;
      final lines = ['7E8 06 $ecm'];
      if (base == 0) {
        lines.add('7E9 06 41 00 98 18 80 01');
        lines.add('7EA 06 41 00 80 00 00 00');
      }
      return lines.join('\n');
    }
    // Mode 01 مفرد أو مجمّع (حتى 5 PIDs على CAN)
    final m = RegExp(r'^OBD 01((?:[0-9A-F]{2})+)$').firstMatch(c);
    if (m != null) {
      if (!engineRunning) return 'NO DATA';
      if (mode01Delay > Duration.zero) await Future<void>.delayed(mode01Delay);
      final hex = m.group(1)!;
      final parts = <String>['41'];
      for (var i = 0; i < hex.length; i += 2) {
        final pid = int.parse(hex.substring(i, i + 2), radix: 16);
        final bytes = ecmPids.contains(pid) ? pidBytes(pid) : null;
        if (bytes == null) continue;
        parts.add(_hex(pid));
        parts.addAll(bytes.map(_hex));
      }
      return parts.length == 1 ? 'NO DATA' : parts.join(' ');
    }
    if (c.startsWith('UDS')) return '7F 19 11';
    if (scanDelay > Duration.zero && c.startsWith('OBDH')) await Future<void>.delayed(scanDelay);
    return 'NO DATA';
  }

  @override
  Future<void> dispose() async {
    await _status.close();
    await _scan.close();
  }
}

// ---------------------------------------------------------------------------
// تحليل الأكواد (يحاكي /api/analyze/dtc بنفس المخطط)
// ---------------------------------------------------------------------------

Map<String, dynamic> _fault(String code, String nameEn, String title, String system, String meaning,
        String severity, int pct, String sevText, List<String> causes, List<String> symptoms,
        List<String> steps, List<String> solutions) =>
    {
      'code': code, 'nameEn': nameEn, 'title': title, 'system': system, 'meaning': meaning,
      'description': meaning, 'severity': severity, 'severityPercentage': pct,
      'severityExplanation': sevText, 'possibleCauses': causes, 'possibleSymptoms': symptoms,
      'diagnosticSteps': steps, 'solutions': solutions, 'status': 'active', 'confidence': 0.88,
    };

final Map<String, Map<String, dynamic>> demoFaults = {
  'P0301': _fault('P0301', 'Cylinder 1 Misfire Detected', 'خلل في احتراق الأسطوانة الأولى', 'نظام الإشعال',
      'رصدت وحدة المحرك احتراقاً غير مكتمل في الأسطوانة رقم 1 بشكل متكرر.', 'high', 72,
      'استمرار القيادة قد يرفع حرارة المحفز ويؤدي لتلفه، ويزيد استهلاك الوقود.',
      ['شمعة إشعال (بوجيه) متآكلة', 'ملف إشعال ضعيف في الأسطوانة 1', 'رشاش وقود مسدود جزئياً', 'تسرب هواء قرب مجمع السحب'],
      ['اهتزاز المحرك عند الوقوف', 'ضعف في التسارع', 'وميض لمبة فحص المحرك'],
      ['افحص شمعة الأسطوانة 1 وقارنها بالباقي', 'بدّل ملف الإشعال بين أسطوانتين وراقب انتقال العطل', 'افحص مقاومة الرشاش'],
      ['استبدال شمعات الإشعال حسب جدول الصيانة', 'استبدال ملف الإشعال إن انتقل العطل معه']),
  'P0420': _fault('P0420', 'Catalyst System Efficiency Below Threshold (Bank 1)', 'انخفاض كفاءة المحول الحفاز', 'نظام العادم والانبعاثات',
      'حساس الأكسجين الخلفي يقرأ تذبذباً قريباً من الأمامي، ما يعني أن المحفز لا يعمل بكفاءة.', 'medium', 55,
      'لا يؤثر فوراً على السلامة، لكنه يرفع الانبعاثات وقد يكون نتيجة لعطل الاحتراق.',
      ['تلف المحفز بسبب احتراق غير مكتمل', 'حساس أكسجين خلفي ضعيف', 'تسرب في العادم'],
      ['رائحة كبريت', 'ارتفاع الانبعاثات'],
      ['عالج أعطال الاحتراق أولاً', 'قارن قراءات حساسي الأكسجين'],
      ['إصلاح سبب الاحتراق ثم إعادة الفحص', 'استبدال المحفز إن استمر العطل']),
  'P0700': _fault('P0700', 'Transmission Control System Malfunction', 'خلل في نظام التحكم بناقل الحركة', 'ناقل الحركة',
      'وحدة ناقل الحركة سجلت عطلاً داخلياً وطلبت إضاءة لمبة المحرك.', 'medium', 50,
      'يحتاج قراءة الأكواد التفصيلية من وحدة ناقل الحركة.',
      ['عطل في حساس سرعة داخلي', 'مستوى زيت ناقل الحركة منخفض'], ['تبديل متأخر للسرعات'],
      ['افحص مستوى زيت القير وحالته'], ['فحص متخصص لوحدة ناقل الحركة']),
  'C0035': _fault('C0035', 'Left Front Wheel Speed Sensor Circuit', 'دائرة حساس سرعة العجلة الأمامية اليسرى', 'نظام المكابح ABS',
      'إشارة حساس سرعة العجلة الأمامية اليسرى غير منتظمة أو مفقودة.', 'high', 68,
      'قد يتعطل نظام ABS ونظام الثبات أثناء الكبح المفاجئ.',
      ['اتساخ الحساس أو حلقة الإشارة', 'تلف في سلك الحساس'], ['إضاءة لمبة ABS'],
      ['افحص سلك الحساس وموصله'], ['تنظيف أو استبدال الحساس']),
  'B0001': _fault('B0001', 'Driver Frontal Stage 1 Deployment Control', 'خلل في دائرة الوسادة الهوائية الأمامية للسائق', 'الوسائد الهوائية SRS',
      'وحدة الوسائد الهوائية رصدت خللاً في دائرة تفعيل الوسادة الأمامية للسائق.', 'critical', 92,
      'قد لا تعمل الوسادة الهوائية عند الحادث — يُنصح بالفحص فوراً.',
      ['موصل الوسادة تحت المقود (Clock spring)', 'مقاومة دائرة غير طبيعية'], ['إضاءة لمبة الوسادة الهوائية'],
      ['لا تفحص الدائرة بنفسك — افحص لدى مختص'], ['فحص واستبدال الشريط الحلزوني لدى مختص']),
  'P0171': _fault('P0171', 'System Too Lean (Bank 1)', 'خليط وقود فقير (الضفة 1)', 'نظام الوقود',
      'وحدة المحرك تضيف وقوداً أكثر من المعتاد لتعويض هواء زائد أو وقود ناقص.', 'medium', 45,
      'غالباً مرتبط بتسرب هواء؛ عطل معلّق لم يتأكد بعد.',
      ['تسرب هواء بعد حساس MAF', 'ضعف ضغط الوقود'], ['تقطيع خفيف عند السرعات المنخفضة'],
      ['اختبار دخان لكشف تسرب الهواء'], ['إصلاح التسرب أو استبدال الحساس']),
};

Map<String, dynamic> demoAnalysisJson(List<String> codes) {
  final faults = [for (final c in codes) demoFaults[c] ?? _fault(c, c, 'رمز $c', 'غير محدد', 'لا توجد معلومات توضيحية لهذا الرمز.', 'low', 20, '', [], [], [], [])];
  return {
    'success': true,
    'codes': codes,
    'status': faults.isEmpty ? 'no_faults' : 'faults_detected',
    'title': faults.isEmpty ? 'لا توجد أعطال' : 'تم اكتشاف أعطال',
    'description': 'تم تحليل ${codes.length} رمز عطل في السيارة.',
    'totalFaults': faults.length,
    'faults': faults,
  };
}

class DemoDtcAnalysisService extends DtcAnalysisService {
  /// زمن «التحليل الذكي» الاصطناعي (يُطال في الالتقاط ليظهر الإرشاد المبدئي أولاً).
  Duration delay = const Duration(milliseconds: 600);

  /// خطأ يُرمى بدل النتيجة (لإظهار «التحليل الذكي غير متاح مؤقتاً»).
  Object? failure;
  @override
  Future<DtcAnalysisResult> analyzeCodes(List<String> codes, {DtcAnalysisContext? context}) async {
    await Future<void>.delayed(delay);
    if (failure != null) throw failure!;
    return DtcAnalysisResult.fromJson(demoAnalysisJson(codes.map((c) => c.toUpperCase()).toList()));
  }
}

/// أبواب وأضواء وهمية (فيديو «وضع القيادة»): نفس نمط test/virtual_garage_screen_test.dart.
class DemoBodySignals extends BodySignalService {
  DemoBodySignals() : super(send: (_) async => 'ERROR');
  Map<BodySignal, bool> now = const {};
  @override
  Map<BodySignal, bool> get states => now;
}

/// متحكم التطبيق الحقيقي مع خدمة تحليل الأكواد الوهمية (لأن الأصلية لا تقبل حقن عميل HTTP).
class DemoAppController extends AppController {
  DemoAppController(this._dtc, {
    super.vehicleDetailsRepository,
    super.healthRepository,
    super.remoteHealthRepository,
    super.bleService,
    super.healthBackendApi,
    super.systemNotifier,
    super.backgroundHost,
    super.vehicleImageFiles,
    super.tripRouteStorage,
    super.monitorDtcInterval,
  }) : super(dtcAnalysisService: _dtc);
  final DemoDtcAnalysisService _dtc;
  set dtcAnalysisDelay(Duration value) => _dtc.delay = value;
  DemoDtcAnalysisService get dtcService => _dtc;

  final DemoBodySignals _body = DemoBodySignals();
  @override
  DemoBodySignals get bodySignals => _body;

  /// يضبط إشارات الأبواب والأضواء ويبلغ الواجهة.
  void setBody(Map<BodySignal, bool> value) {
    _body.now = value;
    notifyListeners();
  }
}

// ---------------------------------------------------------------------------
// الخادم الوهمي (مطابق لعقود الواجهات التي يقرؤها التطبيق)
// ---------------------------------------------------------------------------

String _iso(DateTime d) => d.toUtc().toIso8601String();

class DemoBackend {
  DemoBackend();

  final requests = <String>[];

  /// تحكم بث إجابة المساعد (يدفع الالتقاط الأجزاء تدريجياً).
  StreamController<List<int>>? assistantStream;
  String? lastAssistantRequestId;
  bool vehicleRegistered = false;
  bool assistantHasHistory = true;

  // ---- مفاتيح فيديوهات حالات الميزات (المزامنة، خط الأساس) ----
  /// لا إنترنت لطلبات الكتابة (POST/PUT/PATCH/DELETE): يرمي SocketException.
  bool offline = false;

  /// رمز HTTP يُعاد لطلبات الكتابة (503 خادم، 401 غير مصرّح، 422 رفض)، مع جسم اختياري.
  int? failStatus;
  Map<String, dynamic>? failBody;

  /// أي الطلبات يطالها offline/failStatus/gate (افتراضياً طلبات الكتابة فقط).
  bool Function(http.BaseRequest r) failWhen = _isWrite;
  static bool _isWrite(http.BaseRequest r) => r.method != 'GET';

  /// يُنتظر قبل الرد على طلبات الكتابة (لإظهار «جارٍ المزامنة…»).
  Completer<void>? gate;

  /// خط الأساس لدى الخادم: تأخير الجلب، وجسم بديل، ورمز خطأ.
  Duration baselineDelay = Duration.zero;
  Map<String, dynamic>? baselineOverride;
  int? baselineErrorStatus;

  /// درجة الخادم: رمز خطأ (404 غير منشورة، 500) أو جسم بديل (مثل بيانات غير كافية).
  int? healthScoreStatus;
  Map<String, dynamic>? healthScoreOverride;

  final DateTime now = DateTime.now();

  Map<String, dynamic> get vehicleJson => {
        '_id': demoVehicleServerId,
        'vin': demoVin,
        'vehicle_name': demoVehicleName,
        'make': demoMake,
        'model': demoModel,
        'year': demoYear,
        'createdAt': _iso(now.subtract(const Duration(days: 200))),
        'updatedAt': _iso(now.subtract(const Duration(days: 1))),
      };

  static http.StreamedResponse _json(Object? data, {int status = 200}) => http.StreamedResponse(
        Stream<List<int>>.value(utf8.encode(jsonEncode({'status': true, 'data': data}))),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
  static http.StreamedResponse _status(int status) => http.StreamedResponse(const Stream<List<int>>.empty(), status);
  static List<int> sse(String name, Object data) => utf8.encode('event: $name\ndata: ${jsonEncode(data)}\n\n');

  http.Client get client => MockClient.streaming((request, stream) async {
        final body = utf8.decode(await stream.toBytes());
        requests.add('${request.method} ${request.url.path}');
        return handle(request, body);
      });

  Future<http.StreamedResponse> handle(http.BaseRequest r, String body) async {
    final p = r.url.path;
    final m = r.method;
    bool ends(String s) => p.endsWith(s);

    if (failWhen(r)) {
      if (gate != null) await gate!.future;
      if (offline) throw const SocketException('Network is unreachable');
      if (failStatus != null) {
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode(jsonEncode(failBody ?? {'status': false}))),
          failStatus!,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
    }
    if (ends('/baseline') && m == 'GET') {
      if (baselineDelay > Duration.zero) await Future<void>.delayed(baselineDelay);
      if (baselineErrorStatus != null) return _status(baselineErrorStatus!);
      return _json(baselineOverride ?? _baseline);
    }

    // ---- سجل صحة المركبة على الخادم: نفس بيانات المستودع المحلي (عالم العرض) ----
    if (m == 'GET' && p.contains('/health/vehicles/')) {
      final local = await _localHealthRecord(p);
      if (local != null) return local;
    }

    // ---- إدارة المركبات ----
    if (p.contains('/vehicles/search')) {
      return _json({'results': vehicleRegistered ? [vehicleJson] : [], 'totalCount': vehicleRegistered ? 1 : 0});
    }
    if (m == 'POST' && (ends('/vehicles/') || ends('/vehicles'))) {
      vehicleRegistered = true;
      return _json(vehicleJson, status: 201);
    }

    // ---- المساعد الذكي ----
    if (p.contains('/assistant/')) return _assistant(r, body);

    // ---- الصحة ----
    if (ends('/health-score')) {
      if (healthScoreStatus != null) return _status(healthScoreStatus!);
      return _json(healthScoreOverride ?? _healthScore);
    }
    if (ends('/health-score/history')) {
      return _json([
        for (final e in [[150, 84], [120, 81], [90, 79], [60, 76], [30, 74], [10, 71], [0, 68]])
          {'at': _iso(now.subtract(Duration(days: e[0]))), 'score': e[1]},
      ]);
    }
    if (ends('/baseline') && m == 'GET') return _json(_baseline);
    if (ends('/analysis/multi-session') && m == 'POST') return _json(multiSessionResult(body));
    if (p.contains('/analysis/') && m == 'GET') return _json(multiSessionResult('{}'));
    if (ends('/analysis') && m == 'GET') return _json({'results': [], 'totalCount': 0});
    if (ends('/notifications') && m == 'GET') return _json({'results': _notifications, 'totalCount': _notifications.length});
    if (ends('/scans') || p.contains('/scans?')) return _json({'results': _remoteScans, 'totalCount': _remoteScans.length});
    if (ends('/profile')) return _status(404);
    // مزامنة العداد والرحلات: الخادم متزامن ولا جديد لديه.
    if (ends('/trips') && m == 'GET') return _json({'results': [], 'totalCount': 0});
    if (ends('/odometer') && m == 'GET') return _json(null);
    if (ends('/image') && m == 'GET') return _json(null);
    if (m == 'POST' || m == 'PUT' || m == 'PATCH') return _json({'id': 'srv-${requests.length}', 'status': 'accepted'});
    return _status(404);
  }

  Future<http.StreamedResponse?> _localHealthRecord(String p) async {
    final repo = LocalHealthRecordRepository();
    if (p.endsWith('/profile')) {
      final profile = await repo.getProfile(demoHealthId);
      return profile == null ? _status(404) : _json(profile.toJson());
    }
    if (p.endsWith('/dtcs')) return _json([for (final d in await repo.getDtcRecords(demoHealthId)) d.toJson()]);
    if (p.endsWith('/sensors')) return _json([for (final d in await repo.getReadings(demoHealthId, limit: 2000)) d.toJson()]);
    if (p.endsWith('/maintenance')) return _json([for (final d in await repo.getMaintenance(demoHealthId)) d.toJson()]);
    return null;
  }

  // ---- بيانات الخادم التوضيحية ----
  Map<String, dynamic> get _healthScore => {
        'overallScore': 68,
        'status': 'attention',
        'confidence': 0.74,
        'coverage': 0.71,
        'systems': [
          {'system': 'engine', 'score': 58},
          {'system': 'emissions', 'score': 62},
          {'system': 'transmission', 'score': 77},
          {'system': 'electrical', 'score': 88},
          {'system': 'cooling', 'score': 84},
          {'system': 'abs', 'score': 66},
          {'system': 'srs', 'score': 45},
        ],
        'factors': [
          {'factor': 'P0301 متكرر في 3 جلسات', 'impact': -12},
          {'factor': 'عطل حرج في دائرة الوسادة الهوائية B0001', 'impact': -9},
          {'factor': 'تغيير الزيت متأخر 513 كم', 'impact': -4},
          {'factor': 'جهد الشحن مستقر 14.1 فولت', 'impact': 3},
        ],
        'recommendations': [
          'افحص دائرة الوسادة الهوائية للسائق لدى مختص فوراً',
          'استبدل شمعات الإشعال (تجاوزت 40,000 كم)',
          'غيّر زيت المحرك والفلتر',
        ],
      };

  Map<String, dynamic> get _baseline => {
        'vehicleId': demoHealthId,
        'baselineVersion': 'v4',
        'status': 'established',
        'completeness': 0.86,
        'confidence': 0.78,
        'updatedAt': _iso(now.subtract(const Duration(hours: 6))),
        'deviations': [
          {'sensorKey': 'coolant_c', 'condition': 'idle', 'ambient': 'hot', 'referenceMean': 88.4, 'currentMean': 93.1, 'deviationPct': 5.3, 'severity': 'LOW', 'confidence': 0.7, 'note': 'ارتفاع تدريجي خلال 3 أسابيع'},
          {'sensorKey': 'ltft_pct', 'condition': 'idle', 'ambient': 'hot', 'referenceMean': 2.1, 'currentMean': 6.3, 'deviationPct': 200, 'severity': 'MEDIUM', 'confidence': 0.66, 'note': 'تعويض وقود متزايد — يتوافق مع P0171'},
          {'sensorKey': 'rpm', 'condition': 'idle', 'ambient': 'hot', 'referenceMean': 720, 'currentMean': 780, 'deviationPct': 8.3, 'severity': 'LOW', 'confidence': 0.72, 'note': 'تذبذب أعلى في الدوران الحر'},
          {'sensorKey': 'battery_v', 'condition': 'idle', 'ambient': 'hot', 'referenceMean': 14.2, 'currentMean': 14.1, 'deviationPct': -0.7, 'severity': 'NORMAL', 'confidence': 0.8},
        ],
        'recommendations': ['فحص شمعات الإشعال وملفاتها', 'اختبار تسرب الهواء في مجمع السحب', {'text': 'مراقبة حرارة المحرك خلال الأسبوع القادم'}],
        'repairComparison': {
          'maintenanceId': 'm-o2',
          'repairedAt': _iso(now.subtract(const Duration(days: 45))),
          'description': 'استبدال حساس الأكسجين الأمامي',
          'items': [
            {'sensorKey': 'stft_pct', 'condition': 'idle', 'preRepairMean': 9.8, 'postRepairMean': 1.6, 'changePct': -84},
            {'sensorKey': 'maf_gps', 'condition': 'idle', 'preRepairMean': 3.1, 'postRepairMean': 3.6, 'changePct': 16},
          ],
        },
      };

  List<Map<String, dynamic>> get _notifications => [
        {
          'id': 'srv-n1', 'vehicleId': demoHealthId, 'type': 'maintenance_due', 'severity': 'medium',
          'title': 'موعد تغيير زيت المحرك', 'message': 'تجاوزت المسافة المحددة بـ 513 كم.',
          'createdAt': _iso(now.subtract(const Duration(days: 1, hours: 3))),
        },
        {
          'id': 'srv-n2', 'vehicleId': demoHealthId, 'type': 'baseline_deviation', 'severity': 'low',
          'title': 'انحراف تدريجي في تعويض الوقود', 'message': 'LTFT أعلى من خط الأساس بنسبة ملحوظة.',
          'createdAt': _iso(now.subtract(const Duration(days: 2, hours: 5))),
        },
      ];

  List<Map<String, dynamic>> get _remoteScans => [
        for (final s in demoSessions())
          {
            'id': s.id, 'vehicleId': demoHealthId, 'startedAt': _iso(s.startedAt), 'completedAt': _iso(s.completedAt ?? s.startedAt),
            'dtcCodes': s.dtcCodes, 'mode': s.mode.name, 'status': 'completed', 'odometerKm': s.odometerKm,
          }
      ];

  Map<String, dynamic> multiSessionResult(String body) => {
        'analysisId': 'an-demo-1',
        'status': 'completed',
        'summary': 'تكرر عطل الاحتراق P0301 في ثلاث جلسات خلال 4 أشهر، وتبعه ظهور P0420. النمط يشير إلى سبب جذري واحد في نظام الإشعال أثّر لاحقاً على المحفز.',
        'overallConfidence': 0.78,
        'generatedAt': _iso(now),
        'sessionIds': [for (final s in demoSessions()) s.id],
        'relatedFaults': [
          {'codes': ['P0301', 'P0420'], 'relationship': 'الاحتراق غير المكتمل يرفع حرارة المحفز ويضعف كفاءته', 'evidence': ['P0301 سبق P0420 في جلستين', 'ارتفاع LTFT تدريجياً'], 'confidence': 0.74},
          {'codes': ['P0171', 'P0301'], 'relationship': 'خليط فقير قد يساهم في تقطّع الاحتراق', 'evidence': ['P0171 معلّق مع P0301'], 'confidence': 0.42},
        ],
        'rootCauses': [
          {'cause': 'تآكل شمعات الإشعال (آخر استبدال قبل 43,500 كم)', 'likelihood': 'likely', 'evidence': ['P0301 متكرر', 'سجل الصيانة: استبدال الشمعات عند 60,000 كم'], 'verificationTests': ['فحص فجوة الشمعات', 'تبديل ملفات الإشعال بين الأسطوانات']},
          {'cause': 'ملف إشعال الأسطوانة 1', 'likelihood': 'possible', 'evidence': ['العطل محصور في الأسطوانة 1']},
          {'cause': 'تسرب هواء في مجمع السحب', 'likelihood': 'unlikely', 'evidence': ['P0171 معلّق فقط']},
        ],
        'recurringFaults': [
          {'code': 'P0301', 'occurrences': 3},
          {'code': 'P0420', 'occurrences': 2},
        ],
        'sensorDegradation': [
          {'sensorKey': 'ltft_pct', 'trend': 'increasing', 'note': 'من 2.1% إلى 6.3% خلال 3 أشهر'},
        ],
        'repairPriorities': [
          {'priority': 1, 'action': 'فحص دائرة الوسادة الهوائية لدى مختص', 'codes': ['B0001'], 'safetyCritical': true},
          {'priority': 2, 'action': 'استبدال شمعات الإشعال وفحص ملف الأسطوانة 1', 'codes': ['P0301']},
          {'priority': 3, 'action': 'إعادة فحص المحفز بعد إصلاح الاحتراق', 'codes': ['P0420']},
        ],
        'recommendedTests': ['اختبار ضغط الأسطوانات', 'مقارنة قراءات حساسي الأكسجين'],
        'futureRisks': ['تلف المحفز نهائياً إذا استمر الاحتراق غير المكتمل'],
        'limitations': ['لا تتوفر قراءات ضغط الوقود.'],
        'disclaimer': 'نتيجة استرشادية من الخادم — ليست بديلاً عن فحص فني.',
      };

  // ---- المساعد ----
  static const conversationId = 'conv-demo-1';

  FutureOr<http.StreamedResponse> _assistant(http.BaseRequest r, String body) {
    final p = r.url.path;
    final m = r.method;
    if (m == 'POST' && p.endsWith('/assistant/conversations')) {
      return _json({'id': conversationId, 'vehicleId': demoHealthId, 'title': 'تكرار عطل P0301'});
    }
    if (m == 'GET' && p.endsWith('/assistant/conversations')) {
      return _json({
        'results': assistantHasHistory
            ? [
                {'id': 'conv-old-2', 'vehicleId': demoHealthId, 'title': 'لماذا ارتفعت حرارة المحرك؟', 'updatedAt': _iso(now.subtract(const Duration(days: 3))), 'lastMessagePreview': 'الحرارة ضمن المجال الطبيعي…'},
                {'id': 'conv-old-1', 'vehicleId': demoHealthId, 'title': 'متى أغيّر زيت المحرك؟', 'updatedAt': _iso(now.subtract(const Duration(days: 12))), 'lastMessagePreview': 'بناءً على العداد 103,513 كم…'},
              ]
            : [],
        'totalCount': assistantHasHistory ? 2 : 0,
      });
    }
    if (p.endsWith('/assistant/suggestions')) {
      return _json({
        'suggestions': [
          {'text': 'لماذا يتكرر عطل P0301؟', 'category': 'diagnostics', 'reason': 'ظهر في 3 جلسات'},
          {'text': 'هل يمكنني القيادة مع عطل الوسادة الهوائية؟', 'category': 'safety'},
          {'text': 'ما الصيانة المستحقة الآن؟', 'category': 'maintenance'},
        ],
      });
    }
    if (p.endsWith('/messages/stream')) {
      final id = (jsonDecode(body) as Map)['requestId'] as String?;
      lastAssistantRequestId = id;
      final ctrl = assistantStream = StreamController<List<int>>();
      return http.StreamedResponse(ctrl.stream, 200, headers: {'content-type': 'text/event-stream'});
    }
    if (p.endsWith('/feedback')) return _json(null);
    if (p.endsWith('/cancel')) return _json({'requestId': 'x', 'status': 'cancelled'});
    if (p.contains('/messages') && m == 'GET') return _json({'results': [], 'totalCount': 0});
    return _status(404);
  }

  /// الإجابة النهائية الغنية للمساعد (مبنية على بيانات المركبة التوضيحية).
  Map<String, dynamic> assistantAnswer(String id) => {
        'id': id,
        'role': 'assistant',
        'vehicleId': demoHealthId,
        'conversationId': conversationId,
        'status': 'completed',
        'createdAt': _iso(now),
        'content': assistantMarkdown,
        'severity': 'medium',
        'confidenceLevel': 'moderate',
        'dataSufficiency': 'sufficient',
        'dataAsOf': _iso(now),
        'sections': [
          {'kind': 'possible_cause', 'text': 'السبب الأرجح: تآكل شمعات الإشعال — آخر استبدال عند 60,000 كم والعداد الآن 103,513 كم.'},
          {'kind': 'general_knowledge', 'text': 'العمر المعتاد لشمعات الإيريديوم بين 60 و100 ألف كم حسب الاستخدام.'},
        ],
        'components': {
          'dtcs': [
            {'code': 'P0301', 'severity': 'high', 'state': 'confirmed', 'title': 'خلل احتراق الأسطوانة 1'},
            {'code': 'P0420', 'severity': 'medium', 'state': 'confirmed', 'title': 'كفاءة المحفز'},
          ],
          'sensors': [
            {'parameter': 'ltft_pct', 'label': 'LTFT', 'value': 6.3, 'unit': '%', 'status': 'abnormal', 'isLive': true},
            {'parameter': 'rpm', 'label': 'دوران المحرك', 'value': 780, 'unit': 'rpm', 'status': 'normal', 'isLive': true},
          ],
        },
        'sources': [
          {'type': 'diagnostic_session', 'id': 'scan-demo-3', 'vehicleId': demoHealthId, 'label': 'جلسة فحص قبل 18 يوماً'},
          {'type': 'maintenance_record', 'id': 'm-plugs', 'vehicleId': demoHealthId, 'label': 'سجل الصيانة: شمعات الإشعال'},
          {'type': 'sensor_reading', 'sensorKey': 'ltft_pct', 'label': 'قراءات LTFT الحية', 'collectedAt': _iso(now)},
        ],
        'suggestedActions': [
          {'type': 'OPEN_MAINTENANCE_SCHEDULE', 'label': 'افتح جدول الصيانة'},
          {'type': 'VIEW_HEALTH_BASELINE', 'label': 'قارن بخط الأساس'},
        ],
        'followUpQuestions': ['كم تكلفة استبدال الشمعات تقريباً؟', 'هل يجب فحص المحفز بعد الإصلاح؟'],
        'limitations': ['لا تتوفر قراءات ضغط الأسطوانات.'],
        'recommendedTests': ['تبديل ملف الإشعال بين الأسطوانتين 1 و2 ومراقبة انتقال العطل'],
      };

  static const assistantMarkdown = '## لماذا يتكرر P0301؟\n'
      'ظهر العطل في **3 جلسات** خلال 4 أشهر، وفي كل مرة على الأسطوانة 1.\n\n'
      '- آخر استبدال لشمعات الإشعال كان عند **60,000 كم** (قبل 43,513 كم).\n'
      '- قيمة LTFT الحالية **6.3%** أعلى من خط الأساس (2.1%).\n'
      '- ظهر P0420 بعد P0301، وهذا متوقع إذا استمر الاحتراق غير المكتمل.\n\n'
      '| الدليل | القيمة |\n|---|---|\n| تكرار P0301 | 3 جلسات |\n| عداد المسافة | 103,513 كم |\n| LTFT | 6.3 % |';
}

// ---------------------------------------------------------------------------
// البيانات التاريخية المزروعة
// ---------------------------------------------------------------------------

List<DiagnosticScanSession> demoSessions() {
  final now = DateTime.now();
  DiagnosticScanSession s(String id, int daysAgo, List<String> codes, List<String> pending, int km,
          {List<Map<String, dynamic>> systems = const []}) =>
      DiagnosticScanSession(
        id: id,
        vehicleId: demoHealthId,
        mode: ScanMode.comprehensive,
        startedAt: now.subtract(Duration(days: daysAgo, hours: 2)),
        completedAt: now.subtract(Duration(days: daysAgo, hours: 2)).add(const Duration(minutes: 2)),
        status: ScanStatus.completed,
        readOnly: true,
        dtcCodes: codes,
        pendingCodes: pending,
        odometerKm: km.toDouble(),
        odometerSource: 'ecu',
        firmwareVersion: 'telelogger 5.2.1 / BLE v2',
        dtcAnalysis: {
          'faults': [
            for (final c in codes) {'code': c, 'title': demoFaults[c]?['title'] ?? c, 'severity': demoFaults[c]?['severity'] ?? 'low'},
          ],
        },
        details: {'systems': systems},
      );
  return [
    s('scan-demo-1', 124, ['P0301'], [], 96820, systems: [
      {'system': 'engine', 'state': 'faultDetected', 'codes': ['P0301'], 'reason': ''},
    ]),
    s('scan-demo-2', 61, ['P0301', 'P0420'], ['P0171'], 99940, systems: [
      {'system': 'engine', 'state': 'faultDetected', 'codes': ['P0301'], 'reason': ''},
      {'system': 'emissions', 'state': 'faultDetected', 'codes': ['P0420'], 'reason': ''},
    ]),
    s('scan-demo-3', 18, ['P0301', 'P0420'], [], 102610, systems: [
      {'system': 'engine', 'state': 'faultDetected', 'codes': ['P0301'], 'reason': ''},
      {'system': 'emissions', 'state': 'faultDetected', 'codes': ['P0420'], 'reason': ''},
    ]),
  ];
}

/// قراءات تاريخية (للمقارنة التاريخية في البيانات الحية والاتجاهات في الصحة).
List<SensorReading> demoReadings() {
  final now = DateTime.now();
  final out = <SensorReading>[];
  void add(String key, List<double> values) {
    for (var i = 0; i < values.length; i++) {
      final at = now.subtract(Duration(days: (values.length - i) * 6, hours: i));
      out.add(SensorReading(
        id: 'r-$key-$i',
        vehicleId: demoHealthId,
        key: key,
        label: HealthSensorKeys.label(key),
        value: values[i],
        unit: HealthSensorKeys.unit(key),
        recordedAt: at,
        source: ObservationOrigin.ecu,
      ));
    }
  }

  add(HealthSensorKeys.coolant, [87, 88, 88, 89, 88, 90, 89, 91, 90, 92]);
  add(HealthSensorKeys.rpm, [720, 735, 710, 740, 730, 760, 750, 770, 765, 780]);
  add(HealthSensorKeys.battery, [14.2, 14.2, 14.1, 14.2, 14.1, 14.2, 14.1, 14.1, 14.0, 14.1]);
  add(HealthSensorKeys.ltft, [2.0, 2.3, 2.6, 3.1, 3.4, 4.0, 4.4, 5.1, 5.7, 6.3]);
  add(HealthSensorKeys.engineLoad, [21, 22, 22, 23, 21, 24, 22, 23, 24, 23]);
  add(HealthSensorKeys.fuelLevel, [82, 74, 66, 58, 90, 81, 70, 61, 49, 41]);
  add(HealthSensorKeys.speed, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
  return out;
}

Future<void> seedLocalHistory() async {
  final repo = LocalHealthRecordRepository();
  for (final s in demoSessions()) {
    await repo.saveScan(s);
  }
  await repo.addReadings(demoReadings());
  // تبويب «السجل»: عمليات تشخيص سابقة (قراءات وأوامر) بأوقات الجلسات السابقة.
  final history = HistoryRepository();
  final now = DateTime.now();
  final ops = <(int, int, String, String, bool, String)>[
    (124, 0, 'قراءة أكواد الأعطال — فحص شامل', 'فحص مكتمل: مخزّنة 1. معلّقة 0. دائمة 0 — P0301', true, '03: 43 01 03 01 00 00 00'),
    (124, 4, 'قراءة إطار التجميد (Mode 02)', 'الكود المسبب P0301 • دوران 812 • حرارة 86°م', true, '02 02 00: 42 02 00 03 01'),
    (61, 0, 'قراءة أكواد الأعطال — فحص شامل', 'فحص مكتمل: مخزّنة 2. معلّقة 0. دائمة 1 — P0301 P0420', true, '03: 43 02 03 01 04 20 00'),
    (61, 6, 'قراءة جهد البطارية من الجهاز', 'BATT = 14.2 V', true, 'BATT=14.2'),
    (18, 0, 'قراءة أكواد الأعطال — فحص شامل', 'فحص مكتمل: مخزّنة 4. معلّقة 1. دائمة 1 — P0301 P0420 P0700 C0035', true, '03: 43 04 03 01 04 20 07 00'),
    (18, 3, 'قراءة رقم الهيكل (VIN)', '$demoVin', true, '09 02: 49 02 01 34 54 31 42'),
    (9, 0, 'قراءة أكواد الأعطال (03/07/0A)', 'تعذر الحصول على رد من وحدة التحكم — المفتاح متوقف', false, 'NO DATA'),
  ];
  for (final (days, minutes, title, result, ok, raw) in ops) {
    await history.save(InspectionRecord(
      id: 'hist-$days-$minutes',
      createdAt: now.subtract(Duration(days: days, minutes: 30 - minutes)),
      title: title,
      result: result,
      success: ok,
      rawResponse: raw,
    ));
  }
}

/// مسارات الرحلات (على هذا الهاتف فقط في التطبيق؛ في الذاكرة هنا).
final MemoryTripRouteStorage demoRouteStorage = MemoryTripRouteStorage();

/// الرحلات الأحدث من قراءة العداد المؤكدة تُضاف إليه (سجل العداد).
const double demoRecentTripsKm = 36.6;

/// الرحلة التي لها مسار مرسوم.
const String demoRouteTripId = 'trip-demo-1';

/// مسار توضيحي ناعم (نقاط مولّدة، لا يطابق عنواناً حقيقياً).
List<TripLocationPoint> demoRoutePoints(DateTime start, int minutes) {
  final pts = <TripLocationPoint>[];
  const n = 140;
  for (var i = 0; i < n; i++) {
    final k = i / (n - 1);
    // منحنى على شكل S: شارع رئيسي ثم انعطافان ثم طريق دائري
    final lat = 24.700 + 0.030 * k + 0.006 * math.sin(k * math.pi * 3);
    final lon = 46.640 + 0.052 * k - 0.010 * math.sin(k * math.pi * 1.6) + 0.004 * math.cos(k * math.pi * 5);
    pts.add(TripLocationPoint(
      at: start.add(Duration(seconds: (minutes * 60 * k).round())),
      latitude: lat,
      longitude: lon,
      speedKph: 30 + 40 * math.sin(k * math.pi),
      satellites: 9,
    ));
  }
  return pts;
}

Future<void> seedTrips() async {
  final store = TripStore();
  final now = DateTime.now();
  // [أيام مضت، دقائق، كم، أقصى سرعة، متوسط سرعة، لترات، أقصى حرارة]
  final trips = <List<num>>[
    [1, 21, 8.6, 74, 29, 0.78, 91],
    [2, 24, 9.8, 82, 31, 0.86, 92],
    [4, 33, 18.2, 104, 41, 1.49, 93],
    [6, 18, 6.4, 66, 27, 0.61, 90],
    [7, 47, 38.1, 121, 52, 2.94, 95],
    [9, 15, 5.2, 58, 24, 0.52, 89],
    [11, 29, 14.7, 96, 36, 1.28, 92],
    [12, 22, 7.9, 71, 28, 0.73, 90],
    [14, 41, 31.5, 118, 49, 2.51, 94],
    [16, 12, 4.1, 52, 23, 0.41, 88],
    [18, 26, 11.3, 88, 33, 1.01, 91],
    [20, 35, 22.6, 109, 44, 1.86, 93],
  ];
  // العداد قبل الرحلات الثلاث الأحدث، ثم يُطرح منه رجوعاً لما قبلها.
  var odoAfter = demoOdometerKm.toDouble();
  for (var i = 0; i < trips.length; i++) {
    final t = trips[i];
    final start = now.subtract(Duration(days: t[0].toInt(), hours: 2 + (i % 5)));
    final km = t[2].toDouble();
    final minutes = t[1].toInt();
    final odoEnd = odoAfter;
    final odoStart = odoEnd - km;
    odoAfter = odoStart;
    final hasRoute = 'trip-demo-$i' == demoRouteTripId;
    if (hasRoute) await demoRouteStorage.append(demoHealthId, 'trip-demo-$i', demoRoutePoints(start, minutes));
    await store.saveTrip(TripSummary(
      id: 'trip-demo-$i',
      vehicleId: demoHealthId,
      startedAt: start,
      endedAt: start.add(Duration(minutes: minutes)),
      endReason: TripEndReason.values.first,
      durationSeconds: minutes * 60,
      distanceKm: km,
      distanceCoverageRatio: 0.98,
      maxSpeedKph: t[3].toDouble(),
      averageSpeedKph: t[4].toDouble(),
      movingSeconds: (minutes * 60 * 0.82).round(),
      idleSeconds: (minutes * 60 * 0.18).round(),
      engineRunSeconds: minutes * 60,
      coolantMaxC: t[6].toDouble(),
      coolantAvgC: t[6].toDouble() - 3,
      fuelUsedL: t[5].toDouble(),
      fuelEstimateMethod: TripMethods.mafStoichGasoline,
      fuelCoverageRatio: 0.96,
      fuelType: 'gasoline',
      route: hasRoute ? const TripRouteInfo(pointCount: 140) : null,
      sampleCount: minutes * 60,
      gapCount: 0,
      coverageRatio: 0.98,
      odometerStartKm: odoStart,
      odometerStartSource: 'ecu',
      odometerEndKm: odoEnd,
      odometerEndSource: 'ecu',
      completeness: TripCompleteness.values.first,
      completenessReasons: const [],
      gpsAvailable: hasRoute,
    ));
  }
}

/// صورة المركبة التوضيحية (رسم عام، ليست صورة طراز حقيقي).
Uint8List demoCarJpeg() => File('video_production/assets/demo_car.jpg').readAsBytesSync();

/// قيم SharedPreferences الأولية لعالم العرض.
Map<String, Object> demoPrefs({bool withVehicle = true, DateTime? lastActive}) => {
      if (lastActive != null) 'user_activity_v1.last_active': lastActive.toIso8601String(),
      'live_favorites_v1': ['rpm', 'speed_kph', 'coolant_c', 'battery_v', 'fuel_level_pct', 'engine_load_pct'],
      'vehicle_health_first_scan_v1.$demoHealthId': true,
      if (withVehicle)
        'selected_vehicle_v1': jsonEncode({
          'id': demoVehicleServerId,
          'name': demoVehicleName,
          'vin': demoVin,
          'vinSource': 'device',
          'make': demoMake,
          'model': demoModel,
          'year': demoYear,
          'createdAt': DateTime.now().subtract(const Duration(days: 200)).toIso8601String(),
        }),
    };

/// إنشاء متحكم التطبيق الكامل موصولاً بعالم العرض.
DemoAppController buildDemoController(VirtualFreematics ble, DemoBackend backend) {
  final client = backend.client;
  return DemoAppController(
    DemoDtcAnalysisService(),
    bleService: ble,
    vehicleDetailsRepository: VehicleDetailsRepository(api: HttpVehicleManagementApi(client: client)),
    healthRepository: LocalHealthRecordRepository(),
    remoteHealthRepository: RemoteHealthRecordRepository(client: client),
    healthBackendApi: HealthBackendApi(baseUrl: 'https://api.drivescop.demo/api', client: client, maxRetries: 0, sleep: (_) async {}),
    systemNotifier: NoopSystemNotifier(),
    backgroundHost: NoopBackgroundMonitorHost(supported: true),
    vehicleImageFiles: MemoryImageFileStore(),
    tripRouteStorage: demoRouteStorage,
  );
}

// ---------------------------------------------------------------------------
// منصة الطباعة الوهمية: تُرسم صفحات PDF الحقيقية عبر pdftoppm خارج المحرك
// وتُعاد لواجهة PdfPreview الحقيقية في التطبيق.
// ---------------------------------------------------------------------------

class RasterRequest {
  RasterRequest(this.document, this.pages, this.dpi, this.sink);
  final Uint8List document;
  final List<int>? pages;
  final double dpi;
  final StreamController<PdfRaster> sink;
}

class DemoPrinting extends PrintingPlatform {
  final pending = <RasterRequest>[];
  int shares = 0;
  Uint8List? lastPdf;

  @override
  Future<PrintingInfo> info() async => const PrintingInfo(
        directPrint: false, dynamicLayout: true, canPrint: true, canListPrinters: false,
        canShare: true, canRaster: true, canConvertHtml: false);

  @override
  Stream<PdfRaster> raster(Uint8List document, List<int>? pages, double dpi) {
    final c = StreamController<PdfRaster>();
    lastPdf = document;
    pending.add(RasterRequest(document, pages, dpi, c));
    return c.stream;
  }

  @override
  Future<bool> sharePdf(Uint8List bytes, String filename, Rect bounds, String? subject, String? body, List<String>? emails) async {
    shares++;
    lastPdf = bytes;
    return true;
  }

  @override
  Future<bool> layoutPdf(Printer? printer, LayoutCallback onLayout, String name, PdfPageFormat format, bool dynamicLayout,
          bool usePrinterSettings, OutputType outputType, bool forceCustomPrintPaper, bool windowsModernDialog) async =>
      true;
  @override
  Future<List<Printer>> listPrinters() async => const [];
  @override
  Future<Printer?> pickPrinter(Rect bounds) async => null;
  @override
  Future<Uint8List> convertHtml(String html, String? baseUrl, PdfPageFormat format) async => Uint8List(0);

  /// يُستدعى داخل tester.runAsync: يرسم الطلبات المعلقة بـ pdftoppm.
  Future<void> servePending(String workDir) async {
    while (pending.isNotEmpty) {
      final req = pending.removeAt(0);
      final dir = Directory('$workDir/raster_${DateTime.now().microsecondsSinceEpoch}')..createSync(recursive: true);
      final pdf = File('${dir.path}/doc.pdf')..writeAsBytesSync(req.document);
      final dpi = req.dpi.clamp(60, 160).round();
      final res = await Process.run('/opt/homebrew/bin/pdftoppm', ['-r', '$dpi', pdf.path, '${dir.path}/p']);
      if (res.exitCode != 0) {
        req.sink.addError(StateError('pdftoppm failed: ${res.stderr}'));
        unawaited(req.sink.close());
        continue;
      }
      final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.ppm')).toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      for (var i = 0; i < files.length; i++) {
        if (req.pages != null && !req.pages!.contains(i)) continue;
        final (w, h, rgba) = _readPpm(files[i].readAsBytesSync());
        req.sink.add(PdfRaster(w, h, rgba));
      }
      // لا ننتظر close(): المستمع يعمل على الساعة الوهمية للاختبار.
      unawaited(req.sink.close());
    }
  }

  static (int, int, Uint8List) _readPpm(Uint8List b) {
    var pos = 0;
    String token() {
      while (b[pos] == 0x23 || b[pos] <= 0x20) {
        if (b[pos] == 0x23) {
          while (b[pos] != 0x0A) {
            pos++;
          }
        }
        pos++;
      }
      final start = pos;
      while (b[pos] > 0x20) {
        pos++;
      }
      return String.fromCharCodes(b.sublist(start, pos));
    }

    token(); // P6
    final w = int.parse(token());
    final h = int.parse(token());
    token(); // 255
    pos++;
    final out = Uint8List(w * h * 4);
    for (var i = 0, j = pos; i < w * h; i++, j += 3) {
      out[i * 4] = b[j];
      out[i * 4 + 1] = b[j + 1];
      out[i * 4 + 2] = b[j + 2];
      out[i * 4 + 3] = 255;
    }
    return (w, h, out);
  }
}
