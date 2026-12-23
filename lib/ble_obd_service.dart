import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/protocol_detection.dart';
import 'obd_protocol.dart';
import 'services/app_log.dart';

/// حالة رابط Bluetooth مع جهاز Freematics (وليست حالة الاتصال بالمركبة —
/// تلك في [VehicleLinkState]).
enum ObdConnectionStatus {
  disconnected,
  scanning,
  connecting,
  connected,

  /// انقطع الاتصال بشكل غير متوقع ويجري إعادة الاتصال تلقائياً.
  reconnecting,
  error
}

/// أولوية الأمر في طابور BLE. أوامر المستخدم والتشخيص تسبق الاستطلاع الحي.
enum CommandPriority { high, normal, low }

/// حالة تواصل الجهاز مع المركبة نفسها (منفصلة عن اتصال Bluetooth).
enum VehicleLinkState {
  /// لم يُعرف بعد (لا رد OBD منذ الاتصال، أو فيرموير v1 بلا STAT?).
  unknown,

  /// الجهاز يتواصل مع ECU (آخر رد OBD ناجح أو STAT? يقول OBD=1).
  active,

  /// الجهاز متصل بـ Bluetooth لكن لا تواصل مع ECU (المفتاح مطفأ مثلاً).
  noResponse,

  /// الجهاز في وضع الاستعداد (STBY=1) — المعالج المساعد OBD نائم.
  standby,
}

extension VehicleLinkStateX on VehicleLinkState {
  String get label {
    switch (this) {
      case VehicleLinkState.unknown:
        return 'غير معروف بعد';
      case VehicleLinkState.active:
        return 'يتواصل مع المركبة';
      case VehicleLinkState.noResponse:
        return 'لا تواصل مع المركبة';
      case VehicleLinkState.standby:
        return 'الجهاز في وضع الاستعداد';
    }
  }
}

/// هوية الفيرموير وقدراته كما أبلغ بها الجهاز (VER?/CAP? في البروتوكول v2).
class FirmwareInfo {
  const FirmwareInfo({
    required this.protocolVersion,
    this.name,
    this.version,
    this.build,
    this.capabilities = const <String, String>{},
    this.rawVersion = '',
    this.rawCapabilities = '',
  });

  /// فيرموير v1 (الأصلي + رقعة DTC): لا يجيب على VER?.
  const FirmwareInfo.legacy({this.rawVersion = ''})
      : protocolVersion = 1,
        name = null,
        version = null,
        build = null,
        capabilities = const <String, String>{},
        rawCapabilities = '';

  final int protocolVersion;
  final String? name;
  final String? version;
  final String? build;
  final Map<String, String> capabilities;
  final String rawVersion;
  final String rawCapabilities;

  bool get isLegacy => protocolVersion < 2;
  bool get supportsTags => !isLegacy && capabilities['TAGS'] != '0';

  Set<String> get commands => _list('CMDS');
  Set<String> get obdModes => _list('OBDMODES');
  Set<String> get udsServices => _list('UDS');

  bool supportsObdMode(String mode) =>
      !isLegacy && obdModes.contains(mode.toUpperCase());
  bool get supportsObdPassthrough => commands.contains('OBD');
  bool get supportsHeaders => commands.contains('OBDH');
  bool get supportsUds => commands.contains('UDS');

  /// فيرموير 5.2.0+: كشف البروتوكول وأدواته (DET?/PROTOS?/DETLOG?/DETECT/
  /// OBDRESET/PROTO=/PROTOCLR/PHINT=).
  bool get supportsDetection => commands.contains('DET?');

  /// فيرموير 5.3.0+: استقبال ما تبثه السيارة (الأبواب والأضواء).
  bool get supportsBodySignals => commands.contains('MON?');

  bool flag(String key) => capabilities[key] == '1';

  String get displayVersion {
    if (isLegacy) return 'فيرموير قديم (بروتوكول v1)';
    return '${name ?? 'firmware'} ${version ?? '?'} • بروتوكول v$protocolVersion';
  }

  Set<String> _list(String key) => (capabilities[key] ?? '')
      .split(',')
      .map((item) => item.trim().toUpperCase())
      .where((item) => item.isNotEmpty)
      .toSet();

  /// فك رد VER? مثل "FW=telelogger 5.1.0;BLEP=2;BUILD=Dec  1 2026".
  static FirmwareInfo? parseVersion(String response) {
    final fields = parseFields(response);
    final protocol = int.tryParse(fields['BLEP'] ?? '');
    final fw = fields['FW'];
    if (protocol == null || fw == null) return null;
    final parts = fw.split(RegExp(r'\s+'));
    return FirmwareInfo(
      protocolVersion: protocol,
      name: parts.isEmpty ? null : parts.first,
      version: parts.length > 1 ? parts.sublist(1).join(' ') : null,
      build: fields['BUILD'],
      rawVersion: response.trim(),
    );
  }

  FirmwareInfo withCapabilities(String response) => FirmwareInfo(
        protocolVersion: protocolVersion,
        name: name,
        version: version,
        build: build,
        capabilities: parseFields(response),
        rawVersion: rawVersion,
        rawCapabilities: response.trim(),
      );

  /// "A=1;B=x,y" → {A: 1, B: x,y}
  static Map<String, String> parseFields(String response) {
    final result = <String, String>{};
    for (final part in response.trim().split(';')) {
      final index = part.indexOf('=');
      if (index <= 0) continue;
      result[part.substring(0, index).trim().toUpperCase()] =
          part.substring(index + 1).trim();
    }
    return result;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'protocolVersion': protocolVersion,
        if (name != null) 'name': name,
        if (version != null) 'version': version,
        if (build != null) 'build': build,
        'capabilities': capabilities,
      };
}

/// حالة الجهاز اللحظية من STAT? (v2).
class DeviceRuntimeStatus {
  const DeviceRuntimeStatus({
    required this.receivedAt,
    this.obdReady,
    this.standby,
    this.gpsReady,
    this.memsReady,
    this.storageReady,
    this.voltage,
    this.uptimeMs,
    this.obdErrors,
    this.obdTimeouts,
    this.vinKnown,
    this.detection,
    this.protocol,
  });

  final DateTime receivedAt;
  final bool? obdReady;
  final bool? standby;
  final bool? gpsReady;
  final bool? memsReady;
  final bool? storageReady;

  /// جهد يقيسه الجهاز (ATRV أو ADC داخلي) — ليس جهد وحدة التحكم PID 0142.
  final double? voltage;
  final int? uptimeMs;
  final int? obdErrors;
  final int? obdTimeouts;
  final bool? vinKnown;

  /// حالة الكشف (5.2.0): IDLE/RUNNING/OK/FAILED/ABORTED، null في الأقدم.
  final String? detection;

  /// بروتوكول الجلسة (رقم ATSP)، null إن لم توجد جلسة أو فيرموير أقدم.
  final int? protocol;

  static DeviceRuntimeStatus? parse(String response, DateTime at) {
    final fields = FirmwareInfo.parseFields(response);
    if (!fields.containsKey('OBD')) return null;
    bool? flag(String key) =>
        fields[key] == null ? null : fields[key] == '1';
    return DeviceRuntimeStatus(
      receivedAt: at,
      obdReady: flag('OBD'),
      standby: flag('STBY'),
      gpsReady: flag('GPS'),
      memsReady: flag('MEMS'),
      storageReady: flag('STOR'),
      voltage: double.tryParse(fields['V'] ?? ''),
      uptimeMs: int.tryParse(fields['UP'] ?? ''),
      obdErrors: int.tryParse(fields['OBDERR'] ?? ''),
      obdTimeouts: int.tryParse(fields['OBDTO'] ?? ''),
      vinKnown: flag('VIN'),
      detection: fields['DET'],
      protocol: () {
        final value = int.tryParse(fields['PROTO'] ?? '', radix: 16);
        return value == null || value == 0xFF ? null : value;
      }(),
    );
  }
}

/// إحصاءات رابط الاتصال لشاشة إدارة الجهاز.
class BleLinkStats {
  int commandsSent = 0;
  int responses = 0;
  int timeouts = 0;
  int errors = 0;
  int staleDiscarded = 0;
  int reconnects = 0;
  int rejectedBusy = 0;
  int _latencyTotalMs = 0;
  String? lastError;
  DateTime? lastErrorAt;
  DateTime? lastResponseAt;

  double? get averageLatencyMs =>
      responses == 0 ? null : _latencyTotalMs / responses;

  void _recordLatency(Duration value) => _latencyTotalMs += value.inMilliseconds;
}

class DiscoveredObdDevice {
  const DiscoveredObdDevice({required this.result});
  final ScanResult result;

  BluetoothDevice get device => result.device;
  String get name {
    final advName = result.advertisementData.advName.trim();
    if (advName.isNotEmpty) return advName;

    final platformName = result.device.platformName.trim();
    if (platformName.isNotEmpty) return platformName;

    final idFragment = result.device.remoteId.toString();
    return idFragment.isNotEmpty
        ? 'جهاز BLE قريب ($idFragment)'
        : 'جهاز BLE بدون اسم';
  }

  String get id => result.device.remoteId.toString();
  int get rssi => result.rssi;

  /// هل يعلن الجهاز عن خدمة Freematics (ABF0) أو اسمها الافتراضي؟
  bool get isLikelyFreematics {
    final services = result.advertisementData.serviceUuids
        .map((uuid) => uuid.toString().toLowerCase());
    if (services.any((uuid) => uuid == 'abf0' || uuid.startsWith('0000abf0'))) {
      return true;
    }
    return name.toLowerCase().contains('freematics');
  }
}

class _PendingCommand {
  _PendingCommand(this.command, this.timeout, this.priority);
  final String command;
  final Duration timeout;
  final CommandPriority priority;
  final Completer<String> completer = Completer<String>();
  final DateTime enqueuedAt = DateTime.now();
}

class BleObdService {
  /// المُدد قابلة للتبديل في الاختبارات فقط.
  BleObdService({
    List<Duration> reconnectDelays = _defaultReconnectDelays,
    Duration backgroundReconnectInterval = const Duration(seconds: 60),
    Duration handshakeTimeout = const Duration(seconds: 4),
    Duration statusPollInterval = const Duration(seconds: 20),
  })  : _reconnectDelays = reconnectDelays,
        _backgroundReconnectInterval = backgroundReconnectInterval,
        _handshakeTimeout = handshakeTimeout,
        _statusPollInterval = statusPollInterval;

  /// مُدد المحاولات السريعة بعد الانقطاع، بالترتيب.
  final List<Duration> _reconnectDelays;

  /// الفاصل بين المحاولات بعد انتهاء السريعة (الجهاز بعيد أو بلا طاقة).
  final Duration _backgroundReconnectInterval;
  final Duration _handshakeTimeout;

  final _scanResults = StreamController<List<DiscoveredObdDevice>>.broadcast();
  final _status = StreamController<ObdConnectionStatus>.broadcast();
  final _rawResponses = StreamController<String>.broadcast();
  final _infoChanges = StreamController<void>.broadcast();

  static const String _serviceUuid = '0000abf0-0000-1000-8000-00805f9b34fb';
  static const String _commandUuid = '0000ffe1-0000-1000-8000-00805f9b34fb';
  static const String _notifyUuid = '0000ffe2-0000-1000-8000-00805f9b34fb';
  static const String _lastDeviceKey = 'ble_last_device_v1';

  /// طول خاصية الأوامر FFE1 في الفيرموير (SPP_CMD_MAX_LEN).
  static const int maxCommandBytes = 20;
  static const int _maxQueued = 24;
  static const int _maxLowPriorityQueued = 6;
  static const List<Duration> _defaultReconnectDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 60),
  ];
  final Duration _statusPollInterval;

  String _normalizeUuid(Guid uuid) {
    final value = uuid.toString().toLowerCase();
    if (value.length == 4) {
      return '0000$value-0000-1000-8000-00805f9b34fb';
    }
    return value;
  }

  Stream<List<DiscoveredObdDevice>> get scanResults => _scanResults.stream;
  Stream<ObdConnectionStatus> get status => _status.stream;

  /// الردود الكاملة بعد التأطير (رد واحد لكل أمر).
  Stream<String> get rawResponses => _rawResponses.stream;

  /// يُطلق عند تغيّر معلومات الفيرموير/حالة الجهاز/حالة المركبة/الإحصاءات.
  Stream<void> get infoChanges => _infoChanges.stream;

  BluetoothDevice? _device;
  BluetoothCharacteristic? _commandCharacteristic;
  BluetoothCharacteristic? _responseCharacteristic;

  BluetoothCharacteristic? get responseCharacteristic =>
      _responseCharacteristic;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<List<int>>? _responseSubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  StreamSubscription<BluetoothAdapterState>? _adapterSubscription;

  ObdConnectionStatus _currentStatus = ObdConnectionStatus.disconnected;
  ObdConnectionStatus get currentStatus => _currentStatus;
  BluetoothDevice? get connectedDevice => _device;

  // ---- معلومات الجهاز ----
  FirmwareInfo? _firmwareInfo;
  FirmwareInfo? get firmwareInfo => _firmwareInfo;

  Completer<void>? _identifying;

  /// البلوتوث متصل، ولم يُعرف إصدار الفيرموير بعد. كل ما يختار أوامره حسب
  /// الإصدار ينتظر [identified]: قبلها يبدو كل جهاز قديماً.
  bool get identifying => _identifying != null;

  /// يكتمل حين يُعرف الإصدار أو يفشل الاتصال (فوراً إن لم يكن تعرّف جارٍ).
  Future<void> get identified => _identifying?.future ?? Future<void>.value();

  void _endIdentifying() {
    final running = _identifying;
    _identifying = null;
    running?.complete();
  }

  bool _versionUnanswered = false;

  /// عومل كفيرموير قديم لأنه لم يرد على VER?، لا لأنه أجاب بذلك. يُعاد
  /// السؤال لاحقاً أثناء الاتصال نفسه.
  bool get firmwareUncertain => _versionUnanswered;
  DeviceRuntimeStatus? _deviceStatus;
  DeviceRuntimeStatus? get deviceStatus => _deviceStatus;
  VehicleLinkState _vehicleLink = VehicleLinkState.unknown;
  VehicleLinkState get vehicleLink => _vehicleLink;
  DetectionStatus? _detection;

  /// آخر رد DET? (فيرموير 5.2.0+).
  DetectionStatus? get detectionStatus => _detection;
  ObdProtocolCatalog? _protocolCatalog;

  /// البروتوكولات التي يدعمها الفيرموير (PROTOS?).
  ObdProtocolCatalog? get protocolCatalog => _protocolCatalog;
  int? _mtu;
  int? get mtu => _mtu;
  final BleLinkStats stats = BleLinkStats();
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  BluetoothAdapterState get adapterState => _adapterState;
  String? _lastDeviceId;
  String? _lastDeviceName;
  String? get lastDeviceId => _lastDeviceId;
  String? get lastDeviceName => _lastDeviceName;
  DateTime? _connectedAt;
  DateTime? get connectedAt => _connectedAt;

  // ---- الطابور والتأطير ----
  final List<_PendingCommand> _queue = <_PendingCommand>[];
  _PendingCommand? _active;
  bool _pumping = false;
  final StringBuffer _rxBuffer = StringBuffer();
  Completer<String>? _frameCompleter;
  String? _expectedTag;
  String? _activeWireCommand;
  int _tagCounter = 0;
  bool _tagsEnabled = false;
  DateTime? _drainUntil;

  // ---- إعادة الاتصال ----
  bool _userDisconnect = false;
  bool _establishing = false;
  bool _droppedDuringEstablish = false;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;

  /// يتغيّر مع كل إلغاء: نتيجة محاولة ملغاة لا تبدأ محاولة جديدة.
  int _reconnectGeneration = 0;
  bool _resumeReconnectWhenAdapterOn = false;

  /// انقطع الرابط دون طلب المستخدم ولم يعد بعد: تستمر المحاولات حتى ينجح
  /// الاتصال أو يفصل المستخدم الجهاز.
  bool _autoReconnectActive = false;

  /// محاولة الاتصال الجارية (لإلغائها أو انتظارها).
  BluetoothDevice? _establishingDevice;
  Future<void>? _establishDone;
  static const int _versionAttempts = 5;
  Timer? _statusPollTimer;
  Timer? _detectionPollTimer;
  int _detectionWatchers = 0;
  static const Duration _detectionPollInterval = Duration(seconds: 2);

  static const Set<String> _firmwareSupportedCommands = {
    'UPTIME', 'TICK', 'BATT', 'RESET', 'OFF', 'ON', 'ON?', 'FS',
    'APN?', 'NET_OP', 'NET_IP', 'NET_PACKET', 'NET_DATA', 'NET_RATE',
    'RSSI', 'SSID?', 'WPWD?', 'TEMP', 'ACC', 'GYRO', 'GF',
    'ATE0', 'ATE1', 'VIN', 'LAT', 'LNG', 'ALT', 'SAT', 'SPD', 'CRS',
    'DTC?', 'DTCS?', 'DTCS>', 'DTCCLR',
    '02', '03',
    // بروتوكول v2 (انظر BLUETOOTH_PROTOCOL_SPECIFICATION.md)
    'VER?', 'CAP?', 'STAT?', 'PROTO?',
    // 5.2.0: كشف البروتوكول وأدوات الاتصال
    'DET?', 'PROTOS?', 'DETLOG?', 'DETECT', 'DETECT FULL', 'OBDRESET',
    'PROTOCLR',
    // 5.3.0: استقبال حالة الأبواب والأضواء (لا إرسال إلى السيارة)
    'MON?', 'MON=0', 'MONV?', 'MONRAW?',
  };

  static const Set<String> _firmwareSupportedPrefixes = {
    '01',
    'APN=',
    'SSID=',
    'WPWD=',
    // v2: تمرير OBD/UDS للقراءة فقط
    'OBD ',
    'OBDH ',
    'UDS ',
    // 5.2.0
    'DETLOG? ',
    'PROTO=',
    'PHINT=',
    // 5.3.0
    'MON+',
    'MONSCAN=',
    'MONP=',
  };

  static bool isCommandSupported(String command) {
    var cmd = command.trim().toUpperCase().replaceAll('\r', '');
    final tagged = RegExp(r'^#[A-Z0-9]{1,6}:').firstMatch(cmd);
    if (tagged != null) cmd = cmd.substring(tagged.end);
    if (cmd.isEmpty) return false;
    if (_firmwareSupportedCommands.contains(cmd)) return true;
    for (final prefix in _firmwareSupportedPrefixes) {
      if (cmd.startsWith(prefix)) return true;
    }
    return false;
  }

  void _setStatus(ObdConnectionStatus next) {
    _currentStatus = next;
    if (!_status.isClosed) _status.add(next);
    _emitInfo();
  }

  void _emitInfo() {
    if (!_infoChanges.isClosed) _infoChanges.add(null);
  }

  Future<void> requestPermissions() async {
    await _requestBluetoothPermissions();
    _ensureAdapterMonitor();
  }

  Future<void> _requestBluetoothPermissions() async {
    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();

      final denied = statuses.entries
          .where((entry) => !entry.value.isGranted)
          .map((entry) => entry.key)
          .toList();

      if (denied.contains(Permission.locationWhenInUse)) {
        _log('تنبيه: رُفضت صلاحية الموقع — على Android 11 وما قبله '
            'لن تظهر نتائج البحث عن أجهزة BLE.');
      }

      final bluetoothDenied = statuses.entries
          .where((entry) =>
              (entry.key == Permission.bluetoothScan ||
                  entry.key == Permission.bluetoothConnect) &&
              !entry.value.isGranted)
          .map((entry) => entry.key)
          .toList();

      if (bluetoothDenied.isNotEmpty) {
        final permanentlyDenied = statuses.entries
            .where((entry) =>
                (entry.key == Permission.bluetoothScan ||
                    entry.key == Permission.bluetoothConnect) &&
                entry.value == PermissionStatus.permanentlyDenied)
            .map((entry) => entry.key)
            .toList();

        if (permanentlyDenied.isNotEmpty) {
          await openAppSettings();
        }

        throw const ObdProtocolException(
          'يجب السماح بصلاحيات Bluetooth للبحث عن أجهزة OBD.',
          kind: ObdErrorKind.bluetoothPermission,
        );
      }
      return;
    }

    if (Platform.isIOS) {
      final statuses = await [Permission.bluetooth].request();
      final denied = statuses.entries
          .where((entry) => !entry.value.isGranted)
          .map((entry) => entry.key)
          .toList();

      if (denied.isNotEmpty) {
        throw const ObdProtocolException(
          'يجب السماح بصلاحية Bluetooth للبحث عن أجهزة OBD.',
          kind: ObdErrorKind.bluetoothPermission,
        );
      }
    }
  }

  /// مراقبة تشغيل/إيقاف البلوتوث في الهاتف.
  void _ensureAdapterMonitor() {
    if (_adapterSubscription != null) return;
    try {
      // مكتبة البلوتوث تكتب عناوين الأجهزة في سجل الهاتف من تلقاء نفسها.
      if (kReleaseMode) {
        unawaited(FlutterBluePlus.setLogLevel(LogLevel.none)
            .catchError((Object _) {}));
      }
      _adapterSubscription = FlutterBluePlus.adapterState.listen(
        _onAdapterState,
        onError: (Object error) => _log('BLE adapter state error: $error'),
      );
    } catch (error) {
      _log('تعذر مراقبة حالة البلوتوث: $error');
    }
  }

  bool get _adapterOff =>
      _adapterState == BluetoothAdapterState.off ||
      _adapterState == BluetoothAdapterState.turningOff;

  void _onAdapterState(BluetoothAdapterState state) {
    _adapterState = state;
    _log('حالة محوّل البلوتوث: $state');
    if (state == BluetoothAdapterState.off) {
      _cancelReconnect();
      if (_autoReconnectActive) _resumeReconnectWhenAdapterOn = true;
      if (_currentStatus == ObdConnectionStatus.connected ||
          _currentStatus == ObdConnectionStatus.reconnecting ||
          _currentStatus == ObdConnectionStatus.connecting) {
        _resumeReconnectWhenAdapterOn = _lastDeviceId != null && !_userDisconnect;
        _teardownLink(
          const ObdProtocolException(
            'أُطفئ البلوتوث في الهاتف.',
            kind: ObdErrorKind.bluetoothUnavailable,
          ),
        );
        _recordError(ObdErrorKind.bluetoothUnavailable.userMessage);
        _setStatus(ObdConnectionStatus.error);
      }
    } else if (state == BluetoothAdapterState.on &&
        _resumeReconnectWhenAdapterOn) {
      // الحالة السابقة على Android هي turningOn لا off، فلا يُعتمد عليها.
      _resumeReconnectWhenAdapterOn = false;
      _reconnectAttempt = 0;
      _scheduleReconnect(immediate: true);
    }
    _emitInfo();
  }

  /// البحث عن أجهزة. لا يبدأ والجهاز متصل: نهايته تعلن «غير متصل» فتُغلق
  /// الرحلة والرابط قائم.
  Future<void> scan({
    Duration timeout = const Duration(seconds: 10),
    int minRssi = -85,
  }) async {
    await _requestBluetoothPermissions();
    _ensureAdapterMonitor();

    final adapter = await FlutterBluePlus.adapterState.first;
    if (Platform.isAndroid && adapter != BluetoothAdapterState.on) {
      throw const ObdProtocolException(
        'البلوتوث غير مشغّل. قم بتشغيل Bluetooth أولاً.',
        kind: ObdErrorKind.bluetoothUnavailable,
      );
    }

    if (_currentStatus == ObdConnectionStatus.connected) return;
    _setStatus(ObdConnectionStatus.scanning);

    await _scanSubscription?.cancel();
    _scanSubscription = null;

    final devices = <String, DiscoveredObdDevice>{};

    if (!_scanResults.isClosed) {
      _scanResults.add([]);
    }

    _scanSubscription = FlutterBluePlus.onScanResults.listen(
      (results) {
        for (final result in results) {
          if (result.rssi < minRssi) continue;

          final key = result.device.remoteId.toString();
          devices[key] = DiscoveredObdDevice(result: result);
        }

        // أجهزة Freematics أولاً ثم الأقوى إشارة.
        final sorted = devices.values.toList()
          ..sort((a, b) {
            if (a.isLikelyFreematics != b.isLikelyFreematics) {
              return a.isLikelyFreematics ? -1 : 1;
            }
            return b.rssi.compareTo(a.rssi);
          });

        if (!_scanResults.isClosed) {
          _scanResults.add(sorted);
        }
      },
      onError: (error) {
        debugPrint('BLE scan error: $error');
        _scanFailed();
      },
    );

    try {
      final scanCompleted =
          FlutterBluePlus.isScanning.where((scanning) => !scanning).first;

      await FlutterBluePlus.startScan(
        timeout: timeout,
        androidUsesFineLocation: false,
      );

      await scanCompleted;

      if (_currentStatus == ObdConnectionStatus.scanning) {
        _setStatus(ObdConnectionStatus.disconnected);
      }
    } catch (e) {
      debugPrint('BLE scan failed: $e');
      _scanFailed();
      rethrow;
    }
  }

  /// فشل البحث لا يغيّر حالة اتصال نجح أثناءه.
  void _scanFailed() {
    if (_currentStatus == ObdConnectionStatus.connected) return;
    _setStatus(ObdConnectionStatus.error);
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (error) {
      _log('تعذر إيقاف البحث: $error');
    }
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    if (_currentStatus == ObdConnectionStatus.scanning) {
      _setStatus(ObdConnectionStatus.disconnected);
    }
  }

  final StreamController<String> _debugLogController =
      StreamController<String>.broadcast();

  Stream<String> get debugLogs => _debugLogController.stream;

  static final RegExp _coordinate =
      RegExp(r'^(#[A-Za-z0-9]{1,6}:)?-?\d{1,3}\.\d{5,}$');

  /// ردود الموقع (LAT/LNG: رقم بست منازل عشرية) لا تُكتب في السجل.
  static String redactLocation(String response) =>
      _coordinate.hasMatch(response.trim()) ? '[location]' : response;

  void appLog(String message) => _log(message);

  void _log(String raw) {
    final message = maskVins(raw);
    // في نسخة الإصدار: السجل داخل التطبيق فقط، لا سجل الهاتف.
    if (!kReleaseMode) debugPrint(message);

    if (!_debugLogController.isClosed) {
      _debugLogController.add(
        '${DateTime.now().toIso8601String()}  $message',
      );
    }
  }

  void _recordError(String message) {
    stats.errors++;
    stats.lastError = message;
    stats.lastErrorAt = DateTime.now();
  }

  // ============================================================
  // الاتصال
  // ============================================================

  /// اتصال يطلبه المستخدم بجهاز محدد.
  Future<void> connect(BluetoothDevice device) async {
    _log('========== بدء الاتصال بجهاز BLE ==========');
    _cancelReconnect();
    _userDisconnect = false;
    _resumeReconnectWhenAdapterOn = false;
    _reconnectAttempt = 0;
    // اختيار جهاز آخر يلغي انتظار الجهاز السابق.
    _autoReconnectActive =
        _autoReconnectActive && device.remoteId.toString() == _lastDeviceId;
    await _abortEstablish();
    await stopScan();
    await _disconnectInternal();
    _setStatus(ObdConnectionStatus.connecting);
    try {
      await _establish(device);
    } catch (error, st) {
      if (_userDisconnect) {
        _log('أُلغي الاتصال بطلب المستخدم.');
        return;
      }
      _log('فشل الاتصال: $error');
      _log('$st');
      _recordError('$error');
      _setStatus(ObdConnectionStatus.error);
      try {
        await _disconnectInternal();
      } catch (disconnectError) {
        _log('خطأ أثناء التنظيف بعد فشل الاتصال: $disconnectError');
      }
      if (_autoReconnectActive) _scheduleReconnect();
      rethrow;
    }
  }

  /// محاولة الاتصال بآخر جهاز ناجح (من الذاكرة المحلية). لا ترمي أخطاء.
  Future<bool> reconnectToLastDevice() async {
    await _loadLastDevice();
    final id = _lastDeviceId;
    if (id == null || _currentStatus == ObdConnectionStatus.connected) {
      return false;
    }
    final running = _establishDone;
    if (running != null) {
      // محاولة تلقائية جارية الآن: ننتظر نتيجتها بدل بدء اتصال ثانٍ.
      await running;
      return _currentStatus == ObdConnectionStatus.connected;
    }
    try {
      _ensureAdapterMonitor();
      final adapter = await FlutterBluePlus.adapterState.first
          .timeout(const Duration(seconds: 3));
      if (adapter != BluetoothAdapterState.on) return false;
      _cancelReconnect();
      _userDisconnect = false;
      _setStatus(ObdConnectionStatus.connecting);
      await _establish(BluetoothDevice.fromId(id));
      return true;
    } catch (error) {
      _log('تعذر الاتصال التلقائي بآخر جهاز ($id): $error');
      await _disconnectInternal();
      _setStatus(ObdConnectionStatus.disconnected);
      if (_autoReconnectActive) _scheduleReconnect();
      return false;
    }
  }

  /// إلغاء محاولة اتصال جارية وانتظار انتهائها.
  Future<void> _abortEstablish() async {
    final device = _establishingDevice;
    final done = _establishDone;
    if (device == null || done == null) return;
    try {
      await device.disconnect(queue: false);
    } catch (error) {
      _log('تعذر إلغاء محاولة الاتصال: $error');
    }
    await done;
  }

  Future<void> _establish(BluetoothDevice device) async {
    final done = Completer<void>();
    _establishDone = done.future;
    _establishingDevice = device;
    _establishing = true;
    _droppedDuringEstablish = false;
    try {
      _log('الاتصال بالجهاز: ${device.remoteId}');
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 15),
        autoConnect: false,
      );
      _device = device;
      _log('نجح اتصال Bluetooth');

      await _connectionSubscription?.cancel();
      _connectionSubscription =
          device.connectionState.listen(_onConnectionState);

      _log('اكتشاف الخدمات');
      final services = await device.discoverServices();

      if (Platform.isAndroid) {
        try {
          // MTU أكبر = إشعارات أقل للردود الطويلة (VIN، قوائم DTC).
          _mtu = await device.requestMtu(247);
          _log('MTU بعد التفاوض: $_mtu');
        } catch (e) {
          _log('تنبيه: تعذر التفاوض على MTU: $e');
        }
      } else {
        try {
          _mtu = device.mtuNow;
        } catch (_) {}
      }

      _log('عدد الخدمات المكتشفة: ${services.length}');
      BluetoothService? obdService;
      for (final service in services) {
        _log('SERVICE UUID: ${service.uuid}');
        if (_normalizeUuid(service.uuid) == _serviceUuid) {
          obdService = service;
        }
      }
      if (obdService == null) {
        throw const ObdProtocolException(
          'لم يتم العثور على خدمة ABF0 — الجهاز ليس Freematics أو أن '
          'فيرموير BLE غير مفعّل.',
          kind: ObdErrorKind.firmwareCompatibility,
        );
      }

      BluetoothCharacteristic? commandChar;
      BluetoothCharacteristic? notifyChar;
      for (final characteristic in obdService.characteristics) {
        final uuid = _normalizeUuid(characteristic.uuid);
        final p = characteristic.properties;
        _log('CHAR UUID: ${characteristic.uuid} | WRITE: ${p.write} | '
            'WRITE NR: ${p.writeWithoutResponse} | NOTIFY: ${p.notify} | '
            'INDICATE: ${p.indicate}');
        if (uuid == _commandUuid && (p.write || p.writeWithoutResponse)) {
          commandChar = characteristic;
        }
        if (uuid == _notifyUuid && (p.notify || p.indicate)) {
          notifyChar = characteristic;
        }
      }
      if (commandChar == null) {
        throw const ObdProtocolException(
          'FFE1 غير موجودة أو لا تدعم الكتابة',
          kind: ObdErrorKind.firmwareCompatibility,
        );
      }
      if (notifyChar == null) {
        throw const ObdProtocolException(
          'FFE2 غير موجودة أو لا تدعم الإشعارات',
          kind: ObdErrorKind.firmwareCompatibility,
        );
      }

      _commandCharacteristic = commandChar;
      _responseCharacteristic = notifyChar;
      _rxBuffer.clear();
      _tagsEnabled = false;
      _firmwareInfo = null;
      _versionUnanswered = false;
      _deviceStatus = null;
      _vehicleLink = VehicleLinkState.unknown;

      await _responseSubscription?.cancel();
      _responseSubscription = notifyChar.onValueReceived.listen(
        _onBytesReceived,
        onError: (Object error, StackTrace stackTrace) {
          _log('خطأ استقبال BLE: $error');
        },
      );
      await notifyChar.setNotifyValue(true);
      _log('تم تفعيل إشعارات FFE2');

      _connectedAt = DateTime.now();
      _identifying = Completer<void>();
      _setStatus(ObdConnectionStatus.connected);
      _log('========== اكتمل اتصال BLE ==========');
      await _rememberDevice(device);
      await _handshake();
      if (_droppedDuringEstablish || _device == null) {
        // كان الرابط قائماً ثم سقط: يُعاد الاتصال كأي انقطاع آخر.
        _autoReconnectActive = !_userDisconnect;
        throw const ObdProtocolException(
          'انقطع اتصال Bluetooth أثناء تهيئة الجهاز.',
          kind: ObdErrorKind.bluetoothConnection,
        );
      }
      _reconnectAttempt = 0;
      _autoReconnectActive = false;
      _startStatusPolling();
    } finally {
      _endIdentifying();
      _establishing = false;
      _establishingDevice = null;
      _establishDone = null;
      done.complete();
    }
  }

  /// أمر تهيئة: null عند الفشل أو انتهاء المهلة، بلا رمي.
  Future<String?> _quiet(String command, Duration timeout) async {
    try {
      return await sendCommand(command,
          timeout: timeout, priority: CommandPriority.high);
    } catch (error) {
      _log('تنبيه: تعذر "$command": $error');
      return null;
    }
  }

  /// تهيئة ما بعد الاتصال: إيقاف الصدى، تنشيط الجهاز، كشف الفيرموير.
  Future<void> _handshake() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await _quiet('ATE0', _handshakeTimeout);
    final on = await _quiet('ON', _handshakeTimeout);
    _log('تنشيط رابط OBD عبر أمر ON: $on');

    // بعد إعادة تشغيل الجهاز قد تمضي ثوانٍ قبل أن يجيب. الصمت ليس دليلاً
    // على فيرموير قديم (v1 يجيب بـ ERROR)، فيُعاد السؤال.
    var version = await _quiet('VER?', _handshakeTimeout);
    for (var attempt = 1;
        version == null && attempt < _versionAttempts && _device != null;
        attempt++) {
      version = await _quiet('VER?', _handshakeTimeout);
    }
    if (_device == null) return;
    await _applyVersion(version);
  }

  /// يعتمد رد VER? (null = لم يرد)، ثم يقرأ قدرات الجهاز وحالته.
  Future<void> _applyVersion(String? version) async {
    _versionUnanswered = version == null;
    final parsed = version == null ? null : FirmwareInfo.parseVersion(version);
    if (parsed == null) {
      _firmwareInfo = FirmwareInfo.legacy(rawVersion: version?.trim() ?? '');
      _log(version == null
          ? 'لم يرد الجهاز على VER? — يُعامل كبروتوكول v1 مؤقتاً، ويُعاد السؤال.'
          : 'الفيرموير لا يدعم VER? — يُعامل كبروتوكول v1 (ميزات محدودة).');
      _endIdentifying();
    } else {
      // القدرات قبل النشر: بينهما يبدو جهاز حديث بلا قراءة OBD.
      final caps = await _quiet('CAP?', _handshakeTimeout);
      if (_device == null) return;
      _firmwareInfo =
          caps != null && !caps.trim().toUpperCase().startsWith('ERR')
              ? parsed.withCapabilities(caps)
              : parsed;
      _tagsEnabled = _firmwareInfo!.supportsTags;
      _log('الفيرموير: ${_firmwareInfo!.displayVersion} '
          '(وسوم الطلبات: ${_tagsEnabled ? 'مفعّلة' : 'معطّلة'})');
      _endIdentifying();
      await refreshDeviceStatus();
      if (_firmwareInfo?.supportsDetection ?? false) {
        await loadProtocolCatalog();
        await refreshDetectionStatus();
      }
    }
    _emitInfo();
  }

  /// قراءة STAT? (v2) لتحديث حالة الجهاز والمركبة.
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async {
    final info = _firmwareInfo;
    if (info == null || info.isLegacy) return null;
    if (_currentStatus != ObdConnectionStatus.connected) return null;
    try {
      final response = await sendCommand('STAT?',
          timeout: const Duration(seconds: 4), priority: CommandPriority.low);
      final status = DeviceRuntimeStatus.parse(response, DateTime.now());
      if (status != null) {
        _deviceStatus = status;
        if (status.detection == 'RUNNING') _ensureDetectionPolling();
        if (status.standby == true) {
          _setVehicleLink(VehicleLinkState.standby);
        } else if (status.obdReady == true) {
          _setVehicleLink(VehicleLinkState.active);
        } else if (status.obdReady == false) {
          _setVehicleLink(VehicleLinkState.noResponse);
        }
        _emitInfo();
      }
      return status;
    } catch (error) {
      _log('STAT? فشل: $error');
      return null;
    }
  }

  // ============================================================
  // كشف بروتوكول المركبة (فيرموير 5.2.0+)
  // ============================================================

  // عبر الـ getters العامة (نفس الحقول) ليمكن اختبارها ببديل وهمي.
  bool get _detectionAvailable =>
      firmwareInfo?.supportsDetection == true &&
      currentStatus == ObdConnectionStatus.connected;

  /// قراءة DET?: حالة الكشف وتقدمه. null عند عدم الدعم أو الفشل.
  Future<DetectionStatus?> refreshDetectionStatus() async {
    if (!_detectionAvailable) return null;
    try {
      final response = await sendCommand('DET?',
          timeout: const Duration(seconds: 4), priority: CommandPriority.low);
      final status = DetectionStatus.parse(response, DateTime.now());
      if (status == null) {
        _log('DET?: رد غير متوقع: $response');
        return null;
      }
      final previous = _detection;
      _detection = status;
      if (previous == null ||
          previous.state != status.state ||
          previous.activeProtocol != status.activeProtocol) {
        _log('كشف البروتوكول: ${status.state.name} '
            '(${status.mode}, جولة ${status.round}) '
            'البروتوكول: ${status.activeProtocol?.toRadixString(16) ?? '-'} '
            'آخر نتيجة: ${status.lastResult.name}');
      }
      if (_deviceStatus?.standby != true) {
        if (status.ecuConnected) {
          // DET? ECU=1 = الجهاز تحقق من رد 0100 صالح
          _setVehicleLink(VehicleLinkState.active);
        } else if (!status.running) {
          _setVehicleLink(VehicleLinkState.noResponse);
        }
      }
      if (status.running) _ensureDetectionPolling();
      _emitInfo();
      return status;
    } catch (error) {
      _log('DET? فشل: $error');
      return null;
    }
  }

  /// قراءة قائمة البروتوكولات المدعومة (PROTOS?).
  Future<ObdProtocolCatalog?> loadProtocolCatalog() async {
    if (!_detectionAvailable) return null;
    try {
      final response = await sendCommand('PROTOS?',
          timeout: const Duration(seconds: 4), priority: CommandPriority.normal);
      final catalog = ObdProtocolCatalog.parse(response);
      if (catalog != null) {
        _protocolCatalog = catalog;
        _emitInfo();
      } else {
        _log('PROTOS?: رد غير متوقع: $response');
      }
      return catalog;
    } catch (error) {
      _log('PROTOS? فشل: $error');
      return null;
    }
  }

  /// قراءة سجل الكشف كاملاً من الجهاز (DETLOG? على صفحات).
  /// الوقت الفعلي لكل سطر يُقدّر من NOW في رأس الصفحة.
  Future<List<DetectionLogEntry>> fetchDetectionLog() async {
    if (!_detectionAvailable) {
      throw const ObdProtocolException(
        'سجل الكشف يتطلب فيرموير 5.2.0 أو أحدث.',
        kind: ObdErrorKind.unsupportedCommand,
      );
    }
    final entries = <DetectionLogEntry>[];
    int? from;
    for (var page = 0; page < 40; page++) {
      final response = await sendCommand(
          from == null ? 'DETLOG?' : 'DETLOG? $from',
          timeout: const Duration(seconds: 5),
          priority: CommandPriority.normal);
      final received = DateTime.now();
      final parsed = DetectionLogPage.parse(response);
      if (parsed == null) {
        throw ObdProtocolException('رد غير متوقع على DETLOG?: $response',
            kind: ObdErrorKind.invalidResponse);
      }
      for (final entry in parsed.entries) {
        final age = parsed.deviceNowMs - entry.deviceTimeMs;
        entries.add(entry.withTime(
            age >= 0 ? received.subtract(Duration(milliseconds: age)) : null));
      }
      if (parsed.complete || parsed.next == from) break;
      from = parsed.next;
    }
    return entries;
  }

  /// إرسال أمر من أدوات الاتصال (DETECT, DETECT FULL, OBDRESET, PROTO=..,
  /// PROTOCLR, PHINT=..). يعيد الرد؛ يرمي عند ERR:... أو عدم الدعم.
  Future<String> sendDetectionCommand(String command) async {
    if (!_detectionAvailable) {
      throw const ObdProtocolException(
        'أدوات كشف البروتوكول تتطلب فيرموير 5.2.0 أو أحدث.',
        kind: ObdErrorKind.unsupportedCommand,
      );
    }
    final response = await sendCommand(command,
        timeout: const Duration(seconds: 5), priority: CommandPriority.high);
    final upper = response.trim().toUpperCase();
    if (upper.startsWith('ERR') || upper == 'ERROR') {
      throw ObdProtocolException('رفض الجهاز الأمر $command: $response',
          kind: ObdErrorKind.unsupportedCommand);
    }
    _ensureDetectionPolling();
    unawaited(Future<void>.delayed(
        const Duration(milliseconds: 600), refreshDetectionStatus));
    return response.trim();
  }

  /// متابعة حالة الكشف كل ثانيتين ما دامت شاشة تعرضها (مع عدّ المراقبين).
  void watchDetection(bool watching) {
    _detectionWatchers += watching ? 1 : -1;
    if (_detectionWatchers < 0) _detectionWatchers = 0;
    if (_detectionWatchers > 0) {
      _ensureDetectionPolling();
      unawaited(refreshDetectionStatus());
    }
  }

  void _ensureDetectionPolling() {
    if (_detectionPollTimer != null || !_detectionAvailable) return;
    _detectionPollTimer = Timer.periodic(_detectionPollInterval, (timer) {
      final keep = _detectionAvailable &&
          (_detectionWatchers > 0 || _detection?.running == true);
      if (!keep) {
        timer.cancel();
        if (identical(_detectionPollTimer, timer)) _detectionPollTimer = null;
        return;
      }
      // لا نزاحم أوامر المستخدم أو التشخيص
      if (_active != null || _queue.isNotEmpty) return;
      unawaited(refreshDetectionStatus());
    });
  }

  void _startStatusPolling() {
    _statusPollTimer?.cancel();
    _statusPollTimer = Timer.periodic(_statusPollInterval, (_) {
      if (_currentStatus != ObdConnectionStatus.connected) return;
      // لا نزاحم أوامر قائمة: الاستطلاع فقط عند فراغ الطابور.
      if (_active != null || _queue.isNotEmpty) return;
      unawaited(_versionUnanswered ? _askVersionAgain() : refreshDeviceStatus());
    });
  }

  Future<void> _askVersionAgain() async {
    final version = await _quiet('VER?', _handshakeTimeout);
    if (version == null || !_versionUnanswered || _device == null) return;
    await _applyVersion(version);
  }

  void _setVehicleLink(VehicleLinkState state) {
    if (_vehicleLink == state) return;
    _vehicleLink = state;
    _log('حالة التواصل مع المركبة: ${state.label}');
    _emitInfo();
  }

  void _onConnectionState(BluetoothConnectionState state) {
    _log('Bluetooth connection state: $state');
    if (state != BluetoothConnectionState.disconnected) return;
    final unexpected = !_userDisconnect;
    _teardownLink(
      const ObdProtocolException(
        'انقطع اتصال Bluetooth أثناء انتظار رد الأمر.',
        kind: ObdErrorKind.bluetoothConnection,
      ),
    );
    if (_establishing) {
      // _establish() يكتشف ذلك ويفشل، فيتولى المستدعي المعالجة.
      _droppedDuringEstablish = true;
      return;
    }
    if (unexpected && _lastDeviceId != null) {
      _recordError('انقطع اتصال Bluetooth بشكل غير متوقع');
      _log('انقطاع غير متوقع — بدء إعادة الاتصال التلقائي.');
      _scheduleReconnect();
    } else {
      _setStatus(ObdConnectionStatus.disconnected);
    }
  }

  /// إغلاق الحالة المحلية للرابط وإفشال كل الأوامر المعلّقة.
  void _teardownLink(ObdProtocolException reason) {
    _statusPollTimer?.cancel();
    _statusPollTimer = null;
    _detectionPollTimer?.cancel();
    _detectionPollTimer = null;
    _detection = null;
    _protocolCatalog = null;
    _commandCharacteristic = null;
    _responseCharacteristic = null;
    _responseSubscription?.cancel();
    _responseSubscription = null;
    _connectionSubscription?.cancel();
    _connectionSubscription = null;
    _device = null;
    _connectedAt = null;
    _tagsEnabled = false;
    _vehicleLink = VehicleLinkState.unknown;
    final frame = _frameCompleter;
    _frameCompleter = null;
    if (frame != null && !frame.isCompleted) frame.completeError(reason);
    for (final item in List<_PendingCommand>.from(_queue)) {
      if (!item.completer.isCompleted) item.completer.completeError(reason);
    }
    _queue.clear();
    _rxBuffer.clear();
  }

  void _scheduleReconnect({bool immediate = false}) {
    _cancelReconnect();
    if (_userDisconnect || _lastDeviceId == null) return;
    _autoReconnectActive = true;
    if (_adapterOff) {
      // لا محاولات والبلوتوث مطفأ: تُستأنف فور تشغيله.
      _resumeReconnectWhenAdapterOn = true;
      if (_currentStatus != ObdConnectionStatus.error) {
        _setStatus(ObdConnectionStatus.error);
      }
      return;
    }
    // بعد المحاولات السريعة تظهر الحالة "غير متصل" (فتبقى أزرار البحث
    // والاتصال متاحة) وتستمر المحاولات على فترات متباعدة.
    final background = _reconnectAttempt >= _reconnectDelays.length;
    final delay = immediate
        ? Duration.zero
        : background
            ? _backgroundReconnectInterval
            : _reconnectDelays[_reconnectAttempt];
    _reconnectAttempt++;
    if (!background) {
      _setStatus(ObdConnectionStatus.reconnecting);
    } else if (_currentStatus == ObdConnectionStatus.reconnecting) {
      _log('انتهت المحاولات السريعة — تستمر المحاولة كل '
          '${_backgroundReconnectInterval.inSeconds}s.');
      _setStatus(ObdConnectionStatus.disconnected);
    }
    _log('إعادة الاتصال (محاولة $_reconnectAttempt) بعد ${delay.inSeconds}s');
    _reconnectTimer = Timer(delay, () => unawaited(_attemptReconnect()));
  }

  Future<void> _attemptReconnect() async {
    if (_userDisconnect) return;
    if (_establishing || _currentStatus == ObdConnectionStatus.scanning) {
      // لا نزاحم بحثاً أو اتصالاً بدأه المستخدم.
      _reconnectTimer = Timer(
          _reconnectDelays.first, () => unawaited(_attemptReconnect()));
      return;
    }
    final generation = _reconnectGeneration;
    try {
      await _establish(BluetoothDevice.fromId(_lastDeviceId!));
      stats.reconnects++;
      _log('نجحت إعادة الاتصال التلقائي.');
    } catch (error) {
      _log('فشلت محاولة إعادة الاتصال: $error');
      // أُلغيت المحاولة (فصل المستخدم أو اتصال آخر): لا نمسّ الحالة الجديدة.
      if (generation != _reconnectGeneration) return;
      try {
        await _device?.disconnect();
      } catch (_) {}
      if (generation != _reconnectGeneration) return;
      _teardownLink(
        const ObdProtocolException(
          'فشلت محاولة إعادة الاتصال.',
          kind: ObdErrorKind.bluetoothConnection,
        ),
      );
      _scheduleReconnect();
    }
  }

  void _cancelReconnect() {
    _reconnectGeneration++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// محاولة فورية عند عودة المستخدم إلى التطبيق (قد يكون النظام علّق
  /// المؤقتات في الخلفية). لا أثر لها إن لم يكن هناك انقطاع قائم.
  void retryReconnectNow() {
    if (!_autoReconnectActive ||
        _establishing ||
        _currentStatus == ObdConnectionStatus.connected ||
        _currentStatus == ObdConnectionStatus.scanning) {
      return;
    }
    _reconnectAttempt = 0;
    _scheduleReconnect(immediate: true);
  }

  bool get isReconnecting => _currentStatus == ObdConnectionStatus.reconnecting;

  Future<void> _rememberDevice(BluetoothDevice device) async {
    _lastDeviceId = device.remoteId.toString();
    final name = device.platformName.trim();
    _lastDeviceName = name.isEmpty ? _lastDeviceId : name;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastDeviceKey,
        jsonEncode({'id': _lastDeviceId, 'name': _lastDeviceName}),
      );
    } catch (error) {
      _log('تعذر حفظ آخر جهاز: $error');
    }
  }

  Future<void> _loadLastDevice() async {
    if (_lastDeviceId != null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_lastDeviceKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['id'] is String) {
        _lastDeviceId = decoded['id'] as String;
        _lastDeviceName = decoded['name']?.toString();
      }
    } catch (error) {
      _log('تعذر قراءة آخر جهاز محفوظ: $error');
    }
  }

  /// فصل يطلبه المستخدم: يوقف إعادة الاتصال التلقائي.
  Future<void> disconnect() async {
    _userDisconnect = true;
    _autoReconnectActive = false;
    _resumeReconnectWhenAdapterOn = false;
    _cancelReconnect();
    await _abortEstablish();
    await _disconnectInternal();
    _setStatus(ObdConnectionStatus.disconnected);
  }

  Future<void> _disconnectInternal() async {
    final device = _device;
    _teardownLink(
      const ObdProtocolException(
        'تم فصل الجهاز.',
        kind: ObdErrorKind.bluetoothConnection,
      ),
    );
    if (device != null) {
      try {
        await device.disconnect();
      } catch (_) {}
    }
  }

  // ============================================================
  // الأوامر: طابور بأولويات + مطابقة الطلب/الرد
  // ============================================================

  /// إرسال أمر وانتظار رده الكامل.
  ///
  /// الأوامر تُنفَّذ واحداً تلو الآخر من طابور مرتّب بالأولوية — لا يُرفض
  /// أمر لأن آخر قيد التنفيذ. في فيرموير v2 يحمل كل طلب وسماً `#tag:`
  /// ويُطابق الرد به، فتُهمل الردود المتأخرة لطلبات انتهت مهلتها.
  /// يعيد نص الرد بلا الوسم وبلا محرف النهاية `\r`.
  Future<String> sendCommand(
    String command, {
    Duration timeout = const Duration(seconds: 30),
    CommandPriority priority = CommandPriority.normal,
  }) {
    final characteristic = _commandCharacteristic;
    _log('إرسال أمر OBD: $command');
    if (characteristic == null ||
        _currentStatus != ObdConnectionStatus.connected) {
      return Future<String>.error(
        const ObdProtocolException(
          'لا يوجد جهاز متصل وجاهز لإرسال الأمر.',
          kind: ObdErrorKind.bluetoothConnection,
        ),
      );
    }

    final normalized = command.replaceAll(RegExp(r'[\r\n]'), '').trim();
    if (normalized.isEmpty) {
      return Future<String>.error(
        const ObdProtocolException(
          'لا يمكن إرسال أمر فارغ.',
          kind: ObdErrorKind.invalidResponse,
        ),
      );
    }
    if (utf8.encode('$normalized\r').length > maxCommandBytes) {
      return Future<String>.error(
        const ObdProtocolException(
          'طول الأمر يتجاوز 20 بايت؛ خاصية الأوامر FFE1 في جهاز'
          ' Freematics ترفض أوامر أطول من ذلك.',
          kind: ObdErrorKind.unsupportedCommand,
        ),
      );
    }
    if (!isCommandSupported(normalized)) {
      _log('تحذير: أمر "$normalized" غير مدرج في قائمة أوامر'
          ' فيرموير Freematics؛ قد يرد الجهاز "ERROR".');
    }

    final lowQueued =
        _queue.where((item) => item.priority == CommandPriority.low).length;
    if (_queue.length >= _maxQueued ||
        (priority == CommandPriority.low &&
            lowQueued >= _maxLowPriorityQueued)) {
      stats.rejectedBusy++;
      return Future<String>.error(
        const ObdProtocolException(
          'طابور أوامر BLE ممتلئ؛ أُهمل الطلب لتجنّب تراكم الطلبات.',
          kind: ObdErrorKind.busy,
        ),
      );
    }

    final item = _PendingCommand(normalized, timeout, priority);
    // إدراج مستقر حسب الأولوية.
    final index = _queue.indexWhere((queued) => queued.priority.index > priority.index);
    if (index < 0) {
      _queue.add(item);
    } else {
      _queue.insert(index, item);
    }
    unawaited(_pump());
    return item.completer.future;
  }

  /// عدد الأوامر المنتظرة (لتقليل الاستطلاع الحي عند الانشغال).
  int get pendingCommands => _queue.length + (_active == null ? 0 : 1);

  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (_queue.isNotEmpty) {
        final item = _queue.removeAt(0);
        if (item.completer.isCompleted) continue;
        if (_currentStatus != ObdConnectionStatus.connected ||
            _commandCharacteristic == null) {
          item.completer.completeError(
            const ObdProtocolException(
              'انقطع الاتصال قبل تنفيذ الأمر.',
              kind: ObdErrorKind.bluetoothConnection,
            ),
          );
          continue;
        }
        _active = item;
        try {
          final response = await _execute(item);
          if (!item.completer.isCompleted) item.completer.complete(response);
        } catch (error, st) {
          if (!item.completer.isCompleted) {
            item.completer.completeError(error, st);
          }
        } finally {
          _active = null;
        }
      }
    } finally {
      _pumping = false;
    }
  }

  static const String _tagAlphabet =
      '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

  /// خانة واحدة دائماً: دفعة 5 حساسات مع وسمها 20 بايت بالضبط، وخانة ثانية
  /// تتجاوز [maxCommandBytes] فتُرسل الدفعة بلا حماية.
  String _nextTag() {
    _tagCounter = (_tagCounter + 1) % _tagAlphabet.length;
    return _tagAlphabet[_tagCounter];
  }

  Future<String> _execute(_PendingCommand item) async {
    final characteristic = _commandCharacteristic!;

    // بعد مهلة أمر بلا وسم (v1، أو أطول من أن يتسع له) قد يصل رد متأخر — ننتظر قليلاً
    // ونفرغ المخزن كي لا يُنسب لأمر لاحق.
    final drainUntil = _drainUntil;
    if (drainUntil != null) {
      final wait = drainUntil.difference(DateTime.now());
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      _drainUntil = null;
    }

    String? tag = _tagsEnabled ? _nextTag() : null;
    var wire = tag == null ? '${item.command}\r' : '#$tag:${item.command}\r';
    if (utf8.encode(wire).length > maxCommandBytes) {
      tag = null;
      wire = '${item.command}\r';
    }

    _rxBuffer.clear();
    _expectedTag = tag;
    _activeWireCommand = item.command;
    final frame = Completer<String>();
    // قد ينقطع الرابط أثناء الكتابة وقبل انتظار الرد: الخطأ يصل عندها من
    // write() نفسها، ولا يُترك خطأ هذا المؤشر بلا مستمع.
    frame.future.ignore();
    _frameCompleter = frame;

    final bytes = utf8.encode(wire);
    _log('BLE TX: ${jsonEncode(wire)}');
    final started = DateTime.now();
    stats.commandsSent++;

    try {
      final properties = characteristic.properties;
      await characteristic.write(
        bytes,
        withoutResponse: !properties.write && properties.writeWithoutResponse,
      );

      final response = await frame.future.timeout(item.timeout);
      stats.responses++;
      stats.lastResponseAt = DateTime.now();
      stats._recordLatency(DateTime.now().difference(started));
      _log('BLE RX: ${jsonEncode(redactLocation(response))}');
      if (!_rawResponses.isClosed) _rawResponses.add(response);
      _observeVehicleLink(item.command, response);
      return response;
    } on TimeoutException {
      stats.timeouts++;
      final partial = _rxBuffer.toString();
      _recordError('مهلة الأمر ${item.command}');
      if (tag == null) {
        _drainUntil = DateTime.now().add(const Duration(milliseconds: 600));
      }
      if (partial.trim().isNotEmpty) {
        // رد بلا محرف النهاية = غير مكتمل؛ لا يُعامل كنجاح.
        throw ObdProtocolException(
          'رد غير مكتمل على الأمر ${item.command}: ${partial.trim()}',
          kind: ObdErrorKind.invalidResponse,
        );
      }
      throw TimeoutException(
        'لم يصل رد من جهاز OBD على الأمر: ${item.command}',
        item.timeout,
      );
    } finally {
      if (identical(_frameCompleter, frame)) _frameCompleter = null;
      _expectedTag = null;
      _activeWireCommand = null;
    }
  }

  /// استنتاج حالة التواصل مع المركبة من نتائج أوامر OBD.
  void _observeVehicleLink(String command, String response) {
    final upper = command.toUpperCase();
    final isObd = upper.startsWith('OBD ') ||
        upper.startsWith('OBDH ') ||
        upper.startsWith('UDS ') ||
        RegExp(r'^0[1-9A]').hasMatch(upper);
    if (!isObd) return;
    final kind = ObdResponseClassifier.classify(response);
    if (kind == null) {
      _setVehicleLink(VehicleLinkState.active);
    } else if (kind == ObdErrorKind.obdConnection) {
      _setVehicleLink(VehicleLinkState.noResponse);
    }
  }

  void _onBytesReceived(List<int> bytes) {
    final chunk = utf8.decode(bytes, allowMalformed: true);
    _rxBuffer.write(chunk);

    // التأطير: كل رد من الفيرموير ينتهي بمحرف '\r' واحد (الأسطر الداخلية
    // في v2 تُفصل بـ '\n'). الردود قد تصل مجزأة على عدة إشعارات.
    var buffer = _rxBuffer.toString();
    var index = buffer.indexOf('\r');
    while (index >= 0) {
      final frame = buffer.substring(0, index);
      buffer = buffer.substring(index + 1);
      _handleFrame(frame);
      index = buffer.indexOf('\r');
    }
    _rxBuffer
      ..clear()
      ..write(buffer);
  }

  static final RegExp _tagPattern =
      RegExp(r'^#([A-Za-z0-9]{1,6}):', dotAll: true);

  void _handleFrame(String rawFrame) {
    final frame = rawFrame.replaceAll('>', '').trim();
    if (frame.isEmpty) return;

    final completer = _frameCompleter;
    final match = _tagPattern.firstMatch(frame);
    final tag = match?.group(1);
    final payload = match == null ? frame : frame.substring(match.end).trim();

    if (completer == null || completer.isCompleted) {
      stats.staleDiscarded++;
      _log('BLE RX (بلا طلب نشط، أُهمل): '
          '${jsonEncode(redactLocation(frame))}');
      return;
    }

    final expected = _expectedTag;
    if (expected != null) {
      if (tag != expected) {
        stats.staleDiscarded++;
        _log('BLE RX: رد بوسم ${tag ?? 'بلا وسم'} لا يطابق $expected — أُهمل.');
        return;
      }
    } else if (tag != null) {
      // الطلب الحالي بلا وسم: رد موسوم يخص طلباً سابقاً انتهت مهلته.
      stats.staleDiscarded++;
      _log('BLE RX: رد بوسم $tag لطلب سابق — أُهمل.');
      return;
    } else if (_activeWireCommand != null &&
        payload.toUpperCase() == _activeWireCommand!.toUpperCase()) {
      // صدى الأمر (ATE1): ليس الرد نفسه.
      return;
    }
    completer.complete(payload);
  }

  Future<void> dispose() async {
    _cancelReconnect();
    _userDisconnect = true;
    await _adapterSubscription?.cancel();
    _adapterSubscription = null;
    await _abortEstablish();
    await _disconnectInternal();
    await stopScan();
    await _scanResults.close();
    await _status.close();
    await _rawResponses.close();
    await _infoChanges.close();
    await _debugLogController.close();
  }
}
