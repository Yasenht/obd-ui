// DEVELOPMENT-ONLY PREVIEW — never part of the shipped app.
//
// Runs the real home screen (MainShell + AppPolicies, exactly as main.dart)
// with a SIMULATED Bluetooth service, so the hero vehicle card and the
// connection transition can be inspected on an iOS simulator / Android
// emulator that has no OBD dongle. Nothing here is imported by lib/.
//
//   flutter run -t tool/dev_preview/home_hero_preview.dart \
//     --dart-define=PREVIEW_PHOTO=/abs/path/to/car.png
//
// Isolation: backend traffic goes to a local mock client (no records, no
// uploads reach the production API). The vehicle below is sample data for
// the preview only. Simulated states are labelled "SIM" in the DEV panel.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/main.dart' show AppPolicies;
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/models/vehicle_image.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_specs.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/vehicle_image_processing.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';

const _photoPath = String.fromEnvironment('PREVIEW_PHOTO');

/// SIM: a Bluetooth service whose states are driven from the DEV panel.
/// reconnectToLastDevice behaves like the real one (connecting → result).
class _SimulatedBle extends BleObdService {
  final _states = StreamController<ObdConnectionStatus>.broadcast();
  final _info = StreamController<void>.broadcast();
  ObdConnectionStatus _current = ObdConnectionStatus.disconnected;
  VehicleLinkState _link = VehicleLinkState.unknown;
  bool failNextAttempt = false;
  bool ready = false;
  Duration attemptDuration = const Duration(milliseconds: 1400);

  void emit(ObdConnectionStatus status) {
    _current = status;
    _states.add(status);
  }

  void setLink(VehicleLinkState link) {
    _link = link;
    _info.add(null);
  }

  @override
  Stream<ObdConnectionStatus> get status => _states.stream;
  @override
  ObdConnectionStatus get currentStatus => _current;
  @override
  Stream<void> get infoChanges => _info.stream;
  @override
  VehicleLinkState get vehicleLink => _link;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  String? get lastDeviceId => 'SIM:00:00:00:00:01';
  @override
  String? get lastDeviceName => 'SIM Freematics ONE+';
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async => null;
  @override
  Future<String> sendCommand(String command,
          {Duration timeout = const Duration(seconds: 30),
          CommandPriority priority = CommandPriority.normal}) async =>
      'NO DATA';

  @override
  Future<bool> reconnectToLastDevice() async {
    // Startup auto-reconnect is not simulated: the preview opens disconnected.
    if (!ready || _current == ObdConnectionStatus.connected) return false;
    emit(ObdConnectionStatus.connecting);
    await Future<void>.delayed(attemptDuration);
    if (failNextAttempt) {
      failNextAttempt = false;
      emit(ObdConnectionStatus.disconnected);
      return false;
    }
    emit(ObdConnectionStatus.connected);
    return true;
  }

  @override
  Future<void> disconnect() async => emit(ObdConnectionStatus.disconnected);

  @override
  Future<void> dispose() async {
    await _states.close();
    await _info.close();
  }
}

/// Local mock for every backend call: empty, successful-looking answers.
http.Client _offlineBackend() => MockClient((request) async {
      if (request.url.path.endsWith('/profile')) return http.Response('', 404);
      return http.Response('{"status":true,"data":{"results":[]}}', 200,
          headers: {'content-type': 'application/json'});
    });

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  await initializeDateFormatting('en');
  final ble = _SimulatedBle();
  final controller = AppController(
    bleService: ble,
    healthBackendApi: HealthBackendApi(client: _offlineBackend()),
    remoteHealthRepository:
        RemoteHealthRecordRepository(client: _offlineBackend()),
  );
  await controller.loadPreferences();
  controller.startServices();

  // Sample vehicle (preview data only — never sent anywhere).
  final now = DateTime.utc(2026, 12, 10);
  controller.selectVehicle(Vehicle(
    id: 'preview_sonata',
    vin: 'KMHEC41BBBA229520',
    vehicleName: 'بوي',
    make: 'Hyundai',
    model: 'Sonata',
    year: 2011,
    createdAt: now,
    updatedAt: now,
    specs: const VehicleSpecs(
      cylinders: 4,
      displacementL: 2.0,
      fuelType: VehicleFuelType.petrol,
      transmission: VehicleTransmissionType.automatic,
      driveType: VehicleDriveType.fwd,
    ),
  ));
  const key = 'vehicle:preview_sonata';
  await controller.maintenanceCenter.load(key);
  if (controller.maintenanceCenter.currentOdometer == null) {
    await controller.maintenanceCenter.recordOdometer(OdometerReading(
      km: 129204,
      source: OdometerSource.manual,
      recordedAt: now,
    ));
  }
  if (_photoPath.isNotEmpty) {
    try {
      final bytes = await File(_photoPath).readAsBytes();
      final processed = await processVehicleImageAsync(
          VehicleImageRequest(bytes: Uint8List.fromList(bytes)));
      await controller.vehicleImages
          .saveCustom(key, processed, syncState: VehicleImageSyncState.synced);
    } catch (error) {
      debugPrint('PREVIEW: custom photo not loaded: $error');
    }
  }
  Future<void>.delayed(const Duration(seconds: 2), () => ble.ready = true);
  runApp(AppScope(controller: controller, child: _PreviewApp(ble: ble)));
}

class _PreviewApp extends StatefulWidget {
  const _PreviewApp({required this.ble});
  final _SimulatedBle ble;

  @override
  State<_PreviewApp> createState() => _PreviewAppState();
}

class _PreviewAppState extends State<_PreviewApp> {
  Locale _locale = const Locale(
      String.fromEnvironment('PREVIEW_LOCALE', defaultValue: 'ar'));
  ThemeMode _mode = const String.fromEnvironment('PREVIEW_THEME') == 'dark'
      ? ThemeMode.dark
      : ThemeMode.light;
  bool _reduceMotion = false;
  bool _panelVisible = true;
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final rtl = _locale.languageCode == 'ar';
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      title: 'DriveScope — DEV preview',
      themeMode: _mode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      locale: _locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => AppPolicies(
        reduceMotion: _reduceMotion || controller.reduceMotion,
        hapticsEnabled: controller.hapticsEnabled,
        child: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: Stack(children: [
            child ?? const SizedBox.shrink(),
            if (_panelVisible)
              PositionedDirectional(
                bottom: 96,
                end: 8,
                child: _DevPanelButton(onOpen: _openPanel),
              ),
          ]),
        ),
      ),
      home: const MainShell(),
    );
  }

  void _openPanel() {
    final ble = widget.ble;
    final navContext = _navigator.currentContext;
    if (navContext == null) return;
    showModalBottomSheet<void>(
      context: navContext,
      builder: (sheet) => SafeArea(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            const ListTile(
                dense: true,
                title:
                    Text('DEV preview — SIMULATED connection (not real BLE)')),
            for (final (label, action) in <(String, VoidCallback)>[
              ('SIM: next attempt fails', () => ble.failNextAttempt = true),
              (
                'SIM: connect in 2 s',
                () => Future<void>.delayed(const Duration(seconds: 2),
                    () => ble.emit(ObdConnectionStatus.connected))
              ),
              (
                'SIM: drop connection',
                () => ble.emit(ObdConnectionStatus.disconnected)
              ),
              (
                'SIM: reconnecting',
                () => ble.emit(ObdConnectionStatus.reconnecting)
              ),
              (
                'SIM: ECU silent',
                () => ble.setLink(VehicleLinkState.noResponse)
              ),
              ('SIM: ECU active', () => ble.setLink(VehicleLinkState.active)),
              (
                'Language AR/EN',
                () => setState(() => _locale =
                    Locale(_locale.languageCode == 'ar' ? 'en' : 'ar'))
              ),
              (
                'Theme light/dark',
                () => setState(() => _mode =
                    _mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark)
              ),
              (
                'Reduce motion: ${_reduceMotion ? 'ON' : 'off'}',
                () => setState(() => _reduceMotion = !_reduceMotion)
              ),
              (
                'Slow motion x5: ${timeDilation > 1 ? 'ON' : 'off'}',
                () => timeDilation = timeDilation > 1 ? 1 : 5
              ),
              (
                'Hide this button 15 s',
                () {
                  setState(() => _panelVisible = false);
                  Future<void>.delayed(
                      const Duration(seconds: 15),
                      () => mounted
                          ? setState(() => _panelVisible = true)
                          : null);
                }
              ),
            ])
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  action();
                },
                child: Text(label),
              ),
          ]),
        ),
      ),
    );
  }
}

class _DevPanelButton extends StatelessWidget {
  const _DevPanelButton({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withValues(alpha: .55),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onOpen,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text('DEV',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1)),
          ),
        ),
      );
}
