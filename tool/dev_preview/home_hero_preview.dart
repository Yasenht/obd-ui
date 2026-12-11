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
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/main.dart' show AppPolicies;
import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_image.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_specs.dart';
import 'package:drive_scope/screens/fault_details_screen.dart';
import 'package:drive_scope/screens/faults_screen.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/screens/live_data_screen.dart';
import 'package:drive_scope/screens/maintenance_center_screen.dart';
import 'package:drive_scope/screens/monitoring_settings_screen.dart';
import 'package:drive_scope/screens/reports_center_screen.dart';
import 'package:drive_scope/screens/trip_details_cards.dart';
import 'package:drive_scope/screens/trip_route_screen.dart';
import 'package:drive_scope/screens/trip_street_layer.dart';
import 'package:drive_scope/screens/trips_screen.dart';
import 'package:drive_scope/services/dtc_analysis_service.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/street_tile_service.dart';
import 'package:drive_scope/services/user_last_active_tracker.dart';
import 'package:drive_scope/services/vehicle_image_processing.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/ai_assistant_response_renderer.dart';
import 'package:drive_scope/widgets/app_motion.dart';
import 'package:drive_scope/widgets/diagnostic_fault_card.dart';
import 'package:drive_scope/widgets/odometer_sync_widgets.dart';
import 'package:drive_scope/widgets/page_information.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _photoPath = String.fromEnvironment('PREVIEW_PHOTO');

/// --dart-define=PREVIEW_SCENARIO=odometer (or trip, map, faults): runs the welcome-back
/// and odometer, or the trip route, checks by itself and prints "SCENARIO:" lines (no captures).
const _scenario = String.fromEnvironment('PREVIEW_SCENARIO');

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
          CommandPriority priority = CommandPriority.normal}) async {
    // SIM: GNSS replies in the firmware's format, moving along a fake loop.
    final t = DateTime.now().difference(_simStart).inMilliseconds / 1000;
    final angle = t / 40; // about 100 km/h
    return switch (command.trim()) {
      'LAT' => (10 + .01 * math.sin(angle)).toStringAsFixed(6),
      'LNG' => (20 + .01 * math.cos(angle)).toStringAsFixed(6),
      'SAT' => '9',
      'SPD' => '60',
      // SIM faults: P0171 from two ECUs, P0174, P0217, manufacturer P1234.
      'OBDH 03' when _scenario == 'faults' =>
        '7E8 06 43 02 01 71 02 17\r7E9 06 43 02 01 71 12 34',
      'OBDH 07' when _scenario == 'faults' => '7E8 04 47 01 01 74',
      _ => 'NO DATA',
    };
  }

  @override
  FirmwareInfo? get firmwareInfo => _scenario == 'faults'
      ? FirmwareInfo.parseVersion('FW=telelogger 5.1.0;BLEP=2')!
          .withCapabilities(
              'BLEP=2;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;'
              'OBDMODES=01,02,03,05,06,07,09,0A')
      : super.firmwareInfo;

  static final DateTime _simStart = DateTime.now();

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

/// SIM: DTC analysis answers (local only). Down until [_analysisUp] is set.
var _analysisUp = false;
final _analysisBodies = <Map<String, dynamic>>[];
http.Client _offlineAnalysis() => MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      _analysisBodies.add(body);
      if (!_analysisUp) return http.Response('{}', 503);
      return http.Response(
          jsonEncode({
            'success': true,
            'status': 'faults_detected',
            'title': 'SIM',
            'description': 'SIM',
            'faults': [
              // The long shape the service returns today.
              for (final code in body['codes'] as List)
                {
                  'code': code,
                  'title': 'عنوان $code',
                  'nameEn': 'SIM $code',
                  'severity': 'low',
                  'severityPercentage': 20,
                  'meaning': 'يشير هذا الكود إلى أن القراءة خارج الحد. قد يضعف '
                      'الأداء. شرح إضافي طويل لا يظهر في البطاقة.',
                  'possibleCauses': ['سبب أول', 'سبب ثانٍ', 'سبب ثالث'],
                  'diagnosticSteps': ['افحص الوصلة.', 'اختبر الإشارة.'],
                  'solutions': ['استبدال الحساس'],
                }
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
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
    dtcAnalysisService: DtcAnalysisService(clientFactory: _offlineAnalysis),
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
  runApp(AppScope(controller: controller, child: _PreviewApp(key: _previewKey, ble: ble)));
  if (_scenario == 'odometer') unawaited(_odometerScenario(controller));
  if (_scenario == 'trip') unawaited(_tripScenario(controller, ble));
  if (_scenario == 'map') unawaited(_mapScenario(controller));
  if (_scenario == 'faults') unawaited(_faultsScenario(controller, ble));
}

// ---- Scripted welcome-back / odometer scenario (simulated data only) ----

final _previewKey = GlobalKey<_PreviewAppState>();

void _say(String text) => debugPrint('SCENARIO: $text');

/// First mounted widget of [T] (optionally with [key]) in the running app.
T? _widget<T extends Widget>([Key? key]) {
  T? found;
  void visit(Element element) {
    if (found != null) return;
    final widget = element.widget;
    if (widget is T && (key == null || widget.key == key)) {
      found = widget;
      return;
    }
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}

String _rect(Key key) {
  var result = 'absent';
  void visit(Element element) {
    if (element.widget.key == key) {
      final box = element.renderObject;
      if (box is RenderBox && box.hasSize) {
        final at = box.localToGlobal(Offset.zero);
        result = '${at.dx.round()},${at.dy.round()} '
            '${box.size.width.round()}x${box.size.height.round()}';
      }
      return;
    }
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return result;
}

List<String> _textsUnder(Key key) {
  final texts = <String>[];
  void collect(Element element) {
    final widget = element.widget;
    if (widget is Text && widget.data != null) texts.add(widget.data!);
    element.visitChildren(collect);
  }

  void visit(Element element) =>
      element.widget.key == key ? collect(element) : element.visitChildren(visit);
  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return texts;
}

/// One ordinary view of the street map (real tiles, no panning or zooming).
Future<void> _mapScenario(AppController c) async {
  Future<void> wait(int ms) =>
      Future<void>.delayed(Duration(milliseconds: ms));
  int images() {
    var count = 0;
    void visit(Element element) {
      if (element.widget is RawImage &&
          (element.widget as RawImage).image != null) {
        count++;
      }
      element.visitChildren(visit);
    }

    void find(Element element) => element.widget is TripStreetLayer
        ? visit(element)
        : element.visitChildren(find);
    WidgetsBinding.instance.rootElement?.visitChildren(find);
    return count;
  }

  await wait(4000);
  final trip =
      c.tripLog.trips.where((t) => t.route?.isDrawable ?? false).firstOrNull;
  _say('MAP trip=${trip != null} consent=${c.streetTiles.consent}');
  if (trip == null) return;
  final nav = _previewKey.currentState!;
  unawaited(openTripRoute(nav.navigatorContext!, trip));
  await wait(2000);
  _say('before consent layer=${_widget<TripStreetLayer>() != null} '
      'toggle=${_rect(const ValueKey('trip-street-toggle'))}');
  await c.streetTiles.setEnabled(true);
  await wait(9000);
  _say('streets drawn=${images()} failing=${c.streetTiles.failing} '
      'credit=${_textsUnder(const ValueKey('trip-route-map')).contains(StreetMapConfig.attribution)}');
  nav.show(const Locale('ar'), ThemeMode.dark);
  await wait(2500);
  _say('dark streets drawn=${images()}');
  _say('END');
}

/// Fault cards, details and the concise assistant answer (simulated data).
Future<void> _faultsScenario(AppController c, _SimulatedBle ble) async {
  Future<void> wait([int ms = 1400]) =>
      Future<void>.delayed(Duration(milliseconds: ms));
  List<Element> all<T extends Widget>() {
    final found = <Element>[];
    void visit(Element element) {
      if (element.widget is T) found.add(element);
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
    return found;
  }

  String cards() => [
        for (final e in all<DiagnosticFaultCard>())
          () {
            final insight = (e.widget as DiagnosticFaultCard).insight;
            final size = (e.renderObject as RenderBox).size;
            return '${insight.observation.id}:${insight.severity.name}:'
                '${insight.source.name}:${size.width.round()}x${size.height.round()}';
          }(),
      ].join(' ');

  await wait(4000);
  ble.emit(ObdConnectionStatus.connected);
  ble.setLink(VehicleLinkState.active);
  await wait(3000);
  await c.readDtc();
  await wait();
  final nav = _previewKey.currentState!;
  Future<void> open(Widget page) async {
    unawaited(Navigator.of(nav.navigatorContext!)
        .push(MaterialPageRoute<void>(builder: (_) => page)));
    await wait();
  }

  _say('codes=${c.dtcCodes} critical='
      '${c.notificationCenter.activeCritical().map((n) => n.dtcCode)} '
      'analysisError=${c.dtcAnalysisError != null}');
  await open(const FaultsScreen());
  _say('AI down: ${cards()}');
  _analysisUp = true;
  await c.analyzeDtcCodes(c.dtcCodes);
  await wait();
  _say('AI up: ${cards()} related=${all<RelatedFaultsSummary>().length}');
  final sent = _analysisBodies.length;
  await c.analyzeDtcCodes(c.dtcCodes);
  _say('same evidence again: requests=${_analysisBodies.length - sent} '
      'keys=${_analysisBodies.last.keys.toList()}');
  for (final (locale, mode) in [
    (const Locale('ar'), ThemeMode.dark),
    (const Locale('en'), ThemeMode.light),
    (const Locale('en'), ThemeMode.dark),
    (const Locale('ar'), ThemeMode.light),
  ]) {
    nav.show(locale, mode);
    await wait();
    _say('$locale ${mode.name}: ${cards()}');
  }
  await open(const FaultDetailsScreen(code: 'P0171', ecuId: '7E9'));
  _say('details: ${cards()} expandables=${all<MotionExpandable>().length}');
  await open(Scaffold(
    appBar: AppBar(),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      AIAssistantResponseRenderer(
        message: AssistantMessage(
          id: 'sim',
          conversationId: 'c',
          vehicleId: 'vehicle:sim',
          role: AssistantRole.assistant,
          status: AssistantMessageStatus.completed,
          content: [
            for (var i = 1; i <= 8; i++)
              'جملة رقم $i من إجابة طويلة محاكاة للاختبار فقط لا غير.',
            '\n\nأوقف المركبة عند ارتفاع الحرارة.',
          ].join(' '),
        ),
        details: const [Text('SIM evidence')],
      ),
    ]),
  ));
  final renderer = all<AIAssistantResponseRenderer>().single;
  _say('assistant height=${(renderer.renderObject as RenderBox).size.height.round()} '
      'evidence hidden=${_widget<Text>() != null && !all<Text>().any((e) => (e.widget as Text).data == 'SIM evidence')}');
  _say('END');
}

Future<void> _tripScenario(AppController c, _SimulatedBle ble) async {
  Future<void> wait([int ms = 1200]) =>
      Future<void>.delayed(Duration(milliseconds: ms));
  final key = c.activeVehicleKey!;
  await wait(4000);
  _say('START trips=${c.tripLog.trips.map((t) => '${t.endReason.name}/'
      'route=${t.route?.pointCount}').toList()} consent=${c.tripRoutes.consent}');
  for (final old in c.tripLog.trips.take(1)) {
    final route = await c.tripRoutes.loadRoute(key, old.id);
    _say('persisted route points=${route.points.length}');
  }

  /// [seconds] of driving: fuel 65% -> 60%, 60 km/h, fuel rate 5 L/h.
  Future<void> drive(int seconds) async {
    for (var i = 0; i < seconds; i++) {
      c.tripLog.onLiveSample(LiveSample(at: DateTime.now().toUtc(), values: {
        HealthSensorKeys.rpm: 2000,
        HealthSensorKeys.speed: 60,
        HealthSensorKeys.fuelRate: 5,
        HealthSensorKeys.fuelLevel: 65 - 5 * i / seconds,
      }));
      final active = c.tripLog.activeTrip;
      if (active != null) {
        await c.tripRoutes.poll(vehicleId: key, tripId: active.id);
      }
      await wait(1000);
    }
  }

  await c.tripRoutes.setEnabled(true);
  c.tripLog.startTrip();
  await drive(45);
  final trip = (await c.tripLog.stopTrip())!;
  _say('TRIP km=${trip.distanceKm?.toStringAsFixed(2)} '
      'route=${trip.route?.pointCount} gaps=${trip.route?.gapCount} '
      'odo=${trip.odometerStartKm}->${trip.odometerEndKm?.toStringAsFixed(2)} '
      'fuel=${trip.fuelStartPct}->${trip.fuelEndPct} '
      'used=${trip.fuelUsedL?.toStringAsFixed(3)} gnss=${c.tripRoutes.gnss.status.name}');
  final nav = _previewKey.currentState!;
  for (final (locale, mode) in const [
    ('ar', ThemeMode.light),
    ('ar', ThemeMode.dark),
    ('en', ThemeMode.dark),
  ]) {
    nav.show(Locale(locale), mode);
    await wait();
    unawaited(openTripRoute(nav.navigatorContext!, trip));
    await wait(1800);
    _say('$locale ${mode.name} map=${_rect(const ValueKey('trip-route-paint'))} '
        'fit=${_rect(const ValueKey('fit-trip-route'))} '
        'info=${_rect(const ValueKey('page-info:tripRoute'))} '
        'start=${_widget<TripStartMarker>()?.at} end=${_widget<TripEndMarker>()?.at}');
    nav.home();
    await wait();
  }
  nav.show(const Locale('ar'), ThemeMode.light);
  await wait();
  unawaited(showTripDetails(nav.navigatorContext!, trip));
  await wait(1800);
  _say('details odometer=${_widget<TripOdometerSummaryCard>() != null} '
      'fuel=${_widget<TripFuelSummaryCard>() != null} '
      'routeButton=${_widget<FilledButton>(const ValueKey('view-trip-route'))?.onPressed != null}');
  nav.home();
  await wait();
  for (final (page, screen) in <(PageInfo, Widget)>[
    (PageInfo.trips, TripsScreen(controller: c.tripLog)),
    (PageInfo.liveData, const LiveDataScreen()),
    (PageInfo.reports, const ReportsCenterScreen()),
    (PageInfo.monitoring, const MonitoringSettingsScreen()),
  ]) {
    unawaited(Navigator.of(nav.navigatorContext!)
        .push(MaterialPageRoute<void>(builder: (_) => screen)));
    await wait();
    final button = ValueKey('page-info:${page.name}');
    final rect = _rect(button);
    unawaited(showPageInformation(nav.navigatorContext!, page));
    await wait();
    _say('page ${page.name} button=$rect '
        'sheet=${_widget<PageInformationSheet>()?.sections.length} sections');
    nav.home();
    await wait(800);
  }

  // Unplanned silence: nothing arrives any more. A blip must not end it.
  c.tripLog.startTrip();
  await drive(40);
  ble.emit(ObdConnectionStatus.reconnecting);
  await wait(20000);
  _say('20 s after dropout recording=${c.tripLog.isRecording}');
  await drive(6);
  final resumed = c.tripLog.activeTrip;
  _say('resumed same trip gaps=${resumed?.gapCount}');
  await wait(130000);
  final lost = c.tripLog.trips.first;
  _say('130 s after loss recording=${c.tripLog.isRecording} '
      'reason=${lost.endReason.name} ${lost.completeness.name} '
      'km=${lost.distanceKm?.toStringAsFixed(2)} route=${lost.route?.pointCount} '
      'odo=${c.maintenanceCenter.currentOdometer?.km.toStringAsFixed(2)}');
  _say('END trips=${c.tripLog.trips.length}');
}

Future<void> _odometerScenario(AppController c) async {
  const card = ValueKey('smart-welcome-back-card');
  const later = ValueKey('welcome-back-later');
  Future<void> wait([int ms = 1500]) =>
      Future<void>.delayed(Duration(milliseconds: ms));
  String km() {
    final o = c.maintenanceCenter.currentOdometer;
    return '${o?.km.toStringAsFixed(2)} ${o?.source.name}';
  }

  Future<void> away(Duration duration) async {
    final prefs = await SharedPreferences.getInstance();
    final old = DateTime.now().toUtc().subtract(duration);
    await prefs.setString(
        UserLastActiveTracker.lastActiveKey, old.toIso8601String());
    // ignore: invalid_use_of_visible_for_testing_member
    c.userActivity.debugReload();
    await c.userActivity.onForeground();
    await wait();
  }

  await wait(4000);
  _say('START odometer=${km()} trips=${c.tripLog.trips.length} '
      'card=${_rect(card)}');
  await away(const Duration(hours: 47));
  _say('after 47h card=${_rect(card)}');
  await away(const Duration(hours: 49));
  _say('after 49h card=${_rect(card)} texts=${_textsUnder(card)}');
  for (final (locale, mode) in const [
    ('en', ThemeMode.dark),
    ('en', ThemeMode.light),
    ('ar', ThemeMode.dark),
    ('ar', ThemeMode.light),
  ]) {
    _previewKey.currentState?.show(Locale(locale), mode);
    await wait();
    _say('$locale ${mode.name} card=${_rect(card)} later=${_rect(later)} '
        'texts=${_textsUnder(card)}');
  }
  _widget<TextButton>(later)?.onPressed?.call();
  await wait();
  _say('dismissed card=${_rect(card)} pending=${c.userActivity.pendingReturn}');
  await away(const Duration(days: 8));
  _say('after 8d texts=${_textsUnder(card)}');
  _widget<FilledButton>(const ValueKey('welcome-back-odometer'))
      ?.onPressed
      ?.call();
  await wait(2500);
  _say('odometer dialog=${_widget<AlertDialog>() != null} '
      'maintenance=${_widget<MaintenanceCenterScreen>() != null}');
  _previewKey.currentState?.home();
  await wait();

  // A 3 km simulated trip through the real recorder and trip log.
  final before = km();
  final started = c.tripLog.startTrip();
  final start = DateTime.now().toUtc();
  for (var s = 1; s <= 181; s += 5) {
    c.tripLog.onLiveSample(LiveSample(
        at: start.add(Duration(seconds: s)),
        values: const {
          HealthSensorKeys.rpm: 2000,
          HealthSensorKeys.speed: 60,
        }));
  }
  final trip = await c.tripLog.stopTrip();
  await wait();
  _say('trip started=$started km=${trip?.distanceKm?.toStringAsFixed(2)} '
      'odometer $before -> ${km()} sync=${c.odometerSyncState(c.activeVehicleKey).name}');
  if (trip != null) {
    for (var i = 0; i < 3; i++) {
      c.tripLog.onTripCompleted?.call(trip);
    }
  }
  await wait();
  _say('same trip x3 odometer=${km()} history='
      '${c.odometerSync.historyFor(c.activeVehicleKey).map((r) => r.cause.name).toList()}');
  final context = _previewKey.currentState?.navigatorContext;
  if (context != null && context.mounted) {
    unawaited(showOdometerUpdateHistory(context, c.activeVehicleKey!));
    await wait();
    _say('history sheet=${_widget<OdometerUpdateHistory>() != null}');
    _previewKey.currentState?.home();
  }
  await wait();
  _say('END odometer=${km()} card=${_rect(card)}');
}

class _PreviewApp extends StatefulWidget {
  const _PreviewApp({super.key, required this.ble});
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

  BuildContext? get navigatorContext => _navigator.currentContext;
  void home() => _navigator.currentState?.popUntil((r) => r.isFirst);
  void show(Locale locale, ThemeMode mode) => setState(() {
        _locale = locale;
        _mode = mode;
      });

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
