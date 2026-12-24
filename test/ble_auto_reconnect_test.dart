// جهاز Freematics وهمي تحت flutter_blue_plus نفسها: يُختبر منطق الاتصال
// الفعلي في BleObdService دون عتاد.
// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_blue_plus_platform_interface/flutter_blue_plus_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _service = Guid('0000abf0-0000-1000-8000-00805f9b34fb');
final _command = Guid('0000ffe1-0000-1000-8000-00805f9b34fb');
final _notify = Guid('0000ffe2-0000-1000-8000-00805f9b34fb');

base class _FakePlatform extends FlutterBluePlusPlatform {
  final _adapter = StreamController<BmBluetoothAdapterState>.broadcast();
  final _connection = StreamController<BmConnectionStateResponse>.broadcast();
  final _services = StreamController<BmDiscoverServicesResult>.broadcast();
  final _received = StreamController<BmCharacteristicData>.broadcast();
  final _written = StreamController<BmCharacteristicData>.broadcast();
  final _descriptor = StreamController<BmDescriptorData>.broadcast();

  BmAdapterStateEnum adapterState = BmAdapterStateEnum.on;
  bool inRange = true;
  bool linked = false;
  int connectCalls = 0;
  DeviceIdentifier? last;

  /// أوامر لا يجيب عليها الجهاز: الأمر → عدد المرات المتبقية.
  final silent = <String, int>{};

  /// ردود بديلة: الأمر → الرد.
  final replies = <String, String>{};

  /// رد متأخر (مرة واحدة): الأمر → المدة.
  final late = <String, Duration>{};

  /// ما وصل إلى الجهاز كما أُرسل.
  final wires = <String>[];

  /// يقطع الرابط عند استلام هذا الأمر (مرة واحدة).
  String? dropOn;

  @override
  Stream<BmBluetoothAdapterState> get onAdapterStateChanged => _adapter.stream;
  @override
  Stream<BmConnectionStateResponse> get onConnectionStateChanged =>
      _connection.stream;
  @override
  Stream<BmDiscoverServicesResult> get onDiscoveredServices => _services.stream;
  @override
  Stream<BmCharacteristicData> get onCharacteristicReceived => _received.stream;
  @override
  Stream<BmCharacteristicData> get onCharacteristicWritten => _written.stream;
  @override
  Stream<BmDescriptorData> get onDescriptorWritten => _descriptor.stream;

  void setAdapter(BmAdapterStateEnum state) {
    adapterState = state;
    _adapter.add(BmBluetoothAdapterState(adapterState: state));
  }

  void _emitLink(DeviceIdentifier id, bool up) {
    linked = up;
    _connection.add(BmConnectionStateResponse(
      remoteId: id,
      connectionState: up
          ? BmConnectionStateEnum.connected
          : BmConnectionStateEnum.disconnected,
      disconnectReasonCode: up ? null : 8,
      disconnectReasonString: up ? null : 'LINK_SUPERVISION_TIMEOUT',
    ));
  }

  /// انقطاع من جهة الجهاز.
  void drop() => _emitLink(last!, false);

  /// تسلسل Android الحقيقي: turningOff → قطع الأجهزة → off.
  Future<void> androidBluetoothOff() async {
    setAdapter(BmAdapterStateEnum.turningOff);
    if (linked) drop();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    setAdapter(BmAdapterStateEnum.off);
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }

  Future<void> androidBluetoothOn() async {
    setAdapter(BmAdapterStateEnum.turningOn);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    setAdapter(BmAdapterStateEnum.on);
  }

  @override
  Future<BmBluetoothAdapterState> getAdapterState(
          BmBluetoothAdapterStateRequest request) async =>
      BmBluetoothAdapterState(adapterState: adapterState);

  @override
  Future<bool> setLogLevel(BmSetLogLevelRequest request) async => true;
  @override
  Future<bool> setOptions(BmSetOptionsRequest request) async => true;
  @override
  Future<bool> stopScan(BmStopScanRequest request) async => true;

  int startScans = 0;
  bool failScan = false;

  @override
  Future<bool> startScan(BmScanSettings request) async {
    startScans++;
    if (failScan) throw StateError('scan failed');
    return true;
  }

  @override
  Future<bool> connect(BmConnectRequest request) async {
    connectCalls++;
    last = request.remoteId;
    if (adapterState != BmAdapterStateEnum.on) {
      throw StateError('Bluetooth must be turned on');
    }
    if (linked) return false;
    final up = inRange;
    Timer(const Duration(milliseconds: 2), () => _emitLink(request.remoteId, up));
    return true;
  }

  @override
  Future<bool> disconnect(BmDisconnectRequest request) async {
    if (!linked) return false;
    Timer(Duration.zero, () => _emitLink(request.remoteId, false));
    return true;
  }

  @override
  Future<bool> discoverServices(BmDiscoverServicesRequest request) async {
    BmBluetoothCharacteristic characteristic(Guid uuid,
            {bool write = false, bool notify = false}) =>
        BmBluetoothCharacteristic(
          remoteId: request.remoteId,
          primaryServiceUuid: null,
          serviceUuid: _service,
          characteristicUuid: uuid,
          instanceId: 0,
          descriptors: [
            if (notify)
              BmBluetoothDescriptor(
                remoteId: request.remoteId,
                primaryServiceUuid: null,
                serviceUuid: _service,
                characteristicUuid: uuid,
                instanceId: 0,
                descriptorUuid: Guid('2902'),
              ),
          ],
          properties: BmCharacteristicProperties(
            broadcast: false,
            read: true,
            writeWithoutResponse: write,
            write: write,
            notify: notify,
            indicate: false,
            authenticatedSignedWrites: false,
            extendedProperties: false,
            notifyEncryptionRequired: false,
            indicateEncryptionRequired: false,
          ),
        );
    Timer(
        Duration.zero,
        () => _services.add(BmDiscoverServicesResult(
              remoteId: request.remoteId,
              services: [
                BmBluetoothService(
                  remoteId: request.remoteId,
                  primaryServiceUuid: null,
                  serviceUuid: _service,
                  characteristics: [
                    characteristic(_command, write: true),
                    characteristic(_notify, notify: true),
                  ],
                ),
              ],
              success: true,
              errorCode: 0,
              errorString: '',
            )));
    return true;
  }

  @override
  Future<bool> setNotifyValue(BmSetNotifyValueRequest request) async {
    Timer(
        Duration.zero,
        () => _descriptor.add(BmDescriptorData(
              remoteId: request.remoteId,
              primaryServiceUuid: null,
              serviceUuid: _service,
              characteristicUuid: _notify,
              instanceId: 0,
              descriptorUuid: Guid('2902'),
              value: const [1, 0],
              success: true,
              errorCode: 0,
              errorString: '',
            )));
    return true;
  }

  BmCharacteristicData _data(DeviceIdentifier id, Guid uuid, List<int> value) =>
      BmCharacteristicData(
        remoteId: id,
        primaryServiceUuid: null,
        serviceUuid: _service,
        characteristicUuid: uuid,
        instanceId: 0,
        value: value,
        success: true,
        errorCode: 0,
        errorString: '',
      );

  @override
  Future<bool> writeCharacteristic(BmWriteCharacteristicRequest request) async {
    wires.add(utf8.decode(request.value));
    final wire = wires.last.trim();
    final match = RegExp(r'^(#\w+:)?(.*)$').firstMatch(wire)!;
    final tag = match.group(1) ?? '';
    final command = match.group(2)!;
    Timer(Duration.zero, () {
      _written.add(_data(request.remoteId, _command, request.value));
      if (command == dropOn) {
        dropOn = null;
        drop();
        return;
      }
      final left = silent[command] ?? 0;
      if (left > 0) {
        silent[command] = left - 1;
        return;
      }
      final reply = replies[command] ?? switch (command) {
        'VER?' => 'FW=telelogger 5.2.1;BLEP=2;BUILD=test',
        'CAP?' => 'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,OBD',
        'STAT?' => 'OBD=1;STBY=0;V=12.6;UP=1000',
        _ => 'OK',
      };
      Timer(
          late.remove(command) ?? Duration.zero,
          () => _received.add(
              _data(request.remoteId, _notify, utf8.encode('$tag$reply\r'))));
    });
    return true;
  }
}

Future<void> _until(bool Function() done, String what) async {
  final limit = DateTime.now().add(const Duration(seconds: 8));
  while (!done()) {
    if (DateTime.now().isAfter(limit)) fail('لم يتحقق: $what');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Future<void> _wait(int milliseconds) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // flutter_blue_plus تشترك في تدفقات المنصة مرة واحدة: نسخة واحدة للملف.
  final platform = _FakePlatform();
  FlutterBluePlusPlatform.instance = platform;

  late BleObdService ble;
  var nextId = 0;
  late BluetoothDevice device;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    platform
      ..inRange = true
      ..linked = false
      ..connectCalls = 0
      ..dropOn = null
      ..replies.clear()
      ..late.clear()
      ..wires.clear()
      ..silent.clear();
    platform.setAdapter(BmAdapterStateEnum.on);
    device = BluetoothDevice.fromId('00:00:00:00:00:0${nextId++}');
    ble = BleObdService(
      reconnectDelays: const [
        Duration(milliseconds: 20),
        Duration(milliseconds: 20),
      ],
      backgroundReconnectInterval: const Duration(milliseconds: 80),
      handshakeTimeout: const Duration(milliseconds: 80),
      statusPollInterval: const Duration(milliseconds: 60),
    );
  });

  tearDown(() => ble.dispose());

  bool connected() =>
      ble.currentStatus == ObdConnectionStatus.connected &&
      ble.firmwareInfo?.isLegacy == false &&
      ble.deviceStatus != null; // آخر خطوة في التهيئة

  Future<void> connect() async {
    await ble.requestPermissions();
    await ble.connect(device);
    expect(connected(), isTrue);
  }

  // PA-49: البحث كان ينتهي بحالة «غير متصل» والرابط قائم.
  test('البحث أثناء الاتصال لا يعلن انقطاعاً ولا يبدأ', () async {
    await connect();
    final scans = platform.startScans;
    final seen = <ObdConnectionStatus>[];
    final sub = ble.status.listen(seen.add);
    await ble.scan(timeout: const Duration(milliseconds: 50));
    await _wait(150);
    expect(seen, isEmpty);
    expect(connected(), isTrue);
    expect(platform.startScans, scans);
    expect(platform.linked, isTrue);
    await sub.cancel();
  });

  test('البحث بلا اتصال يعمل كما كان، وفشله يظهر', () async {
    final seen = <ObdConnectionStatus>[];
    final sub = ble.status.listen(seen.add);
    await ble.scan(timeout: const Duration(milliseconds: 50));
    await _wait(20);
    expect(seen,
        [ObdConnectionStatus.scanning, ObdConnectionStatus.disconnected]);
    platform.failScan = true;
    await expectLater(ble.scan(), throwsA(anything));
    platform.failScan = false;
    expect(ble.currentStatus, ObdConnectionStatus.error);
    await sub.cancel();
  });

  test('انقطاع مفاجئ: يعود الاتصال تلقائياً', () async {
    await connect();
    platform.drop();
    await _until(() => ble.currentStatus == ObdConnectionStatus.reconnecting,
        'بدء إعادة الاتصال');
    await _until(() => ble.stats.reconnects == 1, 'عودة الاتصال');
    expect(connected(), isTrue);
  });

  test('إطفاء البلوتوث ثم تشغيله على Android: يعود الاتصال', () async {
    // كالواقع: المحوّل ينطفئ قبل أن يحين موعد أول محاولة.
    await ble.dispose();
    ble = BleObdService(
      reconnectDelays: const [Duration(milliseconds: 400)],
      handshakeTimeout: const Duration(milliseconds: 80),
    );
    await connect();
    await platform.androidBluetoothOff();
    expect(ble.currentStatus, ObdConnectionStatus.error);
    final calls = platform.connectCalls;
    await _wait(500);
    expect(platform.connectCalls, calls, reason: 'لا محاولات والبلوتوث مطفأ');
    await platform.androidBluetoothOn();
    await _until(connected, 'عودة الاتصال بعد تشغيل البلوتوث');
  });

  test('إطفاء البلوتوث أثناء إعادة الاتصال لا يعلّق الحالة', () async {
    await connect();
    platform.inRange = false;
    platform.drop();
    await _until(() => platform.connectCalls >= 2, 'محاولة إعادة اتصال');
    await platform.androidBluetoothOff();
    await _wait(100);
    expect(ble.currentStatus, ObdConnectionStatus.error);
    platform.inRange = true;
    await platform.androidBluetoothOn();
    await _until(connected, 'عودة الاتصال');
  });

  test('غياب طويل: تستمر المحاولات بعد انتهاء المحاولات السريعة', () async {
    await connect();
    platform.inRange = false;
    platform.drop();
    await _until(() => ble.currentStatus == ObdConnectionStatus.disconnected,
        'انتهاء المحاولات السريعة');
    platform.inRange = true;
    await _until(connected, 'عودة الاتصال بعد رجوع الجهاز');
  });

  test('انقطاع أثناء تهيئة اتصال المستخدم: يعاد الاتصال تلقائياً', () async {
    await ble.requestPermissions();
    platform.dropOn = 'VER?';
    await expectLater(ble.connect(device), throwsA(anything));
    await _until(connected, 'عودة الاتصال');
  });

  test('جهاز يقلع ولا يرد على VER? فوراً لا يُعامل كفيرموير قديم', () async {
    await connect();
    platform.silent['VER?'] = 2;
    platform.drop();
    await _until(() => ble.stats.reconnects == 1, 'عودة الاتصال');
    expect(ble.firmwareInfo?.isLegacy, isFalse);
  });

  // DS-20: «متصل» تُعلن قبل معرفة الإصدار.
  test('بين الاتصال ومعرفة الإصدار: تعرّف جارٍ، ثم قدرات كاملة', () async {
    await ble.requestPermissions();
    platform.silent['VER?'] = 1;
    final seen = <bool>[];
    final sub = ble.infoChanges.listen((_) {
      // إصدار حديث بلا قدراته يبدو جهازاً لا يقرأ OBD.
      final info = ble.firmwareInfo;
      if (info != null) seen.add(info.supportsTags);
    });
    expect(ble.identifying, isFalse);
    final connecting = ble.connect(device);
    await _until(() => ble.currentStatus == ObdConnectionStatus.connected,
        'إعلان الاتصال');
    expect(ble.identifying, isTrue);
    expect(ble.firmwareInfo, isNull);
    await ble.identified;
    expect(ble.firmwareInfo!.isLegacy, isFalse);
    expect(ble.firmwareInfo!.supportsTags, isTrue);
    expect(ble.identifying, isFalse);
    await connecting;
    await _wait(10);
    expect(seen, isNotEmpty);
    expect(seen, everyElement(isTrue));
    await sub.cancel();
  });

  test('انقطاع أثناء التعرّف يُنهي الانتظار', () async {
    await ble.requestPermissions();
    platform.dropOn = 'VER?';
    final connecting = expectLater(ble.connect(device), throwsA(anything));
    await _until(() => ble.identifying, 'بدء التعرّف');
    await ble.identified.timeout(const Duration(seconds: 3));
    await connecting;
  });

  test('جهاز صامت يُسأل من جديد أثناء الاتصال نفسه', () async {
    await ble.requestPermissions();
    platform.silent['VER?'] = 6; // كل محاولات البداية (5)، ثم واحدة.
    await ble.connect(device);
    expect(ble.firmwareInfo!.isLegacy, isTrue);
    expect(ble.firmwareUncertain, isTrue);
    await _until(() => ble.firmwareInfo?.isLegacy == false, 'معرفة الإصدار');
    expect(ble.firmwareUncertain, isFalse);
    expect(ble.firmwareInfo!.supportsTags, isTrue);
    expect(ble.stats.reconnects, 0);
  });

  test('جهاز قديم فعلاً أجاب بخطأ: لا يُعاد سؤاله', () async {
    await ble.requestPermissions();
    platform.replies['VER?'] = 'ERROR';
    await ble.connect(device);
    expect(ble.firmwareInfo!.isLegacy, isTrue);
    expect(ble.firmwareUncertain, isFalse);
    platform.replies.clear();
    await _wait(250);
    expect(ble.firmwareInfo!.isLegacy, isTrue);
  });

  test('فصل المستخدم نهائي: لا إعادة اتصال', () async {
    await connect();
    await ble.disconnect();
    final calls = platform.connectCalls;
    await _wait(250);
    ble.retryReconnectNow();
    await _wait(50);
    expect(platform.connectCalls, calls);
    expect(ble.currentStatus, ObdConnectionStatus.disconnected);
  });

  test('فصل المستخدم أثناء إعادة الاتصال يوقفها', () async {
    await connect();
    platform.inRange = false;
    platform.drop();
    await _until(() => platform.connectCalls >= 2, 'محاولة إعادة اتصال');
    await ble.disconnect();
    final calls = platform.connectCalls;
    platform.inRange = true;
    await _wait(250);
    expect(platform.connectCalls, calls);
    expect(ble.currentStatus, ObdConnectionStatus.disconnected);
  });

  test('فشل اتصال يدوي أثناء الغياب لا يوقف المحاولات التلقائية', () async {
    await connect();
    platform.inRange = false;
    platform.drop();
    await _until(() => ble.currentStatus == ObdConnectionStatus.disconnected,
        'انتهاء المحاولات السريعة');
    expect(await ble.reconnectToLastDevice(), isFalse);
    platform.inRange = true;
    await _until(connected, 'عودة الاتصال');
  });

  test('العودة إلى التطبيق تعيد المحاولة فوراً', () async {
    await ble.dispose();
    ble = BleObdService(
      reconnectDelays: const [Duration(minutes: 5)],
      handshakeTimeout: const Duration(milliseconds: 80),
    );
    await connect();
    platform.drop();
    await _until(() => ble.currentStatus == ObdConnectionStatus.reconnecting,
        'بدء إعادة الاتصال');
    ble.retryReconnectNow();
    await _until(connected, 'اتصال فوري');
  });

  group('DS-19: رد متأخر لا يُنسب إلى أمر آخر', () {
    const batch = 'OBD 010C0D05040B';
    const next = 'OBD 010C0D05040F';
    const short = Duration(milliseconds: 60);

    test('دفعة 5 حساسات تحمل وسماً دائماً ولا تتجاوز 20 بايت', () async {
      await connect();
      platform.wires.clear();
      for (var i = 0; i < 80; i++) {
        await ble.sendCommand(batch);
      }
      final sent = platform.wires.where((w) => w.contains(batch)).toList();
      expect(sent, hasLength(80));
      for (final wire in sent) {
        expect(wire, matches(RegExp(r'^#[0-9A-Za-z]:OBD 010C0D05040B\r$')));
        expect(utf8.encode(wire).length, BleObdService.maxCommandBytes);
      }
      expect(sent.take(60).toSet(), hasLength(60), reason: 'وسوم مختلفة');
    });

    test('دفعة تأخر ردها لا تصير جواب الدفعة التالية', () async {
      await connect();
      for (var i = 0; i < 40; i++) {
        await ble.sendCommand('OBD 010C');
      }
      platform.replies[batch] = 'OLD';
      platform.replies[next] = 'NEW';
      platform.late[batch] = const Duration(milliseconds: 90);
      platform.late[next] = const Duration(milliseconds: 90);
      final stale = ble.stats.staleDiscarded;
      await expectLater(ble.sendCommand(batch, timeout: short),
          throwsA(isA<TimeoutException>()));
      expect(await ble.sendCommand(next), 'NEW');
      expect(ble.stats.staleDiscarded, stale + 1);
    });

    test('أمر طويل بلا وسم: لا يقبل رداً موسوماً لغيره', () async {
      await connect();
      const long = 'UDS 7E0 22F19001';
      const longer = '${long}02';
      platform.replies[batch] = 'OLD';
      platform.replies[longer] = 'NEW';
      platform.late[batch] = const Duration(milliseconds: 90);
      platform.late[longer] = const Duration(milliseconds: 90);
      await expectLater(ble.sendCommand(batch, timeout: short),
          throwsA(isA<TimeoutException>()));
      expect(await ble.sendCommand(longer), 'NEW');
      expect(platform.wires, contains('$longer\r'), reason: 'لا يتسع لوسم');
    });

    test('أمر بلا وسم تأخر رده: يُهمل قبل الأمر الطويل التالي', () async {
      await connect();
      const first = 'UDS 7E0 22F1900102', second = 'UDS 7E0 22F1900103';
      platform.replies[first] = 'OLD';
      platform.replies[second] = 'NEW';
      platform.late[first] = const Duration(milliseconds: 90);
      platform.late[second] = const Duration(milliseconds: 90);
      await expectLater(ble.sendCommand(first, timeout: short),
          throwsA(isA<TimeoutException>()));
      expect(await ble.sendCommand(second), 'NEW');
    });
  });
}
