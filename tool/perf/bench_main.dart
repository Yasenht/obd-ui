// DEVELOPMENT-ONLY BENCHMARK — never part of the shipped app.
//
// Runs the real app code (AccountHost, encrypted account storage, MainShell and
// the real screens) with a SIMULATED car and NO network, and prints one line:
//   BENCH {json}
//
// Always measure an AOT build, never debug mode:
//   flutter build macos --profile -t tool/perf/bench_main.dart
//
// Data is synthetic. Preferences live in memory, so writes are counted (calls
// and bytes) instead of touching the disk.
//
// ignore_for_file: depend_on_referenced_packages, invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/account_host.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/controllers/auth_controller.dart';
import 'package:drive_scope/data/account_storage.dart';
import 'package:drive_scope/data/data_cipher.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/session_store.dart';
import 'package:drive_scope/data/trip_store.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/history_repository.dart';
import 'package:drive_scope/main.dart' show AppPolicies;
import 'package:drive_scope/models.dart';
import 'package:drive_scope/models/account.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/screens/faults_screen.dart';
import 'package:drive_scope/screens/health_screen.dart';
import 'package:drive_scope/screens/history_screen.dart';
import 'package:drive_scope/screens/live_data_screen.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/screens/reports_center_screen.dart';
import 'package:drive_scope/screens/trips_screen.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

const _driveSeconds = int.fromEnvironment('BENCH_DRIVE', defaultValue: 34);
const _account = 'bench_account';
const _vehicle = 'vehicle:bench_car';
const _vin = '1G1JC5444R7252367';

// ---------------------------------------------------------------- measuring

/// CPU time of the whole process (all threads), from getrusage.
Duration _cpu() {
  final malloc = ffi.DynamicLibrary.process().lookupFunction<
      ffi.Pointer<ffi.Int64> Function(ffi.Size),
      ffi.Pointer<ffi.Int64> Function(int)>('malloc');
  final free = ffi.DynamicLibrary.process().lookupFunction<
      ffi.Void Function(ffi.Pointer<ffi.Int64>),
      void Function(ffi.Pointer<ffi.Int64>)>('free');
  final getrusage = ffi.DynamicLibrary.process().lookupFunction<
      ffi.Int Function(ffi.Int, ffi.Pointer<ffi.Int64>),
      int Function(int, ffi.Pointer<ffi.Int64>)>('getrusage');
  final usage = malloc(512);
  getrusage(0, usage);
  // struct timeval { int64 sec; int32 usec; int32 pad } × 2 (user, system).
  final us = usage[0] * 1000000 +
      (usage[1] & 0xffffffff) +
      usage[2] * 1000000 +
      (usage[3] & 0xffffffff);
  free(usage);
  return Duration(microseconds: us);
}

/// Longest time the UI isolate could not run anything, and dropped-frame time.
class _Watch {
  final _clock = Stopwatch();
  final _gaps = <int>[];
  final _frames = <FrameTiming>[];
  Timer? _timer;
  late Duration _cpuAt;
  late (int, int) _io;

  void start() {
    _gaps.clear();
    _frames.clear();
    _cpuAt = _cpu();
    _io = (_store.writes, _store.bytes);
    _clock
      ..reset()
      ..start();
    var last = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 1), (_) {
      final now = _clock.elapsedMicroseconds;
      _gaps.add(now - last);
      last = now;
    });
    SchedulerBinding.instance.addTimingsCallback(_frames.addAll);
  }

  Future<Map<String, Object>> stop() async {
    final elapsed = _clock.elapsedMilliseconds;
    final cpu = _cpu() - _cpuAt;
    // The engine reports frame timings in batches, up to a second late.
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    SchedulerBinding.instance.removeTimingsCallback(_frames.addAll);
    _timer?.cancel();
    double ms(int us) => (us / 100).round() / 10;
    final build = [for (final f in _frames) f.buildDuration.inMicroseconds]
      ..sort();
    int at(double q) =>
        build.isEmpty ? 0 : build[((build.length - 1) * q).round()];
    return {
      'elapsedMs': elapsed,
      'cpuMs': cpu.inMilliseconds,
      'longestBlockMs': ms(_gaps.fold(0, (a, b) => a > b ? a : b)),
      'blockedOver16Ms':
          ms(_gaps.where((g) => g > 16700).fold(0, (a, b) => a + b)),
      'blocksOver16': _gaps.where((g) => g > 16700).length,
      'frames': build.length,
      'buildP50Ms': ms(at(.5)),
      'buildP95Ms': ms(at(.95)),
      'buildMaxMs': ms(at(1)),
      'buildTotalMs': ms(build.fold(0, (a, b) => a + b)),
      'writes': _store.writes - _io.$1,
      'writtenKB': (_store.bytes - _io.$2) ~/ 1024,
    };
  }
}

/// In-memory preferences that count what the app would write to the phone.
class _CountingStore extends SharedPreferencesStorePlatform {
  final Map<String, Object> data = {};
  int writes = 0;
  int bytes = 0;

  @override
  Future<bool> clear() async {
    data.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => Map.of(data);
  @override
  Future<bool> remove(String key) async {
    data.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    writes++;
    bytes += switch (value) {
      final String text => text.length,
      final List<Object?> list => list.fold(0, (sum, e) => sum + '$e'.length),
      _ => 8,
    };
    data[key] = value;
    return true;
  }
}

final _store = _CountingStore();

// ---------------------------------------------------------------- simulation

String _hex(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();

/// SIM: a CAN car with 24 live PIDs whose values change all the time.
class _SimCar extends BleObdService {
  final _states = StreamController<ObdConnectionStatus>.broadcast();
  ObdConnectionStatus _now = ObdConnectionStatus.disconnected;
  int _asked = 0;

  static const _pids = [
    0x04, 0x05, 0x06, 0x07, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x10, 0x11, 0x1F, //
    0x21, 0x2C, 0x2E, 0x2F, 0x31, 0x33, 0x42, 0x43, 0x45, 0x46, 0x49, 0x5C,
  ];

  void plugIn() => _states.add(_now = ObdConnectionStatus.connected);

  @override
  Stream<ObdConnectionStatus> get status => _states.stream;
  @override
  ObdConnectionStatus get currentStatus => _now;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async => null;
  @override
  FirmwareInfo? get firmwareInfo =>
      FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!.withCapabilities(
          'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;'
          'OBDMODES=01,02,03,05,06,07,09,0A');

  String _bitmap(int base) {
    var bits = 0;
    for (final pid in [..._pids, 0x20, 0x40]) {
      if (pid > base && pid <= base + 32) bits |= 1 << (32 - (pid - base));
    }
    return '41 ${_hex(base)} '
        '${[
      for (var i = 3; i >= 0; i--) _hex((bits >> (8 * i)) & 0xFF)
    ].join(' ')}';
  }

  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    // The dongle answers in a few milliseconds.
    await Future<void>.delayed(const Duration(milliseconds: 4));
    final c = command.replaceAll('\r', '').trim();
    if (c == 'BATT') return '13.9';
    if (c == 'OBD 0100') return _bitmap(0);
    if (c == 'OBD 0120') return _bitmap(0x20);
    if (c == 'OBD 0140') return _bitmap(0x40);
    final pid = c.startsWith('OBD 01') && c.length == 8
        ? int.tryParse(c.substring(6), radix: 16)
        : null;
    if (pid == null || !_pids.contains(pid)) return 'NO DATA';
    final wave = 100 + (_asked++ % 20);
    return '41 ${_hex(pid)} ${switch (pid) {
      0x05 => _hex(130),
      0x0C => '1F ${_hex(wave)}',
      0x0D => _hex(60 + _asked % 5),
      0x10 || 0x1F || 0x21 || 0x31 || 0x42 || 0x43 => '05 ${_hex(wave)}',
      _ => _hex(wave),
    }}';
  }

  @override
  Future<void> disconnect() async {}
  @override
  Future<void> dispose() => _states.close();
}

http.Client _offline() =>
    MockClient((request) async => request.url.path.endsWith('/profile')
        ? http.Response('', 404)
        : http.Response('{"status":true,"data":{"results":[]}}', 200,
            headers: {'content-type': 'application/json'}));

class _Session implements SessionStore {
  @override
  Future<StoredSession?> read() async => StoredSession(
        tokens: AuthTokens(
            access: 'sim',
            refresh: 'sim',
            accessExpiresAt:
                DateTime.now().toUtc().add(const Duration(days: 1))),
        account: const UserAccount(
            id: _account,
            username: 'bench',
            type: AccountType.personal,
            status: AccountStatus.active),
        confirmedAt: DateTime.now().toUtc(),
      );
  @override
  Future<void> write(StoredSession session) async {}
  @override
  Future<void> clear() async {}
}

/// A fixed key: the same encryption as a phone, without Keychain/Keystore.
class _Keys extends DataKeyStore {
  final DataCipher _cipher = DataCipher(List.generate(32, (i) => i));
  @override
  Future<DataCipher?> cipher() async => _cipher;
}

// ---------------------------------------------------------------- data

/// A regular user after a few weeks: every store near its own limit.
Future<void> _seed() async {
  const storage = AccountStorage(_account);
  final prefs = await storage.prefs();
  final now = DateTime.now().toUtc();
  await prefs.setString(
      'selected_vehicle_v1',
      jsonEncode(VehicleDetailsRecord(
        id: 'bench_car',
        name: 'Bench',
        vin: _vin,
        vinSource: 'manual',
        createdAt: now,
        make: 'Hyundai',
        model: 'Sonata',
        year: 2011,
      ).toJson()));

  final health = LocalHealthRecordRepository(preferencesLoader: storage.prefs);
  const keys = [
    'rpm', 'speed_kph', 'coolant_c', 'engine_load', 'battery_v', 'map_kpa', //
    'maf_gps', 'throttle_pct', 'intake_c', 'stft', 'ltft', 'fuel_level',
  ];
  await health.addReadings([
    for (var i = 0; i < 4000; i++)
      SensorReading(
        id: 'reading-${now.microsecondsSinceEpoch}-$i',
        vehicleId: _vehicle,
        key: keys[i % keys.length],
        label: 'قراءة ${keys[i % keys.length]}',
        value: 50 + (i * 7) % 40 + .25,
        unit: 'unit',
        recordedAt: now.subtract(Duration(seconds: (4001 - i) * 30)),
        source: ObservationOrigin.ecu,
        pid: 12,
        raw: '41 0C 1F 40',
      ),
  ]);
  for (var i = 0; i < 40; i++) {
    await health.saveScan(DiagnosticScanSession(
      id: 'scan-$i',
      vehicleId: _vehicle,
      mode: ScanMode.values.first,
      startedAt: now.subtract(Duration(days: 40 - i)),
      completedAt: now.subtract(Duration(days: 40 - i)),
      status: ScanStatus.completed,
      readOnly: true,
      vin: _vin,
      dtcCodes: const ['P0301', 'P0420'],
      dataCoverage: .8,
      notes: 'x' * 3000,
    ));
  }
  await health.recordDtcObservation(
      vehicleId: _vehicle,
      scanId: 'scan-39',
      codes: const ['P0301', 'P0420', 'P0171'],
      observedAt: now,
      source: ObservationOrigin.ecu);
  await prefs.setString(
      'inspection_history_v1',
      encodeHistory([
        for (var i = 0; i < 100; i++)
          InspectionRecord(
              id: '$i',
              createdAt: now.subtract(Duration(hours: i)),
              title: 'قراءة أكواد الأعطال',
              result: 'P0301, P0420',
              success: true,
              rawResponse: '43 02 03 01 04 20 ' * 10),
      ]));
  final trips = TripStore(preferencesLoader: storage.prefs);
  for (var i = 0; i < 60; i++) {
    final start = now.subtract(Duration(days: 60 - i));
    await trips.saveTrip(TripSummary(
      id: 'trip-$i',
      vehicleId: _vehicle,
      startedAt: start,
      endedAt: start.add(const Duration(minutes: 30)),
      durationSeconds: 1800,
      distanceKm: 20.0 + i,
      averageSpeedKph: 40,
      maxSpeedKph: 90,
      sampleCount: 900,
      coverageRatio: .95,
      completeness: TripCompleteness.values.last,
    ));
  }
  // The history repository is imported for its real key and format.
  assert((await HistoryRepository(preferencesLoader: storage.prefs).load())
      .isNotEmpty);
}

// ---------------------------------------------------------------- app

final _navigator = GlobalKey<NavigatorState>();
AppController? _controller;

class _BenchApp extends StatelessWidget {
  const _BenchApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
        navigatorKey: _navigator,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.dark,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => AppPolicies(
          reduceMotion: false,
          hapticsEnabled: false,
          child:
              Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
        home: const _Boot(),
      );
}

class _Boot extends StatefulWidget {
  const _Boot();
  @override
  State<_Boot> createState() => _BootState();
}

class _BootState extends State<_Boot> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) =>
        context.getInheritedWidgetOfExactType<AppScope>()!.controller
          ..startServices());
  }

  @override
  Widget build(BuildContext context) => const MainShell();
}

Future<void> _until(bool Function() ready, {int seconds = 30}) async {
  final limit = Stopwatch()..start();
  while (!ready()) {
    if (limit.elapsed.inSeconds > seconds) throw TimeoutException('bench');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  SharedPreferencesStorePlatform.instance = _store;
  SharedPreferences.resetStatic();
  final result = <String, Object>{
    'mode':
        const bool.fromEnvironment('dart.vm.product') ? 'release' : 'profile'
  };
  final watch = _Watch();
  try {
    AccountStorage.reset(_Keys());
    await _seed();
    result['storedKB'] =
        _store.data.values.fold<int>(0, (a, v) => a + '$v'.length) ~/ 1024;

    // 1) Cold start with that data: nothing decrypted or cached yet.
    SharedPreferences.resetStatic();
    AccountStorage.reset(_Keys());
    final car = _SimCar();
    watch.start();
    final boot = Stopwatch()..start();
    unawaited(VehicleCatalog.shared.load());
    final auth = AuthController(
        store: _Session(),
        publicApi: HealthBackendApi(client: _offline()),
        protectedApi: (_) => HealthBackendApi(client: _offline()));
    unawaited(auth.restore());
    runApp(AccountHost(
      auth: auth,
      create: (auth, id) => _controller = AppController(
        storage: AccountStorage(id),
        bleService: car,
        healthBackendApi: HealthBackendApi(client: _offline(), maxRetries: 0),
        remoteHealthRepository:
            RemoteHealthRecordRepository(client: _offline()),
        systemNotifier: NoopSystemNotifier(),
        backgroundHost: NoopBackgroundMonitorHost(),
        vehicleImageFiles: MemoryImageFileStore(),
      ),
      child: const _BenchApp(),
    ));
    await _until(() => _navigator.currentState != null);
    await WidgetsBinding.instance.endOfFrame;
    result['firstScreenMs'] = boot.elapsedMilliseconds;
    await _until(() =>
        _controller!.healthReadings.length == 4000 &&
        _controller!.vehicleDetails != null &&
        !_controller!.healthLoading &&
        _controller!.tripLog.trips.isNotEmpty);
    result['dataReadyMs'] = boot.elapsedMilliseconds;
    await _wait(2500);
    result['startup'] = await watch.stop();

    final c = _controller!;

    // 2) Opening screens, nothing connected.
    final screens = <String, Widget Function()>{
      'health': () => const HealthScreen(),
      'faults': () => const FaultsScreen(),
      'history': () => const HistoryScreen(),
      'trips': () => TripsScreen(controller: c.tripLog),
      'reports': () => const ReportsCenterScreen(),
    };
    final opened = <String, Object>{};
    for (final entry in screens.entries) {
      watch.start();
      unawaited(_navigator.currentState!
          .push(MaterialPageRoute<void>(builder: (_) => entry.value())));
      await _wait(700);
      opened[entry.key] = await watch.stop();
      _navigator.currentState!.pop();
      await _wait(400);
    }
    result['open'] = opened;

    // 3) Driving: half on the home tab, half on the live data screen.
    // Measured from the connection: readings are saved about every 30 s.
    watch.start();
    car.plugIn();
    await _until(() => c.liveEnabled && c.liveValues.isNotEmpty);
    await _wait(_driveSeconds * 500);
    unawaited(_navigator.currentState!
        .push(MaterialPageRoute<void>(builder: (_) => const LiveDataScreen())));
    await _wait(_driveSeconds * 500);
    result['drive'] = await watch.stop();
    result['liveSensors'] = c.liveValues.length;
    result['readingsAfterDrive'] = (await c.healthRepository
            .getReadings(_vehicle, limit: 9999))
        .where((r) =>
            !r.id.startsWith('reading-') ||
            r.recordedAt.isAfter(
                DateTime.now().toUtc().subtract(const Duration(minutes: 1))))
        .length;

    // 4) One batch of 16 readings saved on top of a full history.
    final saves = <double>[];
    for (var i = 0; i < 5; i++) {
      final at = DateTime.now().toUtc();
      watch.start();
      await c.healthRepository.addReadings([
        for (var j = 0; j < 16; j++)
          SensorReading(
              id: 'extra-$i-$j',
              vehicleId: 'vehicle:bench_car',
              key: 'rpm',
              label: 'rpm',
              value: 900 + j,
              unit: 'rpm',
              recordedAt: at,
              source: ObservationOrigin.ecu),
      ]);
      saves.add((await watch.stop())['longestBlockMs']! as double);
    }
    saves.sort();
    result['saveBatchBlockMs'] = saves[2];

    // 5) Enough readings to fill the small block and merge it into the archive.
    final merges = <double>[];
    var mergedKB = 0;
    for (var i = 0; i < 5; i++) {
      final at = DateTime.now().toUtc();
      watch.start();
      await c.healthRepository.addReadings([
        for (var j = 0; j < 240; j++)
          SensorReading(
              id: 'merge-$i-$j',
              vehicleId: 'vehicle:bench_car',
              key: 'rpm',
              label: 'rpm',
              value: 900 + j,
              unit: 'rpm',
              recordedAt: at,
              source: ObservationOrigin.ecu),
      ]);
      final step = await watch.stop();
      merges.add(step['longestBlockMs']! as double);
      mergedKB = step['writtenKB']! as int;
    }
    merges.sort();
    result['mergeBlockMs'] = merges[2];
    result['mergeWrittenKB'] = mergedKB;
    result['rssMB'] = ProcessInfo.currentRss ~/ (1024 * 1024);
    result['maxRssMB'] = ProcessInfo.maxRss ~/ (1024 * 1024);
  } catch (error, stack) {
    result['error'] = '$error\n$stack';
  }
  stdout.writeln('BENCH ${jsonEncode(result)}');
  await stdout.flush();
  exit(0);
}
