import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart'
    show BluetoothAdapterState;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../ble_obd_service.dart';
import '../data/account_storage.dart';
import '../data/garage_model_library.dart';
import '../data/garage_store.dart';
import '../data/health_record_repository.dart';
import '../data/local_health_repository.dart';
import '../data/remote_health_repository.dart';
import '../history_repository.dart';
import '../models/fleet.dart';
import '../services/drive_lock.dart';
import '../services/engine_idle_watch.dart';
import '../services/access_policy.dart';
import '../services/fleet_api.dart';
import '../services/fleet_telemetry_reporter.dart';
import '../services/manual_command_policy.dart';
import '../services/vehicle_claim_service.dart';
import 'ai_usage_controller.dart';
import 'auth_controller.dart';
import 'fleet_controller.dart';
import '../models.dart';
import '../models/ai_usage.dart';
import '../models/dtc_analysis.dart';
import '../models/dtc_analysis_context.dart';
import '../models/fault_insight.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_management.dart';
import '../obd_protocol.dart';
import '../services/body_signal_service.dart';
import '../services/dtc_analysis_service.dart';
import '../services/health_analysis_engine.dart';
import '../services/report_service.dart';
import '../services/vehicle_catalog.dart';
import '../services/vin_decoder.dart';
import '../services/vehicle_management_api.dart';
import '../vehicle_details_repository.dart';
import '../data/baseline_store.dart';
import '../data/pending_submission_queue.dart';
import '../models/backend_analysis.dart';
import '../services/health_backend_api.dart';
import '../services/multi_session_aggregator.dart';
import '../data/maintenance_plan_store.dart';
import '../data/odometer_ledger_store.dart';
import '../data/trip_route_storage.dart';
import '../data/trip_store.dart';
import '../models/diagnostic_scan.dart';
import '../models/live_sample.dart';
import '../models/live_value.dart';
import '../models/odometer.dart';
import '../models/odometer_ledger.dart';
import '../models/protocol_detection.dart';
import '../models/trip.dart';
import '../obd_pid_catalog.dart';
import '../models/baseline.dart';
import '../services/baseline_controller.dart';
import '../services/operating_condition.dart';
import '../services/diagnostic_scan_service.dart';
import '../services/local_alert_rules.dart';
import '../services/maintenance_center_controller.dart';
import '../services/maintenance_planner.dart' show MaintenanceDueSummary;
import '../services/notification_center.dart';
import '../services/odometer_synchronization_service.dart';
import '../services/street_tile_service.dart';
import '../services/freematics_gnss_service.dart';
import '../services/trip_gap_estimator.dart';
import '../services/trip_log_controller.dart';
import '../services/trip_route_tracking_service.dart';
import '../services/user_last_active_tracker.dart';
import '../services/welcome_back_message_service.dart';
import '../services/vehicle_assistant_controller.dart';
import '../data/vehicle_image_store.dart';
import '../data/vehicle_spec_store.dart';
import '../models/vehicle_specs.dart';
import '../models/monitoring.dart';
import '../models/vehicle_image.dart';
import '../models/vehicle_notification.dart';
import '../models/sensor_anomaly.dart';
import '../services/alert_dispatcher.dart';
import '../services/background_monitor_host.dart';
import '../services/dtc_change_detector.dart';
import '../services/dtc_classifier.dart';
import '../services/monitoring_settings.dart';
import '../services/sensor_anomaly_tracker.dart';
import '../services/sensor_reference.dart';
import '../services/system_notifier.dart';
import '../services/scan_comparison.dart';
import '../services/vehicle_image_processing.dart';
import '../services/vehicle_image_repository.dart';
import '../services/vehicle_monitor.dart';
import '../theme/app_theme_settings.dart';

part 'app_controller_monitoring.dart';
part 'app_controller_vehicle_deletion.dart';

/// خدمة تحليل الأكواد تغلق عميلها بعد كل طلب؛ عميل الحساب مشترك فلا يُغلق.
class _Unclosed extends http.BaseClient {
  _Unclosed(this._inner);
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request);

  @override
  void close() {}
}

/// نتيجة مسح الأكواد كما ظهرت بإعادة القراءة، لا كما ردّ الجهاز.
enum DtcClearOutcome {
  /// لا أكواد مخزّنة ولا معلّقة. قد تبقى أكواد دائمة: السيارة تزيلها بنفسها.
  cleared,

  /// ما زالت أكواد موجودة: رُفض المسح أو عاد العطل فوراً.
  stillPresent,

  /// أُرسل المسح وتعذرت القراءة بعده.
  unverified,
}

/// الحالة المشتركة للتطبيق: الاتصال، الفحص، البيانات الحية،
/// السجل، وإعدادات المظهر.
///
/// تُستمع إليها من الواجهات عبر InheritedNotifier (AppScope) —
/// منطق الاتصال والفك نفسه في [BleObdService] و[ObdParser]
/// لم يُغيَّر، فقط فُصل عن ملف الواجهة الأحادي.
class AppController extends ChangeNotifier {
  AppController({
    VehicleDetailsRepository? vehicleDetailsRepository,
    HealthRecordRepository? healthRepository,
    RemoteHealthRecordRepository? remoteHealthRepository,
    BleObdService? bleService,
    HealthBackendApi? healthBackendApi,
    SystemNotifier? systemNotifier,
    BackgroundMonitorHost? backgroundHost,
    MonitoringSettings? monitoringSettings,
    VehicleImageFileStore? vehicleImageFiles,
    VehicleSpecStore? vehicleSpecStore,
    GarageStore? garageStore,
    GarageModelLibrary? garageLibrary,
    VehicleCatalog? vehicleCatalog,
    VinDecoder? vinDecoder,
    UserLastActiveTracker? userActivity,
    TripRouteStorage? tripRouteStorage,
    StreetTileService? streetTiles,
    DtcAnalysisService? dtcAnalysisService,
    this.storage = const AccountStorage.device(),
    http.Client? apiClient,
    this.auth,
    this.monitorDtcInterval = const Duration(seconds: 60),
    this.monitorSensorInterval,
  })  : _healthBackendOverride = healthBackendApi,
        systemNotifier = systemNotifier ?? LocalSystemNotifier(),
        backgroundHost = backgroundHost ?? ForegroundServiceMonitorHost(),
        _apiClient = apiClient,
        monitoringSettings = monitoringSettings ??
            MonitoringSettings(preferencesLoader: storage.prefs),
        _vehicleImageFiles = vehicleImageFiles,
        _tripRouteStorage = tripRouteStorage,
        streetTiles =
            streetTiles ?? StreetTileService(preferencesLoader: storage.prefs),
        dtcAnalysisService = dtcAnalysisService ??
            DtcAnalysisService(
                endpoint: '${const HealthApiConfig().baseUrl}/analyze/dtc',
                clientFactory:
                    apiClient == null ? null : () => _Unclosed(apiClient)),
        vehicleSpecStore =
            vehicleSpecStore ?? VehicleSpecStore(preferences: storage.prefs),
        garageStore = garageStore ?? GarageStore(preferences: storage.prefs),
        _garageLibrary = garageLibrary,
        vehicleCatalog = vehicleCatalog ?? VehicleCatalog.shared,
        vinDecoder = vinDecoder ?? VinDecoder.shared,
        userActivity = userActivity ??
            UserLastActiveTracker(preferencesLoader: storage.prefs),
        vehicleDetailsRepository = vehicleDetailsRepository ??
            VehicleDetailsRepository(
                api: HttpVehicleManagementApi(
                    baseUrl: const HealthApiConfig().baseUrl,
                    client: apiClient)),
        healthRepository = healthRepository ??
            LocalHealthRecordRepository(preferencesLoader: storage.prefs),
        remoteHealthRepository = remoteHealthRepository ??
            RemoteHealthRecordRepository(client: apiClient),
        bleService = bleService ?? BleObdService();

  /// مكان بيانات هذا الحساب على الهاتف. المتحكم كله يُبنى لحساب واحد، ويُستبدل
  /// عند تبديله (`AccountHost`): لا حالة في الذاكرة تنتقل بين حسابين.
  final AccountStorage storage;

  /// الجلسة التي بُني لها هذا المتحكم. null = بلا حسابات (الاختبارات القائمة).
  final AuthController? auth;

  /// أساطيل هذا الحساب. null حين لا توجد جلسة.
  late final FleetController? fleet = switch (auth) {
    null => null,
    final auth => FleetController(
        api: FleetApi(healthBackend),
        account: () => storage.accountId == null ? null : auth.account,
        refreshAccount: auth.refreshAccount,
        preferences: storage.prefs,
      ),
  };

  /// متابعة سيارات الأسطول عن بعد، من هاتف السائق.
  late final FleetTelemetryReporter fleetTelemetry = FleetTelemetryReporter(
    send: FleetApi(healthBackend).sendTelemetry,
    preferences: storage.prefs,
  );

  /// يضيف رمز الحساب إلى طلبات الخادم. null = بلا حساب.
  final http.Client? _apiClient;

  final BleObdService bleService;
  late final HistoryRepository historyRepository =
      HistoryRepository(preferencesLoader: storage.prefs);
  final DtcAnalysisService dtcAnalysisService;
  final VehicleDetailsRepository vehicleDetailsRepository;

  /// مواصفات المركبات المسجّلة (الجيل، المحرك، الوقود...) — محلية أولاً.
  final VehicleSpecStore vehicleSpecStore;

  /// أبواب السيارة وأضواؤها كما تبثها (فيرموير 5.3.0). استقبال فقط.
  late final BodySignalService bodySignals = BodySignalService(
    send: (command) => bleService.sendCommand(
      command,
      timeout: const Duration(seconds: 8),
      priority: CommandPriority.normal,
    ),
    preferences: storage.prefs,
  );

  /// مظهر كل مركبة في المرآب الافتراضي — محلي فقط.
  final GarageStore garageStore;
  final GarageModelLibrary? _garageLibrary;

  /// مكتبة النماذج ثلاثية الأبعاد: المضمّنة، وفهرس الخادم (ومنه CarImagesAPI).
  ///
  /// الملفات تُنزَّل بعميل الجلسة نفسه: يضيف رمز الدخول لمضيف الخادم فقط
  /// (`/api/garage/files/…` يرفض الطلب بدونه)، ويطلب أي مضيف آخر بلا رمز.
  late final GarageModelLibrary garageLibrary = _garageLibrary ??
      GarageModelLibrary(
          remote: GarageModelRemote.enabled
              ? GarageModelRemote(
                  api: healthBackend,
                  clientFactory:
                      _apiClient == null ? null : () => _Unclosed(_apiClient))
              : null);

  /// كتالوج المركبات (الافتراضي المشترك؛ قابل للاستبدال في الاختبارات).
  final VehicleCatalog vehicleCatalog;

  /// فك ترميز VIN (محلي + NHTSA مع التخزين المؤقت).
  final VinDecoder vinDecoder;

  /// آخر نشاط فعلي للمستخدم (رسالة العودة بعد الغياب).
  final UserLastActiveTracker userActivity;
  final HealthRecordRepository healthRepository;
  final RemoteHealthRecordRepository remoteHealthRepository;
  final HealthAnalysisEngine healthEngine = const HealthAnalysisEngine();

  // ---- وحدات المواصفة الموسّعة (فحص شامل، تنبيهات، صيانة، رحلات، خط أساس) ----
  late final DiagnosticScanService scanService =
      DiagnosticScanService(bleService);
  late final NotificationCenter notificationCenter =
      NotificationCenter(preferencesLoader: storage.prefs);
  final LocalAlertRules alertRules = LocalAlertRules();

  /// الحدود الفعّالة لكل مركبة (ما ضبطه المستخدم ← الخادم ← العامة).
  late final LiveAlertEvaluator _liveAlerts = LiveAlertEvaluator(
    thresholdsFor: (vehicleId) =>
        monitoringSettings.thresholdsFor(vehicleId).$1,
    thresholdSourceFor: (vehicleId) =>
        monitoringSettings.thresholdsFor(vehicleId).$2.rangeSource,
  );

  // ---- المراقبة التلقائية والتنبيهات الذكية (انظر app_controller_monitoring) ----
  final SystemNotifier systemNotifier;
  final BackgroundMonitorHost backgroundHost;
  final MonitoringSettings monitoringSettings;
  final Duration monitorDtcInterval;

  /// فترة جمع ثابتة (للاختبارات)؛ null = متكيّفة ([liveRefreshInterval]).
  final Duration? monitorSensorInterval;
  late final VehicleMonitor monitor = VehicleMonitor(
    port: _ControllerMonitorPort(this),
    settings: monitoringSettings,
    dtcInterval: monitorDtcInterval,
    sensorInterval: monitorSensorInterval ?? const Duration(seconds: 5),
    sensorIntervalOf:
        monitorSensorInterval == null ? () => liveRefreshInterval : null,
    dtcIntervalOf: () => batterySaving && monitorDtcInterval < _idleDtcInterval
        ? _idleDtcInterval
        : monitorDtcInterval,
  );

  /// سجل شذوذ الحساسات ودورة حياته (يستهلك ناتج [_liveAlerts]).
  late final SensorAnomalyTracker anomalyTracker = SensorAnomalyTracker(
      preferencesLoader: storage.prefs, onSync: _enqueueAnomalySync);
  late final AlertDispatcher alertDispatcher = AlertDispatcher(
    center: notificationCenter,
    settings: monitoringSettings,
    notifier: systemNotifier,
    isForeground: () => !_appInBackground,
    onInAppAlert: _emitInAppAlert,
  );
  final VehicleImageFileStore? _vehicleImageFiles;
  final TripRouteStorage? _tripRouteStorage;

  /// خريطة الشوارع خلف مسار الرحلة (بموافقة منفصلة).
  final StreetTileService streetTiles;

  /// صور المركبات (المخصصة لها الأولوية على الافتراضية).
  late final VehicleImageRepository vehicleImages = VehicleImageRepository(
    files: _vehicleImageFiles ??
        AppSupportImageFileStore(baseDirectory: storage.directory),
    preferencesLoader: storage.prefs,
    remote: HealthApiVehicleImageRemote(healthBackend),
    onSyncNeeded: _enqueueVehicleImageSync,
  );
  final StreamController<VehicleNotification> _inAppAlerts =
      StreamController<VehicleNotification>.broadcast();
  final StreamController<String> _notificationOpenRequests =
      StreamController<String>.broadcast();
  final List<StreamSubscription<Object?>> _monitoringSubscriptions =
      <StreamSubscription<Object?>>[];
  bool _appInBackground = false;

  /// دورات جمع متتالية بلا أي قيمة من ECU (لكشف انقطاع التواصل).
  int _liveEmptyTicks = 0;
  bool? _ecuCommunicating;

  /// PIDs أعلنتها المركبة لكنها لا ترد: تُؤجَّل بدل طلبها مع كل دورة.
  final Map<int, int> _pidMisses = <int, int>{};
  final Map<int, DateTime> _pidRetryAt = <int, DateTime>{};
  DateTime? _liveDiscoveryRetryAt;
  DateTime? _lastDriftCheck;
  String? _pendingNotificationOpen;
  String? _backgroundText;
  DateTime? _backgroundDisconnectedSince;
  bool _notificationPermissionAsked = false;
  final Set<String> _thresholdsFetched = <String>{};
  final Set<String> _anomaliesFetched = <String>{};
  Timer? _preferencesSyncDebounce;
  String? _lastSyncedPreferences;
  String? _lastMonitorSignature;
  Timer? _backgroundGraceTimer;
  bool _backgroundSyncBusy = false;
  bool _backgroundSyncAgain = false;
  late final MaintenanceCenterController maintenanceCenter =
      MaintenanceCenterController(
    store: MaintenancePlanStore(preferencesLoader: storage.prefs),
    manualOdometerAllowed: () => can(FleetPermission.updateOdometer),
    // الخدمة المنجزة من خطة الصيانة تُسجَّل في سجل الصيانة الموجود نفسه
    // (MaintenanceRecord) — سجل صيانة واحد بلا نسخة ثانية.
    onServiceLogged: (item, km, at, notes) async {
      final record = await addMaintenanceRecord(
        type: MaintenanceType.maintenance,
        title: item.title,
        performedAt: at,
        odometerKm: km,
        notes: notes,
      );
      if (record == null) {
        throw HealthRepositoryException(
            _healthError ?? 'تعذر إضافة الخدمة إلى سجل الصيانة.');
      }
    },
  );
  late final TripLogController tripLog = TripLogController(
    store: TripStore(preferencesLoader: storage.prefs),
    // قرار المالك (2026-12-16): كل رحلة ومسارها يُسجَّلان تلقائياً دائماً.
    alwaysAutoRecord: true,
    odometerLookup: (vehicleId) =>
        maintenanceCenter.vehicleId == vehicleId && !maintenanceCenter.loading
            ? maintenanceCenter.currentOdometer
            : null,
    fuelTypeLookup: (vehicleId) => vehicleId == _activeVehicleKey
        ? _vehicleDetails?.specs?.fuelType?.code
        : null,
    isDeviceConnected: () => connected,
    readInterval: () => liveRefreshInterval,
    // الفحص والأوامر اليدوية تحجب القراءات الحية مؤقتاً.
    isSilenceExcused: () =>
        connected &&
        (_busy ||
            _comprehensiveScanning ||
            _healthScanning ||
            _detectionActionBusy),
  )
    ..onTripCompleted = _onTripCompleted
    ..onFinalizing = _attachTripRoute
    ..onTripDeleted = _onTripDeletedByUser;

  /// مسار الرحلة من GNSS جهاز Freematics (تلقائي مع كل رحلة).
  late final TripRouteTrackingService tripRoutes = TripRouteTrackingService(
    alwaysOn: true,
    storage: _tripRouteStorage ??
        FileTripRouteStorage(
            baseDirectory: storage.directory, cipher: storage.cipher),
    preferencesLoader: storage.prefs,
    gnss: FreematicsGNSSService(
      send: (command) => bleService.sendCommand(command,
          timeout: const Duration(seconds: 2), priority: CommandPriority.low),
    ),
  );

  /// يضيف مسافات الرحلات المنتهية إلى عداد المركبة (مرة واحدة لكل رحلة) في
  /// سجل العداد نفسه داخل [maintenanceCenter].
  late final OdometerSynchronizationService odometerSync =
      OdometerSynchronizationService(
    store: OdometerLedgerStore(preferencesLoader: storage.prefs),
    maintenance: maintenanceCenter,
    onSubmit: (vehicleId, submissionId, reading) => _enqueueSubmission(
      id: submissionId,
      kind: PendingSubmissionKind.odometer,
      vehicleId: vehicleId,
      payload: reading.toJson(),
    ),
  );
  OdometerReading? _lastEcuOdometerSubmitted;
  final Map<String, DateTime> _odometerPulledAt = <String, DateTime>{};
  late BaselineController baseline = _createBaselineController();

  // ---- تكامل الخادم: عميل الواجهات الجديدة + صندوق الإرسال المؤجل ----
  /// عميل خادم محقون (للاختبارات)؛ null = العميل الافتراضي.
  final HealthBackendApi? _healthBackendOverride;
  late final HealthBackendApi healthBackend =
      _healthBackendOverride ?? HealthBackendApi(client: _apiClient);

  /// المساعد الذكي للمركبة: محادثات مستقلة لكل مركبة مسجّلة (عبر الخادم).
  late final VehicleAssistantController assistant =
      VehicleAssistantController(api: healthBackend)
        ..onMessageSettled = _onAiMessageSettled;

  /// المساعد نفسه بموضوع آخر: أسطول كامل. محادثاته منفصلة عن محادثات المركبة.
  late final VehicleAssistantController fleetAssistant =
      VehicleAssistantController(api: healthBackend)
        ..onScopeLost = (() => unawaited(auth?.refreshAccount()))
        ..onMessageSettled = _onAiMessageSettled;

  /// رصيد الذكاء الاصطناعي اليومي لهذا الحساب.
  late final AiUsageController aiUsage = AiUsageController(
    api: healthBackend,
    enabled: () =>
        !_disposed && storage.accountId != null && auth?.signedIn == true,
  );

  void _onAiMessageSettled(bool failed) =>
      failed ? unawaited(aiUsage.refresh()) : aiUsage.used();

  /// سيارات سُجّلت قبل الحساب ووافق المستخدم على ربطها به.
  late final VehicleClaimService vehicleClaims = VehicleClaimService(
    preferences: storage.prefs,
    register: (claim) async => (await vehicleDetailsRepository.register(
      name: claim.name,
      vin: claim.vin,
      vinSource: 'manual',
      make: claim.make,
      model: claim.model,
      year: claim.year,
    ))
        .id,
  );
  late final PendingSubmissionQueue outbox =
      PendingSubmissionQueue(preferencesLoader: storage.prefs);
  Timer? _outboxTimer;
  Timer? _maintenancePlanDebounce;

  StreamSubscription<List<DiscoveredObdDevice>>? _scanSubscription;
  StreamSubscription<ObdConnectionStatus>? _statusSubscription;
  StreamSubscription<String>? _debugLogSubscription;
  StreamSubscription<void>? _infoSubscription;
  Timer? _debugNotifyTimer;

  // ---- وضع العرض (فاتح/داكن/النظام) — محفوظ محلياً ----
  static const String _themekey = 'app_theme_mode_v1';
  ThemeMode _themeMode = ThemeMode.dark;
  ThemeMode get themeMode => _themeMode;

  // ---- ألوان التطبيق التي اختارها المستخدم — محفوظة محلياً ----
  // لا واجهة خادم لتفضيلات الواجهة ولا حسابات مستخدمين: لا مزامنة.
  static const String _themeColorsKey = 'app_theme_colors_v1';
  AppThemeSettings _themeSettings = AppThemeSettings.original;
  AppThemeSettings get themeSettings => _themeSettings;

  // ---- تفضيلات الحركة والاهتزاز (واجهة فقط) — محفوظة محلياً ----
  static const String _reduceMotionKey = 'ui_reduce_motion_v1';
  static const String _hapticsKey = 'ui_haptics_v1';
  bool _reduceMotion = false;
  bool _hapticsEnabled = true;

  /// اختيار المستخدم «تقليل الحركة» داخل التطبيق (إضافة لإعداد النظام).
  bool get reduceMotion => _reduceMotion;

  /// اهتزاز لمسي خفيف عند التفاعلات المهمة.
  bool get hapticsEnabled => _hapticsEnabled;

  /// سرعة الحركة التي تُعدّ عندها المركبة متحركة (km/h).
  static const num motionSpeedThreshold = 5;

  /// المركبة تتحرك فعلاً: آخر سرعة مقروءة حديثة (غير قديمة) ≥ 5 km/h.
  /// لا يُستنتج من بيانات قديمة أو مفقودة — عندها تُعدّ غير معروفة (false).
  bool get vehicleInMotion => (liveSpeed ?? 0) >= motionSpeedThreshold;

  late final DriveLock _driveLock = DriveLock(
    staleAfter: liveStaleAfter,
    onChanged: () {
      if (!_disposed) notifyListeners();
    },
  );

  /// أوقف الكتابة وبسّط العرض: السيارة تتحرك (أو توقفت قبل ثوانٍ) والمستخدم
  /// لم يؤكد أنه راكب.
  bool get driveLocked => _driveLock.moving && !passengerMode;

  /// أكّد المستخدم أنه راكب، في هذه الرحلة وهذه المركبة فقط.
  bool get passengerMode => _driveLock.isPassenger(vehicleDetails?.id);

  void setPassengerMode(bool value) => _driveLock.setPassenger(value,
      vehicleId: vehicleDetails?.id, tripId: tripLog.activeTrip?.id);

  Future<void> setReduceMotion(bool value) async {
    if (value == _reduceMotion) return;
    _reduceMotion = value;
    notifyListeners();
    final prefs = await storage.prefs();
    await prefs.setBool(_reduceMotionKey, value);
  }

  Future<void> setHapticsEnabled(bool value) async {
    if (value == _hapticsEnabled) return;
    _hapticsEnabled = value;
    notifyListeners();
    final prefs = await storage.prefs();
    await prefs.setBool(_hapticsKey, value);
  }

  // ---- معلومات المركبة (الماركة/الموديل/سنة الصنع) — محفوظة محلياً ----
  static const String _vehicleMakeKey = 'vehicle_make_v1';
  static const String _vehicleModelKey = 'vehicle_model_v1';
  static const String _vehicleYearKey = 'vehicle_year_v1';

  /// أصغر سنة مدعومة: ما قبل 1996 (OBD-I) لا يدعم الفحص (انظر [VehicleCatalog]).
  static const int minObdYear = VehicleCatalog.minSupportedYear;

  String? _vehicleMake;
  String? _vehicleModel;
  int? _vehicleYear;

  String? get vehicleMake => _vehicleMake;
  String? get vehicleModel => _vehicleModel;
  int? get vehicleYear => _vehicleYear;

  /// هل اختار المستخدم مركبة كاملة (ماركة + موديل + سنة)؟
  bool get hasVehicleSelection =>
      _vehicleMake != null && _vehicleModel != null && _vehicleYear != null;

  /// وصف المركبة المختارة (مثل "1980 Toyota Corolla") أو null.
  String? get vehicleLabel =>
      hasVehicleSelection ? '$_vehicleYear $_vehicleMake $_vehicleModel' : null;

  /// هل المركبة المختارة (إن وُجدت) من سنوات لا تدعم OBD-II؟
  /// عندئذ تُمنع كل الأوامر والفحوصات حتى يغيّر الاختيار.
  bool get vehicleUnsupported =>
      hasVehicleSelection && _vehicleYear! < minObdYear;

  /// تحديث اختيار المركبة: تغيير الماركة يعيد ضبط الموديل.
  /// القيم غير المتغيّرة تبقى كما هي، ويُحفظ الاختيار محلياً.
  Future<void> setVehicle({
    String? make,
    String? model,
    int? year,
  }) async {
    if (make != null && make != _vehicleMake) {
      _vehicleMake = make;
      // قوائم الموديلات تتبع الماركة — إعادة الضبط إجبارية.
      _vehicleModel = null;
    }
    if (model != null) _vehicleModel = model;
    if (year != null) _vehicleYear = year;
    notifyListeners();

    await _persistVehicle();
  }

  /// مسح اختيار المركبة (يعيد السماح بكل الأوامر.
  Future<void> clearVehicle() async {
    _vehicleMake = null;
    _vehicleModel = null;
    _vehicleYear = null;
    notifyListeners();

    await _persistVehicle();
  }

  Future<void> _persistVehicle() async {
    final prefs = await storage.prefs();
    if (_vehicleMake == null) {
      await prefs.remove(_vehicleMakeKey);
      await prefs.remove(_vehicleModelKey);
      await prefs.remove(_vehicleYearKey);
      return;
    }
    await prefs.setString(_vehicleMakeKey, _vehicleMake!);
    if (_vehicleModel != null) {
      await prefs.setString(_vehicleModelKey, _vehicleModel!);
    }
    if (_vehicleYear != null) {
      await prefs.setInt(_vehicleYearKey, _vehicleYear!);
    }
  }

  // ---- تفاصيل المركبة (اسم المركبة + رقم الهيكل VIN) — على الباك إند ----
  // لا تخزين محلي: التسجيل عبر `POST /api/vehicles/` والبحث عبر
  // `GET /api/vehicles/search/` (انظر VehicleDetailsRepository).

  VehicleDetailsRecord? _vehicleDetails;
  VehicleDetailsRecord? get vehicleDetails => _vehicleDetails;

  bool _vehicleDetailsSaving = false;
  bool get vehicleDetailsSaving => _vehicleDetailsSaving;

  String? _vehicleDetailsError;
  String? get vehicleDetailsError => _vehicleDetailsError;

  /// رفض الخادم آخر تسجيل لأن الحساب بلغ حد السيارات.
  bool _vehicleLimitReached = false;
  bool get vehicleLimitReached => _vehicleLimitReached;

  /// اختيار مركبة من نتائج البحث كمركبة حالية (دون إعادة تسجيلها).
  ///
  /// [viewOnly]: من قائمة الأسطول. عرض المركبة لا يعني أن الجهاز موصول بها.
  void selectVehicle(Vehicle vehicle, {bool viewOnly = false}) {
    if (accessTo(vehicle.id).blocked) {
      _vehicleDetailsError = permissionDenied;
      notifyListeners();
      return;
    }
    _viewOnly = viewOnly;
    _stopLive();
    _switchRegisteredHealthIdentity(vehicle.id);
    _dtcCodes = <String>[];
    _freezeFrameCodes = <String>[];
    _scannedDtcs = <ScannedDtc>[];
    _freezeFrames = <FreezeFrameRecord>[];
    _lastScanResult = null;
    _hasReadDtc = false;
    _lastScanCompletedAt = null;
    _resetDtcAnalysis();
    _vehicleDetails = VehicleDetailsRecord(
      id: vehicle.id,
      name: vehicle.vehicleName,
      vin: vehicle.vin,
      vinSource: 'search',
      createdAt: vehicle.createdAt,
      make: vehicle.make,
      model: vehicle.model,
      year: vehicle.year,
      // المحفوظة محلياً (قد تكون أحدث تصحيح للمستخدم) ثم ما يعيده الخادم.
      specs: vehicleSpecStore.specsFor(vehicle.id) ?? vehicle.specs,
    );
    _vehicleDetailsError = null;
    notifyListeners();
    log('VEHICLE DETAILS: تم اختيار المركبة "${vehicle.vehicleName}" '
        '(VIN=${vehicle.vin}) من نتائج البحث');
    _onActiveVehicleChanged();
    unawaited(_syncHealthIdentity(allowDefault: _healthLoaded));
    if (_healthLoaded) unawaited(loadHealthData());
  }

  /// تسجيل تفاصيل المركبة في قاعدة بيانات الباك إند.
  ///
  /// يعيد السجل بعد حفظه في الخادم، أو null عند فشل التحقق
  /// (اسم فارغ أو VIN غير صالح) أو فشل الطلب. تُحفظ رسالة الفشل
  /// في [vehicleDetailsError] لعرضها في الواجهة.
  ///
  /// [vinSource]: "device" إن كان رقم الهيكل مقروءاً من الجهاز،
  /// أو "manual" إن أدخله المستخدم يدوياً.
  Future<VehicleDetailsRecord?> saveVehicleDetails({
    required String name,
    required String vin,
    required String vinSource,
    String? make,
    String? model,
    int? year,
    VehicleSpecs? specs,
    bool selectAfterSave = true,
  }) async {
    final trimmedName = name.trim();
    final trimmedVin = VehicleVin.normalize(vin);

    if (trimmedName.isEmpty) {
      _vehicleDetailsError = 'اسم المركبة مطلوب.';
      notifyListeners();
      return null;
    }
    if (!VehicleVin.isValid(trimmedVin)) {
      _vehicleDetailsError = 'رقم الهيكل (VIN) يجب أن يكون 17 محرفاً '
          'صالحاً — حروف وأرقام دون I/O/Q.';
      notifyListeners();
      return null;
    }

    _vehicleDetailsSaving = true;
    _vehicleDetailsError = null;
    _vehicleLimitReached = false;
    notifyListeners();
    try {
      var record = await vehicleDetailsRepository.register(
        name: trimmedName,
        vin: trimmedVin,
        vinSource: vinSource == 'device' ? 'device' : 'manual',
        make: make,
        model: model,
        year: year,
      );
      // المواصفات الموسّعة: محلياً أولاً ثم مزامنة مؤجلة. فشلها لا يُفشل
      // التسجيل الذي اكتمل على الخادم.
      if (specs != null && record.id.trim().isNotEmpty) {
        final stamped = specs.copyWith(updatedAt: DateTime.now().toUtc());
        await vehicleSpecStore.save(record.id, stamped);
        record = record.withSpecs(stamped);
        _enqueueVehicleSpecsSync(record.id, stamped);
      }
      if (selectAfterSave) {
        _stopLive();
        _switchRegisteredHealthIdentity(record.id);
        _dtcCodes = <String>[];
        _freezeFrameCodes = <String>[];
        _scannedDtcs = <ScannedDtc>[];
        _freezeFrames = <FreezeFrameRecord>[];
        _lastScanResult = null;
        _hasReadDtc = false;
        _lastScanCompletedAt = null;
        _resetDtcAnalysis();
        _viewOnly = false;
        _vehicleDetails = record;
        log('VEHICLE DETAILS: تم تسجيل المركبة "$trimmedName" '
            '(VIN=$trimmedVin، id=${record.id}) في قاعدة البيانات');
        _onActiveVehicleChanged();
        unawaited(_syncHealthIdentity(allowDefault: _healthLoaded));
        if (_healthLoaded) unawaited(loadHealthData());
      }
      return record;
    } on VehicleApiException catch (error) {
      _vehicleDetailsError = error.message;
      _vehicleLimitReached = error.code == 'VEHICLE_LIMIT_REACHED';
      log('VEHICLE DETAILS: فشل تسجيل المركبة: ${error.message}');
      return null;
    } catch (error) {
      _vehicleDetailsError = 'تعذر تسجيل المركبة: $error';
      log('VEHICLE DETAILS: فشل تسجيل المركبة: $error');
      return null;
    } finally {
      _vehicleDetailsSaving = false;
      notifyListeners();
    }
  }

  /// تعديل مواصفات المركبة النشطة (الجيل، المحرك، الوقود...) بعد تسجيلها.
  ///
  /// الماركة/الموديل/السنة واسم المركبة وVIN تبقى كما سجّلها الخادم؛ تُحفظ
  /// المواصفات محلياً فوراً وتُرسل للخادم عبر صندوق الإرسال المؤجل.
  Future<bool> updateVehicleSpecs(VehicleSpecs specs) async {
    final details = _vehicleDetails;
    if (details == null || details.id.trim().isEmpty) return false;
    if (!_allowed(FleetPermission.editVehicle)) return false;
    final stamped = specs.copyWith(updatedAt: DateTime.now().toUtc());
    final saved = await vehicleSpecStore.save(details.id, stamped);
    if (_vehicleDetails?.id != details.id) return saved;
    _vehicleDetails = details.withSpecs(stamped);
    notifyListeners();
    unawaited(_persistSelectedVehicle(_vehicleDetails!));
    _enqueueVehicleSpecsSync(details.id, stamped);
    log('VEHICLE SPECS: حُدّثت مواصفات "${details.name}"');
    return saved;
  }

  void _enqueueVehicleSpecsSync(String vehicleId, VehicleSpecs specs) {
    final id = vehicleId.trim();
    if (id.isEmpty) return;
    unawaited(_enqueueSubmission(
      id: 'vehicle-specs:$id',
      kind: PendingSubmissionKind.vehicleSpecs,
      vehicleId: 'vehicle:$id',
      payload: specs.toJson(),
    ));
  }

  /// إرسال المواصفات عبر خدمة إدارة المركبات مع تحويل أخطائها إلى تصنيف
  /// صندوق الإرسال (404/405/501 = نقطة نهاية غير منشورة ← تأجيل لا حذف).
  Future<void> _sendVehicleSpecs(PendingSubmission item) async {
    try {
      await vehicleDetailsRepository.pushSpecs(item.vehicleId, item.payload);
    } on VehicleApiException catch (error) {
      final status = error.statusCode;
      final HealthApiErrorKind kind;
      if (status == 404 || status == 405 || status == 501) {
        kind = HealthApiErrorKind.endpointUnavailable;
      } else if (status == 400 || status == 409 || status == 422) {
        kind = HealthApiErrorKind.validation;
      } else if (status == null) {
        kind = HealthApiErrorKind.network;
      } else {
        kind = HealthApiErrorKind.server;
      }
      throw HealthApiException(error.message,
          kind: kind, statusCode: status, code: error.code);
    }
  }

  /// بعد تحميل المواصفات المحلية: إرفاقها بالمركبة النشطة إن غابت.
  Future<void> _loadVehicleSpecs() async {
    await vehicleSpecStore.load();
    final details = _vehicleDetails;
    if (details == null || details.specs != null) return;
    final specs = vehicleSpecStore.specsFor(details.id);
    if (specs == null) return;
    _vehicleDetails = details.withSpecs(specs);
    notifyListeners();
  }

  /// مسارات حُفظت قبل التشفير. فشلها يُعاد في التشغيل التالي.
  Future<void> _protectRoutes() async {
    final routes = tripRoutes.storage;
    if (routes is! FileTripRouteStorage) return;
    try {
      final prefs = await storage.prefs();
      if (prefs.getBool(AccountStorage.routesProtectedKey) ?? false) return;
      if (await routes.protectExisting()) {
        await prefs.setBool(AccountStorage.routesProtectedKey, true);
      }
    } on Exception catch (error) {
      debugPrint('AppController: routes not protected (${error.runtimeType})');
    }
  }

  Future<void> loadPreferences() async {
    unawaited(_loadVehicleSpecs());
    unawaited(garageStore.load());
    unawaited(_protectRoutes());
    final prefs = await storage.prefs();
    final saved = prefs.getString(_themekey);
    if (saved == 'light') {
      _themeMode = ThemeMode.light;
    } else if (saved == 'system') {
      _themeMode = ThemeMode.system;
    } else if (saved == 'dark') {
      _themeMode = ThemeMode.dark;
    }
    // `get` لا `getString`: نوع مخزّن خاطئ لا يوقف الإقلاع.
    _themeSettings = AppThemeSettings.decode(prefs.get(_themeColorsKey));
    _loadVehicleView(prefs);
    _reduceMotion = prefs.getBool(_reduceMotionKey) ?? false;
    _hapticsEnabled = prefs.getBool(_hapticsKey) ?? true;

    // استعادة اختيار المركبة المحفوظ (الاختيار الناقص يُستعاد جزئياً).
    final make = prefs.getString(_vehicleMakeKey);
    final model = prefs.getString(_vehicleModelKey);
    final year = prefs.getInt(_vehicleYearKey);
    if (make != null &&
        model != null &&
        year != null &&
        VehicleCatalog.modelsFor(make).contains(model)) {
      _vehicleMake = make;
      _vehicleModel = model;
      _vehicleYear = year;
    } else if (make != null && year != null) {
      // موديل محفوظ بلا ماركة صالحة (قائمة متغيّرة) — استعادة بلا موديل
      // ليختار المستخدم الموديل من جديد دون فقد الماركة والسنة.
      _vehicleMake = make;
      _vehicleModel = null;
      _vehicleYear = year;
    } else if (make != null) {
      // اختيار ماركة فقط (بلا موديل/سنة) كان محفوظاً — يُستعاد كما هو
      // بدل فقدانه كلياً عند إقلاع جديد.
      _vehicleMake = make;
      _vehicleModel = null;
      _vehicleYear = null;
    }
    notifyListeners();
  }

  // ---- عرض السيارة ثلاثي الأبعاد — تفضيلات على هذا الهاتف فقط ----
  static const String _vehiclePaintKey = 'vehicle_paint_v1';
  final Map<String, Color> _vehiclePaints = <String, Color>{};

  /// لون السيارة الذي اختاره المستخدم، null إن لم يختر.
  Color? vehiclePaint(String vehicleId) => _vehiclePaints[vehicleId.trim()];

  Future<void> setVehiclePaint(String vehicleId, Color color) async {
    final id = vehicleId.trim();
    if (id.isEmpty || _vehiclePaints[id] == color) return;
    _vehiclePaints[id] = color;
    notifyListeners();
    final prefs = await storage.prefs();
    await prefs.setString(
        _vehiclePaintKey,
        jsonEncode(<String, String>{
          for (final MapEntry(:key, :value) in _vehiclePaints.entries)
            key: ThemeColorMath.toHex(value),
        }));
  }

  void _loadVehicleView(SharedPreferences prefs) {
    final raw = prefs.get(_vehiclePaintKey);
    if (raw is! String) return;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return;
      for (final MapEntry(:key, :value) in map.entries) {
        final color = ThemeColorMath.tryParseHex(value);
        if (color != null) _vehiclePaints['$key'] = color;
      }
    } on FormatException {
      // قيمة تالفة: اللون الافتراضي حتى يختار من جديد.
    }
  }

  /// يطبّق وضع العرض والألوان معاً بإشعار واحد (شاشة «المظهر والتخصيص»)، ثم
  /// يحفظهما.
  Future<void> applyAppearance({
    required ThemeMode mode,
    required AppThemeSettings settings,
  }) async {
    final colorsChanged = settings != _themeSettings;
    _themeSettings = settings;
    if (mode != _themeMode) {
      // يحفظ الوضع ويُشعر بعده؛ الإشعار أدناه يطبّقه فوراً مع الألوان.
      unawaited(setThemeMode(mode));
    }
    notifyListeners();
    if (!colorsChanged) return;
    final prefs = await storage.prefs();
    if (settings == AppThemeSettings.original) {
      await prefs.remove(_themeColorsKey);
    } else {
      await prefs.setString(_themeColorsKey, settings.encode());
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    final prefs = await storage.prefs();
    final String value;
    switch (mode) {
      case ThemeMode.light:
        value = 'light';
        break;
      case ThemeMode.dark:
        value = 'dark';
        break;
      case ThemeMode.system:
        value = 'system';
        break;
    }
    await prefs.setString(_themekey, value);
    notifyListeners();
  }

  // ---- الاتصال ----
  ObdConnectionStatus _status = ObdConnectionStatus.disconnected;
  ObdConnectionStatus get status => _status;
  bool get connected => _status == ObdConnectionStatus.connected;

  bool get _connected => connected;
  bool get vinMismatch =>
      _vin != null &&
      _hasRegisteredVehicle &&
      VehicleVin.normalize(_vin!) != VehicleVin.normalize(_vehicleDetails!.vin);

  bool get canDiagnose =>
      connected &&
      _hasRegisteredVehicle &&
      !vehicleUnsupported &&
      !vinMismatch &&
      !viewOnly;

  // ---- صلاحيات الحساب على المركبة المختارة ----

  AccessPolicy accessTo(String? vehicleId) =>
      fleet?.accessTo(vehicleId) ?? const AccessPolicy.unrestricted();

  AccessPolicy get access => accessTo(_vehicleDetails?.id);

  bool can(FleetPermission permission) => access.can(permission);

  static const String permissionDenied =
      'لا تملك صلاحية هذه العملية على هذه المركبة. اطلبها من مالك الأسطول.';

  bool _allowed(FleetPermission permission) {
    if (can(permission)) return true;
    _error = permissionDenied;
    notifyListeners();
    return false;
  }

  /// تغيّر الحساب أو صلاحياته: مركبة أُلغي الوصول إليها تُغلق فوراً.
  void _onAccountChanged() {
    final fleet = this.fleet;
    if (_disposed || fleet == null) return;
    unawaited(fleet.onAccountChanged());
    if (_vehicleDetails != null && access.blocked) deselectVehicle();
    // محادثات أسطول خرج منه المستخدم لا تبقى على الهاتف.
    final scope = fleetAssistant.vehicleId;
    if (scope != null &&
        !fleet.memberships.any((m) =>
            'fleet:${m.fleetId}' == scope &&
            m.can(FleetPermission.useAssistant) &&
            m.can(FleetPermission.viewStatistics))) {
      fleetAssistant.setVehicle(null);
    }
    notifyListeners();
  }

  /// يغلق المركبة الحالية: تتوقف قراءاتها وتختفي بياناتها من الشاشات.
  void deselectVehicle() {
    _stopLive();
    _viewOnly = false;
    _vehicleDetails = null;
    _dtcCodes = <String>[];
    _freezeFrameCodes = <String>[];
    _scannedDtcs = <ScannedDtc>[];
    _freezeFrames = <FreezeFrameRecord>[];
    _lastScanResult = null;
    _hasReadDtc = false;
    _lastScanCompletedAt = null;
    _resetDtcAnalysis();
    unawaited(_forgetSelectedVehicle());
    notifyListeners();
    _onActiveVehicleChanged();
    unawaited(_syncHealthIdentity());
  }

  /// مركبات حُذفت في هذه الجلسة: لا يُضاف شيء باسمها إلى صندوق الإرسال.
  final Set<String> _deletedVehicles = <String>{};

  Future<void> _forgetSelectedVehicle() async {
    try {
      await (await storage.prefs()).remove(_selectedVehicleKey);
    } catch (error) {
      log('VEHICLE: تعذر نسيان المركبة المختارة: $error');
    }
  }

  // ---- عرض مركبة دون أن يكون الجهاز فيها ----

  static const String _viewOnlyKey = 'vehicle_view_only_v1';
  bool _viewOnly = false;

  /// فُتحت المركبة من قائمة الأسطول ولم يتأكد أن الجهاز المتصل موصول بها. لا
  /// تُنسب إليها أي قراءة حتى يطابق رقم الهيكل أو يؤكد المستخدم.
  bool get viewOnly =>
      (_viewOnly || _deviceMayHaveMoved) &&
      !(_vin != null &&
          _vehicleDetails != null &&
          VehicleVin.normalize(_vin!) ==
              VehicleVin.normalize(_vehicleDetails!.vin));

  /// أكد المستخدم أن الجهاز موصول بالمركبة المعروضة.
  Future<void> confirmDeviceInVehicle() async {
    _viewOnly = false;
    final confirmed = _deviceMayHaveMoved;
    _deviceMayHaveMoved = false;
    notifyListeners();
    await (await storage.prefs()).remove(_viewOnlyKey);
    await _associateDeviceWithVehicle(vinOptional: confirmed);
    _refreshMonitoring();
  }

  // ---- التحقق من السيارة الموصول بها الجهاز ----
  //
  // الجهاز ينتقل بين السيارات: رقم الهيكل يُقرأ مرة لكل اتصال ويُنسى عند
  // انقطاعه، ولا تُنسب قراءة إلى المركبة المختارة أثناء قراءته.

  Future<void>? _vinCheck;

  /// أجابت السيارة ولا توفر رقم هيكلها: لا يُعاد السؤال في هذا الاتصال.
  bool _vinUnavailable = false;

  /// يزيد مع كل انقطاع: رد اتصال سابق لا يخص الاتصال الحالي.
  int _linkEpoch = 0;

  /// كان الجهاز يقرأ رقم هيكل هذه المركبة، والسيارة الموصول بها الآن تجيب
  /// بلا رقم: قد تكون سيارة أخرى، والمستخدم وحده يعرف.
  bool _deviceMayHaveMoved = false;
  bool get deviceMayHaveMoved => _deviceMayHaveMoved;

  static const String _vinMismatchMessage =
      'رقم الهيكل المقروء من السيارة لا يطابق المركبة المختارة. اختر المركبة '
      'الصحيحة قبل متابعة الفحص.';

  void _forgetCarVin() {
    _linkEpoch++;
    _vin = null;
    _vinCheck = null;
    _vinUnavailable = false;
    _deviceMayHaveMoved = false;
  }

  bool get _vinCheckDue =>
      connected &&
      _hasRegisteredVehicle &&
      !vehicleUnsupported &&
      _vin == null &&
      !_vinUnavailable;

  /// يقرأ رقم هيكل السيارة إن لم يُعرف بعد في هذا الاتصال. لا يمر بحارس
  /// التشخيص لأن الحارس نفسه يعتمد عليه.
  ///
  /// [carAnswers]: وصلت قيم من السيارة الآن، فغياب الرقم يعني أنها لا توفره.
  Future<void> _checkVin({bool carAnswers = false}) {
    final running = _vinCheck;
    if (running != null) return running;
    if (!_vinCheckDue) return Future<void>.value();
    late final Future<void> check;
    check = _runVinCheck(carAnswers).whenComplete(() {
      if (!identical(_vinCheck, check)) return;
      _vinCheck = null;
      notifyListeners();
      _refreshMonitoring();
    });
    return _vinCheck = check;
  }

  Future<void> _runVinCheck(bool carAnswers) async {
    final epoch = _linkEpoch;
    bool stale() => _disposed || epoch != _linkEpoch;
    try {
      if (bleService.identifying) await bleService.identified;
      if (stale()) return;
      final read = await _readCarVin(() => stale());
      if (stale()) return;
      if (read.vin != null) {
        _vin = read.vin;
        if (vinMismatch) {
          log('VIN: السيارة الموصول بها الجهاز ليست المركبة المختارة');
          _stopLive();
          _error = _vinMismatchMessage;
        }
        return;
      }
      _vinUnavailable = carAnswers || read.carAnswered;
      // v1 يعيد نسخة قُرئت عند إقلاعه: غيابها ليس دليلاً على سيارة أخرى.
      if (!_vinUnavailable || !firmwareV2) return;
      final id = _vehicleDetails?.id;
      final linked = await _linkedVehicle();
      if (stale() || id == null || _vehicleDetails?.id != id) return;
      _deviceMayHaveMoved = linked?['id'] == id && linked?['vinRead'] == true;
      if (_deviceMayHaveMoved) _stopLive();
    } catch (error) {
      log('VIN: تعذر التحقق من السيارة: $error');
    }
  }

  /// رقم الهيكل كما تعيده السيارة. رقم يخالف المركبة المختارة لا يُعتمد إلا
  /// إن تكرر، حتى لا يمنع رد تالف واحد الفحص.
  Future<({String? vin, bool carAnswered})> _readCarVin(
      bool Function() stale) async {
    const direct = 'OBD 0902';
    final expected = VehicleVin.normalize(_vehicleDetails?.vin ?? '');

    Future<String?> ask(String command) async {
      if (stale()) return null;
      try {
        final reply = await bleService.sendCommand(command,
            timeout: const Duration(seconds: 6));
        return ObdParser.isError(reply) ? null : reply;
      } catch (_) {
        return null;
      }
    }

    Future<String?> read(String command) async {
      final reply = await ask(command);
      if (reply == null) return null;
      try {
        final vin = VehicleVin.normalize((command == direct
                ? ObdParser.parseVin(reply)
                : ObdParser.parsePlainVin(reply)) ??
            '');
        return VehicleVin.isValid(vin) ? vin : null;
      } catch (_) {
        return null;
      }
    }

    final seen = <String>{};
    for (final command in firmwareV2
        ? const <String>[ObdCommands.vin, direct, direct, ObdCommands.vin]
        : const <String>[ObdCommands.vin, ObdCommands.vin]) {
      final vin = await read(command);
      if (vin == null) {
        // لا رقم من أي طريق: لا يُعاد السؤال قبل معرفة هل تجيب السيارة.
        if (seen.isEmpty && (command == direct || !firmwareV2)) break;
        continue;
      }
      if (vin == expected || !seen.add(vin)) {
        return (vin: vin, carAnswered: true);
      }
    }
    if (seen.isNotEmpty) return (vin: null, carAnswered: false);

    final alive = await ask(firmwareV2 ? 'OBD 0100' : '0100\r');
    if (alive == null ||
        !alive.replaceAll(RegExp(r'\s'), '').contains('4100')) {
      return (vin: null, carAnswered: false);
    }
    // السيارة تجيب: محاولة أخيرة قبل اعتبار الرقم غير متاح.
    final last = await read(firmwareV2 ? direct : ObdCommands.vin);
    if (last == null) return (vin: null, carAnswered: true);
    return (vin: last == expected ? last : null, carAnswered: false);
  }

  /// ينتظر معرفة إصدار الجهاز والسيارة الموصول بها إن كان الاتصال قد بدأ
  /// للتو. false = انقطع أو تغيّرت المركبة أو لم تطابق، والسبب في [error].
  Future<bool> _firmwareIdentified() async {
    if (!bleService.identifying && _vinCheck == null && !_vinCheckDue) {
      return true;
    }
    final vehicle = _vehicleDetails?.id;
    final wasBusy = _busy;
    _busy = true;
    notifyListeners();
    await bleService.identified;
    await _checkVin();
    if (!wasBusy) _busy = false;
    if (_disposed) return false;
    notifyListeners();
    return _guardDiagnostics() && _vehicleDetails?.id == vehicle;
  }

  bool _guardDiagnostics() {
    if (canDiagnose) return true;
    _error = !connected
        ? 'اتصل بجهاز التشخيص أولاً.'
        : !_hasRegisteredVehicle
            ? 'اختر مركبة مسجّلة أولاً.'
            : vinMismatch
                ? 'رقم الهيكل المقروء لا يطابق المركبة المختارة. اختر المركبة الصحيحة قبل متابعة الفحص.'
                : viewOnly
                    ? viewOnlyReason
                    : 'المركبة المختارة غير مدعومة للفحص.';
    notifyListeners();
    return false;
  }

  List<DiscoveredObdDevice> _devices = <DiscoveredObdDevice>[];
  List<DiscoveredObdDevice> get devices => List.unmodifiable(_devices);

  final List<String> _debugLogs = <String>[];
  List<String> get debugLogs => List.unmodifiable(_debugLogs);

  /// يتغيّر مع السجل الفني وحده: رسائله غزيرة ولا تخص بقية الشاشات.
  Listenable get debugLogChanges => _debugLogChanges;
  final ValueNotifier<int> _debugLogChanges = ValueNotifier<int>(0);

  bool _busy = false;
  bool get busy => _busy;

  String? _error;
  String? get error => _error;

  void clearError() {
    _error = null;
    notifyListeners();
  }

  void clearDebugLogs() {
    _debugLogs.clear();
    _debugLogChanges.value++;
  }

  void log(String message) {
    // إظهار رسائل مستوى التعليمة في سجل BLE داخل التطبيق
    // (مشاهدة الأدوات الفنية في شاشة الإعدادات).
    bleService.appLog(message);
  }

  // ---- الفحص والأعطال ----
  List<String> _dtcCodes = <String>[];
  List<String> get dtcCodes => List.unmodifiable(_dtcCodes);

  bool _hasReadDtc = false;
  bool get hasReadDtc => _hasReadDtc;

  // ---- تقرير التشخيص (PDF) ----
  // أكواد إطار التجميد من آخر قراءة ناجحة لأمر "02" (إن وُجدت).
  List<String> _freezeFrameCodes = <String>[];
  List<String> get freezeFrameCodes => List.unmodifiable(_freezeFrameCodes);

  // آخر حالة MIL/جاهزية I/M مقروءة من "0101" (تحديث لطيف بعد كل فحص).
  MilStatus? _lastMilStatus;
  MilStatus? _reportMilStatus;
  MilStatus? get lastMilStatus => _lastMilStatus;

  // طابع زمني لآخر فحص DTC ناجح (لمصدر "تاريخ الفحص" في التقرير).
  DateTime? _lastScanCompletedAt;
  DateTime? get lastScanCompletedAt => _lastScanCompletedAt;
  Map<String, String> _lastScanLiveMetrics = const {};

  bool _reportGenerating = false;
  bool get reportGenerating => _reportGenerating;

  String? _reportError;
  String? get reportError => _reportError;
  bool get reportAnalysisIncomplete => _dtcCodes.any((code) {
        final fault = _dtcAnalysis?.faultForCode(code);
        return fault == null || fault.failed;
      });

  // ---- تحليل أكواد الأعطال عبر /api/analyze/dtc ----
  DtcAnalysisResult? _dtcAnalysis;
  DtcAnalysisResult? get dtcAnalysis => _dtcAnalysis;

  bool _dtcAnalysisLoading = false;
  bool get dtcAnalysisLoading => _dtcAnalysisLoading;

  // مهمة التحليل الجارية حالياً — ينتظرها توليد التقرير
  // لضمان إدراج نتيجة الخادم في المستند.
  Future<void>? _dtcAnalysisJob;
  String? _dtcAnalysisJobSignature;

  // بصمة أدلة [_dtcAnalysis] (لتجنب طلبات مكررة بلا تغيّر).
  String? _dtcAnalysisSignature;

  // ترتيب الطلبات: نتيجة طلب أقدم لا تستبدل نتيجة أحدث.
  int _dtcAnalysisSeq = 0;

  String? _dtcAnalysisError;
  String? get dtcAnalysisError => _dtcAnalysisError;

  /// رفض [dtcAnalysisError] قد يكون سببه حد الذكاء الاصطناعي.
  AiRefusal? _dtcAnalysisRefusal;
  AiRefusal? get dtcAnalysisRefusal => _dtcAnalysisRefusal;

  /// وقت آخر فحص ناجح لأكواد الأعطال (وضع 03 أو إطار التجميد).
  /// المطابقة على بادئة العنوان "قراءة أكواد" كي لا تُحتسب عمليات
  /// المسح (عناوينها "مسح أكواد ...") ولا الأوامر اليدوية كفحوصات.
  DateTime? get lastDtcScanTime => _history
      .where((r) => r.title.contains('قراءة أكواد') && r.success)
      .map((r) => r.createdAt)
      .fold<DateTime?>(null, (a, b) => a == null ? b : (b.isAfter(a) ? b : a));

  String _lastResponse = '';
  String get lastResponse => _lastResponse;

  String? _vin;
  String? get vin => _vin;

  Map<int, PidReading> _readings = <int, PidReading>{};
  List<PidReading> get readings {
    final values = _readings.values.toList()
      ..sort((a, b) => a.pid.compareTo(b.pid));
    return List.unmodifiable(values);
  }

  /// آخر قراءة PID مفكوكة (لعرض معناها في ورقة نتيجة الأوامر اليدوية).
  PidReading? _lastPidReading;
  PidReading? get lastPidReading => _lastPidReading;

  // ---- البيانات الحية: مجمّع مركزي واحد يبدأ تلقائياً بعد التواصل مع ECU ----
  // الجدولة يتولاها [monitor] (لا مؤقت خاص بالشاشة)؛ [_liveEnabled] = الجمع
  // نشط الآن.
  bool _liveEnabled = false;
  bool get liveEnabled => _liveEnabled;
  bool _liveFetching = false;
  bool get liveFetching => _liveFetching;
  num? _liveRpm;
  num? get liveRpm => _liveRpm;
  num? _liveSpeed;
  num? get liveSpeed => _liveSpeed;
  num? _liveCoolant;
  num? get liveCoolant => _liveCoolant;
  double? _liveBattery;
  double? get liveBattery => _liveBattery;
  DateTime? _liveLastUpdate;
  DateTime? get liveLastUpdate => _liveLastUpdate;

  // ---- تعديل الوقود (STFT 0106 / LTFT 0107) — قراءة عند ضغط الزر ----
  num? _liveStft;
  num? get liveStft => _liveStft;
  num? _liveLtft;
  num? get liveLtft => _liveLtft;

  // ---- السجل ----
  List<InspectionRecord> _history = <InspectionRecord>[];
  List<InspectionRecord> get history => List.unmodifiable(_history);
  bool _historyLoading = true;
  bool get historyLoading => _historyLoading;

  String? _historyError;

  /// فشل تحميل السجل المحلي (null = لا خطأ). بدونه كان مؤشر التحميل يبقى
  /// ظاهراً للأبد عند فشل القراءة.
  String? get historyError => _historyError;

  Future<void> loadHistory() async {
    try {
      final records = await historyRepository.load();
      _history = records;
      _historyError = null;
    } catch (error) {
      _historyError = 'تعذر تحميل السجل المحفوظ على الجهاز: $error';
    } finally {
      _historyLoading = false;
      notifyListeners();
    }
  }

  Future<void> clearHistory() async {
    await historyRepository.clear();
    _history = <InspectionRecord>[];
    notifyListeners();
  }

  Future<void> _saveRecord({
    required String title,
    required String result,
    required bool success,
    String rawResponse = '',
  }) async {
    final record = InspectionRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      createdAt: DateTime.now(),
      title: title,
      result: result,
      success: success,
      rawResponse: rawResponse,
    );
    await historyRepository.save(record);
    _history = [record, ..._history].take(100).toList();
    notifyListeners();
  }

  // ============================================================
  // الإقلاع والتنظيف
  // ============================================================

  bool _started = false;

  /// انتهت محاولة استعادة آخر مركبة (نجحت أو لا).
  bool _vehicleRestoreDone = false;

  void startServices() {
    if (_started) return;
    _started = true;
    auth?.addListener(_onAccountChanged);
    unawaited(fleet?.load());
    unawaited(fleetTelemetry.load());

    _scanSubscription = bleService.scanResults.listen((devices) {
      _devices = devices;
      notifyListeners();
    });
    _statusSubscription = bleService.status.listen((status) {
      final previous = _status;
      _status = status;
      notifyListeners();
      // انقطاع الاتصال يوقف قسم البيانات الحية تلقائياً (لا مثمن للطلب).
      if (status != ObdConnectionStatus.connected) {
        _forgetCarVin();
        _stopLive();
        bodySignals.onDisconnected();
        if (previous == ObdConnectionStatus.connected) {
          // قرار المالك (2026-12-16): انقطاع الجهاز يُنهي الرحلة فوراً، مقصوداً
          // كان أو مفاجئاً. إن عاد الاتصال والمحرك يعمل بدأت رحلة جديدة.
          unawaited(tripLog.onConnectionLost(_userRequestedDisconnect
              ? TripEndReason.deviceDisconnected
              : TripEndReason.connectionLost));
          // تنبيه فقط للانقطاع غير المقصود (ليس عند ضغط المستخدم "فصل").
          final alert = alertRules.deviceDisconnected(
            _healthVehicleId,
            _lastConnectedDeviceName,
            unexpected: !_userRequestedDisconnect,
          );
          if (alert != null) unawaited(notificationCenter.post(alert));
        }
      } else {
        _userRequestedDisconnect = false;
        tripLog.onDeviceConnected();
        tripRoutes.gnss.reset();
        _lastConnectedDeviceName = connectedDeviceName;
        unawaited(_autoAssociateVehicle());
      }
      _refreshMonitoring();
    });
    _infoSubscription =
        bleService.infoChanges.listen((_) => _onDeviceInfoChanged());
    maintenanceCenter.addListener(_onMaintenanceChanged);
    odometerSync.start();
    unawaited(tripRoutes.load());
    unawaited(streetTiles.load());
    unawaited(notificationCenter.load());
    _startMonitoringServices();
    unawaited(outbox.load().then((_) => syncPendingSubmissions()));
    _outboxTimer = Timer.periodic(
        const Duration(minutes: 5), (_) => unawaited(syncPendingSubmissions()));
    unawaited(_loadLiveFavorites());
    unawaited(_restoreLastVehicle().whenComplete(() {
      _vehicleRestoreDone = true;
      notifyListeners();
      if (_healthAfterRestore && !_healthLoaded) unawaited(loadHealthData());
    }));
    _debugLogSubscription = bleService.debugLogs.listen((message) {
      _debugLogs.add(message);
      // الاحتفاظ بآخر 200 رسالة فقط
      if (_debugLogs.length > 200) {
        _debugLogs.removeAt(0);
      }
      // تجميع الإشعارات: كل رسالة سجل BLE (واردة بغزارة أثناء كل رد)
      // لا تستدعي إعادة بناء كامل للتطبيق — تُجمَّع الرسائل خلال نافذة
      // قصيرة في إشعار واحد.
      _debugNotifyTimer ??= Timer(const Duration(milliseconds: 300), () {
        _debugNotifyTimer = null;
        _debugLogChanges.value++;
      });
    });

    unawaited(_requestRequiredPermissions().then((_) => _autoReconnect()));
  }

  Future<void> _requestRequiredPermissions() async {
    try {
      await bleService.requestPermissions();
    } catch (error) {
      _error = 'يجب منح الأذونات لاكتشاف الأجهزة: $error';
      notifyListeners();
    }
  }

  bool _disposed = false;

  /// المهام غير المنتظرة (تحليل، تحديث MIL...) قد تنتهي بعد إغلاق
  /// المتحكم؛ عندها لا يُرسل أي إشعار بدل رمي استثناء.
  @override
  void notifyListeners() {
    if (_disposed) return;
    bodySignals.setVehicle(_activeVehicleKey);
    super.notifyListeners();
  }

  /// قبل تبديل الحساب: الرحلة الجارية وما لم يُكتب بعد يُحفظان للحساب الذي
  /// سجّلهما.
  Future<void> prepareToClose() async {
    _userRequestedDisconnect = true;
    _stopLive();
    try {
      await tripLog.onConnectionLost(TripEndReason.deviceDisconnected);
      await Future.wait([
        tripLog.flush(),
        tripRoutes.flush(),
        baseline.flush(),
        flushHealthReadings(),
      ]);
    } on Exception catch (error) {
      log('ACCOUNT: تعذر حفظ بعض البيانات قبل الإغلاق: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _driveLock.dispose();
    auth?.removeListener(_onAccountChanged);
    fleet?.dispose();
    fleetTelemetry.dispose();
    _scanSubscription?.cancel();
    _statusSubscription?.cancel();
    _debugLogSubscription?.cancel();
    _debugNotifyTimer?.cancel();
    _debugLogChanges.dispose();
    _infoSubscription?.cancel();
    bodySignals.dispose();
    _outboxTimer?.cancel();
    _maintenancePlanDebounce?.cancel();
    _disposeMonitoringServices();
    _multiAnalysisPollCancelled = true;
    outbox.dispose();
    assistant.dispose();
    fleetAssistant.dispose();
    aiUsage.dispose();
    vehicleClaims.dispose();
    healthBackend.close();
    maintenanceCenter.removeListener(_onMaintenanceChanged);
    odometerSync.dispose();
    userActivity.dispose();
    unawaited(baseline.flush());
    maintenanceCenter.dispose();
    tripLog.dispose();
    tripRoutes.dispose();
    streetTiles.dispose();
    baseline.dispose();
    notificationCenter.dispose();
    bleService.dispose();
    vehicleDetailsRepository.dispose();
    healthRepository.dispose();
    if (!identical(healthRepository, remoteHealthRepository)) {
      remoteHealthRepository.dispose();
    }
    super.dispose();
  }

  // ============================================================
  // الاتصال: بحث / ربط / فصل
  // ============================================================

  Future<void> scan() async {
    _error = null;
    notifyListeners();
    try {
      await bleService.scan();
    } catch (error) {
      _error = 'تعذر البحث عن الأجهزة: $error';
      notifyListeners();
    }
  }

  /// سحب الشاشة الرئيسية: يحدّث بيانات المركبة وحالة الجهاز المتصل، ولا يبحث
  /// عن أجهزة. ما يتأخر يكمل في الخلفية دون أن يُبقي المؤشر ظاهراً.
  Future<void> refreshHome() => Future.wait<void>([
        loadHealthData(showLoading: false),
        refreshBackendNotifications(),
        refreshRemoteHealthScore(),
        if (connected) refreshDeviceStatus(),
      ]).timeout(const Duration(seconds: 8), onTimeout: () => const <void>[]);

  Future<void> connect(DiscoveredObdDevice item) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      await bleService.connect(item.device);
      // فحص أول تلقائي للقراءة فقط بعد نجاح الاتصال (مرة لكل هوية).
      unawaited(_maybeRunFirstConnectionScan());
    } catch (error) {
      _error = 'فشل الاتصال أو اكتشاف خصائص الجهاز: $error';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    _userRequestedDisconnect = true;
    await flushHealthReadings();
    await bleService.disconnect();
    _forgetCarVin();
  }

  String get statusLabel {
    switch (_status) {
      case ObdConnectionStatus.scanning:
        return 'جارٍ البحث...';
      case ObdConnectionStatus.connecting:
        return 'جارٍ الاتصال...';
      case ObdConnectionStatus.reconnecting:
        return 'جارٍ إعادة الاتصال...';
      case ObdConnectionStatus.connected:
        return 'متصل بالجهاز';
      case ObdConnectionStatus.error:
        return 'خطأ بالاتصال';
      case ObdConnectionStatus.disconnected:
        return 'غير متصل';
    }
  }

  String get connectedDeviceName {
    final device = bleService.connectedDevice;
    if (device == null) return '';
    final name = device.platformName;
    return name.isEmpty ? device.remoteId.toString() : name;
  }

  // ============================================================
  // تنفيذ الأوامر (عام — للفحص السريع والمنفذ اليدوي)
  // ============================================================

  /// إرسال أمر عبر BLE مع تسجيل السجل وتفويض/تحليل الرد.
  /// يعيد الرد الخام أو null عند الفشل.
  Future<String?> executeCommand(
    String title,
    String command, {
    Duration? timeout,
  }) async {
    // حارس الدعم: المركبة المختارة من سنوات ما قبل OBD-II (قبل 1996)
    // لا تُرسل إليها أوامر إطلاقاً — اتصال الجهاز وحده متاح.
    if (vehicleUnsupported) {
      _error = 'المركبة غير مدعومة: $vehicleLabel (سيارات ما قبل '
          '$minObdYear تستخدم نظام تشخيص أقدم OBD-I لا يقرؤه الجهاز). تم '
          'منع إرسال الأوامر — اختر مركبة من سنة $minObdYear فأحدث من قسم '
          '«معلومات المركبة».';
      notifyListeners();
      return null;
    }

    if (!_connected) {
      _error = 'اتصل بجهاز BLE أولاً.';
      notifyListeners();
      return null;
    }

    // إرسال أمر BLE أحادي (لا يتزامن مع غيره) — انتظر انتهاء دورة
    // القراءة الحية كي لا يفشل أمر المستخدم بخطأ "يوجد أمر آخر قيد
    // التنفيذ". _liveTick يفحص _busy فيتوقف أثناء هذا الأمر، فلا يوجد
    // حلقة انتظار إلا هنا.
    var waited = Duration.zero;
    while (_liveFetching && waited < const Duration(seconds: 15)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      waited += const Duration(milliseconds: 100);
    }
    await _vinCheck;

    if (!_guardDiagnostics()) return null;
    final activeId = _vehicleDetails!.id;

    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final response = await bleService.sendCommand(
        command,
        timeout: timeout ?? const Duration(seconds: 30),
      );
      if (!canDiagnose || _vehicleDetails?.id != activeId) {
        throw StateError('انقطع الاتصال أو تغيّرت المركبة أثناء العملية.');
      }
      _lastResponse = response.trim();
      // نجاح الأمر يمسح خطأ الأمر السابق — لعرض نتيجة ناضجة بلا تضليل.
      _error = null;
      notifyListeners();

      await _saveRecord(
        title: title,
        result: response.trim().isEmpty ? 'لم يصل رد' : response.trim(),
        success: !ObdParser.isError(response),
        rawResponse: response,
      );
      return response;
    } catch (error) {
      _error = '$title: $error';
      notifyListeners();
      return null;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<PidReading?> readPid(int pid, String title) async {
    log('READ PID START: $pid');
    final response = await executeCommand(title, ObdCommands.readPid(pid));
    log('READ PID RESPONSE: ${response ?? "NULL"}');
    if (response == null) return null;

    log('PID: 0x${pid.toRadixString(16).toUpperCase()}');
    log('PID raw response: ${response.trim()}');

    try {
      final reading = ObdParser.parsePid(
        pid: pid,
        response: response,
      );
      log('PID parsed value: ${reading.value} ${reading.unit}');
      _lastPidReading = reading;
      _readings = {..._readings, pid: reading};
      notifyListeners();
      return reading;
    } catch (error) {
      log('PID parsing error: $error');
      _error = '$error';
      notifyListeners();
      return null;
    }
  }

  Future<String?> readBattery() async {
    final response = await executeCommand(
      'قراءة جهد البطارية',
      ObdCommands.battery,
      timeout: const Duration(seconds: 30),
    );
    if (response == null) return null;

    final voltage = double.tryParse(response.trim());
    if (voltage == null) {
      _error = 'تعذرت قراءة جهد البطارية: $response';
      notifyListeners();
      return null;
    }
    _error = null;
    notifyListeners();
    return response.trim();
  }

  /// سبب فشل آخر قراءة مفردة من المركبة ([readVinForRegistration] أو
  /// [readOdometerFromVehicle])، أو null بعد النجاح. للواجهة فقط: تختار
  /// منه رسالة مفهومة بدل "تعذرت القراءة" العامة.
  ObdErrorKind? _vehicleReadError;
  ObdErrorKind? get lastVehicleReadError => _vehicleReadError;

  /// قراءة مفردة قصيرة من المركبة خارج الفحص والبث الحي: ترفض التداخل مع
  /// عملية أخرى، وتُسقط النتيجة إن انقطع البلوتوث أثناءها.
  Future<T?> _quickVehicleRead<T>(
      Future<({T? value, ObdErrorKind? error})> Function() read) async {
    _vehicleReadError = null;
    if (!connected) {
      _vehicleReadError = ObdErrorKind.bluetoothConnection;
      return null;
    }
    // الجمع الحي المستمر لا يجعل القراءة "مشغولة": طابور BLE يسلسل الأوامر
    // ويقدّم أوامر المستخدم على طلبات الجمع منخفضة الأولوية.
    if (_busy || _healthScanning) {
      _vehicleReadError = ObdErrorKind.busy;
      return null;
    }
    _busy = true;
    notifyListeners();
    try {
      if (bleService.identifying) await bleService.identified;
      final result = await read();
      if (!connected) {
        _vehicleReadError = ObdErrorKind.bluetoothConnection;
        return null;
      }
      if (result.value == null) {
        _vehicleReadError = result.error ?? ObdErrorKind.invalidResponse;
      }
      return result.value;
    } on TimeoutException {
      _vehicleReadError = ObdErrorKind.timeout;
      return null;
    } on ObdProtocolException catch (error) {
      _vehicleReadError = error.kind;
      return null;
    } catch (_) {
      _vehicleReadError = ObdErrorKind.deviceCommunication;
      return null;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// قراءة رقم الهيكل (VIN) — يعيد الرقم عند النجاح.
  /// قراءة VIN فقط قبل التسجيل، دون تغيير المركبة النشطة أو تسجيل فحص.
  ///
  /// أولاً أمر "VIN" (النسخة المخزّنة في الجهاز)، ثم — في فيرموير v2 —
  /// طلب 0902 من ECU مباشرة: الجهاز لا يقرأ VIN إلا إن اتصل بالمركبة عند
  /// إقلاعه، فيعيد "N/A" إن شُغّل المفتاح بعد ذلك. سبب الفشل في
  /// [lastVehicleReadError].
  Future<String?> readVinForRegistration() =>
      _quickVehicleRead<String>(() async {
        final response = await bleService.sendCommand(ObdCommands.vin,
            timeout: const Duration(seconds: 30));
        if (!ObdParser.isError(response)) {
          String? value;
          try {
            value = ObdParser.parsePlainVin(response) ??
                ObdParser.parseVin(response);
          } catch (_) {}
          final normalized = VehicleVin.normalize(value ?? '');
          if (VehicleVin.isValid(normalized)) {
            return (value: normalized, error: null);
          }
        }
        var error = ObdResponseClassifier.classify(response) ??
            ObdErrorKind.invalidResponse;
        if (connected &&
            (bleService.firmwareInfo?.supportsObdPassthrough ?? false)) {
          final ecu = await scanService.readVinFromEcu();
          final normalized = VehicleVin.normalize(ecu.vin ?? '');
          if (VehicleVin.isValid(normalized)) {
            return (value: normalized, error: null);
          }
          error = ecu.error ?? ObdErrorKind.invalidResponse;
        } else if (error == ObdErrorKind.unsupportedPid) {
          // "N/A" من فيرموير لا يملك طلب 0902 المباشر: الجهاز لم يحفظ
          // الرقم، وليس بالضرورة أن السيارة لا توفره.
          error = ObdErrorKind.firmwareCompatibility;
        }
        return (value: null, error: error);
      });

  /// قراءة عداد المسافة من ECU (PID 01A6) دون تسجيلها. يعيد الكيلومترات
  /// أو null، وسبب الفشل في [lastVehicleReadError] (غالباً
  /// [ObdErrorKind.unsupportedPid]: المركبة لا توفر العداد عبر OBD).
  Future<double?> readOdometerFromVehicle() =>
      _quickVehicleRead<double>(() async {
        final result = await scanService.readOdometer();
        return (value: result.km, error: result.error);
      });

  /// تسجيل قراءة عداد لمركبة مسجّلة بمعرّف الخادم [vehicleRecordId]
  /// (ولو لم تكن المركبة النشطة)، وإضافتها إلى صندوق الإرسال للخادم.
  Future<bool> recordVehicleOdometer(
      String vehicleRecordId, OdometerReading reading) async {
    final id = vehicleRecordId.trim();
    if (id.isEmpty) return false;
    if (!accessTo(id).can(FleetPermission.updateOdometer)) return false;
    final vehicleId = 'vehicle:$id';
    final ok = await maintenanceCenter.recordOdometerFor(vehicleId, reading);
    if (ok) {
      _enqueueOdometer(reading, vehicleId: vehicleId);
      unawaited(odometerSync.reconcile(vehicleId));
    }
    return ok;
  }

  Future<String?> readVin() async {
    // فيرموير Freematics (telelogger) يرد على أمر "VIN" نصاً مباشرة.
    // أمر "0902" القياسي غير مدعوم في هذا الفيرموير ويُجاب بـ "ERROR".
    final response = await executeCommand(
      'قراءة رقم الهيكل ',
      ObdCommands.vin,
      timeout: const Duration(seconds: 30),
    );
    if (response == null) return null;
    try {
      // أولاً: التحليل النصي المباشر المسند من فيرموير Freematics
      // ثم صيغة OBD-II القياسية 49 02 01 (لتوافق أي جسر ELM327 أولي).
      final vin =
          ObdParser.parsePlainVin(response) ?? ObdParser.parseVin(response);
      if (vin.isNotEmpty) {
        _vin = vin;
        if (vinMismatch) {
          _stopLive();
          _error = _vinMismatchMessage;
          notifyListeners();
          return null;
        }
        notifyListeners();
        unawaited(_syncHealthIdentity(allowDefault: _healthLoaded));
        return vin;
      }
      _error = 'تعذر استخراج رقم الهيكل من الرد: ${response.trim()}';
      notifyListeners();
      return null;
    } catch (error) {
      _error = '$error';
      notifyListeners();
      return null;
    }
  }

  /// قراءة أكواد الأعطال بأمر "03" القياسي ثم "DTCS?" (فيرموير مرقّع).
  /// يعيد الرد الخام عند النجاح (للعرض في ورقة النتيجة) أو null.
  ///
  /// الرد يُفكّ محلياً بـ [ObdParser.parseDtc] قبل أي عرض أو إرسال:
  /// الفيرموير المُرقّع يرد بصيغة بايتية قياسية "43 <عدد> <أزواج>"
  /// (مثال: "43 02 01 08 01 09" → P0108، P0109)، وأي جسر ELM قد يرد
  /// نصاً حرفياً ("P0128, P0420") — parseDtc يدعم الصيغتين معاً.
  /// تُرسَل الأكواد المفكوكة فقط إلى `POST /api/analyze/dtc` (لا الرموز
  /// الخام مثل "43"/"02" التي تفشل في مخطط خدمة التحليل) — على نمط
  /// [readDtcFreezeFrame] أدناه.
  Future<String?> readDtc() async {
    if (!_requireRegisteredVehicleForDiagnostics()) return null;
    if (!_allowed(FleetPermission.readDtc)) return null;
    if (!await _firmwareIdentified()) return null;
    final sessionVehicle = _vehicleDetails!;
    // فيرموير v2: قراءة 03/07/0A مع نسب الأكواد إلى ECU.
    if (firmwareV2) return _readDtcV2(sessionVehicle);
    final stopwatch = Stopwatch()..start();
    log('DTC FLOW: ================= <start> =================');

    _resetDtcAnalysis();
    notifyListeners();

    Future<String?> attempt(String label, String command) async {
      log('DTC FLOW: قبل الإرسال — "$label" عبر خاصية الكتابة FFE1 '
          '(الحالة: $_status، الجهاز: ${bleService.connectedDevice != null ? 'موجود' : 'مفقود'})');
      final response = await executeCommand('قراءة أكواد الأعطال', command);
      log('DTC FLOW: بعد الاستقبال — "$label" استغرق '
          '${stopwatch.elapsedMilliseconds}ms، الرد الخام: ${response ?? "NULL"}');
      stopwatch.reset();
      if (response == null) {
        final errorText = _error ?? '';
        final failedStage = errorText.contains('لم يصل رد')
            ? 'الاستقبال (FFE2)'
            : 'الإرسال (FFE1)';
        log('DTC FLOW: فشل "$label" في مرحلة $failedStage — التفاصيل: $errorText');
      }
      return response;
    }

    var response = await attempt('03', ObdCommands.readDtc);

    var codes =
        response == null ? const <String>[] : ObdParser.parseDtc(response);

    if (response == null || ObdParser.isError(response)) {
      if (_vehicleDetails?.id != sessionVehicle.id) return null;
      if (response != null) {
        log('DTC FLOW: رد "03" = "${response.trim()}" خطأ — إعادة '
            'المحاولة بأمر "DTCS?" (فيرموير مرقّع).');
      } else {
        log('لا رد على "03"؛ إعادة المحاولة بأمر "DTCS?" (فيرموير مرقّع).');
      }
      response = await attempt('DTCS?', ObdCommands.readDtcCached);
      codes =
          response == null ? const <String>[] : ObdParser.parseDtc(response);
    }

    if (response == null) {
      log('DTC FLOW: ================= <end: فشل> ==================');
      return null;
    }
    if (_vehicleDetails?.id != sessionVehicle.id || vinMismatch) return null;

    // الجسر ردّ بخطأ على الأمرين "03" و"DTCS?" معاً؛ نتعامل مع الرد
    // الخاطئ صراحة بدل إظهار "لا توجد أكواد".
    if (ObdParser.isError(response)) {
      final trimmed = response.trim();
      log('DTC FLOW: الأمران "03" و"DTCS?" ردّا معاً بخطأ: "$trimmed" '
          '— السبب يقينياً فيرموير غير مرقّع لا يدعم قراءة الأكواد عبر BLE.');
      _dtcCodes = <String>[];
      _hasReadDtc = false;
      _resetDtcAnalysis();
      _error = 'قراءة أكواد الأعطال: ردّ الجهاز "$trimmed" على الأمرين '
          '"03" و"DTCS?" معاً. تم التحقق من الإرسال (FFE1) والاستقبال '
          '(FFE2) وسجلا طبيعيان — المشكلة في الفيرموير نفسه: الفيرموير '
          'لا يدعم قراءة أكواد الأعطال عبر BLE. الحل: تحميل رقعة '
          'firmware_patch/telelogger_dtc.patch على الجهاز.';
      notifyListeners();
      log('DTC FLOW: ================= <end: ERROR> ==================');
      return null;
    }

    // فكّ محلي ثم توجيه: الأكواد المفكوكة (P/C/B/U...) تُعرض في شاشة
    // الأعطال وتُرسل إلى `POST /api/analyze/dtc` — لا تُرسل الرموز
    // الخام مثل "43"/"02" لأنها تفشل في مخطط خدمة التحليل.
    log('DTC FLOW: أكواد مفكوكة محلياً بـ parseDtc: $codes؛ '
        'إرسالها إلى /api/analyze/dtc');
    log('DTC FLOW: ================= <end: نجاح> ==================');

    // بيانات التقرير: طابع زمني للفحص + تحديث لطيف لحالة MIL/I-M.
    _lastScanCompletedAt = DateTime.now();
    _reportMilStatus = null;
    _lastScanLiveMetrics = _liveMetricsSnapshot();
    final lamp = _refreshMilStatus();

    _shownScanId = null;
    _dtcCodes = codes;
    _hasReadDtc = true;
    _scannedDtcs = <ScannedDtc>[
      for (final code in codes)
        ScannedDtc(code: code, state: DtcState.stored, sourceMode: '03'),
    ];
    tripLog.onDtcCodes(codes);
    baseline.setActiveFaultContext(codes);
    // نجاح الإعادة بعد فشل أول محاولة: تُزال رسالة الخطأ القديمة
    // حتى لا تُعرض بجانب نتيجة حديثة صحيحة.
    _error = null;
    notifyListeners();

    // لا نحظر عرض الأكواد المحلية بانتظار التحليل؛ الشاشة تعرض
    // حالة "جارٍ التحليل" ثم تُحدَّث تلقائياً عند وصول الاستجابة.
    final sessionId = 'scan-${DateTime.now().toUtc().microsecondsSinceEpoch}';
    if (!_healthFirstScanActive) {
      await _persistDtcScan(
        codes: codes,
        response: response,
        mil: await lamp,
        mode: ScanMode.dtcScan,
        scanId: sessionId,
        registeredVehicleId: sessionVehicle.id,
        registeredVin: sessionVehicle.vin,
      );
    }
    unawaited(analyzeDtcCodes(codes,
        scanId: _healthFirstScanActive ? null : sessionId,
        vehicleId: sessionVehicle.id));
    return response;
  }

  /// قراءة إطار التجميد الحقيقي (Mode 02).
  ///
  /// فيرموير v2: "OBD(H) 020200" يحدد الكود الذي سجّل الإطار وECU، ثم تُقرأ
  /// قيم PIDs المدعومة في الإطار (02xx00). لا تُستبدل قائمة الأعطال الحالية.
  ///
  /// فيرموير v1: الأمر "02" فيه يعيد نسخة من أكواد وضع 03 ببايت "42" — ليس
  /// إطار تجميد. السلوك السابق كان يعرضها كأكواد إطار تجميد ويستبدل بها
  /// قائمة الأعطال (خلط بيانات)، فأصبح يُعلن عدم الدعم صراحة.
  Future<String?> readDtcFreezeFrame() async {
    if (!_requireRegisteredVehicleForDiagnostics()) return null;
    if (!await _firmwareIdentified()) return null;
    if (!firmwareV2) {
      _error = 'إطار التجميد الحقيقي (Mode 02) غير متاح في فيرموير الجهاز '
          'الحالي (بروتوكول v1): الأمر "02" فيه يعيد نسخة من أكواد وضع 03 '
          'وليس بيانات إطار تجميد. حدّث الفيرموير (انظر '
          'FIRMWARE_MODIFICATIONS.md).';
      notifyListeners();
      return null;
    }
    if (vehicleUnsupported || !_guardDiagnostics()) return null;
    final sessionVehicle = _vehicleDetails!;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final frames = await scanService.readFreezeFrames();
      if (_vehicleDetails?.id != sessionVehicle.id || vinMismatch) return null;
      _freezeFrames = frames;
      _freezeFrameCodes = frames
          .map((frame) => frame.triggerDtc)
          .whereType<String>()
          .toSet()
          .toList();
      final summary = frames.isEmpty
          ? 'لا يوجد إطار تجميد مخزّن في وحدات التحكم.'
          : frames
              .map((frame) => '${frame.triggerDtc ?? '—'}'
                  '${frame.ecuId.isEmpty ? '' : ' @${frame.ecuId}'}: '
                  '${frame.values.map((v) => '${v.label}=${v.value}${v.unit}').join('، ')}')
              .join('\n');
      await _saveRecord(
        title: 'قراءة إطار التجميد (Mode 02)',
        result: summary,
        success: true,
        rawResponse: summary,
      );
      return summary;
    } on ObdProtocolException catch (error) {
      _error = 'إطار التجميد: ${error.message}';
      return null;
    } catch (error) {
      _error = 'إطار التجميد: $error';
      return null;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  bool _clearingCodes = false;

  /// المسح أُرسل ويجري التأكد من نتيجته بإعادة القراءة.
  bool get clearingCodes => _clearingCodes;

  /// الانتظار قبل كل إعادة قراءة بعد المسح: الجهاز يرد "OK" عند استلام
  /// الطلب وينفّذه بعدها في دورته، وبعض الوحدات تصمت قليلاً بعد المسح.
  @visibleForTesting
  List<Duration> clearCheckDelays = const <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 3),
    Duration(seconds: 4),
  ];

  /// مسح أكواد الأعطال (Mode 04 عبر الأمر DTCCLR) ثم التأكد منه بالقراءة.
  ///
  /// يتطلب تأكيداً صريحاً من الواجهة قبل الاستدعاء. لا يُرسل والمركبة تتحرك
  /// (الفيرموير v2 يرفضه أيضاً بـ ERR:MOVING)، ولا قبل جاهزية اتصال الجهاز
  /// بالمركبة: الجهاز يُبقي الطلب معلّقاً وقد ينفّذه لاحقاً أثناء القيادة.
  ///
  /// رد "OK" يعني استلام الطلب فقط، فلا تتغير القائمة ولا يُسجَّل المسح إلا
  /// بقراءة جديدة. null: لم يُرسل المسح أو فشل، والسبب في [error].
  Future<DtcClearOutcome?> clearFaultCodes() async {
    if (_clearingCodes) return null;
    if (!_allowed(FleetPermission.clearDtc)) return null;
    if (_blockedByMotion(liveSpeed)) return null;
    _clearingCodes = true;
    notifyListeners();
    try {
      if (firmwareV2 && !await _readyToClear()) return null;
      final vehicleId = _vehicleDetails?.id;
      final response = await executeCommand(
        'طلب مسح أكواد الأعطال (DTCCLR)',
        ObdCommands.clearDtc,
      );
      if (response == null) return null;

      // ردّ الجهاز بخطأ: ذاكرة الأكواد لم تُمسح — لا نغيّر الحالة المحلية.
      // ERR:TIMEOUT (فيرموير 5.4.0) يعني أن الطلب أُرسل ولم يتضح رد السيارة،
      // فالقراءة بعده هي التي تحسم.
      final kind = ObdResponseClassifier.classify(response);
      if (ObdParser.isError(response) && response.trim() != 'ERR:TIMEOUT') {
        _error = kind == ObdErrorKind.safetyBlocked
            ? 'رفض الجهاز مسح الأكواد لأن المركبة تتحرك. أوقف المركبة أولاً.'
            : response.trim() == 'ERR:REFUSED'
                ? 'رفضت السيارة مسح الأكواد. أطفئ المحرك واترك المفتاح على '
                    'وضع التشغيل، ثم أعد المحاولة.'
                : 'فشل مسح الأكواد: ردّ الجهاز "${response.trim()}" — '
                    'لم تُمسح ذاكرة الأكواد.';
        return null;
      }
      // فيرموير v1 يعيد نسخته المحفوظة لا قراءة جديدة: لا سبيل للتأكد.
      if (!firmwareV2) return DtcClearOutcome.unverified;
      return await _verifyClear(vehicleId);
    } finally {
      _clearingCodes = false;
      notifyListeners();
    }
  }

  bool _blockedByMotion(num? speed) {
    if (speed == null || speed <= 0) return false;
    _error = 'لا يمكن مسح الأكواد أثناء حركة المركبة (السرعة الحالية '
        '${speed.round()} km/h). أوقف المركبة أولاً.';
    notifyListeners();
    return true;
  }

  /// اتصال الجهاز بالمركبة جاهز الآن، والسرعة المقروءة الآن ليست فوق الصفر.
  /// تعذر قراءة السرعة لا يمنع: المركبة قد لا تدعمها، والجهاز يفحصها أيضاً.
  Future<bool> _readyToClear() async {
    if (!await _firmwareIdentified() || !_guardDiagnostics()) return false;
    final status = await refreshDeviceStatus();
    if (status?.obdReady != true) {
      _error = 'لم يُرسل المسح: اتصال الجهاز بالمركبة غير جاهز. شغّل مفتاح '
          'السيارة وانتظر قليلاً ثم أعد المحاولة.';
      return false;
    }
    try {
      final reply = await bleService.sendCommand('OBD 010D',
          timeout: const Duration(seconds: 8));
      return !_blockedByMotion(
          DiagnosticScanService.decodeMultiPid(reply)[0x0D]);
    } catch (error) {
      log('DTC CLEAR: تعذرت قراءة السرعة قبل المسح: $error');
      return true;
    }
  }

  Future<DtcClearOutcome> _verifyClear(String? vehicleId) async {
    var outcome = DtcClearOutcome.unverified;
    var dtcs = const <ScannedDtc>[];
    var raw = '';
    _busy = true;
    notifyListeners();
    try {
      for (final delay in clearCheckDelays) {
        await Future<void>.delayed(delay);
        // انقطع الاتصال أو تغيّرت المركبة: النتيجة لا تُنسب لأي منهما.
        if (!canDiagnose || _vehicleDetails?.id != vehicleId) {
          return DtcClearOutcome.unverified;
        }
        final read = await scanService.readDtcsQuick();
        if (!canDiagnose || _vehicleDetails?.id != vehicleId) {
          return DtcClearOutcome.unverified;
        }
        if (!read.ok || read.unread.contains(DtcState.pending)) continue;
        // الدائمة (0A) لا يحذفها المسح؛ إن لم تُقرأ يبقى المعروف منها.
        dtcs = _withUnread(read.dtcs, read.unread);
        raw = read.raw;
        if (dtcs.every((d) => d.state == DtcState.permanent)) {
          outcome = DtcClearOutcome.cleared;
          break;
        }
        outcome = DtcClearOutcome.stillPresent;
      }
    } catch (error) {
      log('DTC CLEAR: تعذرت القراءة بعد المسح: $error');
    } finally {
      _busy = false;
      notifyListeners();
    }
    if (outcome == DtcClearOutcome.unverified) {
      log('DTC CLEAR: لم تتأكد النتيجة؛ القائمة السابقة باقية.');
      return outcome;
    }

    final cleared = outcome == DtcClearOutcome.cleared;
    final before = _dtcCodes.toSet();
    _applyScannedDtcs(dtcs);
    _shownScanId = null;
    if (!setEquals(before, _dtcCodes.toSet())) _resetDtcAnalysis();
    _lastScanCompletedAt = DateTime.now();
    _reportMilStatus = null;
    _lastScanLiveMetrics = _liveMetricsSnapshot();
    if (cleared) {
      _freezeFrameCodes = <String>[];
      _freezeFrames = <FreezeFrameRecord>[];
      _codesClearedAt = DateTime.now();
      monitor.expectCleared();
    }
    unawaited(_refreshMilStatus());
    notifyListeners();
    log('DTC CLEAR: ${cleared ? 'تأكد المسح' : 'ما زالت أكواد موجودة'} — '
        '${dtcs.map((d) => '${d.code}/${d.sourceMode}').join('، ')} '
        '(السجل التاريخي محفوظ، وزوال الكود لا يعني نجاح إصلاح).');

    await _saveRecord(
      title: 'التأكد من مسح الأكواد (03/07/0A)',
      result: dtcs.isEmpty
          ? 'لا أكواد'
          : dtcs.map((d) => '${d.code} (${d.state.label})').join('، '),
      success: cleared,
      rawResponse: raw,
    );
    // يُسجَّل المسح المؤكد وحده، لتتبع عودة الأكواد.
    final healthId = _healthVehicleId;
    if (cleared && healthId != null && _vehicleDetails?.id == vehicleId) {
      try {
        await healthRepository.recordManualClear(
            vehicleId: healthId, clearedAt: DateTime.now().toUtc());
      } catch (error) {
        log('DTC CLEAR: تعذر تسجيل حدث المسح في السجل: $error');
      }
    }
    return outcome;
  }

  /// تحديث حالة MIL/جاهزية I/M من أمر "0101" — بلا إزعاج:
  /// أي فشل (لا رد/خطأ/مهلة) يُهمل بصمت لأنها بيانات مكمّلة
  /// للفحص ولا تمنع نتيجة الأكواد. يعيد ما قُرئ الآن من المركبة نفسها، أو
  /// null: لا تحل محله قراءة سابقة.
  Future<MilStatus?> _refreshMilStatus() async {
    if (!canDiagnose) return null;
    final scanTime = _lastScanCompletedAt;
    final vehicleId = _vehicleDetails?.id;
    try {
      final response = await bleService.sendCommand(
        firmwareV2 ? 'OBD 0101' : ObdCommands.readMil,
        timeout: const Duration(seconds: 8),
        priority: CommandPriority.low,
      );
      if (ObdParser.isError(response)) return null;
      // تغيّرت المركبة أثناء الانتظار: اللمبة ليست لمبتها.
      if (_vehicleDetails?.id != vehicleId) return null;
      final status = ObdParser.parseMilStatus(response);
      if (status != null) {
        _lastMilStatus = status;
        if (_lastScanCompletedAt == scanTime) _reportMilStatus = status;
        log('REPORT: تحديث MIL — ${status.milOn ? 'مضاء' : 'مطفأ'}، '
            'أكواد: ${status.dtcCount}، غير مكتمل: '
            '${status.incompleteTests.length}');
        notifyListeners();
      }
      return status;
    } catch (error) {
      log('REPORT: فشل قراءة MIL/I-M (مُهمَل): $error');
      return null;
    }
  }

  /// لقطة البيانات الحية لحظة بناء التقرير (المتاح منها فقط):
  /// RPM/السرعة/حرارة التبريد/جهد البطارية وتعديلا الوقود.
  Map<String, String> _liveMetricsSnapshot() {
    final snapshot = <String, String>{};
    String? fmt(String label, num? value, String unit) {
      if (value == null) return null;
      final formatted = value is double && value == value.roundToDouble()
          ? value.round().toString()
          : value.toStringAsFixed(value is double ? 1 : 0);
      return '$label: $formatted $unit';
    }

    for (final line in <String?>[
      fmt('دورات المحرك', _liveRpm, 'RPM'),
      fmt('السرعة', _liveSpeed, 'km/h'),
      fmt('حرارة سائل التبريد', _liveCoolant, '°C'),
      fmt('جهد البطارية', _liveBattery, 'V'),
      fmt('تعديل وقود قصير المدى (STFT)', _liveStft, '%'),
      fmt('تعديل وقود طويل المدى (LTFT)', _liveLtft, '%'),
    ]) {
      if (line != null) snapshot[line.split(': ')[0]] = line.split(': ')[1];
    }
    return snapshot;
  }

  /// بناء بيانات تقرير التشخيص من آخر فحص فعلي.
  ///
  /// يعيد null إذا لم يُجرَ فحص بعد (لا توجد قراءة DTC سابقة).
  DiagnosticReportData? buildReportData() {
    // تاريخ التقرير جزء من الدليل التشخيصي؛ لا نستبدله بوقت إنشاء PDF.
    if (!_hasReadDtc ||
        !_hasRegisteredVehicle ||
        _lastScanCompletedAt == null) {
      return null;
    }

    return DiagnosticReportData(
      vehicleLabel: _vehicleDetails!.name,
      vin: _vehicleDetails!.vin,
      scannedAt: _lastScanCompletedAt!,
      dtcCodes: _dtcCodes,
      freezeFrameCodes: _freezeFrameCodes,
      milStatus: _reportMilStatus,
      liveMetrics: Map.unmodifiable(_lastScanLiveMetrics),
      analysis: _dtcAnalysis,
      deviceName: _lastConnectedDeviceName.isEmpty
          ? (bleService.lastDeviceName ?? connectedDeviceName)
          : _lastConnectedDeviceName,
      firmwareLabel: firmwareLabel,
      odometerKm: maintenanceCenter.currentOdometer?.km,
      odometerSource: maintenanceCenter.currentOdometer?.source.name,
      systems: _lastScanResult?.systems ?? const <SystemScanStatus>[],
      scannedDtcs: _scannedDtcs,
      freezeFrames: _freezeFrames,
      scanCompletenessLabel: _lastScanResult?.completeness.label,
      extraSections: _vehicleSpecsReportSections(_vehicleDetails!),
      healthScoreLine: _healthAssessment?.overallScore == null
          ? null
          : '${_healthAssessment!.overallScore!.round()}/100 (تقييم محلي '
              'معلوماتي، ثقة ${(_healthAssessment!.overallConfidence * 100).round()}%، '
              'تغطية ${(_healthAssessment!.dataCoverage * 100).round()}%)',
      supplementalData: {
        'معلومات المركبة': {
          'make': _vehicleDetails!.make,
          'model': _vehicleDetails!.model,
          'year': _vehicleDetails!.year,
          'name': _vehicleDetails!.name,
          if (_vehicleDetails!.specs != null)
            'specs': _vehicleDetails!.specs!.toJson(),
        },
        if (_healthAssessment != null &&
            _healthAssessment!.vehicleId == _healthVehicleId &&
            _healthVehicleId == 'vehicle:${_vehicleDetails!.id}')
          'تقييم صحة المركبة': _healthAssessment!.toJson(),
        if (_healthVehicleId == 'vehicle:${_vehicleDetails!.id}') ...{
          'سجل أكواد الأعطال':
              _healthDtcRecords.map((item) => item.toJson()).toList(),
          'قراءات الحساسات المسجلة':
              _healthReadings.map((item) => item.toJson()).toList(),
          'جلسات الفحص المسجلة':
              _healthScans.map((item) => item.toJson()).toList(),
          'سجل الصيانة':
              _healthMaintenance.map((item) => item.toJson()).toList(),
        },
      },
    );
  }

  /// قسم «مواصفات المركبة» في التقرير — وصفي فقط؛ لا يعني دعم الأنظمة.
  List<ReportSection> _vehicleSpecsReportSections(
      VehicleDetailsRecord vehicle) {
    final rows = vehicle.specs?.rows() ?? const <(String, String)>[];
    if (rows.isEmpty) return const <ReportSection>[];
    return <ReportSection>[
      ReportSection(
        title: 'مواصفات المركبة',
        paragraphs: const <String>[
          'مواصفات مسجّلة من المستخدم/الكتالوج للتعريف بالمركبة؛ الأنظمة '
              'المدعومة في الفحص تُكتشف من السيارة عبر الجهاز.',
        ],
        headers: const <String>['البند', 'القيمة'],
        rows: <List<String>>[
          for (final row in rows) <String>[row.$1, row.$2],
        ],
      ),
    ];
  }

  /// توليد تقرير التشخيص PDF من آخر فحص فعلي وإقسامه.
  ///
  /// يعيد بايتات PDF عند النجاح (تُشارَك/تُحفَظ من الواجهة)،
  /// وnull عند غياب فحص سابق (بضبط [_reportError] برسالة عربية).
  ///
  /// قبل البناء يضمن وجود نتيجة تحليل الأعطال القادمة من
  /// `POST /api/analyze/dtc`: إن كان التحليل جارياً ننتظر
  /// انتهاءه، وإما نشغّله الآن وننتظره — فلا يُبنى المستند
  /// أبداً قبل وصول استجابة الخادم (أو فشلها الواضح).
  Future<Uint8List?> generateReportPdf({
    bool allowIncomplete = false,
    ReportOptions? options,
    List<ReportSection> extraSections = const <ReportSection>[],
  }) async {
    if (_reportGenerating) return null;
    if (!can(FleetPermission.generateReports)) {
      _reportError = permissionDenied;
      notifyListeners();
      return null;
    }
    if (!_hasReadDtc) {
      _reportError = 'لا يوجد فحص سابق — نفّذ فحص أكواد الأعطال أولاً '
          'لإنشاء التقرير.';
      notifyListeners();
      return null;
    }
    if (!_requireRegisteredVehicleForDiagnostics()) {
      _reportError = _error;
      return null;
    }

    final reportVehicleId = _vehicleDetails!.id;
    final reportScanTime = _lastScanCompletedAt;

    _reportGenerating = true;
    _reportError = null;
    notifyListeners();
    try {
      if (_dtcCodes.isNotEmpty && !allowIncomplete) {
        final job = _dtcAnalysisJob;
        if (job != null) await job;
        if (_vehicleDetails?.id != reportVehicleId ||
            _lastScanCompletedAt != reportScanTime) {
          _reportError =
              'تغيّرت المركبة أو جلسة الفحص أثناء تجهيز التقرير. أعد المحاولة.';
          return null;
        }
        if (job == null || _dtcAnalysis != null) {
          try {
            final completed = await dtcAnalysisService.completeCodes(
                _dtcCodes, _dtcAnalysis,
                context: buildDtcAnalysisContext(_dtcCodes));
            if (_vehicleDetails?.id != reportVehicleId ||
                _lastScanCompletedAt != reportScanTime) {
              _reportError =
                  'تغيّرت المركبة أو جلسة الفحص أثناء تجهيز التقرير. أعد المحاولة.';
              return null;
            }
            _dtcAnalysis = completed;
            aiUsage.used();
            if (completed != null) {
              await _linkAnalysisToScan(
                  _dtcCodes, completed, null, reportVehicleId);
            }
          } catch (error) {
            _dtcAnalysisError = '$error';
            _dtcAnalysisRefusal =
                error is DtcAnalysisException ? error.refusal : null;
            if (_dtcAnalysisRefusal != null) unawaited(aiUsage.refresh());
          }
        }
      }

      if (!allowIncomplete &&
          _dtcCodes.any((code) {
            final fault = _dtcAnalysis?.faultForCode(code);
            return fault == null || fault.failed;
          })) {
        _reportError =
            'بعض شروحات الأكواد غير متاحة. أعد المحاولة أو أنشئ التقرير بالبيانات المتاحة.';
        return null;
      }

      if (_vehicleDetails?.id != reportVehicleId ||
          _lastScanCompletedAt != reportScanTime) {
        _reportError =
            'تغيّرت المركبة أو جلسة الفحص أثناء تجهيز التقرير. أعد المحاولة.';
        return null;
      }
      final data = buildReportData();
      if (data == null) {
        _reportError = 'بيانات الفحص غير مكتملة أو لا تحمل وقت فحص موثوقاً؛ '
            'نفّذ فحص أكواد جديداً قبل بناء التقرير.';
        notifyListeners();
        return null;
      }
      final bytes = await DiagnosticReportService().build(
        extraSections.isEmpty
            ? data
            : DiagnosticReportData(
                vehicleLabel: data.vehicleLabel,
                vin: data.vin,
                scannedAt: data.scannedAt,
                dtcCodes: data.dtcCodes,
                freezeFrameCodes: data.freezeFrameCodes,
                milStatus: data.milStatus,
                liveMetrics: data.liveMetrics,
                analysis: data.analysis,
                supplementalData: data.supplementalData,
                deviceName: data.deviceName,
                firmwareLabel: data.firmwareLabel,
                odometerKm: data.odometerKm,
                odometerSource: data.odometerSource,
                systems: data.systems,
                scannedDtcs: data.scannedDtcs,
                freezeFrames: data.freezeFrames,
                healthScoreLine: data.healthScoreLine,
                scanCompletenessLabel: data.scanCompletenessLabel,
                extraSections: extraSections,
              ),
        options: options ??
            const ReportOptions(
                type: ReportType.comprehensive, includeHistory: true),
      );
      log('REPORT: تقرير PDF جاهز (${bytes.length} بايت)');
      return bytes;
    } catch (error) {
      _reportError = 'تعذر توليد تقرير PDF: $error';
      log('REPORT: فشل التوليد: $error');
      return null;
    } finally {
      _reportGenerating = false;
      notifyListeners();
    }
  }

  /// إرسال أكواد الأعطال المستخرجة من رد الجهاز إلى خدمة التحليل.
  /// الأكواد المستخرجة من رد الجهاز بعد فكّها بـ [ObdParser.parseDtc]
  /// (لا الرموز الخام). قد تكون فارغة، وحينها تعيد الخدمة حالة
  /// "السيارة سليمة".
  ///
  /// تُسجَّل المهمة الجارية في [_dtcAnalysisJob] ليمكن للتقرير
  /// انتظار انتهائها.
  /// لا يُكرر الطلب حين لا تتغيّر الأدلة (الأكواد وحالاتها ووحداتها وإطار
  /// التجميد): النتيجة السابقة تُستخدم، والطلب الجاري نفسه يُنتظر. [force]
  /// لإعادة التحليل بطلب صريح من المستخدم. [trigger] يوضح للخادم سبب الطلب.
  Future<void> analyzeDtcCodes(List<String> codes,
      {String? scanId,
      String? vehicleId,
      bool force = false,
      String? trigger}) async {
    final vehicle = vehicleId ?? _vehicleDetails?.id;
    final context = buildDtcAnalysisContext(codes, trigger: trigger);
    final signature = context.signature(codes);

    final running = _dtcAnalysisJob;
    if (running != null && signature == _dtcAnalysisJobSignature) {
      await running;
      final shared = _dtcAnalysis;
      if (shared != null &&
          signature == _dtcAnalysisSignature &&
          vehicle == _vehicleDetails?.id) {
        await _linkAnalysisToScan(codes, shared, scanId, vehicle);
      }
      return;
    }

    final cached = _dtcAnalysis;
    if (!force &&
        cached != null &&
        signature == _dtcAnalysisSignature &&
        vehicle == _vehicleDetails?.id &&
        codes.every((code) {
          final fault = cached.faultForCode(code);
          // كود غير صالح الصيغة لن يتغيّر بإعادة الطلب.
          return fault != null && (!fault.failed || fault.invalidCode);
        })) {
      log('DTC ANALYSIS: الأدلة لم تتغيّر — استخدام التحليل السابق.');
      _postCriticalFaultAlerts(cached, scanId);
      await _linkAnalysisToScan(codes, cached, scanId, vehicle);
      return;
    }

    final job = _runDtcAnalysis(codes,
        scanId: scanId,
        vehicleId: vehicle,
        context: context,
        signature: signature);
    _dtcAnalysisJob = job;
    _dtcAnalysisJobSignature = signature;
    try {
      await job;
    } finally {
      if (identical(_dtcAnalysisJob, job)) {
        _dtcAnalysisJob = null;
        _dtcAnalysisJobSignature = null;
      }
    }
  }

  /// جلسة الفحص المحفوظة التي تعرض الشاشة أكوادها، أو null إن لم تُحفظ.
  String? _shownScanId;

  /// يحفظ التحليل مع فحصه. بلا [scanId] (إعادة التحليل من الشاشة) يُحفظ مع
  /// الفحص المعروض، إن شمل كل أكواده.
  Future<void> _linkAnalysisToScan(List<String> codes, DtcAnalysisResult result,
      String? scanId, String? vehicleId) async {
    if (vehicleId == null) return;
    var target = scanId;
    if (target == null && vehicleId == _vehicleDetails?.id) {
      final analyzed = codes.map((code) => code.toUpperCase()).toSet();
      final shown = _dtcCodes.map((code) => code.toUpperCase()).toSet();
      if (setEquals(analyzed, shown)) target = _shownScanId;
    }
    if (target == null) return;
    await _attachAnalysisToScan(result, target, vehicleId);
  }

  /// ملاحظات العطل المعروضة (كود + وحدة تحكم)، الأشد خطورة أولاً عند العرض.
  List<FaultObservation> get faultObservations => FaultObservation.group(
        scannedDtcs,
        codes: dtcCodes,
        ecus: lastScanResult?.ecus ?? const <DiscoveredEcu>[],
      );

  /// أدلة المركبة المتاحة لتحليل [codes] — الموجود فعلاً فقط، بلا VIN.
  DtcAnalysisContext buildDtcAnalysisContext(List<String> codes,
      {String? trigger}) {
    final vehicle = _vehicleDetails;
    final specs = vehicle?.specs;
    final wanted = codes.map((code) => code.toUpperCase()).toSet();
    final odometer = maintenanceCenter.currentOdometer?.km;
    final now = DateTime.now();
    return DtcAnalysisContext(
      vehicleId: vehicle == null ? null : 'vehicle:${vehicle.id.trim()}',
      trigger: trigger,
      vehicle: <String, dynamic>{
        if ((vehicle?.make ?? _vehicleMake) case final String make)
          'make': make,
        if ((vehicle?.model ?? _vehicleModel) case final String model)
          'model': model,
        if ((vehicle?.year ?? _vehicleYear) case final int year) 'year': year,
        if (specs?.engineCode != null) 'engineCode': specs!.engineCode,
        if (specs?.displacementL != null) 'displacementL': specs!.displacementL,
        if (specs?.cylinders != null) 'cylinders': specs!.cylinders,
        if (specs?.fuelType != null) 'fuelType': specs!.fuelType!.code,
        if (specs?.transmission != null)
          'transmission': specs!.transmission!.code,
        if (odometer != null) 'odometerKm': odometer.round(),
      },
      observations: FaultObservation.group(
        scannedDtcs,
        codes: codes,
        ecus: lastScanResult?.ecus ?? const <DiscoveredEcu>[],
      ),
      freezeFrames: _freezeFrames
          .where((frame) =>
              frame.triggerDtc == null ||
              wanted.contains(frame.triggerDtc!.toUpperCase()))
          .toList(),
      readings: <DtcEvidenceReading>[
        for (final key in _dtcEvidenceKeys)
          if (_liveValues[key] case final LiveValue value
              when !value.isStaleAt(now, liveStaleAfter))
            DtcEvidenceReading(
              key: key,
              label: value.label,
              value: value.value,
              unit: value.unit,
              sampledAt: value.updatedAt,
            ),
      ],
      history: <DtcEvidenceHistory>[
        for (final record in _healthDtcRecords)
          if (wanted.contains(record.code.toUpperCase()))
            DtcEvidenceHistory(
              code: record.code.toUpperCase(),
              firstSeenAt: record.firstSeenAt,
              lastSeenAt: record.lastSeenAt,
              occurrenceCount: record.occurrenceCount,
              reappearanceCount: record.reappearanceCount,
              returnedAfterClear: record.returnedAfterClear,
            ),
      ],
    );
  }

  /// قراءات ذات قيمة تشخيصية تُرفق كدليل إن كانت حديثة.
  static const List<String> _dtcEvidenceKeys = <String>[
    HealthSensorKeys.rpm,
    HealthSensorKeys.speed,
    HealthSensorKeys.coolant,
    HealthSensorKeys.engineLoad,
    HealthSensorKeys.stft,
    HealthSensorKeys.ltft,
    HealthSensorKeys.maf,
    HealthSensorKeys.map,
    HealthSensorKeys.fuelPressure,
    HealthSensorKeys.battery,
    HealthSensorKeys.intakeAir,
    HealthSensorKeys.throttle,
  ];

  Future<void> _runDtcAnalysis(List<String> codes,
      {String? scanId,
      String? vehicleId,
      DtcAnalysisContext? context,
      String? signature}) async {
    final seq = ++_dtcAnalysisSeq;
    _dtcAnalysisLoading = true;
    _dtcAnalysisError = null;
    _dtcAnalysisRefusal = null;
    notifyListeners();

    try {
      final result =
          await dtcAnalysisService.analyzeCodes(codes, context: context);
      aiUsage.used();
      if (vehicleId != _vehicleDetails?.id) return;
      _postCriticalFaultAlerts(result, scanId);
      if (seq == _dtcAnalysisSeq) {
        _dtcAnalysis = result;
        _dtcAnalysisSignature = signature;
      }
      // تصل نتيجة التحليل بعد حفظ الرد الخام غالباً. نلحقها بآخر جلسة
      // مطابقة كي يُحفظ السبب والشرح مع الأكواد، محلياً أو عبر المستودع
      // البعيد عند تفعيله.
      if (scanId != null || seq == _dtcAnalysisSeq) {
        await _linkAnalysisToScan(codes, result, scanId, vehicleId);
      }
    } catch (error) {
      final refusal = error is DtcAnalysisException ? error.refusal : null;
      // الأرقام أولاً، فتظهر رسالة واحدة صحيحة بدل رسالتين متتاليتين.
      if (refusal != null) await aiUsage.refresh();
      if (seq != _dtcAnalysisSeq) return;
      _dtcAnalysis = null;
      _dtcAnalysisRefusal = refusal;
      _dtcAnalysisError = error is DtcAnalysisException
          ? error.message
          : 'تعذر تحليل أكواد الأعطال: $error';
    } finally {
      if (seq == _dtcAnalysisSeq) _dtcAnalysisLoading = false;
      notifyListeners();
    }
  }

  void _resetDtcAnalysis() {
    _dtcAnalysisSeq++;
    // طلب جارٍ أُسقطت نتيجته: لا ينضم إليه فحص لاحق.
    _dtcAnalysisJobSignature = null;
    _dtcAnalysis = null;
    _dtcAnalysisSignature = null;
    _dtcAnalysisError = null;
    _dtcAnalysisRefusal = null;
    _dtcAnalysisLoading = false;
  }

  /// مركبة مسجّلة (معرّف خادم + VIN صالح) مختارة حالياً.
  bool get hasRegisteredVehicle => _hasRegisteredVehicle;

  /// سبب تعذّر التشخيص الآن (null = متاح) — نص للواجهة.
  String? get diagnoseBlockReason {
    if (!connected) return 'اتصل بجهاز التشخيص أولاً.';
    if (!_hasRegisteredVehicle) {
      return 'اختر مركبة مسجّلة (اسم + رقم هيكل VIN) أولاً.';
    }
    if (vinMismatch) {
      return 'رقم الهيكل المقروء لا يطابق المركبة المختارة.';
    }
    if (vehicleUnsupported) return 'المركبة المختارة غير مدعومة للفحص.';
    if (viewOnly) return viewOnlyReason;
    return null;
  }

  static const String viewOnlyReason =
      'أنت تعرض هذه المركبة فقط. أكّد أن الجهاز موصول بها قبل القراءة منها.';

  bool get _hasRegisteredVehicle =>
      _vehicleDetails != null &&
      _vehicleDetails!.id.trim().isNotEmpty &&
      VehicleVin.isValid(_vehicleDetails!.vin);

  /// لا يمكن أن تبدأ قراءة تشخيصية بلا مركبة خادمية مختارة: يضمن ذلك أن
  /// جلسة الفحص والأكواد والتحليل والتقرير ترتبط جميعها بـ VIN واحد.
  bool _requireRegisteredVehicleForDiagnostics() {
    if (_hasRegisteredVehicle) return true;
    _error = 'اختر مركبة مسجّلة أو سجّل مركبة بالاسم ورقم الهيكل (VIN) '
        'قبل تنفيذ فحص الأعطال.';
    notifyListeners();
    return false;
  }

  Future<void> _attachAnalysisToScan(
    DtcAnalysisResult analysis,
    String scanId,
    String registeredVehicleId,
  ) async {
    try {
      await _syncHealthIdentity(allowDefault: false);
      final vehicleId = _healthVehicleId;
      if (vehicleId == null || vehicleId != 'vehicle:$registeredVehicleId') {
        return;
      }
      // المعرّف وحده يحدد الفحص: أكواده موزعة على مخزّنة ومعلّقة ودائمة
      // ومؤكدة من الوحدات، فمقارنة نوع واحد تُسقط تحليلاً صحيحاً.
      final scans = await healthRepository.getScans(vehicleId, limit: 10);
      final scan = scans
          .where((item) => item.id == scanId && item.succeeded)
          .firstOrNull;
      if (scan == null) return;
      await healthRepository
          .saveScan(scan.copyWith(dtcAnalysis: analysis.toJson()));
      await loadHealthData(showLoading: false);
    } catch (error) {
      // نجاح التحليل لا يجب أن يتحول إلى فشل فحص إن تعذر تحديث الأرشيف.
      log('HEALTH: تعذر إلحاق تحليل الأعطال بجلسة الفحص: $error');
    }
  }

  // ============================================================
  // سجل صحة المركبة (محلي افتراضياً — قابل للحقن بخدمة بعيدة)
  // ============================================================

  static const String _firstScanDonePrefix = 'vehicle_health_first_scan_v1.';

  /// أكبر مما تجمعه السيارة في [_healthReadingFlushInterval]، فالمدة هي التي
  /// تحدد الحفظ: كل حفظ يعيد حساب التقييم وبناء الشاشات.
  static const int _healthReadingBufferLimit = 64;
  static const Duration _healthReadingFlushInterval = Duration(seconds: 60);

  VehicleHealthProfile? _healthProfile;
  VehicleHealthProfile? get healthProfile => _healthProfile;

  List<DiagnosticScanSession> _healthScans = <DiagnosticScanSession>[];
  List<DiagnosticScanSession> get healthScans =>
      List.unmodifiable(_healthScans);

  List<DtcRecord> _healthDtcRecords = <DtcRecord>[];
  List<DtcRecord> get healthDtcRecords => List.unmodifiable(_healthDtcRecords);

  List<SensorReading> _healthReadings = <SensorReading>[];
  List<SensorReading>? _healthReadingsView;
  List<SensorReading>? _healthReadingsViewOf;

  /// نفس القائمة حتى تتغير القراءات: لا تُنسخ آلاف العناصر مع كل بناء.
  List<SensorReading> get healthReadings {
    if (!identical(_healthReadingsViewOf, _healthReadings)) {
      _healthReadingsViewOf = _healthReadings;
      _healthReadingsView = List.unmodifiable(_healthReadings);
      _healthReadingsByKey = null;
    }
    return _healthReadingsView!;
  }

  Map<String, List<SensorReading>>? _healthReadingsByKey;

  /// [healthReadings] مجموعة حسب الحساس، مرة واحدة لكل تغيير.
  Map<String, List<SensorReading>> get healthReadingsByKey {
    final readings = healthReadings;
    return _healthReadingsByKey ??= () {
      final groups = <String, List<SensorReading>>{};
      for (final reading in readings) {
        (groups[reading.key] ??= <SensorReading>[]).add(reading);
      }
      return groups;
    }();
  }

  List<MaintenanceRecord> _healthMaintenance = <MaintenanceRecord>[];
  List<MaintenanceRecord> get healthMaintenance =>
      List.unmodifiable(_healthMaintenance);

  VehicleHealthAssessment? _healthAssessment;
  VehicleHealthAssessment? get healthAssessment => _healthAssessment;

  bool _healthLoading = false;
  bool get healthLoading => _healthLoading;

  bool _healthLoaded = false;
  bool get healthLoaded => _healthLoaded;

  String? _healthError;
  String? get healthError => _healthError;

  bool _healthSaving = false;
  bool get healthSaving => _healthSaving;
  bool _healthRemoteSaving = false;
  bool get healthRemoteSaving => _healthRemoteSaving;
  final Set<String> _confirmedRemoteScans = {};

  /// هل تأكد في هذه الجلسة أن جلسة الفحص محفوظة على الخادم؟
  bool isScanConfirmedOnServer(String vehicleId, String scanId) =>
      _confirmedRemoteScans.contains('$vehicleId/$scanId');
  String? _healthRemoteError;
  String? get healthRemoteError => _healthRemoteError;

  /// حفظ جلسة فحص على الخادم. بلا [scanId]: أحدث جلسة مكتملة (السلوك
  /// السابق). مع [scanId]: تلك الجلسة تحديداً (مكتملة أو جزئية).
  Future<bool> saveLatestHealthScanToServer({String? scanId}) async {
    if (_healthRemoteSaving) return false;
    final vehicle = _vehicleDetails;
    if (vehicle == null ||
        vehicle.id.trim().isEmpty ||
        !VehicleVin.isValid(vehicle.vin)) {
      _healthRemoteError = 'اختر مركبة مسجّلة برقم هيكل صالح أولاً.';
      notifyListeners();
      return false;
    }
    final vehicleId = 'vehicle:${vehicle.id.trim()}';
    if (_healthVehicleId != vehicleId || vinMismatch) {
      _healthRemoteError = 'هوية المركبة أو رقم الهيكل غير متطابق.';
      notifyListeners();
      return false;
    }
    final matching = _healthScans.where((item) =>
        item.vehicleId == vehicleId &&
        (scanId == null
            ? item.status == ScanStatus.completed
            : item.id == scanId && item.status != ScanStatus.failed));
    if (matching.isEmpty) {
      _healthRemoteError = scanId == null
          ? 'لا توجد جلسة فحص مكتملة محفوظة لهذه المركبة.'
          : 'جلسة الفحص المطلوبة غير موجودة في السجل المحلي أو فاشلة.';
      notifyListeners();
      return false;
    }
    final scan = matching.first;
    if (scan.id.trim().isEmpty ||
        (scan.vin != null &&
            VehicleVin.normalize(scan.vin!) !=
                VehicleVin.normalize(vehicle.vin))) {
      _healthRemoteError =
          'جلسة الفحص تفتقد هوية صالحة أو تحمل رقم هيكل مختلفاً.';
      notifyListeners();
      return false;
    }
    final key = '$vehicleId/${scan.id}';
    if (_confirmedRemoteScans.contains(key)) return true;
    _healthRemoteSaving = true;
    _healthRemoteError = null;
    notifyListeners();
    try {
      final existing =
          await remoteHealthRepository.getScanData(vehicleId, scan.id);
      if (existing != null) {
        if (existing['id'] != scan.id ||
            existing['vehicleId'] != vehicleId ||
            existing['vin'] != vehicle.vin) {
          throw const HealthRepositoryException(
              'الفحص الموجود على الخادم لا يطابق المركبة المختارة.');
        }
      } else {
        final snapshot = scan.copyWith(vin: VehicleVin.normalize(vehicle.vin));
        await remoteHealthRepository.saveScanConfirmed(
          snapshot,
          vehicleSnapshot: {
            'vin': snapshot.vin,
            'vehicle_name': vehicle.name,
            if (vehicle.make != null) 'make': vehicle.make,
            if (vehicle.model != null) 'model': vehicle.model,
            if (vehicle.year != null) 'year': vehicle.year,
          },
          sensorReadings: _healthReadings
              .where((reading) =>
                  reading.vehicleId == vehicleId && reading.scanId == scan.id)
              .map((reading) => {
                    'key': reading.key,
                    'value': reading.value,
                    'unit': reading.unit,
                    'recordedAt': reading.recordedAt.toUtc().toIso8601String()
                  })
              .toList(),
        );
      }
      _confirmedRemoteScans.add(key);
      unawaited(evaluateRemoteHealthScore(latestScanId: scan.id));
      return true;
    } catch (error) {
      _healthRemoteError = 'تعذر تأكيد حفظ الفحص على الخادم: $error';
      // فشل الشبكة/الخادم: تُحفظ الجلسة في صندوق الإرسال وتُعاد لاحقاً.
      final retryable = error is HealthRepositoryException
          ? (error.statusCode == null || error.statusCode! >= 500)
          : true;
      if (retryable) {
        unawaited(_enqueueScanSubmission(scan, vehicle));
        _healthRemoteError = '$_healthRemoteError — حُفظت للإرسال تلقائياً عند '
            'توفر الاتصال.';
      }
      return false;
    } finally {
      _healthRemoteSaving = false;
      notifyListeners();
    }
  }

  /// Re-save and verify the latest completed local scan. This does not claim
  /// server persistence: the active default health repository is local.
  Future<bool> saveLatestHealthScanOnDevice() async {
    if (_healthSaving) return false;
    final vehicle = _vehicleDetails;
    final repository = healthRepository;
    if (repository is! LocalHealthRecordRepository ||
        vehicle == null ||
        vehicle.id.trim().isEmpty ||
        !VehicleVin.isValid(vehicle.vin)) {
      _healthError = 'اختر مركبة مسجّلة ومخزناً محلياً صالحاً أولاً.';
      notifyListeners();
      return false;
    }
    final vehicleId = 'vehicle:${vehicle.id.trim()}';
    if (_healthVehicleId != vehicleId || vinMismatch) {
      _healthError = 'تعذر حفظ الفحص: هوية المركبة أو رقم الهيكل غير متطابق.';
      notifyListeners();
      return false;
    }
    final candidates = _healthScans.where((scan) =>
        scan.vehicleId == vehicleId && scan.status == ScanStatus.completed);
    if (candidates.isEmpty) {
      _healthError = 'لا توجد جلسة فحص مكتملة لهذه المركبة لحفظها.';
      notifyListeners();
      return false;
    }
    final scan = candidates.first;
    if (scan.vin != null &&
        VehicleVin.normalize(scan.vin!) != VehicleVin.normalize(vehicle.vin)) {
      _healthError = 'رقم الهيكل في جلسة الفحص لا يطابق المركبة المختارة.';
      notifyListeners();
      return false;
    }
    _healthSaving = true;
    _healthError = null;
    notifyListeners();
    try {
      final snapshot = scan.copyWith(vin: vehicle.vin);
      await repository.saveScan(snapshot);
      final saved = await repository.getScans(vehicleId);
      if (!saved.any((item) =>
          item.id == snapshot.id &&
          item.vehicleId == vehicleId &&
          item.vin == snapshot.vin)) {
        throw const HealthRepositoryException('تعذر التحقق من حفظ جلسة الفحص.');
      }
      if (_healthVehicleId == vehicleId) _healthScans = saved;
      return true;
    } catch (error) {
      _healthError = 'تعذر حفظ جلسة الفحص على الجهاز: $error';
      return false;
    } finally {
      _healthSaving = false;
      notifyListeners();
    }
  }

  bool _healthScanning = false;
  bool get healthScanning => _healthScanning;

  /// هوية سجل الصحة الحالية — لا تنخفض دقتها بعد ترقيتها.
  String? _healthVehicleId;
  String? get healthVehicleId => _healthVehicleId;

  void _switchRegisteredHealthIdentity(String id) {
    final next = 'vehicle:${id.trim()}';
    if (!(_healthVehicleId?.startsWith('vehicle:') ?? false) ||
        _healthVehicleId == next) {
      return;
    }
    _healthVehicleId = next;
    _healthProfile = null;
    _healthScans = [];
    _healthDtcRecords = [];
    _healthReadings = [];
    _healthMaintenance = [];
    _healthAssessment = null;
  }

  final List<SensorReading> _pendingHealthReadings = <SensorReading>[];
  DateTime? _lastHealthReadingFlush;

  /// عند جمع جلسة الفحص الأولى نُعطّل التسجيل التلقائي المنفصل
  /// لأمر قراءة الأكواد حتى لا يُسجَّل الفحص مرتين.
  bool _healthFirstScanActive = false;

  /// مستمع جاهزية الهوية (VIN/المركبة المسجّلة/الجهاز).
  int _healthIdentityRank(String vehicleId) {
    if (vehicleId.startsWith('vehicle:')) return 4;
    if (vehicleId.startsWith('vin:')) return 3;
    if (vehicleId.startsWith('profile:')) {
      return vehicleId == 'profile:unregistered' ? 0 : 2;
    }
    if (vehicleId.startsWith('adapter:')) return 1;
    return 0;
  }

  String _healthDisplayName() {
    if (vehicleLabel != null && vehicleLabel!.trim().isNotEmpty) {
      return vehicleLabel!;
    }
    if (_vehicleDetails != null && _vehicleDetails!.name.trim().isNotEmpty) {
      return _vehicleDetails!.name;
    }
    if ((_vin ?? '').trim().isNotEmpty) return 'مركبة ${_vin!.trim()}';
    final device = connectedDeviceName;
    if (device.isNotEmpty) return 'مركبة متصلة عبر $device';
    return 'مركبة غير مسجّلة';
  }

  String? _candidateHealthIdentity() {
    final detailsId = _vehicleDetails?.id.trim() ?? '';
    if (detailsId.isNotEmpty) return 'vehicle:$detailsId';

    final vin = (_vin ?? _vehicleDetails?.vin ?? '').trim();
    if (vin.isNotEmpty) {
      final normalized = vin.toUpperCase();
      return 'vin:$normalized';
    }

    if (hasVehicleSelection) {
      final raw = <String?>[
        '$_vehicleYear',
        _vehicleMake,
        _vehicleModel,
      ].whereType<String>().join('_').replaceAll(
            RegExp(r'[^A-Za-z0-9\u0600-\u06FF_-]'),
            '_',
          );
      return 'profile:$raw';
    }

    final device = bleService.connectedDevice;
    if (device != null) return 'adapter:${device.remoteId}';
    return null;
  }

  VehicleHealthProfile _profileForIdentity(String vehicleId) {
    final now = DateTime.now().toUtc();
    return VehicleHealthProfile(
      id: vehicleId,
      displayName: _healthDisplayName(),
      vin: _vehicleDetails?.vin ?? _vin,
      make: _vehicleDetails?.make ?? _vehicleMake,
      model: _vehicleDetails?.model ?? _vehicleModel,
      year: _vehicleDetails?.year ?? _vehicleYear,
      createdAt: _healthProfile?.createdAt ?? now,
      updatedAt: now,
    );
  }

  /// مزامنة الهوية: الترقية فقط (VIN ← مركبة مسجّلة، مثلاً) مع ترحيل
  /// السجل القديم بدل فتح سجل فارغ. لا تُنشأ بيانات بديلة.
  Future<void> _syncHealthIdentity({bool allowDefault = false}) async {
    final candidate = _candidateHealthIdentity();
    final current = _healthVehicleId;

    if (candidate == null) {
      if (current == null && allowDefault) {
        _healthVehicleId = 'profile:unregistered';
      }
      return;
    }

    if (current == null) {
      _healthVehicleId = candidate;
      return;
    }
    if (candidate == current) return;
    if (_healthIdentityRank(candidate) <= _healthIdentityRank(current)) {
      // لا تراجع إلى هوية أقل تحديداً (فصل الجهاز لا يغيّر السجل).
      return;
    }

    try {
      await flushHealthReadings();
      await healthRepository.migrate(
        current,
        candidate,
        targetProfile: _profileForIdentity(candidate),
      );
      _healthVehicleId = candidate;
      log('HEALTH: رُحّل سجل الصحة من $current إلى $candidate');
    } catch (error) {
      _healthError = 'تعذر ترحيل سجل الصحة إلى الهوية الأحدث: $error';
      log('HEALTH: فشل الترحيل: $error');
    }
  }

  Future<VehicleHealthProfile> _ensureHealthProfile(String vehicleId) async {
    final existing = await healthRepository.getProfile(vehicleId);
    if (existing != null) return existing;
    final profile = _profileForIdentity(vehicleId);
    await healthRepository.saveProfile(profile);
    return profile;
  }

  /// تحميل السجل عند فتح التطبيق، بعد استعادة آخر مركبة: قبلها يُفتح سجل
  /// مؤقت ثم يُرحّل ويُحمَّل من جديد في كل تشغيل.
  void loadHealthDataAfterRestore() {
    _healthAfterRestore = true;
    if (_vehicleRestoreDone && !_healthLoaded) unawaited(loadHealthData());
  }

  bool _healthAfterRestore = false;
  Future<void>? _healthLoad;
  bool _healthLoadAgain = false;

  /// قراءات حُفظت أثناء تحميل بدأ قبلها، فقد لا تكون فيما قرأه.
  final List<SensorReading> _savedWhileLoading = <SensorReading>[];

  /// تحميل سجل الصحة وحساب التقييم. طلب جديد أثناء تحميل جارٍ يعيده بعده، لأن
  /// الجاري ربما قرأ السجل قبل ما حُفظ للتو.
  Future<void> loadHealthData({bool showLoading = true}) {
    if (_healthLoad case final running?) {
      _healthLoadAgain = true;
      return running;
    }
    return _healthLoad = _loadHealthDataLatest(showLoading);
  }

  Future<void> _loadHealthDataLatest(bool showLoading) async {
    try {
      var show = showLoading;
      do {
        _healthLoadAgain = false;
        await _loadHealthDataOnce(showLoading: show);
        show = false;
      } while (_healthLoadAgain && !_disposed);
    } finally {
      _healthLoad = null;
    }
  }

  Future<void> _loadHealthDataOnce({required bool showLoading}) async {
    String? loadingVehicleId;
    _healthLoading = true;
    _savedWhileLoading.clear();
    if (showLoading) {
      _healthError = null;
      notifyListeners();
    }
    try {
      await _syncHealthIdentity(allowDefault: true);
      final vehicleId = _healthVehicleId;
      loadingVehicleId = vehicleId;
      if (vehicleId == null) {
        _healthLoaded = true;
        return;
      }

      final profile = await _ensureHealthProfile(vehicleId);
      final scans = await healthRepository.getScans(vehicleId);
      final dtcs = await healthRepository.getDtcRecords(vehicleId);
      final readings = await healthRepository.getReadings(
        vehicleId,
        limit: 4000,
      );
      final maintenance = await healthRepository.getMaintenance(vehicleId);

      if (_healthVehicleId != vehicleId) return;

      _healthProfile = profile;
      _healthScans = scans;
      _healthDtcRecords = dtcs;
      _healthReadings = readings;
      if (_savedWhileLoading.isNotEmpty) {
        final loaded = <String>{for (final item in readings) item.id};
        _healthReadings = _withNewReadings(readings, <SensorReading>[
          for (final item in _savedWhileLoading)
            if (item.vehicleId == vehicleId && !loaded.contains(item.id)) item,
        ]);
      }
      _healthMaintenance = maintenance;
      _healthAssessment = healthEngine.analyze(
        vehicleId: vehicleId,
        scans: scans,
        dtcs: dtcs,
        readings: _healthReadings,
        maintenance: maintenance,
      );
      _healthLoaded = true;
      _healthError = null;
    } on HealthRepositoryException catch (error) {
      _healthError = error.message;
      log('HEALTH: ${error.message}');
    } catch (error) {
      _healthError = 'تعذر تحميل سجل الصحة: $error';
      log('HEALTH: $error');
    } finally {
      _healthLoading = false;
      notifyListeners();
      if (loadingVehicleId != null && _healthVehicleId != loadingVehicleId) {
        _healthLoadAgain = true;
      }
    }
  }

  /// إعادة حساب التقييم من البيانات الموجودة في الذاكرة.
  void _recomputeHealthAssessment() {
    final vehicleId = _healthVehicleId;
    if (vehicleId == null) {
      _healthAssessment = null;
      return;
    }
    _healthAssessment = healthEngine.analyze(
      vehicleId: vehicleId,
      scans: _healthScans,
      dtcs: _healthDtcRecords,
      readings: _healthReadings,
      maintenance: _healthMaintenance,
    );
  }

  /// إجراء فحص أعطال يدوي ثم تحديث لوحة الصحة.
  Future<void> runHealthScan() async {
    if (!_connected) {
      _healthError = 'اتصل بجهاز OBD أولاً لتنفيذ الفحص.';
      notifyListeners();
      return;
    }
    _healthScanning = true;
    notifyListeners();
    try {
      final response = await readDtc();
      if (response == null || ObdParser.isError(response)) {
        _healthError = 'لم يكتمل فحص الأعطال؛ راجع سجل الاتصال.';
      } else {
        _healthError = null;
      }
    } finally {
      _healthScanning = false;
      notifyListeners();
    }
  }

  /// تسجيل جلسة DTC بعد فحص ناجح — قراءة فقط، بلا مسح أو برمجة.
  /// [mil] اللمبة كما قُرئت في هذا الفحص، أو null إن لم تُقرأ فيه.
  /// يعيد الجلسة المحفوظة (null عند التعذر).
  Future<DiagnosticScanSession?> _persistDtcScan({
    required List<String> codes,
    required String response,
    required MilStatus? mil,
    required ScanMode mode,
    required String scanId,
    required String registeredVehicleId,
    required String registeredVin,
    List<String> freezeFrameCodes = const <String>[],
    List<DiagnosticRawRecord> extraRaw = const <DiagnosticRawRecord>[],
    List<EcuModuleInfo> modules = const <EcuModuleInfo>[],
    List<UnavailableFeature> unavailable = const <UnavailableFeature>[],
    DateTime? startedAt,
    List<String> pendingCodes = const <String>[],
    List<String> permanentCodes = const <String>[],
    Map<String, DtcState> states = const <String, DtcState>{},
    Map<String, String> ecuByCode = const <String, String>{},
    Map<String, dynamic>? details,
    ScanStatus status = ScanStatus.completed,
    String? rawCommand,
    String? notes,
  }) async {
    // فحص فشل لا يغيّر الأكواد المعروضة، فيبقى فحصها.
    if (status != ScanStatus.failed) _shownScanId = null;
    try {
      await _syncHealthIdentity(allowDefault: true);
      final vehicleId = _healthVehicleId;
      if (vehicleId == null ||
          vehicleId != 'vehicle:$registeredVehicleId' ||
          _vehicleDetails?.id != registeredVehicleId ||
          vinMismatch) {
        return null;
      }
      final now = DateTime.now().toUtc();
      final raw = <DiagnosticRawRecord>[
        ...extraRaw,
        DiagnosticRawRecord(
          id: 'raw-${now.microsecondsSinceEpoch}-dtc',
          command: rawCommand ?? (mode == ScanMode.freezeFrame ? '02' : '03'),
          rawResponse: response,
          decodedSummary: codes.isEmpty ? 'لا أكواد' : codes.join('، '),
          recordedAt: now,
          source: ObservationOrigin.ecu,
          quality: codes.isEmpty ? DataQuality.good : DataQuality.good,
        ),
      ];
      final scan = DiagnosticScanSession(
        id: scanId,
        vehicleId: vehicleId,
        mode: mode,
        startedAt: startedAt ?? now,
        completedAt: now,
        status: status,
        readOnly: true,
        adapterName: connectedDeviceName,
        vin: registeredVin,
        protocol: _lastScanResult?.protocol ?? '',
        pendingCodes: pendingCodes,
        permanentCodes: permanentCodes,
        firmwareVersion: firmwareLabel,
        odometerKm: maintenanceCenter.currentOdometer?.km,
        odometerSource: maintenanceCenter.currentOdometer?.source.name,
        details: details,
        modules: modules,
        rawRecords: raw,
        dtcCodes: codes,
        freezeFrameCodes: freezeFrameCodes,
        milOn: mil?.milOn,
        // العدد هنا قيمة ECU فقط من 0101؛ عدد الأكواد المفكوكة ليس بديلاً
        // مكافئاً له وقد يختلف في بعض البروتوكولات.
        dtcCount: mil?.dtcCount,
        readinessIncomplete: mil?.incompleteTests
                .map((test) => test.name)
                .toList(growable: false) ??
            const <String>[],
        unavailable: unavailable,
        dtcAnalysis: _dtcAnalysis?.toJson(),
        dataCoverage:
            (raw.where((item) => item.quality == DataQuality.good).length /
                    raw.length)
                .clamp(0, 1)
                .toDouble(),
        notes: notes ?? 'جلسة قراءة فقط — لم يُنفَّذ أي مسح أو برمجة.',
      );

      final before = <String, DtcRecord>{
        for (final record in await healthRepository.getDtcRecords(vehicleId))
          record.code: record,
      };
      final observed = <String>{...codes, ...pendingCodes, ...permanentCodes};
      await healthRepository.saveScan(scan);
      if (status != ScanStatus.failed) {
        if (_vehicleDetails?.id == registeredVehicleId) _shownScanId = scanId;
        await healthRepository.recordDtcObservation(
          vehicleId: vehicleId,
          scanId: scanId,
          codes: observed.toList(),
          observedAt: now,
          source: ObservationOrigin.ecu,
          protocol: scan.protocol,
          raw: response,
          freezeFrameCodes: freezeFrameCodes,
          states: states,
          ecuByCode: ecuByCode,
          odometerKm: maintenanceCenter.currentOdometer?.km,
        );
        _postDtcScanAlerts(vehicleId, scanId, before, observed, states: states);
        // لقطة الأعطال الحالية: الفحص التلقائي يقارن بها فلا يكرر سجلاً
        // لأكواد سبق تسجيلها بأي مسار فحص (إطار التجميد ليس قائمة نشطة).
        if (mode != ScanMode.freezeFrame && mode != ScanMode.liveSnapshot) {
          unawaited(monitoringSettings.saveSnapshot(
            vehicleId,
            DtcSnapshot.fromCodeLists(
              stored: codes,
              pending: pendingCodes,
              permanent: permanentCodes,
              at: now,
            ),
          ));
        }
      }
      await _touchHealthProfile(scanAt: now);
      await loadHealthData(showLoading: false);
      return scan;
    } on HealthRepositoryException catch (error) {
      _healthError = error.message;
      log('HEALTH: ${error.message}');
      notifyListeners();
    } catch (error) {
      _healthError = 'تعذر حفظ جلسة الفحص: $error';
      log('HEALTH: $error');
      notifyListeners();
    }
    return null;
  }

  Future<void> _touchHealthProfile({DateTime? scanAt}) async {
    final profile = _healthProfile;
    if (profile == null) return;
    final now = DateTime.now().toUtc();
    final updated = profile.copyWith(
      displayName: _healthDisplayName(),
      vin: vinMismatch ? profile.vin : _vin ?? profile.vin,
      make: _vehicleDetails?.make ?? _vehicleMake ?? profile.make,
      model: _vehicleDetails?.model ?? _vehicleModel ?? profile.model,
      year: _vehicleDetails?.year ?? _vehicleYear ?? profile.year,
      updatedAt: now,
      firstScanAt: profile.firstScanAt ?? scanAt,
      lastScanAt: scanAt ?? profile.lastScanAt,
    );
    _healthProfile = updated;
    await healthRepository.saveProfile(updated);
  }

  /// الفحص التلقائي الأول عند الاتصال — قراءة فقط، مرة واحدة لكل هوية.
  Future<void> _maybeRunFirstConnectionScan() async {
    if (!_connected ||
        vehicleUnsupported ||
        !_hasRegisteredVehicle ||
        _healthScanning) {
      return;
    }
    if (!_healthLoaded) await loadHealthData();
    await _syncHealthIdentity(allowDefault: true);
    final vehicleId = _healthVehicleId;
    if (vehicleId == null || !_connected) return;

    final prefs = await storage.prefs();
    final key = '$_firstScanDonePrefix$vehicleId';
    if (prefs.getBool(key) == true) return;

    // مهلة قصيرة حتى يستقر الاتصال وتُتاح خصائص FFE1/FFE2.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!_connected || _healthScanning) return;
    // جهاز صامت: فحص ناقص الآن يُسجَّل «تم» ولا يُعاد. يُترك لاتصال قادم.
    if (bleService.firmwareUncertain) return;
    await _vinCheck;
    if (!_connected || _healthScanning) return;

    if (await _performFirstConnectionScan()) await prefs.setBool(key, true);
  }

  Future<bool> _performFirstConnectionScan() async {
    if (_healthScanning || !canDiagnose) return false;
    if (firmwareV2) {
      // فيرموير v2: الفحص الأول = الفحص الشامل للقراءة فقط.
      final result = await runComprehensiveScan(mode: ScanMode.firstConnection);
      return result != null &&
          result.completeness != ScanCompleteness.failed &&
          result.faultsRead;
    }
    final registeredVehicleId = _vehicleDetails!.id;
    _healthScanning = true;
    _healthFirstScanActive = true;
    notifyListeners();

    final startedAt = DateTime.now().toUtc();
    final raw = <DiagnosticRawRecord>[];
    final unavailable = <UnavailableFeature>[];

    Future<String?> send(
      String command, {
      Duration timeout = const Duration(seconds: 6),
    }) async {
      if (!canDiagnose || _busy) return null;
      try {
        return await bleService.sendCommand(command, timeout: timeout);
      } catch (error) {
        log('HEALTH FIRST SCAN: تعذر "$command": $error');
        return null;
      }
    }

    void record(
      String command,
      String? response,
      String summary, {
      DataQuality quality = DataQuality.good,
      String? error,
    }) {
      raw.add(
        DiagnosticRawRecord(
          id: 'raw-${DateTime.now().microsecondsSinceEpoch}-$command',
          command: command,
          rawResponse: (response ?? '').trim(),
          decodedSummary: summary,
          recordedAt: DateTime.now().toUtc(),
          source: ObservationOrigin.ecu,
          quality: response == null ? DataQuality.unavailable : quality,
          error: error,
        ),
      );
    }

    try {
      // 1) رقم الهيكل أولاً لرفع دقة هوية السجل قبل حفظ الجلسة.
      final vin = await readVin();
      if (!canDiagnose || _vehicleDetails?.id != registeredVehicleId) {
        return false;
      }
      record('VIN', vin, vin == null ? 'رقم الهيكل غير متاح' : 'VIN=$vin');
      if (vin == null) {
        unavailable.add(
          const UnavailableFeature(
            feature: 'VIN',
            reason: 'لم يرد الجهاز برقم الهيكل عبر الأمر VIN/0902.',
          ),
        );
      }

      // 2) PID المدعومة وحالة MIL/الجاهزية.
      final supported = await send('0100\r');
      record(
          '0100',
          supported,
          supported == null
              ? 'قائمة PID المدعومة غير متاحة'
              : 'رد PID المدعومة: ${supported.trim()}');
      final milResponse = await send(ObdCommands.readMil);
      record('0101', milResponse,
          milResponse == null ? 'حالة MIL غير متاحة' : 'تمت قراءة حالة MIL');
      MilStatus? mil;
      if (milResponse != null && !ObdParser.isError(milResponse)) {
        mil = ObdParser.parseMilStatus(milResponse);
        if (mil != null && _vehicleDetails?.id == registeredVehicleId) {
          _lastMilStatus = mil;
        }
      } else {
        unavailable.add(
          const UnavailableFeature(
            feature: 'MIL / I/M readiness',
            reason: 'لم تُقرأ حالة المصباح أو الجاهزية من PID 01.',
          ),
        );
      }

      // 3) أكواد الأعطال (قراءة فقط) — readDtc يتولى المحاولتين 03/DTCS?
      //    وتسجيل السجل العام، مع تعطيل التسجيل التلقائي هنا.
      final dtcResponse = await readDtc();
      final codes = dtcResponse == null || ObdParser.isError(dtcResponse)
          ? const <String>[]
          : ObdParser.parseDtc(dtcResponse);
      if (dtcResponse == null || ObdParser.isError(dtcResponse)) {
        unavailable.add(
          const UnavailableFeature(
            feature: 'DTC Mode 03',
            reason: 'لم يستجب الجهاز لأمر قراءة الأكواد 03 أو DTCS?.',
          ),
        );
      }

      // 4) إطار التجميد كقراءة مساندة دون تغيير قائمة الأعطال المعروضة.
      final freezeResponse = await send(ObdCommands.readFreezeFrame);
      final freezeCodes =
          freezeResponse == null || ObdParser.isError(freezeResponse)
              ? const <String>[]
              : ObdParser.parseDtc(freezeResponse);
      record(
        '02',
        freezeResponse,
        freezeCodes.isEmpty
            ? 'لا أكواد إطار تجميد أو الأمر غير مدعوم'
            : freezeCodes.join('، '),
        quality: freezeCodes.isEmpty ? DataQuality.partial : DataQuality.good,
      );
      if (freezeResponse == null || ObdParser.isError(freezeResponse)) {
        unavailable.add(
          const UnavailableFeature(
            feature: 'Freeze Frame (Mode 02)',
            reason: 'الأمر 02 غير مدعوم أو لم يرد.',
          ),
        );
      }

      // 5) لقطة حساسات حية (فقط ما يرد به الجهاز).
      final liveReadings = <SensorReading>[];
      Future<void> readSensor({
        required String key,
        required String command,
        required int pid,
      }) async {
        final response = await send(command);
        if (response == null || ObdParser.isError(response)) {
          record(command, response,
              'قراءة ${HealthSensorKeys.label(key)} غير متاحة',
              quality: DataQuality.unavailable);
          return;
        }
        try {
          final reading = ObdParser.parsePid(pid: pid, response: response);
          record(command, response,
              '${HealthSensorKeys.label(key)} = ${reading.value} ${reading.unit}');
          liveReadings.add(
            SensorReading(
              id: 'read-${DateTime.now().microsecondsSinceEpoch}-$key',
              vehicleId: _healthVehicleId ?? 'unknown',
              key: key,
              label: HealthSensorKeys.label(key),
              value: reading.value,
              unit: HealthSensorKeys.unit(key),
              recordedAt: DateTime.now().toUtc(),
              source: ObservationOrigin.ecu,
              pid: pid,
              raw: response.trim(),
            ),
          );
        } catch (_) {
          record(
              command, response, 'تعذر فك قراءة ${HealthSensorKeys.label(key)}',
              quality: DataQuality.partial);
        }
      }

      await readSensor(
        key: HealthSensorKeys.rpm,
        command: ObdCommands.readRpm,
        pid: 0x0C,
      );
      await readSensor(
        key: HealthSensorKeys.coolant,
        command: ObdCommands.readCoolantTemperature,
        pid: 0x05,
      );

      final batteryResponse = await send(ObdCommands.battery);
      final battery = batteryResponse == null
          ? null
          : double.tryParse(
              batteryResponse.trim().replaceAll(RegExp(r'[^0-9.\-]'), ''));
      if (battery != null) {
        record('BATT', batteryResponse, 'جهد البطارية = $battery V');
        liveReadings.add(
          SensorReading(
            id: 'read-${DateTime.now().microsecondsSinceEpoch}-battery',
            vehicleId: _healthVehicleId ?? 'unknown',
            key: HealthSensorKeys.battery,
            label: HealthSensorKeys.label(HealthSensorKeys.battery),
            value: battery,
            unit: HealthSensorKeys.unit(HealthSensorKeys.battery),
            recordedAt: DateTime.now().toUtc(),
            source: ObservationOrigin.adapter,
            raw: batteryResponse?.trim() ?? '',
          ),
        );
      } else {
        record('BATT', batteryResponse, 'جهد البطارية غير متاح',
            quality: DataQuality.unavailable);
      }

      if (_healthVehicleId == null) {
        await _syncHealthIdentity(allowDefault: true);
      }
      final vehicleId = _healthVehicleId;
      if (vehicleId == null ||
          !canDiagnose ||
          _vehicleDetails?.id != registeredVehicleId) {
        return false;
      }

      final modules = <EcuModuleInfo>[
        EcuModuleInfo(
          id: 'engine',
          name: 'وحدة التحكم بالمحرك (ECM)',
          reachable: dtcResponse != null && !ObdParser.isError(dtcResponse),
          notes: mil != null
              ? 'MIL: ${mil.milOn ? 'مضاء' : 'مطفأ'}، أكواد معلنة: ${mil.dtcCount}'
              : 'حالة MIL غير متاحة',
        ),
      ];
      for (final entry in <(String, String)>[
        ('transmission', 'وحدة ناقل الحركة (TCM)'),
        ('abs', 'وحدة الفرامل ABS'),
        ('srs', 'وحدة الوسائد الهوائية SRS'),
        ('body', 'وحدة الهيكل BCM'),
      ]) {
        modules.add(
          EcuModuleInfo(
            id: entry.$1,
            name: entry.$2,
            reachable: false,
            notes:
                'لا تُقرأ عبر OBD-II العام — تحتاج بروتوكولاً/جهازاً متخصصاً',
          ),
        );
        unavailable.add(
          UnavailableFeature(
            feature: entry.$2,
            reason: 'غير متاحة عبر OBD-II العام في هذه النسخة.',
          ),
        );
      }

      await healthRepository.saveScan(
        DiagnosticScanSession(
          id: 'scan-${startedAt.microsecondsSinceEpoch}',
          vehicleId: vehicleId,
          mode: ScanMode.firstConnection,
          startedAt: startedAt,
          completedAt: DateTime.now().toUtc(),
          status: dtcResponse != null &&
                  !ObdParser.isError(dtcResponse) &&
                  raw.any((item) => item.quality == DataQuality.good)
              ? ScanStatus.completed
              : ScanStatus.partial,
          readOnly: true,
          adapterName: connectedDeviceName,
          vin: _vin,
          modules: modules,
          rawRecords: raw,
          dtcCodes: codes,
          freezeFrameCodes: freezeCodes,
          milOn: mil?.milOn,
          dtcCount: mil?.dtcCount,
          readinessIncomplete: mil?.incompleteTests
                  .map((test) => test.name)
                  .toList(growable: false) ??
              const <String>[],
          unavailable: unavailable,
          dataCoverage: raw.isEmpty
              ? 0
              : raw
                      .where((item) => item.quality != DataQuality.unavailable)
                      .length /
                  raw.length,
          notes: 'فحص أول عند الاتصال — قراءة فقط، بلا مسح أو برمجة.',
        ),
      );

      if (dtcResponse != null && !ObdParser.isError(dtcResponse)) {
        await healthRepository.recordDtcObservation(
          vehicleId: vehicleId,
          scanId: 'scan-${startedAt.microsecondsSinceEpoch}',
          codes: codes,
          observedAt: DateTime.now().toUtc(),
          source: ObservationOrigin.ecu,
          raw: dtcResponse,
          freezeFrameCodes: freezeCodes,
        );
        // قد يصل التحليل قبل حفظ هذا الفحص أو بعده: يُحفظ معه في الحالتين.
        _shownScanId = 'scan-${startedAt.microsecondsSinceEpoch}';
        if (_dtcAnalysis case final analysis?) {
          await _linkAnalysisToScan(codes, analysis, null, registeredVehicleId);
        }
      }

      if (liveReadings.isNotEmpty) {
        final fixed = liveReadings
            .map((item) => item.copyWith(vehicleId: vehicleId))
            .toList();
        await healthRepository.addReadings(fixed);
      }

      await _touchHealthProfile(scanAt: DateTime.now().toUtc());
      await loadHealthData(showLoading: false);
      log('HEALTH FIRST SCAN: اكتمل — ${codes.length} كود، '
          '${raw.length} رد خام، ${liveReadings.length} قراءة حساس.');
      return dtcResponse != null && !ObdParser.isError(dtcResponse);
    } catch (error) {
      _healthError = 'تعذر إكمال الفحص الأول: $error';
      log('HEALTH FIRST SCAN: $error');
      return false;
    } finally {
      _healthScanning = false;
      _healthFirstScanActive = false;
      notifyListeners();
    }
  }

  /// إضافة قراءة إلى مخزن مؤقت ثم كتابتها دفعة واحدة لتقليل الضغط.
  void _queueHealthReading(SensorReading reading) {
    // لا تُحفظ أي قراءة تحت هوية اصطناعية مثل "unknown". تُجمع فقط بعد
    // تثبيت هوية مركبة فعلية كي لا تختلط بيانات مركبات مختلفة.
    if (_healthVehicleId == null || reading.vehicleId == 'unknown') return;
    _pendingHealthReadings.add(reading);
    final last = _lastHealthReadingFlush;
    final dueByTime = last == null ||
        DateTime.now().difference(last) >= _healthReadingFlushInterval;
    if (_pendingHealthReadings.length >= _healthReadingBufferLimit ||
        dueByTime) {
      unawaited(flushHealthReadings());
    }
  }

  /// كتابة القراءات المعلّقة فوراً (تُستدعى قبل الفصل والترحيل).
  Future<void> flushHealthReadings() async {
    if (_pendingHealthReadings.isEmpty) return;
    final batch = List<SensorReading>.from(_pendingHealthReadings);
    final vehicleId = _healthVehicleId;
    _pendingHealthReadings.clear();
    _lastHealthReadingFlush = DateTime.now();
    try {
      await healthRepository.addReadings(batch);
      if (_healthVehicleId != vehicleId) return;
      if (_healthLoading) _savedWhileLoading.addAll(batch);
      _healthReadings = _withNewReadings(_healthReadings, batch);
      _recomputeHealthAssessment();
      notifyListeners();
    } catch (error) {
      _healthError = 'تعذر حفظ قراءات الحساسات: $error';
      log('HEALTH: $error');
      notifyListeners();
    }
  }

  /// آخر 4000 قراءة مرتبة زمنياً. قائمة جديدة دائماً: القديمة قد تكون معروضة.
  static List<SensorReading> _withNewReadings(
      List<SensorReading> current, List<SensorReading> added) {
    final all = <SensorReading>[...current, ...added];
    for (var i = max(1, current.length); i < all.length; i++) {
      if (all[i].recordedAt.isBefore(all[i - 1].recordedAt)) {
        all.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
        break;
      }
    }
    return all.length > 4000 ? all.sublist(all.length - 4000) : all;
  }

  SensorReading _healthReading({
    required String key,
    required num value,
    int? pid,
    ObservationOrigin source = ObservationOrigin.ecu,
    String raw = '',
  }) {
    final now = DateTime.now().toUtc();
    return SensorReading(
      id: 'read-${now.microsecondsSinceEpoch}-$key',
      vehicleId: _healthVehicleId ?? 'unknown',
      key: key,
      label: HealthSensorKeys.label(key),
      value: value,
      unit: HealthSensorKeys.unit(key),
      recordedAt: now,
      source: source,
      pid: pid,
      raw: raw,
    );
  }

  /// إضافة سجل صيانة/إصلاح مع لقطة قبل الإصلاح (الدرجة والأكواد).
  Future<MaintenanceRecord?> addMaintenanceRecord({
    required MaintenanceType type,
    required String title,
    String description = '',
    DateTime? performedAt,
    double? odometerKm,
    List<String> partsReplaced = const <String>[],
    String workshop = '',
    String notes = '',
  }) async {
    if (!can(FleetPermission.createMaintenance)) {
      _healthError = permissionDenied;
      notifyListeners();
      return null;
    }
    await _syncHealthIdentity(allowDefault: true);
    final vehicleId = _healthVehicleId;
    if (vehicleId == null) {
      _healthError = 'لا توجد هوية مركبة لحفظ سجل الصيانة.';
      notifyListeners();
      return null;
    }
    if (title.trim().isEmpty) {
      _healthError = 'عنوان سجل الصيانة مطلوب.';
      notifyListeners();
      return null;
    }

    final now = DateTime.now().toUtc();
    final assessment = _healthAssessment;
    final beforeCodes = _healthDtcRecords
        .where((record) => record.activeInLatestScan)
        .map((record) => record.code)
        .toList(growable: false);
    final record = MaintenanceRecord(
      id: 'maint-${now.microsecondsSinceEpoch}',
      vehicleId: vehicleId,
      type: type,
      title: title.trim(),
      description: description.trim(),
      performedAt: performedAt?.toUtc() ?? now,
      createdAt: now,
      odometerKm: odometerKm,
      partsReplaced: partsReplaced,
      workshop: workshop.trim(),
      notes: notes.trim(),
      scoreBefore: assessment?.overallScore,
      confidenceBefore: assessment?.overallConfidence,
      dtcCodesBefore: beforeCodes,
      scanIdBefore: _healthScans.isEmpty ? null : _healthScans.first.id,
    );

    try {
      await healthRepository.saveMaintenance(record);
      _healthMaintenance = [record, ..._healthMaintenance]
        ..sort((a, b) => b.performedAt.compareTo(a.performedAt));
      _recomputeHealthAssessment();
      _healthError = null;
      notifyListeners();
      return record;
    } on HealthRepositoryException catch (error) {
      _healthError = error.message;
      notifyListeners();
      return null;
    } catch (error) {
      _healthError = 'تعذر حفظ سجل الصيانة: $error';
      notifyListeners();
      return null;
    }
  }

  /// فحص ما قبل الإصلاح. إن حُذف من السجل أو لم تكن فيه كل أكواد السجل
  /// (لقطة حية مثلاً)، تُستخدم الأكواد المحفوظة مع سجل الصيانة نفسه.
  DiagnosticScanSession _scanBeforeRepair(MaintenanceRecord record) {
    final saved = _healthScans
        .where((scan) => scan.id == record.scanIdBefore)
        .firstOrNull;
    if (saved != null &&
        ScanComparison.usable(saved) &&
        ScanFaults.fromSession(saved)
            .states
            .keys
            .toSet()
            .containsAll(record.dtcCodesBefore)) {
      return saved;
    }
    return DiagnosticScanSession(
      id: record.scanIdBefore ?? '',
      vehicleId: record.vehicleId,
      mode: ScanMode.manual,
      startedAt: record.createdAt,
      status: ScanStatus.completed,
      readOnly: true,
      dtcCodes: record.dtcCodesBefore,
    );
  }

  /// التحقق من إصلاح بمقارنة الأكواد والدرجة قبل/بعد فحص لاحق.
  Future<MaintenanceRecord?> verifyMaintenanceRecord(String recordId) async {
    await flushHealthReadings();
    await loadHealthData(showLoading: false);
    MaintenanceRecord? record;
    for (final item in _healthMaintenance) {
      if (item.id == recordId) {
        record = item;
        break;
      }
    }
    if (record == null) {
      _healthError = 'سجل الصيانة غير موجود.';
      notifyListeners();
      return null;
    }

    final createdAt = record.createdAt;
    final laterScans = _healthScans
        .where((scan) =>
            scan.status == ScanStatus.completed &&
            ScanComparison.usable(scan) &&
            (scan.completedAt ?? scan.startedAt).isAfter(createdAt))
        .toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    if (laterScans.isEmpty) {
      _healthError =
          'يلزم إجراء فحص مكتمل بعد تسجيل الصيانة قبل التحقق من الإصلاح.';
      notifyListeners();
      return null;
    }

    final after = laterScans.first;
    final comparison = ScanComparison.of(_scanBeforeRepair(record), after);
    final resolved = <String>[
      ...comparison.codes(FaultFate.confirmed),
      ...comparison.codes(FaultFate.waiting),
      ...comparison.codes(FaultFate.notTestable),
    ]..sort();
    final persisting = comparison.codes(FaultFate.stayed);
    final added = comparison.codes(FaultFate.appeared);
    final scoreBefore = record.scoreBefore;
    final scoreAfter = _healthAssessment?.overallScore;

    RepairOutcome outcome;
    if (scoreBefore == null || scoreAfter == null) {
      outcome = RepairOutcome.insufficientData;
    } else if (added.isNotEmpty || scoreAfter < scoreBefore - 1) {
      outcome = RepairOutcome.worse;
    } else if (comparison.unconfirmed ||
        comparison.count(FaultFate.notComparable) > 0) {
      // اختفاء الكود وحده قد يكون مسحاً لا إصلاحاً.
      outcome = RepairOutcome.insufficientData;
    } else if (resolved.isNotEmpty || scoreAfter > scoreBefore + 1) {
      outcome = RepairOutcome.improved;
    } else {
      outcome = RepairOutcome.unchanged;
    }

    final verification = RepairVerification(
      verifiedAt: DateTime.now().toUtc(),
      outcome: outcome,
      scanId: after.id,
      scoreBefore: scoreBefore,
      scoreAfter: scoreAfter,
      confidenceAfter: _healthAssessment?.overallConfidence,
      resolvedCodes: resolved,
      persistingCodes: persisting,
      newCodes: added,
      notes: scoreBefore == null || scoreAfter == null
          ? 'لا تتوفر درجة قبل وبعد — يلزم فحص قبل الإصلاح وفحص لاحق.'
          : outcome != RepairOutcome.insufficientData
              ? 'التحقق يعتمد على بيانات هذا الجهاز وقد يتأثر بمسح الأكواد أو دورة القيادة.'
              : comparison.count(FaultFate.waiting) > 0
                  ? 'اختفت الأعطال ولم تكمل السيارة اختبار نفسها. قُدها عدة '
                      'أيام، ثم أجرِ فحصاً شاملاً وتحقق مرة أخرى.'
                  : comparison.unconfirmed
                      ? 'لا تختبر السيارة هذا النوع من الأعطال بنفسها. اطلب من '
                          'الورشة تأكيد الإصلاح.'
                      : 'لم تُقرأ كل أنواع الأعطال في الفحصين. أجرِ فحصاً '
                          'شاملاً وتحقق مرة أخرى.',
    );

    final updated = record.copyWith(verification: verification);
    try {
      await healthRepository.saveMaintenance(updated);
      _healthMaintenance = <MaintenanceRecord>[
        for (final item in _healthMaintenance)
          if (item.id == updated.id) updated else item,
      ]..sort((a, b) => b.performedAt.compareTo(a.performedAt));
      _healthError = null;
      notifyListeners();
      return updated;
    } on HealthRepositoryException catch (error) {
      _healthError = error.message;
      notifyListeners();
      return null;
    }
  }

  Future<void> deleteMaintenanceRecord(String recordId) async {
    final vehicleId = _healthVehicleId;
    if (vehicleId == null) return;
    try {
      await healthRepository.deleteMaintenance(vehicleId, recordId);
      _healthMaintenance =
          _healthMaintenance.where((item) => item.id != recordId).toList();
      _recomputeHealthAssessment();
      _healthError = null;
      notifyListeners();
    } on HealthRepositoryException catch (error) {
      _healthError = error.message;
      notifyListeners();
    }
  }

  Future<void> deleteHealthRecord() async {
    final vehicleId = _healthVehicleId;
    if (vehicleId == null) return;
    try {
      await flushHealthReadings();
      await healthRepository.deleteVehicleData(vehicleId);
      _healthProfile = null;
      _healthScans = <DiagnosticScanSession>[];
      _healthDtcRecords = <DtcRecord>[];
      _healthReadings = <SensorReading>[];
      _healthMaintenance = <MaintenanceRecord>[];
      _healthAssessment = null;
      _healthLoaded = false;
      _healthError = null;
      notifyListeners();
      await loadHealthData();
    } on HealthRepositoryException catch (error) {
      _healthError = error.message;
      notifyListeners();
    }
  }

  Future<String?> sendManualCommand(String typed) async {
    typed = typed.trim();

    if (typed.isEmpty) {
      _error = 'أدخل أمراً أولاً (مثال: 010C أو BATT).';
      notifyListeners();
      return null;
    }
    if (_busy) {
      _error = 'هناك أمر قيد التنفيذ حالياً؛ انتظر انتهاءه ثم أعد الإرسال.';
      notifyListeners();
      return null;
    }

    _lastPidReading = null;

    final normalized =
        typed.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9_?=>]'), '');

    if (normalized.isEmpty) {
      _error = 'أمر غير صالح: "$typed"';
      notifyListeners();
      return null;
    }

    // قراءة فقط وبصلاحية الحساب: المنفذ اليدوي لا يتجاوز حراسة الشاشات.
    final permission = ManualCommandPolicy.permissionFor(normalized);
    if (permission == null) {
      _error = ManualCommandPolicy.deniedMessage(normalized);
      notifyListeners();
      return null;
    }
    if (!_allowed(permission)) return null;

    final pidMatch = RegExp(r'^01([0-9A-F]{2})$').firstMatch(normalized);
    if (pidMatch != null) {
      final pid = int.parse(pidMatch.group(1)!, radix: 16);
      final (label, _) = ObdParser.pidMetadata(pid);
      return (await readPid(pid, 'فحص $label'))?.raw;
    }

    // أوامر الأعطال: "03" القياسي أو "DTCS?"/"DTC?" (فيرموير مرقّع)
    // → قارئ وضع 03، و"02" القياسي → قارئ إطار التجميد (وضع 02).
    final dtcMatch = RegExp(r'^(0?3|DTCS\?|DTC\?)$').hasMatch(normalized);
    if (dtcMatch) {
      log('DTC FLOW: الأمر اليدوي "$normalized" أُعيد توجيهه إلى قارئ أكواد الأعطال.');
      return readDtc();
    }
    final freezeMatch = RegExp(r'^0?2$').hasMatch(normalized);
    if (freezeMatch) {
      log('DTC FLOW (02): الأمر اليدوي "$normalized" أُعيد توجيهه إلى '
          'قارئ أكواد إطار التجميد.');
      return readDtcFreezeFrame();
    }

    final command = normalized.endsWith('\r') ? normalized : '$normalized\r';
    return executeCommand('أمر يدوي: $normalized', command);
  }

  /// تشغيل/إيقاف الجمع التلقائي للبيانات الحية (تفضيل محفوظ). الجمع يبدأ
  /// تلقائياً بعد الاتصال بالمركبة ولا يتطلب هذا الاستدعاء؛ الإيقاف هنا
  /// اختيار صريح من المستخدم ويبقى حتى يعيد تشغيله.
  void toggleLive(bool enabled) {
    if (enabled && !_guardDiagnostics()) return;
    // المركبات غير المدعومة (قبل 1996) لا تُقرأ منها بيانات حية.
    if (enabled && vehicleUnsupported) {
      _error = 'المركبة غير مدعومة: $vehicleLabel — القراءة الحية '
          'متاحة لمركبات سنة $minObdYear فأحدث فقط.';
      notifyListeners();
      return;
    }
    final prefs = monitoringSettings.preferences;
    if (prefs.sensorMonitoring != enabled) {
      unawaited(
          monitoringSettings.update(prefs.copyWith(sensorMonitoring: enabled)));
    }
    _refreshMonitoring();
    if (enabled && _liveEnabled) monitor.collectNow();
  }

  /// يوقف الجمع مؤقتاً لهذه الهوية (انقطاع، تغيير مركبة، VIN مختلف). القيم
  /// السابقة تبقى معروضة "قديمة"؛ يُستأنف الجمع تلقائياً حين تعود الشروط.
  void _stopLive() {
    _liveRpm = null;
    _liveSpeed = null;
    engineIdle.reset();
    _driveLock
      ..onDisconnected(tripLog.activeTrip?.id)
      ..onSpeed(moving: false);
    _liveCoolant = null;
    _liveBattery = null;
    _liveStft = null;
    _liveLtft = null;
    _liveLastUpdate = null;
    _liveAlerts.reset();
    anomalyTracker.resetPotential();
    _liveSupportedPids = null;
    _liveTickCount = 0;
    if (_liveRecording) unawaited(stopLiveRecording());
    unawaited(baseline.flush());
    unawaited(flushHealthReadings());
    if (_liveEnabled) {
      _liveEnabled = false;
      notifyListeners();
    }
  }

  /// دورة جمع واحدة (يستدعيها [monitor] حسب الفترة المتكيّفة). يعيد true
  /// إن قُرئت أي قيمة.
  Future<bool> _liveTick() async {
    if (!canDiagnose ||
        !_liveEnabled ||
        bleService.identifying ||
        _busy ||
        _liveFetching ||
        _comprehensiveScanning ||
        _healthScanning ||
        bodySignals.scanning ||
        vehicleUnsupported) {
      return false;
    }
    _liveFetching = true;
    final activeId = _vehicleDetails!.id;
    try {
      final values = firmwareV2
          ? await _readLiveValuesV2()
          : await _readLiveValuesLegacy();
      // التواصل مع ECU يُستدل عليه من قيم ECU فعلاً (جهد المحوّل لا يكفي).
      final fromEcu = values.keys.any((k) => k != HealthSensorKeys.battery);
      // شُغّل المفتاح بعد الاتصال: تُعرف السيارة قبل أن تُنسب إليها القيم.
      if (fromEcu && _vinCheckDue) await _checkVin(carAnswers: true);
      if (!canDiagnose || !_liveEnabled || _vehicleDetails?.id != activeId) {
        return false;
      }
      if (fromEcu) {
        _liveEmptyTicks = 0;
        _ecuCommunicating = true;
      } else if (++_liveEmptyTicks >= 3) {
        _ecuCommunicating = false;
      }
      // لا نعرض إلا قيماً ردّ بها الجهاز فعلاً — لا بيانات مصطنعة.
      _ingestLiveValues(values, DateTime.now());
      engineIdle.update(DateTime.now(),
          rpm: _liveRpm,
          speed: _liveSpeed,
          ecuSilent: _ecuCommunicating == false);
      if (batterySaving != _wasSaving) {
        _wasSaving = batterySaving;
        _refreshMonitoring();
      }
      // موقع الرحلة ضمن الدورة نفسها: لا مؤقّت ولا تزاحم مع قراءات المركبة.
      final trip = tripLog.activeTrip;
      if (trip != null) {
        final gnss = tripRoutes.gnss;
        if (gnss.status != GnssStatus.unsupported &&
            bleService.firmwareInfo?.capabilities['GNSS'] == '0') {
          gnss.reset(supported: false);
        }
        await tripRoutes.poll(vehicleId: trip.vehicleId, tripId: trip.id);
      }
      if (supportsBodySignals && !vinMismatch) await bodySignals.poll();
      _reportToFleet();
      return values.isNotEmpty;
    } finally {
      _liveFetching = false;
      notifyListeners();
    }
  }

  /// لقطة للأسطول من القراءات نفسها. بلا انتظار: لا تؤخر القراءة التالية.
  void _reportToFleet() {
    final id = _vehicleDetails?.id;
    final membership = access.membership;
    if (id == null || membership == null || !canDiagnose) return;
    final now = DateTime.now();
    double? fresh(String key) {
      final value = _liveValues[key];
      return value == null || now.difference(value.updatedAt) > liveStaleAfter
          ? null
          : value.value.toDouble();
    }

    final point = tripLog.activeTrip == null ? null : tripRoutes.last;
    unawaited(fleetTelemetry.offer(
      membership.fleetId,
      FleetSample(
        vehicleId: id,
        at: now,
        speedKmh: fresh(HealthSensorKeys.speed),
        fuelPercent: fresh(HealthSensorKeys.fuelLevel),
        batteryVoltage: fresh(HealthSensorKeys.battery),
        coolantC: fresh(HealthSensorKeys.coolant),
        activeFaults: _hasReadDtc ? _dtcCodes.length : null,
        location: point == null
            ? null
            : FleetLocation(
                latitude: point.latitude,
                longitude: point.longitude,
                at: point.at,
                heading: point.headingDeg?.toDouble(),
              ),
      ),
    ));
  }

  Future<T?> _readLiveMetric<T extends num>({
    required String label,
    required String command,
    required T? Function(String response) parse,
    Duration timeout = const Duration(seconds: 3),
    CommandPriority priority = CommandPriority.normal,
  }) async {
    if (!canDiagnose) return null;
    try {
      final response = await bleService.sendCommand(
        command,
        timeout: timeout,
        priority: priority,
      );
      final value = parse(response);
      if (value != null) log('LIVE: $label = $value');
      return value;
    } catch (error) {
      log('LIVE: تعذر قراءة $label: $error');
      return null;
    }
  }

  // ============================================================
  // الجهاز والفيرموير (بروتوكول BLE v2) — حالة منفصلة عن المركبة
  // ============================================================

  bool _userRequestedDisconnect = false;
  String _lastConnectedDeviceName = '';
  VehicleLinkState _lastVehicleLink = VehicleLinkState.unknown;

  FirmwareInfo? get firmwareInfo => bleService.firmwareInfo;
  DeviceRuntimeStatus? get deviceStatus => bleService.deviceStatus;
  VehicleLinkState get vehicleLink => bleService.vehicleLink;
  BleLinkStats get linkStats => bleService.stats;
  int? get bleMtu => bleService.mtu;
  String? get lastKnownDeviceName => bleService.lastDeviceName;

  /// فيرموير يدعم بروتوكول v2 (تمرير OBD للقراءة فقط، VER?/CAP?).
  bool get firmwareV2 =>
      firmwareInfo != null &&
      !firmwareInfo!.isLegacy &&
      firmwareInfo!.supportsObdPassthrough;

  String? get firmwareLabel {
    final info = firmwareInfo;
    if (info == null) return null;
    return info.isLegacy
        ? 'firmware BLE v1 (legacy)'
        : '${info.name ?? 'firmware'} ${info.version ?? '?'} / BLE v${info.protocolVersion}';
  }

  /// قراءة STAT? (v2)؛ null عند عدم الرد أو فيرموير v1.
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async {
    final status = await bleService.refreshDeviceStatus();
    notifyListeners();
    return status;
  }

  // ============================================================
  // كشف بروتوكول المركبة وأدوات الاتصال (فيرموير 5.2.0+)
  // ============================================================

  static const String _appVersion = '0.1.0+1';
  static const String _vehicleProtocolKey = 'vehicle_protocol_map_v1';

  /// الفيرموير يدعم DET?/PROTOS?/DETLOG? وأدوات الاتصال.
  bool get supportsDetection =>
      connected && (firmwareInfo?.supportsDetection ?? false);

  /// الفيرموير يستقبل ما تبثه السيارة (الأبواب والأضواء).
  bool get supportsBodySignals =>
      connected && (firmwareInfo?.supportsBodySignals ?? false);
  DetectionStatus? get detectionStatus => bleService.detectionStatus;
  ObdProtocolCatalog? get protocolCatalog => bleService.protocolCatalog;

  bool _detectionActionBusy = false;
  bool get detectionActionBusy => _detectionActionBusy;
  String? _lastHintedVehicle;
  int? _savedVehicleProtocol;

  /// البروتوكول المحفوظ لهذه المركبة في التطبيق (آخر بروتوكول نجح معها).
  int? get savedVehicleProtocol => _savedVehicleProtocol;

  /// حالة الاتصال الكاملة: لا يُعدّ اتصال Bluetooth اتصالاً بالمركبة.
  VehicleConnectionPhase get connectionPhase => deriveConnectionPhase(
        bluetoothConnected: connected,
        reconnecting: _status == ObdConnectionStatus.reconnecting,
        firmwareKnown: firmwareInfo != null,
        standby: deviceStatus?.standby == true ||
            vehicleLink == VehicleLinkState.standby,
        detection:
            firmwareInfo?.supportsDetection == true ? detectionStatus : null,
        ecuActive: vehicleLink == VehicleLinkState.active,
        ecuSilent: vehicleLink == VehicleLinkState.noResponse,
      );

  /// متابعة تقدم الكشف (كل ثانيتين) أثناء عرض شاشة تستخدمه.
  void watchDetection(bool watching) => bleService.watchDetection(watching);

  Future<DetectionStatus?> refreshDetectionStatus() async {
    final status = await bleService.refreshDetectionStatus();
    notifyListeners();
    return status;
  }

  Future<String?> _detectionAction(String command, String done) async {
    if (_detectionActionBusy) return null;
    _detectionActionBusy = true;
    _error = null;
    notifyListeners();
    try {
      final response = await bleService.sendDetectionCommand(command);
      log('DET: $command -> $response');
      return response == 'OK:CONNECTED'
          ? 'المركبة متصلة بالفعل — لا حاجة لإعادة المحاولة.'
          : response == 'OK:RUNNING'
              ? 'الكشف جارٍ بالفعل.'
              : response == 'OK:VOLATILE'
                  ? '$done (تعذر حفظه في ذاكرة الجهاز؛ يُطبّق حتى إعادة التشغيل).'
                  : done;
    } catch (error) {
      _error = 'تعذر تنفيذ $command: $error';
      return null;
    } finally {
      _detectionActionBusy = false;
      notifyListeners();
    }
  }

  /// إعادة محاولة الاتصال بالمركبة الآن (DETECT).
  Future<String?> retryVehicleConnection() =>
      _detectionAction('DETECT', 'بدأت محاولة اتصال جديدة بالمركبة.');

  /// إعادة كشف البروتوكول بكل البروتوكولات المدعومة (DETECT FULL).
  Future<String?> restartProtocolDetection() => _detectionAction(
      'DETECT FULL', 'بدأت جولة كشف كاملة لكل البروتوكولات المدعومة.');

  /// إغلاق جلسة التشخيص الحالية وبدء اتصال جديد (OBDRESET).
  Future<String?> resetDiagnosticSession() =>
      _detectionAction('OBDRESET', 'أُعيد ضبط جلسة التشخيص وسيُعاد الاتصال.');

  /// مسح البروتوكول المختار والمحفوظ في الجهاز (PROTOCLR) وفي التطبيق.
  Future<String?> clearProtocolCache() async {
    final result = await _detectionAction(
        'PROTOCLR', 'مُسح البروتوكول المحفوظ؛ عاد الجهاز إلى الكشف التلقائي.');
    if (result != null) {
      await _storeVehicleProtocol(null);
      _lastHintedVehicle = null;
    }
    return result;
  }

  /// اختيار بروتوكول يدوياً (null = كشف تلقائي). يقبل فقط ما يعلنه PROTOS?.
  Future<String?> selectVehicleProtocol(int? protocolId) {
    final catalog = protocolCatalog;
    if (protocolId != null &&
        (catalog == null ||
            catalog.byId(protocolId) == null ||
            !catalog.byId(protocolId)!.manual)) {
      _error = 'هذا البروتوكول غير مدعوم في الجهاز.';
      notifyListeners();
      return Future<String?>.value(null);
    }
    final arg = protocolId == null
        ? 'AUTO'
        : protocolId.toRadixString(16).toUpperCase();
    final label = protocolId == null
        ? 'الكشف التلقائي'
        : catalog!.byId(protocolId)!.label;
    return _detectionAction('PROTO=$arg', 'تم اختيار: $label');
  }

  /// تقرير سجل الكشف (نص) للتصدير/المشاركة — بلا VIN أو بيانات شخصية.
  Future<String> buildDetectionLogReport() async {
    final entries = await bleService.fetchDetectionLog();
    final status = await bleService.refreshDetectionStatus() ?? detectionStatus;
    final info = firmwareInfo;
    return buildDetectionReport(
      generatedAt: DateTime.now(),
      appVersion: _appVersion,
      firmware: info == null
          ? null
          : '${info.name ?? 'firmware'} ${info.version ?? '?'} '
              '(BLE protocol v${info.protocolVersion}, build ${info.build ?? '?'})',
      deviceType: info?.capabilities['DEV'],
      deviceId: connectedDeviceId,
      bluetoothState: _status.name,
      mtu: bleMtu,
      phase: connectionPhase,
      status: status,
      catalog: protocolCatalog,
      entries: entries,
    );
  }

  String? get _protocolVehicleKey {
    final id = _vehicleDetails?.id.trim();
    return id == null || id.isEmpty ? null : id;
  }

  Future<Map<String, dynamic>> _readVehicleProtocols() async {
    try {
      final prefs = await storage.prefs();
      final raw = prefs.getString(_vehicleProtocolKey);
      final decoded = raw == null ? null : jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
    } catch (error) {
      log('DET: تعذر قراءة بروتوكولات المركبات: $error');
      return {};
    }
  }

  Future<void> _storeVehicleProtocol(int? protocolId) async {
    final key = _protocolVehicleKey;
    if (key == null) return;
    final map = await _readVehicleProtocols();
    if (protocolId == null) {
      map.remove(key);
    } else {
      map[key] = protocolId;
    }
    _savedVehicleProtocol = protocolId;
    try {
      final prefs = await storage.prefs();
      await prefs.setString(_vehicleProtocolKey, jsonEncode(map));
    } catch (error) {
      log('DET: تعذر حفظ بروتوكول المركبة: $error');
    }
  }

  /// يربط البروتوكول الناجح بالمركبة النشطة، ويقترحه على الجهاز (PHINT=)
  /// عند الاتصال إن لم يكن الجهاز يعرفه بعد.
  Future<void> _syncVehicleProtocol(DetectionStatus status) async {
    final key = _protocolVehicleKey;
    if (key == null) return;
    final map = await _readVehicleProtocols();
    final saved = map[key] is int ? map[key] as int : null;
    _savedVehicleProtocol = saved;
    final active = status.activeProtocol;
    if (status.ecuConnected && active != null && active != 0) {
      if (saved != active) await _storeVehicleProtocol(active);
      return;
    }
    if (saved == null ||
        _lastHintedVehicle == key ||
        status.running ||
        status.selectedProtocol != null ||
        status.cachedProtocol == saved ||
        status.hintProtocol == saved) {
      return;
    }
    final option = protocolCatalog?.byId(saved);
    if (option == null || !option.autoCandidate || option.experimental) return;
    _lastHintedVehicle = key;
    try {
      final reply = await bleService.sendDetectionCommand(
          'PHINT=${saved.toRadixString(16).toUpperCase()}');
      log('DET: اقتراح بروتوكول المركبة المحفوظ 0x${option.hexId} -> $reply');
    } catch (error) {
      log('DET: تعذر إرسال PHINT: $error');
    }
  }

  BluetoothAdapterState get bluetoothAdapterState => bleService.adapterState;
  String? get lastDeviceId => bleService.lastDeviceId;
  DateTime? get connectedAt => bleService.connectedAt;
  String? get connectedDeviceId =>
      bleService.connectedDevice?.remoteId.toString();

  Future<void> _autoReconnect() async {
    if (connected || _status == ObdConnectionStatus.connecting) return;
    try {
      if (await bleService.reconnectToLastDevice()) {
        unawaited(_maybeRunFirstConnectionScan());
      }
    } catch (error) {
      log('BLE: تعذر الاتصال التلقائي بآخر جهاز: $error');
    }
  }

  /// إعادة الاتصال يدوياً بآخر جهاز معروف.
  Future<bool> reconnectLastDevice() async {
    _error = null;
    _busy = true;
    notifyListeners();
    try {
      final ok = await bleService.reconnectToLastDevice();
      if (!ok) _error = 'تعذر الاتصال بآخر جهاز معروف.';
      return ok;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _onDeviceInfoChanged() {
    final link = bleService.vehicleLink;
    if (link != _lastVehicleLink) {
      final previous = _lastVehicleLink;
      _lastVehicleLink = link;
      final vehicleId = _healthVehicleId;
      if (previous == VehicleLinkState.active &&
          (link == VehicleLinkState.noResponse ||
              link == VehicleLinkState.standby) &&
          connected &&
          vehicleId != null &&
          !serverAlerts(vehicleId)) {
        unawaited(notificationCenter.post(alertRules.vehicleCommunicationLost(
          vehicleId,
          link == VehicleLinkState.standby
              ? 'دخل الجهاز وضع الاستعداد (STAT?: STBY=1).'
              : 'الجهاز متصل بالبلوتوث لكن ECU لا تستجيب (STAT?: OBD=0 أو ERR:NO_OBD).',
        )));
      }
    }
    _refreshMonitoring();
    final detection = bleService.detectionStatus;
    if (!connected) {
      _lastHintedVehicle = null;
    } else if (detection != null &&
        !identical(detection, _lastSyncedDetection)) {
      _lastSyncedDetection = detection;
      unawaited(_syncVehicleProtocol(detection));
    }
    notifyListeners();
  }

  DetectionStatus? _lastSyncedDetection;

  // ============================================================
  // المركبة النشطة: حفظ آخر اختيار وربط الجهاز بالمركبة
  // ============================================================

  static const String _selectedVehicleKey = 'selected_vehicle_v1';
  static const String _deviceVehicleMapKey = 'device_vehicle_map_v1';

  void _onActiveVehicleChanged() {
    final details = _vehicleDetails;
    _deviceMayHaveMoved = false;
    _shownScanId = null;
    _liveAlerts.reset();
    // قراءات المركبة السابقة لا تُعرض تحت هوية المركبة الجديدة.
    _liveValues.clear();
    _lastHealthQueued.clear();
    _lastMilStatus = null;
    _reportMilStatus = null;
    _liveRecordings = <Map<String, dynamic>>[];
    _liveSessionStartedAt = null;
    // المساعد يتبع المركبة النشطة: لا محادثة ولا سياق ينتقل بين مركبتين.
    assistant.setVehicle(
        details == null ? null : 'vehicle:${details.id.trim()}',
        label: details?.name);
    if (details == null) {
      maintenanceCenter.clear();
      unawaited(tripLog.load(null));
      _refreshMonitoring();
      return;
    }
    final id = 'vehicle:${details.id.trim()}';
    unawaited(maintenanceCenter.load(id));
    // رحلة حُفظت ولم تصل إلى العداد (إغلاق مفاجئ) تُستكمل هنا مرة واحدة.
    unawaited(tripLog.load(id).then((_) async {
      if (tripLog.vehicleId == id) {
        final trips = tripLog.trips;
        await odometerSync.catchUp(id, trips);
        // الرحلات الأقدم من حد التخزين حُذفت: لا تبقى مساراتها.
        if (trips.length >= TripStore.defaultMaxTrips) {
          await tripRoutes
              .retainOnly(id, <String>{for (final trip in trips) trip.id});
        }
      }
    }));
    unawaited(_pullRemoteOdometer(id));
    unawaited(baseline.load(id));
    unawaited(_loadLiveRecordingsFor(id));
    unawaited(_loadMultiAnalysisCache(id));
    _remoteHealthScore = null;
    _remoteHealthScoreHistory = const <HealthScorePoint>[];
    _remoteHealthScoreError = null;
    unawaited(refreshBackendNotifications());
    unawaited(refreshRemoteHealthScore());
    unawaited(_persistSelectedVehicle(details));
    _vinUnavailable = false;
    unawaited(_checkVin().then((_) => _associateDeviceWithVehicle()));
    _onMonitoredVehicleChanged(id, details.name);
  }

  Future<void> _persistSelectedVehicle(VehicleDetailsRecord details) async {
    try {
      final prefs = await storage.prefs();
      await prefs.setString(_selectedVehicleKey, jsonEncode(details.toJson()));
      await prefs.setBool(_viewOnlyKey, _viewOnly);
    } catch (error) {
      log('VEHICLE: تعذر حفظ المركبة المختارة: $error');
    }
  }

  VehicleDetailsRecord? _decodeVehicle(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final vin = raw['vin'];
    if (id is! String || id.trim().isEmpty || vin is! String) return null;
    if (!VehicleVin.isValid(VehicleVin.normalize(vin))) return null;
    return VehicleDetailsRecord.fromJson(Map<String, dynamic>.from(raw));
  }

  /// استعادة آخر مركبة مسجّلة اختارها المستخدم (بيانات من الخادم سابقاً).
  Future<void> _restoreLastVehicle() async {
    if (_vehicleDetails != null) return;
    await vehicleSpecStore.load();
    try {
      final prefs = await storage.prefs();
      final raw = prefs.getString(_selectedVehicleKey);
      if (raw == null) return;
      final record = _decodeVehicle(jsonDecode(raw));
      if (record == null || _vehicleDetails != null) return;
      // سُحبت المركبة من السائق وهو خارج التطبيق.
      if (accessTo(record.id).blocked) return;
      _viewOnly = prefs.get(_viewOnlyKey) == true;
      _applyRestoredVehicle(record, 'restore');
    } catch (error) {
      log('VEHICLE: تعذر استعادة آخر مركبة: $error');
    }
  }

  void _applyRestoredVehicle(VehicleDetailsRecord record, String reason) {
    _vehicleDetails = record.specs != null
        ? record
        : record.withSpecs(vehicleSpecStore.specsFor(record.id));
    _vehicleDetailsError = null;
    log('VEHICLE: استُعيدت المركبة "${record.name}" ($reason)');
    notifyListeners();
    _onActiveVehicleChanged();
    unawaited(_syncHealthIdentity(allowDefault: _healthLoaded));
    if (_healthLoaded) unawaited(loadHealthData());
  }

  /// ما حُفظ عن آخر مركبة كان فيها الجهاز المتصل.
  Future<Map<String, dynamic>?> _linkedVehicle() async {
    final device = bleService.connectedDevice;
    if (device == null) return null;
    final raw = (await storage.prefs()).getString(_deviceVehicleMapKey);
    final map = raw == null ? null : jsonDecode(raw);
    final linked = map is Map ? map[device.remoteId.toString()] : null;
    return linked is Map ? Map<String, dynamic>.from(linked) : null;
  }

  /// [vinOptional]: أكد المستخدم المركبة رغم غياب رقمها، فلا يُسأل ثانية.
  Future<void> _associateDeviceWithVehicle({bool vinOptional = false}) async {
    final device = bleService.connectedDevice;
    final details = _vehicleDetails;
    if (device == null || details == null || viewOnly || vinMismatch) return;
    final vinRead = _vin != null;
    try {
      final prefs = await storage.prefs();
      final raw = prefs.getString(_deviceVehicleMapKey);
      final map = raw == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final previous = map[device.remoteId.toString()];
      map[device.remoteId.toString()] = <String, dynamic>{
        ...details.toJson(),
        'vinRead': vinRead ||
            (!vinOptional &&
                previous is Map &&
                previous['id'] == details.id &&
                previous['vinRead'] == true),
      };
      await prefs.setString(_deviceVehicleMapKey, jsonEncode(map));
    } catch (error) {
      log('VEHICLE: تعذر ربط الجهاز بالمركبة: $error');
    }
  }

  /// الجهاز نفسه رُبط سابقاً بهذه المركبة: لا حاجة لتأكيد جديد.
  Future<void> _clearViewOnlyIfKnown(String deviceId) async {
    final raw = (await storage.prefs()).getString(_deviceVehicleMapKey);
    if (raw == null) return;
    try {
      final map = jsonDecode(raw);
      final record = _decodeVehicle(map is Map ? map[deviceId] : null);
      if (record != null && record.id == _vehicleDetails?.id) {
        _viewOnly = false;
        notifyListeners();
      }
    } on FormatException {
      // ربط تالف: يبقى العرض فقط حتى يؤكد المستخدم.
    }
  }

  /// عند الاتصال: إن لم تُختر مركبة، تُستعاد المركبة المرتبطة بهذا الجهاز.
  Future<void> _autoAssociateVehicle() async {
    final device = bleService.connectedDevice;
    if (device == null) return;
    if (_vehicleDetails != null) {
      await _checkVin();
      if (_viewOnly) await _clearViewOnlyIfKnown(device.remoteId.toString());
      await _associateDeviceWithVehicle();
      return;
    }
    try {
      final prefs = await storage.prefs();
      final raw = prefs.getString(_deviceVehicleMapKey);
      if (raw == null) return;
      final map = jsonDecode(raw);
      if (map is! Map) return;
      final record = _decodeVehicle(map[device.remoteId.toString()]);
      if (record != null &&
          _vehicleDetails == null &&
          !accessTo(record.id).blocked) {
        _applyRestoredVehicle(record, 'device association');
      }
    } catch (error) {
      log('VEHICLE: تعذر قراءة ربط الجهاز بالمركبة: $error');
    }
  }

  // ============================================================
  // الفحص الشامل (قراءة فقط)
  // ============================================================

  bool _comprehensiveScanning = false;
  bool get comprehensiveScanning => _comprehensiveScanning;
  ScanProgress? _scanProgress;
  ScanProgress? get scanProgress => _scanProgress;
  ComprehensiveScanResult? _lastScanResult;
  ComprehensiveScanResult? get lastScanResult => _lastScanResult;
  List<ScannedDtc> _scannedDtcs = <ScannedDtc>[];

  /// الأكواد بحالتها ووحدة التحكم المبلّغة (آخر قراءة).
  List<ScannedDtc> get scannedDtcs => List.unmodifiable(_scannedDtcs);
  List<FreezeFrameRecord> _freezeFrames = <FreezeFrameRecord>[];
  List<FreezeFrameRecord> get freezeFrames => List.unmodifiable(_freezeFrames);

  /// حالات كود معيّن في آخر قراءة (stored/pending/permanent...).
  List<ScannedDtc> dtcEntries(String code) => _scannedDtcs
      .where((item) => item.code.toUpperCase() == code.toUpperCase())
      .toList(growable: false);

  void cancelComprehensiveScan() => scanService.cancel();

  /// معرّف جلسة السجل لآخر فحص شامل (لحفظه على الخادم مثلاً).
  String? get lastScanSessionId => _lastScanResult == null
      ? null
      : 'scan-${_lastScanResult!.startedAt.microsecondsSinceEpoch}';

  DateTime? _codesClearedAt;

  /// وقت آخر مسح ناجح للأكواد عبر التطبيق (نتائج الفحص قبله قديمة).
  DateTime? get codesClearedAt => _codesClearedAt;

  /// يضيف إلى [read] الأكواد المعروضة سابقاً التي لم يُقرأ وضع حالتها.
  List<ScannedDtc> _withUnread(List<ScannedDtc> read, Set<DtcState> unread) {
    final keys = read.map((d) => d.key).toSet();
    return <ScannedDtc>[
      ...read,
      for (final item in _scannedDtcs)
        if (unread.contains(item.state) && !keys.contains(item.key)) item,
    ];
  }

  void _applyScannedDtcs(List<ScannedDtc> dtcs) {
    _scannedDtcs = dtcs;
    _dtcCodes = dtcs.map((item) => item.code).toSet().toList();
    _hasReadDtc = true;
    _error = null;
    tripLog.onDtcCodes(_dtcCodes);
    // البيانات أثناء الأعطال المؤكدة لا تُعد مرجعاً سليماً لخط الأساس.
    baseline.setActiveFaultContext(dtcs
        .where((item) =>
            item.state == DtcState.stored ||
            item.state == DtcState.confirmed ||
            item.state == DtcState.permanent)
        .map((item) => item.code)
        .toSet()
        .toList());
  }

  Map<String, DtcState> _statesOf(List<ScannedDtc> dtcs) {
    // الأولوية: دائم > مؤكد/مخزّن > معلّق > غيره.
    int rank(DtcState state) => switch (state) {
          DtcState.permanent => 4,
          DtcState.confirmed => 3,
          DtcState.stored => 3,
          DtcState.pending => 2,
          _ => 1,
        };
    final states = <String, DtcState>{};
    for (final item in dtcs) {
      final current = states[item.code];
      if (current == null || rank(item.state) > rank(current)) {
        states[item.code] = item.state;
      }
    }
    return states;
  }

  Map<String, String> _ecuOf(List<ScannedDtc> dtcs) => <String, String>{
        for (final item in dtcs)
          if (item.ecuId.isNotEmpty) item.code: item.ecuId,
      };

  Future<String?> _readDtcV2(VehicleDetailsRecord sessionVehicle) async {
    if (vehicleUnsupported || !_guardDiagnostics()) return null;
    _resetDtcAnalysis();
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final quick = await scanService.readDtcsQuick();
      if (_vehicleDetails?.id != sessionVehicle.id || vinMismatch) return null;
      final dtcs = _withUnread(quick.dtcs, quick.unread);
      final codes = dtcs.map((item) => item.code).toSet().toList();
      await _saveRecord(
        title: 'قراءة أكواد الأعطال (03/07/0A)',
        result: !quick.ok
            ? (quick.error ?? 'فشل')
            : codes.isEmpty
                ? 'لا أكواد'
                : quick.dtcs
                    .map((d) => '${d.code} (${d.state.label}'
                        '${d.ecuId.isEmpty ? '' : ' @${d.ecuId}'})')
                    .join('، '),
        success: quick.ok,
        rawResponse: quick.raw,
      );
      if (!quick.ok) {
        _error = 'قراءة أكواد الأعطال: ${quick.error ?? 'لا رد صالح من ECU'}';
        return null;
      }
      _applyScannedDtcs(dtcs);
      _lastScanCompletedAt = DateTime.now();
      _reportMilStatus = null;
      _lastScanLiveMetrics = _liveMetricsSnapshot();
      final lamp = _refreshMilStatus();
      notifyListeners();

      final sessionId = 'scan-${DateTime.now().toUtc().microsecondsSinceEpoch}';
      if (!_healthFirstScanActive) {
        final stored = dtcs
            .where((d) => d.state == DtcState.stored)
            .map((d) => d.code)
            .toSet()
            .toList();
        await _persistDtcScan(
          codes: stored,
          response: quick.raw,
          mil: await lamp,
          mode: ScanMode.dtcScan,
          scanId: sessionId,
          registeredVehicleId: sessionVehicle.id,
          registeredVin: sessionVehicle.vin,
          pendingCodes: dtcs
              .where((d) => d.state == DtcState.pending)
              .map((d) => d.code)
              .toSet()
              .toList(),
          permanentCodes: dtcs
              .where((d) => d.state == DtcState.permanent)
              .map((d) => d.code)
              .toSet()
              .toList(),
          states: _statesOf(dtcs),
          ecuByCode: _ecuOf(dtcs),
          details: <String, dynamic>{
            'dtcs': quick.dtcs.map((d) => d.toJson()).toList(),
            // ما لم يُقرأ ليس خالياً: تحتاجه مقارنة الفحوص لاحقاً.
            'unread': quick.unread.map((state) => state.name).toList(),
          },
          rawCommand: 'OBDH 03/07/0A',
        );
      }
      unawaited(analyzeDtcCodes(codes,
          scanId: _healthFirstScanActive ? null : sessionId,
          vehicleId: sessionVehicle.id));
      return quick.raw;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// فحص شامل للقراءة فقط عبر كل الأوضاع المتاحة فعلاً (انظر
  /// [DiagnosticScanService]). يوقف الاستطلاع الحي مؤقتاً لتجنّب التداخل.
  /// [enhanced] يجرّب قراءة UDS (تجريبي) من الوحدات المكتشفة فقط.
  Future<ComprehensiveScanResult?> runComprehensiveScan({
    bool enhanced = false,
    ScanMode mode = ScanMode.comprehensive,
  }) async {
    if (_comprehensiveScanning) return null;
    if (!_requireRegisteredVehicleForDiagnostics()) return null;
    if (!_allowed(FleetPermission.runDiagnostics)) return null;
    if (_vinCheck != null && !await _firmwareIdentified()) return null;
    if (_comprehensiveScanning) return null;
    if (vehicleUnsupported || !_guardDiagnostics()) return null;
    final sessionVehicle = _vehicleDetails!;
    _comprehensiveScanning = true;
    _healthScanning = true;
    _scanProgress = null;
    _error = null;
    final previousAnalysis = _dtcAnalysis;
    final previousSignature = _dtcAnalysisSignature;
    _resetDtcAnalysis();
    notifyListeners();
    try {
      final result = await scanService.run(
        enhanced: enhanced,
        onProgress: (progress) {
          _scanProgress = progress;
          notifyListeners();
        },
      );
      if (_vehicleDetails?.id != sessionVehicle.id) return null;
      final failed = result.completeness == ScanCompleteness.failed;
      // توقف قبل قراءة الأعطال (إلغاء أو انقطاع): ما لم يُقرأ لا يمسح ما
      // قُرئ سابقاً، لا في الشاشة ولا في سجل المركبة.
      final applied = !failed && (result.faultsRead || result.faultsPartlyRead);
      final dtcs = _withUnread(result.dtcs, result.unreadStates);
      // سيارة أخرى: لا تُعرض نتيجتها ولا تُحفظ تحت المركبة المختارة.
      if (result.vin != null) {
        _vin = result.vin;
        if (vinMismatch) {
          _dtcAnalysis ??= previousAnalysis;
          _dtcAnalysisSignature ??= previousSignature;
          _error = _vinMismatchMessage;
          return result;
        }
      }
      if (applied || failed || _lastScanResult == null) {
        _lastScanResult = result;
      }
      if (!applied && _dtcAnalysis == null) {
        _dtcAnalysis = previousAnalysis;
        _dtcAnalysisSignature = previousSignature;
      }

      final scannedOdometer = result.odometer;
      if (scannedOdometer != null &&
          odometerSync.acceptAutomaticReading(scannedOdometer)) {
        await maintenanceCenter.recordOdometer(scannedOdometer);
        _enqueueOdometer(scannedOdometer);
      }
      final mil = result.milOn == null
          ? null
          : MilStatus(
              milOn: result.milOn!,
              dtcCount: result.milDtcCount ?? 0,
              readinessReported: result.readinessReported,
              readiness: <MilReadinessTest>[
                for (final name in result.readinessIncomplete)
                  MilReadinessTest(name: name, incomplete: true),
                for (final name in result.readinessComplete)
                  MilReadinessTest(name: name, incomplete: false),
              ],
            );
      if (mil != null) _lastMilStatus = mil;
      if (applied) _reportMilStatus = mil;

      if (applied) {
        _applyScannedDtcs(dtcs);
        // إلغاء قبل اكتمال إطار التجميد لا يمسح إطار عطل ما زال موجوداً.
        _freezeFrames = result.cancelled && result.freezeFrames.isEmpty
            ? _freezeFrames
                .where((frame) => _dtcCodes.contains(frame.triggerDtc))
                .toList()
            : result.freezeFrames;
        _freezeFrameCodes = _freezeFrames
            .map((frame) => frame.triggerDtc)
            .whereType<String>()
            .toSet()
            .toList();
        _lastScanCompletedAt = DateTime.now();
        _lastScanLiveMetrics = <String, String>{
          for (final entry in result.liveSnapshot.entries)
            (PidCatalog.byKey(entry.key)?.label ??
                    HealthSensorKeys.label(entry.key)):
                '${entry.value} ${PidCatalog.byKey(entry.key)?.unit ?? HealthSensorKeys.unit(entry.key)}',
          if (result.adapterVoltage != null)
            'جهد البطارية (مقاس بالجهاز)': '${result.adapterVoltage} V',
        };
      }
      final summary = failed
          ? 'فشل الفحص: ${result.steps.where((s) => s.status == ScanStepStatus.failed).map((s) => s.detail).join(' • ')}'
          : !applied
              ? '${result.cancelled ? 'أُلغي الفحص' : 'توقف الفحص'} قبل اكتمال '
                  'قراءة الأعطال — لم تتغيّر قائمة الأعطال.'
              : '${result.completeness.label}: مخزّنة ${result.storedCodes.length}، '
                  'معلّقة ${result.pendingCodes.length}، دائمة ${result.permanentCodes.length}';
      await _saveRecord(
        title: 'قراءة أكواد الأعطال — فحص شامل',
        result: summary,
        success: applied,
        rawResponse: result.steps
            .map((step) => '[${step.status.label}] ${step.label}'
                '${step.command == null ? '' : ' (${step.command})'}: '
                '${step.raw ?? step.detail}')
            .join('\n'),
      );

      final sessionId = 'scan-${result.startedAt.microsecondsSinceEpoch}';
      _healthFirstScanActive = false;
      if (!applied && !failed && !result.cancelled) _error = summary;
      // إلغاء المستخدم ليس جلسة فحص؛ والانقطاع يُحفظ كفحص فاشل.
      if (!applied && result.cancelled) return result;
      await _persistDtcScan(
        codes: applied
            ? <String>{
                for (final d in dtcs)
                  if (d.state == DtcState.stored) d.code,
              }.toList()
            : result.storedCodes,
        response: summary,
        mil: mil,
        mode: mode,
        scanId: sessionId,
        registeredVehicleId: sessionVehicle.id,
        registeredVin: sessionVehicle.vin,
        freezeFrameCodes: _freezeFrameCodes,
        startedAt: result.startedAt,
        pendingCodes: <String>{
          for (final d in dtcs)
            if (d.state == DtcState.pending) d.code,
        }.toList(),
        permanentCodes: <String>{
          for (final d in dtcs)
            if (d.state == DtcState.permanent) d.code,
        }.toList(),
        states: _statesOf(dtcs),
        ecuByCode: _ecuOf(dtcs),
        details: result.toJson(),
        status: !applied
            ? ScanStatus.failed
            : result.completeness == ScanCompleteness.partial
                ? ScanStatus.partial
                : ScanStatus.completed,
        rawCommand: 'COMPREHENSIVE',
        modules: <EcuModuleInfo>[
          for (final ecu in result.ecus)
            EcuModuleInfo(
              id: ecu.id,
              name: ecu.displayName,
              address: ecu.id,
              protocol: result.protocol ?? '',
              reachable: true,
              notes: 'أوضاع استجابت: ${ecu.respondedModes.join('، ')}'
                  '${ecu.udsResult == null ? '' : ' • UDS: ${ecu.udsResult}'}',
            ),
        ],
        unavailable: <UnavailableFeature>[
          for (final step in result.steps)
            if (step.status == ScanStepStatus.unsupported ||
                step.status == ScanStepStatus.failed)
              UnavailableFeature(feature: step.label, reason: step.detail),
          for (final system in result.systems)
            if (system.state == SystemScanState.unsupported)
              UnavailableFeature(
                  feature: system.system.label, reason: system.reason),
        ],
      );
      if (applied) {
        unawaited(analyzeDtcCodes(dtcs.map((d) => d.code).toSet().toList(),
            scanId: sessionId,
            vehicleId: sessionVehicle.id,
            trigger: 'comprehensive_scan'));
        final vehicleKey = 'vehicle:${sessionVehicle.id.trim()}';
        unawaited(_enqueueSubmission(
          id: 'capabilities:$vehicleKey',
          kind: PendingSubmissionKind.capabilities,
          vehicleId: vehicleKey,
          payload: <String, dynamic>{
            'vehicleId': vehicleKey,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
            'firmware': result.firmware,
            'legacyFirmware': result.legacyFirmware,
            'protocol': result.protocol,
            'supportedPids': result.supportedPids.toList()..sort(),
            'ecus': result.ecus.map((ecu) => ecu.toJson()).toList(),
            'systems': result.systems.map((item) => item.toJson()).toList(),
            'scanId': sessionId,
          },
        ));
        unawaited(refreshBackendNotifications());
      }
      return result;
    } catch (error) {
      _error = 'تعذر إكمال الفحص الشامل: $error';
      log('SCAN: $error');
      return null;
    } finally {
      _comprehensiveScanning = false;
      _healthScanning = false;
      _scanProgress = null;
      notifyListeners();
    }
  }

  /// ملاحظات المستخدم على جلسة فحص محفوظة (§7.2).
  Future<bool> updateSessionNotes(String scanId, String notes) async {
    final vehicleId = _healthVehicleId;
    if (vehicleId == null) return false;
    try {
      final scans = await healthRepository.getScans(vehicleId);
      final scan = scans.where((item) => item.id == scanId).firstOrNull;
      if (scan == null) return false;
      await healthRepository.saveScan(scan.copyWith(userNotes: notes.trim()));
      await loadHealthData(showLoading: false);
      return true;
    } catch (error) {
      _healthError = 'تعذر حفظ ملاحظات الجلسة: $error';
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // التنبيهات المحلية
  // ============================================================

  void _postDtcScanAlerts(String vehicleId, String scanId,
      Map<String, DtcRecord> before, Set<String> observed,
      {Map<String, DtcState>? states}) {
    final newCodes = observed.where((code) => !before.containsKey(code));
    final recurring = observed.where((code) {
      final previous = before[code];
      return previous != null &&
          (!previous.activeInLatestScan || previous.manuallyClearedAt != null);
    });
    // تصنيف محلي فوري: الحرج لا ينتظر تحليل الخادم/Gemini.
    final assessments = <String, LocalDtcAssessment>{
      for (final code in observed)
        code: DtcAlertClassifier.assess(code, state: states?[code]),
    };
    final changed = <String>{...newCodes, ...recurring};
    final alerts = alertRules.evaluateDtcScan(
      vehicleId: vehicleId,
      sessionId: scanId,
      newCodes: newCodes,
      recurringCodes: recurring,
      criticalCodes:
          changed.where((code) => assessments[code]?.isCritical ?? false),
      assessments: assessments,
      odometerKm: maintenanceCenter.currentOdometer?.km,
    );
    if (alerts.isNotEmpty) unawaited(notificationCenter.postAll(alerts));
  }

  void _postCriticalFaultAlerts(DtcAnalysisResult result, String? scanId) {
    final vehicleId = _healthVehicleId;
    if (vehicleId == null) return;
    final critical = <String>[];
    final descriptions = <String, String>{};
    for (final fault in result.faults) {
      final code = fault.code;
      if (code.isEmpty) continue;
      if (!fault.isCritical) continue;
      // كود لم يتأكد له تنبيهه المحلي؛ ليس «حرجاً» في أي شاشة.
      final entries = dtcEntries(code);
      if (entries.isNotEmpty && !entries.any((e) => e.state.isConfirmed)) {
        continue;
      }
      critical.add(code);
      final title = fault.title ?? fault.nameEn ?? '';
      if (title.isNotEmpty) descriptions[code] = title;
    }
    if (critical.isEmpty) return;
    unawaited(notificationCenter.postAll(alertRules.evaluateDtcScan(
      vehicleId: vehicleId,
      sessionId: scanId ?? 'analysis',
      criticalCodes: critical,
      descriptions: descriptions,
    )));
  }

  /// رفع الخطة يستبدلها كاملة على الخادم. سيارة الأسطول لها أكثر من هاتف:
  /// لا يرفعها إلا من يملك صلاحية الصيانة، ولا تُرفع خطة هاتف جديد فارغة.
  @visibleForTesting
  bool mayUploadMaintenancePlan(String vehicleId) {
    final policy = accessTo(vehicleId);
    return policy.can(FleetPermission.createMaintenance) &&
        (policy.membership == null || maintenanceCenter.items.isNotEmpty);
  }

  /// سيارة أسطول: تنبيهات الصيانة وفقدان الاتصال يصدرها الخادم مرة واحدة
  /// للجميع، فلا ينشئها كل هاتف.
  @visibleForTesting
  bool serverAlerts(String vehicleId) => accessTo(vehicleId).membership != null;

  void _onMaintenanceChanged() {
    final vehicleId = maintenanceCenter.vehicleId;
    if (vehicleId != null &&
        vehicleId.startsWith('vehicle:') &&
        !maintenanceCenter.loading &&
        (maintenanceCenter.items.isNotEmpty ||
            maintenanceCenter.odometerHistory.isNotEmpty)) {
      _maintenancePlanDebounce?.cancel();
      _maintenancePlanDebounce = Timer(const Duration(seconds: 5), () {
        if (maintenanceCenter.vehicleId != vehicleId) return;
        if (!mayUploadMaintenancePlan(vehicleId)) return;
        unawaited(_enqueueSubmission(
          id: 'maintenancePlan:$vehicleId',
          kind: PendingSubmissionKind.maintenancePlan,
          vehicleId: vehicleId,
          payload: maintenanceCenter.toBackendPayload(),
        ));
      });
    }
    if (vehicleId != null && !serverAlerts(vehicleId)) {
      final alerts = alertRules.evaluateMaintenance(
        vehicleId: vehicleId,
        items: maintenanceCenter.dueSoon,
        estimatedMileage:
            maintenanceCenter.currentOdometer?.isEstimated ?? false,
      );
      if (alerts.isNotEmpty) unawaited(notificationCenter.postAll(alerts));
    }
    notifyListeners();
  }

  Future<TripSummary> _attachTripRoute(TripSummary trip) async {
    final info =
        await tripRoutes.finish(trip.vehicleId, trip.id, endedAt: trip.endedAt);
    final routed = trip.withRoute(info);
    if (info == null || routed.distanceGaps.isEmpty) return routed;
    // قبل إضافة الرحلة إلى العداد: ما فات أثناء انقطاع القراءات من موقعيه.
    final route = await tripRoutes.loadRoute(trip.vehicleId, trip.id,
        endedAt: trip.endedAt);
    return TripGapEstimator.applyRoute(routed, route.points);
  }

  void _onTripCompleted(TripSummary trip) {
    log('TRIP: انتهت رحلة ${trip.id} (${trip.completeness.name}، '
        '${trip.distanceKm?.toStringAsFixed(2) ?? '?'} km)');
    unawaited(odometerSync.applyTrip(trip));
    // الرحلات "غير الكافية" لا تُرسل.
    if (trip.completeness == TripCompleteness.insufficient) return;
    if (!trip.vehicleId.startsWith('vehicle:')) return;
    unawaited(_enqueueSubmission(
      id: trip.id,
      kind: PendingSubmissionKind.trip,
      vehicleId: trip.vehicleId,
      payload: trip.toBackendPayload(),
    ));
  }

  /// حذف المستخدم رحلة من السجل: العداد لا يتغيّر، ويُلغى إرسالها إن كان ما زال
  /// معلّقاً، ثم يُطلب حذفها من الخادم (فتختفي من الأجهزة الأخرى أيضاً).
  void _onTripDeletedByUser(TripSummary trip) {
    unawaited(odometerSync.removeTrip(trip));
    unawaited(tripRoutes.deleteRoute(trip.vehicleId, trip.id));
    if (!trip.vehicleId.startsWith('vehicle:')) return;
    unawaited(() async {
      // الحذف بعد الإلغاء: إرسال جارٍ للرحلة يسبقه في الصندوق (FIFO).
      await outbox.discard(trip.id);
      await _enqueueSubmission(
        id: tripDeleteSubmissionId(trip.id),
        kind: PendingSubmissionKind.tripDelete,
        vehicleId: trip.vehicleId,
        payload: <String, dynamic>{'trip_id': trip.id},
      );
    }());
  }

  static String tripDeleteSubmissionId(String tripId) => 'trip-delete:$tripId';

  /// رحلة حذفها الخادم (جهاز آخر أو `409 TRIP_DELETED`): تُحذف محلياً بصمت.
  Future<void> _dropServerDeletedTrips(
      String vehicleId, List<String> tripIds) async {
    if (tripIds.isEmpty) return;
    for (final id in tripIds) {
      // إرسال معلّق لها سيرفضه الخادم بـ TRIP_DELETED على أي حال.
      if (outbox.items.any(
          (item) => item.id == id && item.kind == PendingSubmissionKind.trip)) {
        await outbox.discard(id);
      }
      await tripLog.removeDeletedTrip(vehicleId, id);
      await tripRoutes.deleteRoute(vehicleId, id);
    }
  }

  BaselineController _createBaselineController() => BaselineController(
        store: BaselineStore(preferencesLoader: storage.prefs),
        odometer: () => maintenanceCenter.currentOdometer,
        // يُرسل مباشرة (لا عبر الصندوق المؤجل): المتحكم يحتفظ بالنافذة
        // عند الفشل ويعرض رسالة الخطأ بنفسه.
        submit: (batch) async {
          await healthBackend.submitBaselineCollection(
              batch.vehicleId, batch.toJson());
        },
        fetchRemote: healthBackend.getBaseline,
      );

  // ============================================================
  // تقارير غير مرتبطة بفحص أعطال (صيانة، خط أساس، تحليل، مقارنة)
  // ============================================================

  /// توليد تقرير من أقسام جاهزة (لا يتطلب فحص أعطال سابقاً) — لأنواع
  /// الصيانة وخط الأساس والتحليل الذكي والمقارنات.
  Future<Uint8List?> generateSectionReport({
    required ReportOptions options,
    required List<ReportSection> sections,
    DateTime? referenceTime,
  }) async {
    if (_reportGenerating) return null;
    if (!can(FleetPermission.generateReports)) {
      _reportError = permissionDenied;
      notifyListeners();
      return null;
    }
    if (!_requireRegisteredVehicleForDiagnostics()) {
      _reportError = _error;
      return null;
    }
    if (sections.isEmpty) {
      _reportError = 'لا توجد بيانات فعلية لهذا التقرير بعد.';
      notifyListeners();
      return null;
    }
    _reportGenerating = true;
    _reportError = null;
    notifyListeners();
    try {
      final details = _vehicleDetails!;
      final data = DiagnosticReportData(
        vehicleLabel: details.name,
        vin: details.vin,
        scannedAt: referenceTime ?? DateTime.now(),
        dtcCodes: const <String>[],
        freezeFrameCodes: const <String>[],
        milStatus: null,
        liveMetrics: const <String, String>{},
        analysis: null,
        deviceName: bleService.lastDeviceName,
        firmwareLabel: firmwareLabel,
        odometerKm: maintenanceCenter.currentOdometer?.km,
        odometerSource: maintenanceCenter.currentOdometer?.source.name,
        extraSections: sections,
      );
      return await DiagnosticReportService().build(data, options: options);
    } catch (error) {
      _reportError = 'تعذر توليد التقرير: $error';
      return null;
    } finally {
      _reportGenerating = false;
      notifyListeners();
    }
  }

  /// أقسام تقرير الصيانة من خطة الصيانة وسجلها الفعلي.
  List<ReportSection> maintenanceReportSections() {
    final statuses = maintenanceCenter.statuses;
    final odometer = maintenanceCenter.currentOdometer;
    final vehicleId = maintenanceCenter.vehicleId;
    final history = _healthMaintenance
        .where((record) => record.vehicleId == vehicleId)
        .toList();
    if (statuses.isEmpty && history.isEmpty) return const <ReportSection>[];
    return <ReportSection>[
      ReportSection(
        title: 'جدول الصيانة',
        paragraphs: <String>[
          odometer == null
              ? 'العدّاد الحالي غير معروف — الاستحقاقات حسب المسافة غير محسوبة.'
              : 'العدّاد الحالي: ${odometer.km.toStringAsFixed(0)} km (${odometer.source.label}).',
          'الفترات المعروضة هي ما ضبطه المستخدم؛ راجع جدول الشركة المصنّعة.',
        ],
        headers: const <String>[
          'البند',
          'الحالة',
          'المتبقي',
          'الاستحقاق التالي'
        ],
        rows: <List<String>>[
          for (final status in statuses)
            <String>[
              status.item.title,
              status.state.label,
              [
                if (status.remainingKm != null)
                  '${status.remainingKm!.toStringAsFixed(0)} km',
                if (status.remainingDays != null) '${status.remainingDays} يوم',
              ].join(' / ').ifEmpty('—'),
              [
                if (status.nextDueKm != null)
                  '${status.nextDueKm!.toStringAsFixed(0)} km',
                if (status.nextDueDate != null)
                  status.nextDueDate!.toIso8601String().substring(0, 10),
              ].join(' / ').ifEmpty(status.reasons.join('، ').ifEmpty('—')),
            ],
        ],
      ),
      if (history.isNotEmpty)
        ReportSection(
          title: 'سجل الصيانة والإصلاح',
          headers: const <String>['التاريخ', 'النوع', 'العنوان', 'العدّاد'],
          rows: <List<String>>[
            for (final record in history)
              <String>[
                record.performedAt.toIso8601String().substring(0, 10),
                record.type.label,
                record.title,
                record.odometerKm == null
                    ? '—'
                    : '${record.odometerKm!.toStringAsFixed(0)} km',
              ],
          ],
        ),
    ];
  }

  /// أقسام تقرير خط الأساس (حالة الجمع المحلي + نتيجة الخادم إن وُجدت).
  List<ReportSection> baselineReportSections() {
    final completeness = baseline.completeness;
    final remote = baseline.remote;
    final sections = <ReportSection>[];
    if (completeness != null) {
      sections.add(ReportSection(
        title: 'جمع بيانات خط الأساس (محلي)',
        paragraphs: <String>[
          '${completeness.localStatus.label} — اكتمال '
              '${(completeness.overall * 100).round()}%. هذه حالة الجمع المحلي '
              'وليست خط الأساس المعتمد (يُنشئه الخادم).',
        ],
        headers: const <String>['الحساس', 'التقدّم'],
        rows: <List<String>>[
          for (final entry in completeness.perKey.entries)
            <String>[
              HealthSensorKeys.label(entry.key),
              '${(entry.value * 100).round()}%',
            ],
        ],
      ));
    }
    if (remote != null) {
      sections.add(ReportSection(
        title: 'نتيجة خط الأساس من الخادم',
        paragraphs: <String>[
          'الحالة: ${remote.status ?? 'غير محددة'}'
              '${remote.completeness == null ? '' : ' • الاكتمال ${(remote.completeness! * 100).round()}%'}'
              '${remote.confidence == null ? '' : ' • الثقة ${(remote.confidence! * 100).round()}%'}',
          'الانحراف عن خط الأساس لا يعني عطلاً مؤكداً.',
          ...remote.recommendations,
        ],
        headers: const <String>[
          'الحساس',
          'الظرف',
          'المرجع',
          'الحالي',
          'الانحراف'
        ],
        rows: <List<String>>[
          for (final deviation in remote.deviations)
            <String>[
              HealthSensorKeys.label(deviation.sensorKey),
              deviation.condition?.label ?? deviation.conditionName ?? '—',
              deviation.referenceMean?.toStringAsFixed(2) ?? '—',
              deviation.currentMean?.toStringAsFixed(2) ?? '—',
              deviation.deviationPct == null
                  ? '—'
                  : '${deviation.deviationPct!.toStringAsFixed(1)}%',
            ],
        ],
      ));
    }
    return sections;
  }

  /// مقارنة قبل/بعد إصلاح محدد (من التحقق المسجل في سجل الصيانة).
  List<ReportSection> prePostRepairSections(String maintenanceRecordId) {
    final record = _healthMaintenance
        .where((item) => item.id == maintenanceRecordId)
        .firstOrNull;
    if (record == null) return const <ReportSection>[];
    final verification = record.verification;
    return <ReportSection>[
      ReportSection(
        title: 'الإصلاح: ${record.title}',
        paragraphs: <String>[
          'التاريخ: ${record.performedAt.toIso8601String().substring(0, 10)} • '
              '${record.type.label}${record.workshop.isEmpty ? '' : ' • ${record.workshop}'}',
          if (record.partsReplaced.isNotEmpty)
            'القطع المستبدلة: ${record.partsReplaced.join('، ')}',
          if (verification == null)
            'لم يُتحقق من الإصلاح بعد — يلزم فحص مكتمل بعد الإصلاح.'
          else
            'نتيجة التحقق: ${verification.label}. ${verification.notes}',
          'اختفاء الكود أو مسحه لا يثبت نجاح الإصلاح بحد ذاته.',
        ],
        headers: const <String>['البند', 'قبل', 'بعد'],
        rows: <List<String>>[
          <String>[
            'تقييم الصحة (محلي)',
            record.scoreBefore?.round().toString() ?? '—',
            verification?.scoreAfter?.round().toString() ?? '—',
          ],
          <String>[
            'الأكواد',
            record.dtcCodesBefore.isEmpty
                ? '—'
                : record.dtcCodesBefore.join('، '),
            verification == null
                ? '—'
                : [
                    if (verification.persistingCodes.isNotEmpty)
                      'مستمرة: ${verification.persistingCodes.join('، ')}',
                    if (verification.newCodes.isNotEmpty)
                      'جديدة: ${verification.newCodes.join('، ')}',
                    if (verification.resolvedCodes.isNotEmpty)
                      'اختفت: ${verification.resolvedCodes.join('، ')}',
                  ].join(' • ').ifEmpty('لا أكواد'),
          ],
        ],
      ),
      ...baselineReportSections()
          .where((section) => section.title == 'نتيجة خط الأساس من الخادم'),
    ];
  }

  // ============================================================
  // تكامل الخادم: الإرسال المؤجل، التنبيهات، درجة الصحة، التحليل المتعدد
  // ============================================================

  static final Random _idRandom = Random.secure();

  /// معرّف طلب فريد (لا توجد حزمة uuid في المشروع).
  String _newRequestId(String prefix) {
    final bytes = List<int>.generate(8, (_) => _idRandom.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '$prefix-${DateTime.now().toUtc().microsecondsSinceEpoch}-$hex';
  }

  Future<void> _enqueueSubmission({
    required String id,
    required String kind,
    required String vehicleId,
    required Map<String, dynamic> payload,
  }) async {
    if (_deletedVehicles.contains(vehicleId)) return;
    try {
      await outbox.enqueue(PendingSubmission(
        id: id,
        kind: kind,
        vehicleId: vehicleId,
        payload: payload,
        createdAt: DateTime.now().toUtc(),
      ));
      unawaited(syncPendingSubmissions());
    } catch (error) {
      log('OUTBOX: تعذر إضافة $kind ($id): $error');
    }
  }

  void _enqueueOdometer(OdometerReading reading, {String? vehicleId}) {
    vehicleId ??= maintenanceCenter.vehicleId ?? _healthVehicleId;
    if (vehicleId == null || !vehicleId.startsWith('vehicle:')) return;
    unawaited(_enqueueSubmission(
      id: HealthBackendApi.odometerIdempotencyKey(vehicleId, reading),
      kind: PendingSubmissionKind.odometer,
      vehicleId: vehicleId,
      payload: reading.toJson(),
    ));
  }

  static const Duration _odometerPullInterval = Duration(minutes: 15);

  /// أول مزامنة للرحلات تبدأ من هنا (`since`).
  static const String _tripsEpoch = '1970-01-01T00:00:00.000Z';
  static const int _tripsPageSize = 200;
  static const int _tripsMaxPages = 50;

  /// يقرأ عداد المركبة ورحلاتها من الخادم (سجّلتها أو عدّلتها أو حذفتها
  /// أجهزة أخرى). غير منشورة أو بلا شبكة: العمل المحلي يستمر كما هو.
  /// [force]: دون انتظار الفاصل (بعد إرسال الصندوق مثلاً).
  Future<void> _pullRemoteOdometer(String vehicleId,
      {bool force = false}) async {
    if (!odometerSync.started) return;
    final now = DateTime.now();
    final last = _odometerPulledAt[vehicleId];
    if (!force &&
        last != null &&
        now.difference(last) < _odometerPullInterval) {
      return;
    }
    _odometerPulledAt[vehicleId] = now;

    final (plan, changes) = await (
      _readRemote(() => healthBackend.getMaintenancePlan(vehicleId)),
      _readRemote(() => _fetchTripChanges(vehicleId)),
    ).wait;
    if (_disposed) return;
    final history = plan?['odometerHistory'];
    final readings = <OdometerReading>[
      if (history is List)
        for (final raw in history)
          // مصدر غير معروف لا يُعامل كقراءة مؤكدة.
          if (raw is Map &&
              OdometerSource.values.any((s) => s.name == raw['source']))
            if (OdometerReading.fromJson(raw) case final OdometerReading r) r,
    ];
    if (changes != null) {
      await _dropServerDeletedTrips(vehicleId, changes.deleted);
    }
    if (readings.isNotEmpty || changes != null) {
      await odometerSync.mergeRemote(
        vehicleId,
        readings: readings,
        trips: changes?.trips ?? const <Map<String, dynamic>>[],
        deletedTripIds: changes?.deleted ?? const <String>[],
        authoritative: changes?.incremental ?? false,
        keepLocalTripIds: <String>{
          for (final item in outbox.items)
            if (item.kind == PendingSubmissionKind.trip &&
                item.vehicleId == vehicleId)
              item.id,
        },
        tripsCursor: changes?.cursor,
      );
    }
    await _refreshServerOdometer(vehicleId);
  }

  /// `GET .../odometer`: القيمة التي حسبها الخادم تحل محل المحلية.
  Future<void> _refreshServerOdometer(String vehicleId) async {
    if (!odometerSync.started || _disposed) return;
    final server =
        await _readRemote(() => healthBackend.getOdometer(vehicleId));
    if (server == null || _disposed) return;
    await odometerSync.applyServerOdometer(vehicleId, server);
  }

  Future<T?> _readRemote<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on HealthApiException catch (error) {
      if (!error.isEndpointUnavailable) log('ODOMETER: ${error.message}');
    } catch (error) {
      log('ODOMETER: $error');
    }
    return null;
  }

  /// تغييرات الرحلات منذ المؤشر المحفوظ، الأقدم أولاً. `since` ثابت طوال
  /// المزامنة و`offset` يزيد حتى `totalCount` (قد يتكرر عنصر، ولا يُفقد).
  /// المؤشر التالي أكبر `received_at` (وقت الخادم، لا ساعة الجهاز).
  ///
  /// خادم لم يُنشر عليه `since` بعد (عناصر بلا `received_at`): الصفحة الأولى
  /// فقط كما كانت، بلا حذف ولا مؤشر.
  Future<
      ({
        List<Map<String, dynamic>> trips,
        List<String> deleted,
        String? cursor,
        bool incremental,
      })> _fetchTripChanges(String vehicleId) async {
    final since = await odometerSync.tripsCursorOf(vehicleId) ?? _tripsEpoch;
    final trips = <String, Map<String, dynamic>>{};
    final deleted = <String>{};
    String? cursor;
    DateTime? cursorAt;
    var offset = 0;
    for (var page = 0; page < _tripsMaxPages; page++) {
      final result = await healthBackend.listTrips(vehicleId,
          since: since, limit: _tripsPageSize, offset: offset);
      if (result.items.any((item) => item['received_at'] is! String)) {
        return (
          trips: page == 0 ? result.items : trips.values.toList(),
          deleted: const <String>[],
          cursor: null,
          incremental: false,
        );
      }
      for (final item in result.items) {
        final id = item['trip_id'];
        if (id is! String || id.isEmpty) continue;
        // الأقدم أولاً: العنصر الأحدث للمعرّف نفسه يفوز.
        if (item['deleted'] == true) {
          trips.remove(id);
          deleted.add(id);
        } else {
          deleted.remove(id);
          trips[id] = item;
        }
        final received = item['received_at'] as String;
        final at = DateTime.tryParse(received);
        if (at != null && (cursorAt == null || at.isAfter(cursorAt))) {
          cursorAt = at;
          cursor = received;
        }
      }
      offset += result.items.length;
      final total = result.totalCount;
      if (result.items.isEmpty ||
          (total != null
              ? offset >= total
              : result.items.length < _tripsPageSize)) {
        break;
      }
    }
    return (
      trips: trips.values.toList(),
      deleted: deleted.toList(),
      cursor: cursor,
      incremental: true,
    );
  }

  /// يربط سيارات ما قبل الحساب أولاً: سجلاتها مرفوضة (404) قبل ذلك.
  Future<void> _linkVehicles() async {
    if (storage.accountId == null) return;
    final linked = await vehicleClaims.run();
    if (_disposed || linked.isEmpty) return;
    await outbox.release(linked);
    final details = _vehicleDetails;
    if (details == null || !linked.contains('vehicle:${details.id}')) return;
    // طلبات الإقلاع سبقت الربط ورُفضت.
    unawaited(_pullRemoteOdometer('vehicle:${details.id}'));
    unawaited(refreshBackendNotifications());
    unawaited(refreshRemoteHealthScore());
  }

  bool _syncing = false;

  /// إرسال ما في صندوق الإرسال المؤجل (عند بدء التطبيق، دورياً، بعد كل
  /// إضافة، أو يدوياً). يعيد عدد العناصر المرسلة بنجاح.
  Future<int> syncPendingSubmissions() async {
    if (_syncing) return 0;
    _syncing = true;
    try {
      await _linkVehicles();
      final touched = <String>{};
      final sent =
          await outbox.flush(hold: vehicleClaims.isPending, (item) async {
        await _sendPending(item);
        if (item.kind == PendingSubmissionKind.trip ||
            item.kind == PendingSubmissionKind.tripDelete ||
            item.kind == PendingSubmissionKind.odometer) {
          touched.add(item.vehicleId);
        }
      });
      // بعد انتهاء الإرسال: قيمة الخادم الجديدة تحل محل الحساب المحلي.
      for (final vehicleId in touched) {
        unawaited(_refreshServerOdometer(vehicleId));
      }
      return sent;
    } catch (error) {
      log('OUTBOX: فشل الإرسال: $error');
      return 0;
    } finally {
      _syncing = false;
    }
  }

  Future<void> _sendPending(PendingSubmission item) async {
    switch (item.kind) {
      case PendingSubmissionKind.trip:
        try {
          // نفس trip_id بمحتوى جديد تعديل (200)؛ الأحدث وصولاً يفوز.
          await healthBackend.submitTrip(item.vehicleId, item.payload);
        } on HealthApiException catch (error) {
          // حُذفت الرحلة (من أي جهاز): تُحذف محلياً ويُزال العنصر بلا رسالة.
          if (!error.isTripDeleted) rethrow;
          await _dropServerDeletedTrips(item.vehicleId, <String>[item.id]);
          await odometerSync
              .markTripsDeleted(item.vehicleId, <String>[item.id]);
        }
        return;
      case PendingSubmissionKind.tripDelete:
        final tripId = item.payload['trip_id'];
        if (tripId is! String || tripId.trim().isEmpty) {
          throw const HealthApiException(
            'طلب حذف الرحلة المحفوظ غير صالح.',
            kind: HealthApiErrorKind.validation,
          );
        }
        await healthBackend.deleteTrip(item.vehicleId, tripId);
        return;
      case PendingSubmissionKind.odometer:
        final reading = OdometerReading.fromJson(item.payload);
        if (reading == null) {
          throw const HealthApiException(
            'قراءة العدّاد المحفوظة غير صالحة.',
            kind: HealthApiErrorKind.validation,
          );
        }
        final response =
            await healthBackend.submitOdometer(item.vehicleId, reading);
        final warning = response?['warning'];
        if (warning is String) {
          await odometerSync.noteSubmissionWarning(
              item.vehicleId, item.id, warning);
        }
        return;
      case PendingSubmissionKind.maintenancePlan:
        await healthBackend.putMaintenancePlan(item.vehicleId, item.payload);
        return;
      case PendingSubmissionKind.capabilities:
        await healthBackend.putCapabilities(item.vehicleId, item.payload);
        return;
      case PendingSubmissionKind.liveRecording:
        await healthBackend.submitLiveRecording(item.vehicleId, item.payload);
        return;
      case PendingSubmissionKind.baseline:
        await healthBackend.submitBaselineCollection(
            item.vehicleId, item.payload);
        return;
      case PendingSubmissionKind.notification:
      case PendingSubmissionKind.sensorAnomaly:
      case PendingSubmissionKind.notificationState:
      case PendingSubmissionKind.notificationPreferences:
      case PendingSubmissionKind.alertThresholds:
      case PendingSubmissionKind.vehicleImage:
        await _sendMonitoringSubmission(item);
        return;
      case PendingSubmissionKind.vehicleSpecs:
        await _sendVehicleSpecs(item);
        return;
      case PendingSubmissionKind.scan:
        final scanJson = item.payload['scan'];
        if (scanJson is! Map) {
          throw const HealthApiException(
            'جلسة الفحص المحفوظة غير صالحة.',
            kind: HealthApiErrorKind.validation,
          );
        }
        await remoteHealthRepository.saveScanConfirmed(
          DiagnosticScanSession.fromJson(Map<String, dynamic>.from(scanJson)),
          vehicleSnapshot: Map<String, dynamic>.from(
              (item.payload['vehicleSnapshot'] as Map?) ?? const {}),
          sensorReadings: <Map<String, dynamic>>[
            for (final reading
                in (item.payload['sensorReadings'] as List?) ?? const [])
              if (reading is Map) Map<String, dynamic>.from(reading),
          ],
        );
        return;
      default:
        throw HealthApiException(
          'نوع إرسال غير معروف: ${item.kind}',
          kind: HealthApiErrorKind.validation,
        );
    }
  }

  // ---- التنبيهات القادمة من الخادم ----

  /// وقت آخر مزامنة ناجحة لكل مركبة.
  final Map<String, DateTime> _notificationSyncs = <String, DateTime>{};
  bool _backendNotificationsUnavailable = false;
  bool get backendNotificationsUnavailable => _backendNotificationsUnavailable;

  Future<void> refreshBackendNotifications() async {
    final vehicleId = _activeVehicleKey;
    if (vehicleId == null) return;
    try {
      // قبل الطلب: ما يُنشأ على الخادم أثناءه يدخل في الطلب التالي.
      final startedAt = DateTime.now().toUtc();
      final items = await healthBackend.getNotifications(vehicleId,
          since: _notificationSyncs[vehicleId]);
      _backendNotificationsUnavailable = false;
      if (items.isNotEmpty) await notificationCenter.ingestBackend(items);
      _notificationSyncs[vehicleId] = startedAt;
    } on HealthApiException catch (error) {
      // الواجهة غير منشورة بعد: حالة متوقعة، لا تُعرض كخطأ.
      _backendNotificationsUnavailable = error.isEndpointUnavailable;
      if (!error.isEndpointUnavailable) {
        log('NOTIFICATIONS: ${error.message}');
      }
    } catch (error) {
      log('NOTIFICATIONS: $error');
    }
  }

  String? get _activeVehicleKey {
    final details = _vehicleDetails;
    if (details == null || details.id.trim().isEmpty) return null;
    return 'vehicle:${details.id.trim()}';
  }

  // ---- درجة صحة المركبة من الخادم (منفصلة عن التقدير المحلي) ----

  RemoteHealthScore? _remoteHealthScore;
  RemoteHealthScore? get remoteHealthScore => _remoteHealthScore;
  List<HealthScorePoint> _remoteHealthScoreHistory = const <HealthScorePoint>[];
  List<HealthScorePoint> get remoteHealthScoreHistory =>
      _remoteHealthScoreHistory;
  String? _remoteHealthScoreError;
  String? get remoteHealthScoreError => _remoteHealthScoreError;
  bool _remoteHealthScoreUnavailable = false;

  /// الخادم لا يوفر واجهة درجة الصحة بعد (404/501).
  bool get remoteHealthScoreUnavailable => _remoteHealthScoreUnavailable;
  bool _remoteHealthScoreLoading = false;
  bool get remoteHealthScoreLoading => _remoteHealthScoreLoading;

  Future<void> refreshRemoteHealthScore() async {
    final vehicleId = _activeVehicleKey;
    if (vehicleId == null || _remoteHealthScoreLoading) return;
    _remoteHealthScoreLoading = true;
    notifyListeners();
    try {
      final previous = _remoteHealthScore;
      final scoreRequest = healthBackend.getHealthScore(vehicleId);
      final historyRequest = healthBackend.getHealthScoreHistory(vehicleId);
      await Future.wait<void>([scoreRequest, historyRequest]);
      final score = await scoreRequest;
      final history = await historyRequest;
      if (_activeVehicleKey != vehicleId) return;
      _remoteHealthScore = score;
      _remoteHealthScoreHistory = history;
      _remoteHealthScoreError = null;
      _remoteHealthScoreUnavailable = false;
      final before = previous?.overallScore;
      final after = score?.overallScore;
      if (before != null && after != null) {
        final alert = alertRules.healthScoreDropped(
            vehicleId, before.toDouble(), after.toDouble());
        if (alert != null) unawaited(notificationCenter.post(alert));
      }
    } on HealthApiException catch (error) {
      _remoteHealthScoreUnavailable = error.isEndpointUnavailable;
      _remoteHealthScoreError =
          error.isEndpointUnavailable ? null : error.message;
    } catch (error) {
      _remoteHealthScoreError = 'تعذر جلب درجة الصحة من الخادم: $error';
    } finally {
      _remoteHealthScoreLoading = false;
      notifyListeners();
      // تغيّرت المركبة أثناء الطلب: طلبها رُدّ لأن هذا كان جارياً.
      final active = _activeVehicleKey;
      if (!_disposed && active != null && active != vehicleId) {
        unawaited(refreshRemoteHealthScore());
      }
    }
  }

  /// طلب تقييم جديد من الخادم بعد حفظ جلسة فحص عليه.
  Future<void> evaluateRemoteHealthScore({String? latestScanId}) async {
    final vehicleId = _activeVehicleKey;
    if (vehicleId == null) return;
    try {
      final score = await healthBackend.evaluateHealthScore(
        vehicleId: vehicleId,
        requestId: _newRequestId('score'),
        latestScanId: latestScanId,
      );
      if (_activeVehicleKey != vehicleId) return;
      _remoteHealthScore = score;
      _remoteHealthScoreUnavailable = false;
      notifyListeners();
      unawaited(refreshRemoteHealthScore());
    } on HealthApiException catch (error) {
      _remoteHealthScoreUnavailable = error.isEndpointUnavailable;
      if (!error.isEndpointUnavailable) {
        _remoteHealthScoreError = error.message;
      }
      notifyListeners();
    } catch (error) {
      log('HEALTH SCORE: $error');
    }
  }

  // ---- التحليل الذكي لجلسات متعددة (عبر الخادم فقط) ----

  static const String _multiAnalysisPrefix = 'multi_analysis_v1.';
  bool _multiAnalysisRunning = false;
  bool get multiAnalysisRunning => _multiAnalysisRunning;
  String? _multiAnalysisStatusText;
  String? get multiAnalysisStatusText => _multiAnalysisStatusText;
  MultiSessionAnalysisResult? _multiAnalysisResult;
  MultiSessionAnalysisResult? get multiAnalysisResult => _multiAnalysisResult;
  String? _multiAnalysisError;
  String? get multiAnalysisError => _multiAnalysisError;

  /// رفض [multiAnalysisError] قد يكون سببه حد الذكاء الاصطناعي.
  AiRefusal? _multiAnalysisRefusal;
  AiRefusal? get multiAnalysisRefusal => _multiAnalysisRefusal;
  bool _multiAnalysisEndpointUnavailable = false;
  bool get multiAnalysisEndpointUnavailable =>
      _multiAnalysisEndpointUnavailable;
  bool _multiAnalysisPollCancelled = false;
  String? _multiAnalysisRequestId;
  String? _multiAnalysisSelectionKey;
  List<MultiSessionAnalysisResult> _multiAnalysisHistory =
      <MultiSessionAnalysisResult>[];

  /// نتائج تحليلات سابقة لهذه المركبة (نسخة محلية لما أعاده الخادم).
  List<MultiSessionAnalysisResult> get multiAnalysisHistory =>
      List.unmodifiable(_multiAnalysisHistory);

  /// معاينة الحمولة قبل الإرسال (يرمي ArgumentError برسالة عربية).
  Map<String, dynamic> previewMultiSessionPayload(List<String> scanIds) {
    final vehicle = _vehicleDetails;
    final vehicleId = _activeVehicleKey;
    if (vehicle == null || vehicleId == null) {
      throw ArgumentError('اختر مركبة مسجّلة أولاً.');
    }
    final selected = _healthScans
        .where((scan) => scanIds.contains(scan.id))
        .toList(growable: false);
    return buildMultiSessionPayload(
      requestId: _multiAnalysisRequestId ?? 'preview',
      vehicle: <String, dynamic>{
        'vehicleId': vehicleId,
        'vin': vehicle.vin,
        'vehicle_name': vehicle.name,
        if (vehicle.make != null) 'make': vehicle.make,
        if (vehicle.model != null) 'model': vehicle.model,
        if (vehicle.year != null) 'year': vehicle.year,
      },
      sessions: selected,
      dtcHistory: _healthDtcRecords,
      maintenance: _healthMaintenance
          .where((record) => record.vehicleId == vehicleId)
          .toList(),
    );
  }

  /// تجميع الجلسات المختارة زمنياً وإرسالها للخادم للتحليل (Gemini يعمل
  /// في الخادم فقط). نفس الاختيار يعيد استخدام نفس requestId لمنع
  /// التكرار. إن أعاد الخادم حالة "قيد المعالجة" يُستعلم دورياً حتى 3 دقائق.
  Future<MultiSessionAnalysisResult?> submitMultiSessionAnalysis(
      List<String> scanIds) async {
    if (_multiAnalysisRunning) return null;
    final vehicleId = _activeVehicleKey;
    if (vehicleId == null) {
      _multiAnalysisError = 'اختر مركبة مسجّلة أولاً.';
      notifyListeners();
      return null;
    }
    final selectionKey = ([...scanIds]..sort()).join(',');
    if (selectionKey != _multiAnalysisSelectionKey) {
      _multiAnalysisSelectionKey = selectionKey;
      _multiAnalysisRequestId = _newRequestId('msa');
    }
    final Map<String, dynamic> payload;
    try {
      payload = previewMultiSessionPayload(scanIds)
        ..['requestId'] = _multiAnalysisRequestId;
    } on ArgumentError catch (error) {
      _multiAnalysisError = '${error.message}';
      notifyListeners();
      return null;
    }

    _multiAnalysisRunning = true;
    _multiAnalysisPollCancelled = false;
    _multiAnalysisError = null;
    _multiAnalysisRefusal = null;
    _multiAnalysisEndpointUnavailable = false;
    _multiAnalysisStatusText = 'جارٍ إرسال الجلسات إلى الخادم…';
    notifyListeners();
    try {
      var result = await healthBackend.submitMultiSessionAnalysis(
        vehicleId: vehicleId,
        payload: payload,
        requestId: _multiAnalysisRequestId!,
      );
      final deadline = DateTime.now().add(const Duration(minutes: 3));
      var delay = const Duration(seconds: 3);
      while (result.isPending &&
          !_multiAnalysisPollCancelled &&
          DateTime.now().isBefore(deadline) &&
          result.analysisId != null) {
        _multiAnalysisStatusText = 'التحليل قيد المعالجة على الخادم…';
        notifyListeners();
        await Future<void>.delayed(delay);
        if (_multiAnalysisPollCancelled) break;
        result = await healthBackend.getAnalysis(vehicleId, result.analysisId!);
        delay = Duration(seconds: (delay.inSeconds * 2).clamp(3, 20));
      }
      if (_activeVehicleKey != vehicleId) return null;
      _multiAnalysisResult = result;
      if (result.isPending) {
        _multiAnalysisStatusText = _multiAnalysisPollCancelled
            ? 'أُوقفت المتابعة؛ يمكن استرجاع النتيجة لاحقاً.'
            : 'لم يكتمل التحليل خلال 3 دقائق؛ أعد المحاولة لاحقاً.';
      } else if (result.isFailed) {
        await aiUsage.refresh();
        if (_activeVehicleKey != vehicleId) return null;
        _multiAnalysisRefusal = AiRefusal.service;
        _multiAnalysisError = 'أبلغ الخادم بفشل التحليل.';
        _multiAnalysisStatusText = null;
      } else {
        _multiAnalysisStatusText =
            result.isPartial ? 'وصلت نتيجة جزئية من الخادم.' : 'اكتمل التحليل.';
        aiUsage.used();
        await _cacheMultiAnalysis(vehicleId, result);
      }
      return result;
    } on HealthApiException catch (error) {
      if (error.refusal != null) await aiUsage.refresh();
      if (_activeVehicleKey != vehicleId) return null;
      _multiAnalysisRefusal = error.refusal;
      _multiAnalysisEndpointUnavailable = error.isEndpointUnavailable;
      _multiAnalysisError = error.isEndpointUnavailable
          ? 'خدمة التحليل متعدد الجلسات غير متاحة على الخادم بعد.'
          : error.message;
      _multiAnalysisStatusText = null;
      return null;
    } catch (error) {
      _multiAnalysisError = 'تعذر إكمال التحليل: $error';
      _multiAnalysisStatusText = null;
      return null;
    } finally {
      _multiAnalysisRunning = false;
      notifyListeners();
    }
  }

  void cancelMultiAnalysisPolling() {
    _multiAnalysisPollCancelled = true;
  }

  /// استئناف متابعة تحليل ما زال "قيد المعالجة" بمعرّفه دون إعادة الإرسال.
  Future<MultiSessionAnalysisResult?> resumeMultiAnalysis() async {
    final current = _multiAnalysisResult;
    final vehicleId = _activeVehicleKey;
    if (_multiAnalysisRunning ||
        current == null ||
        !current.isPending ||
        current.analysisId == null ||
        vehicleId == null) {
      return current;
    }
    _multiAnalysisRunning = true;
    _multiAnalysisPollCancelled = false;
    _multiAnalysisError = null;
    _multiAnalysisRefusal = null;
    _multiAnalysisStatusText = 'جارٍ استئناف متابعة التحليل…';
    notifyListeners();
    try {
      var result = current;
      final deadline = DateTime.now().add(const Duration(minutes: 3));
      var delay = const Duration(seconds: 3);
      while (
          !_multiAnalysisPollCancelled && DateTime.now().isBefore(deadline)) {
        result =
            await healthBackend.getAnalysis(vehicleId, current.analysisId!);
        if (!result.isPending) break;
        await Future<void>.delayed(delay);
        delay = Duration(seconds: (delay.inSeconds * 2).clamp(3, 20));
      }
      if (_activeVehicleKey != vehicleId) return null;
      _multiAnalysisResult = result;
      _multiAnalysisStatusText = result.isPending
          ? 'ما زال التحليل قيد المعالجة؛ أعد المحاولة لاحقاً.'
          : result.isFailed
              ? null
              : 'اكتمل التحليل.';
      if (result.isFailed) {
        _multiAnalysisRefusal = AiRefusal.service;
        await aiUsage.refresh();
        _multiAnalysisError = 'أبلغ الخادم بفشل التحليل.';
      } else {
        aiUsage.used();
      }
      if (result.isCompleted) await _cacheMultiAnalysis(vehicleId, result);
      return result;
    } on HealthApiException catch (error) {
      _multiAnalysisEndpointUnavailable = error.isEndpointUnavailable;
      _multiAnalysisError = error.message;
      return null;
    } finally {
      _multiAnalysisRunning = false;
      notifyListeners();
    }
  }

  void clearMultiAnalysisMessages() {
    _multiAnalysisError = null;
    _multiAnalysisRefusal = null;
    _multiAnalysisStatusText = null;
    notifyListeners();
  }

  /// حذف نتيجة من النسخة المحلية فقط (الخادم يحتفظ بنسخته).
  Future<void> deleteCachedMultiAnalysis(
      MultiSessionAnalysisResult result) async {
    final vehicleId = _activeVehicleKey;
    if (vehicleId == null) return;
    _multiAnalysisHistory = _multiAnalysisHistory
        .where((item) => !identical(item, result))
        .toList();
    if (identical(_multiAnalysisResult, result)) _multiAnalysisResult = null;
    notifyListeners();
    try {
      // قبل الانتظار: تغيير المركبة أثناءه يُفرغ القائمة.
      final encoded = jsonEncode(
          _multiAnalysisHistory.map((item) => item.toJson()).toList());
      final prefs = await storage.prefs();
      await prefs.setString('$_multiAnalysisPrefix$vehicleId', encoded);
    } catch (error) {
      log('ANALYSIS: تعذر تحديث النتائج المحفوظة: $error');
    }
  }

  void showCachedMultiAnalysis(MultiSessionAnalysisResult result) {
    _multiAnalysisResult = result;
    _multiAnalysisError = null;
    _multiAnalysisRefusal = null;
    _multiAnalysisStatusText = 'نتيجة محفوظة سابقاً.';
    notifyListeners();
  }

  Future<void> _cacheMultiAnalysis(
      String vehicleId, MultiSessionAnalysisResult result) async {
    _multiAnalysisHistory = <MultiSessionAnalysisResult>[
      result,
      ..._multiAnalysisHistory.where((item) =>
          item.analysisId == null || item.analysisId != result.analysisId),
    ].take(10).toList();
    try {
      // قبل الانتظار: تغيير المركبة أثناءه يُفرغ القائمة.
      final encoded = jsonEncode(
          _multiAnalysisHistory.map((item) => item.toJson()).toList());
      final prefs = await storage.prefs();
      await prefs.setString('$_multiAnalysisPrefix$vehicleId', encoded);
    } catch (error) {
      log('ANALYSIS: تعذر حفظ النتيجة محلياً: $error');
    }
  }

  Future<void> _loadMultiAnalysisCache(String vehicleId) async {
    _multiAnalysisHistory = <MultiSessionAnalysisResult>[];
    _multiAnalysisResult = null;
    _multiAnalysisError = null;
    _multiAnalysisRefusal = null;
    _multiAnalysisStatusText = null;
    _multiAnalysisSelectionKey = null;
    _multiAnalysisRequestId = null;
    try {
      final prefs = await storage.prefs();
      final raw = await prefs.loadString('$_multiAnalysisPrefix$vehicleId');
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is List && _activeVehicleKey == vehicleId) {
        _multiAnalysisHistory = decoded
            .whereType<Map>()
            .map((item) => MultiSessionAnalysisResult.fromJson(
                Map<String, dynamic>.from(item)))
            .toList();
        notifyListeners();
      }
    } catch (error) {
      log('ANALYSIS: تعذر قراءة النتائج المحفوظة: $error');
    }
  }

  // ============================================================
  // البيانات الحية الموسّعة (v2): PIDs مدعومة فعلاً + استطلاع متدرّج
  // ============================================================

  static const Duration liveStaleAfter = Duration(seconds: 12);
  static const String _liveFavoritesKey = 'live_favorites_v1';
  static const Duration _healthReadingMinGap = Duration(seconds: 30);

  final Map<String, LiveValue> _liveValues = <String, LiveValue>{};
  DateTime? _liveSessionStartedAt;

  /// بداية جلسة القراءة الحية الحالية (لفصل القراءات الحالية عن التاريخية).
  DateTime? get liveSessionStartedAt => _liveSessionStartedAt;

  @visibleForTesting
  final EngineIdleWatch engineIdle = EngineIdleWatch();
  bool _wasSaving = false;
  static const Duration _idleSensorInterval = Duration(seconds: 15);
  static const Duration _idleDtcInterval = Duration(minutes: 10);

  /// التطبيق في الخلفية والمحرك متوقف منذ دقيقتين: قراءات أبطأ توفيراً لبطارية
  /// الهاتف (DS-38). تشغيل المحرك أو فتح التطبيق يعيد السرعة الكاملة.
  bool get batterySaving =>
      _appInBackground && engineIdle.isIdle(DateTime.now());

  /// فترة الجمع المتكيّفة: الفيرموير (v2 يجمّع الطلبات)، البروتوكول (CAN
  /// سريع؛ K-Line/J1850 بطيئة)، وحالة التطبيق (أبطأ في الخلفية توفيراً
  /// للبطارية). القيم الحرجة تُقرأ في كل دورة بغض النظر عن الفترة.
  Duration get liveRefreshInterval {
    if (batterySaving) return _idleSensorInterval;
    final background = _appInBackground;
    if (!firmwareV2) {
      return Duration(seconds: background ? 10 : 5);
    }
    if (!_liveIsCan) return Duration(seconds: background ? 8 : 4);
    return Duration(seconds: background ? 5 : 2);
  }

  /// ECU يرد فعلاً في دورات الجمع الأخيرة (null = لم يُعرف بعد). اتصال
  /// البلوتوث وحده لا يُعدّ تواصلاً مع المركبة.
  bool? get ecuCommunicating => _ecuCommunicating;

  /// PIDs مؤجلة لأنها لا ترد رغم إعلان دعمها.
  Set<int> get livePausedPids => _pidRetryAt.keys.toSet();
  Set<int>? _liveSupportedPids;
  bool _liveIsCan = false;
  int _liveTickCount = 0;
  final Map<String, DateTime> _lastHealthQueued = <String, DateTime>{};
  Set<String> _favoriteLiveKeys = <String>{};
  String? _liveError;
  String? get liveError => _liveError;

  /// كل القراءات الحية منذ بدء الجلسة (الأحدث لكل مفتاح).
  List<LiveValue> get liveValues {
    final values = _liveValues.values.toList()
      ..sort((a, b) => (a.pid ?? 999).compareTo(b.pid ?? 999));
    return List.unmodifiable(values);
  }

  LiveValue? liveValue(String key) => _liveValues[key];
  Set<int> get liveSupportedPids => _liveSupportedPids ?? const <int>{};
  Set<String> get favoriteLiveKeys => Set.unmodifiable(_favoriteLiveKeys);

  num? _fresh(String key, DateTime now) {
    final value = _liveValues[key];
    if (value == null || value.isStaleAt(now, liveStaleAfter)) return null;
    return value.value;
  }

  Future<void> _loadLiveFavorites() async {
    try {
      final prefs = await storage.prefs();
      _favoriteLiveKeys =
          (prefs.getStringList(_liveFavoritesKey) ?? const <String>[]).toSet();
      notifyListeners();
    } catch (error) {
      log('LIVE: تعذر تحميل المفضلة: $error');
    }
  }

  Future<void> toggleFavoriteLive(String key) async {
    if (!_favoriteLiveKeys.remove(key)) _favoriteLiveKeys.add(key);
    notifyListeners();
    try {
      final prefs = await storage.prefs();
      await prefs.setStringList(_liveFavoritesKey, _favoriteLiveKeys.toList());
    } catch (error) {
      log('LIVE: تعذر حفظ المفضلة: $error');
    }
  }

  /// قيم حرجة للسلامة تُقرأ في كل دورة (دوران، سرعة، حمل، حرارة التبريد
  /// والزيت، جهد وحدة التحكم) — لا تنتظر تدرّج الكتالوج.
  static const Set<int> _safetyPids = <int>{0x04, 0x05, 0x0C, 0x0D, 0x42, 0x5C};

  /// بطيئة في الكتالوج لكنها تلزم قواعد الشذوذ (الوقود، ضغط الوقود،
  /// البارومتر للضغط النسبي، الحرارة الخارجية): تُرفع إلى "متوسطة".
  static const Set<int> _promotedPids = <int>{0x2F, 0x0A, 0x23, 0x33, 0x46};

  Future<Map<String, num>> _readLiveValuesV2() async {
    final now = DateTime.now();
    final retry = _liveDiscoveryRetryAt;
    if (_liveSupportedPids == null ||
        (_liveSupportedPids!.isEmpty &&
            (retry == null || now.isAfter(retry)))) {
      // اكتشاف PIDs المدعومة = التحقق من التواصل مع ECU؛ يُعاد كل 15 ث إن
      // فشل (المفتاح أُدير بعد الاتصال مثلاً) بدل البقاء فارغاً حتى الانقطاع.
      final caps = await scanService.probeLiveCapabilities();
      _liveSupportedPids = caps.supportedPids;
      _liveIsCan = caps.isCan;
      if (caps.supportedPids.isEmpty) {
        _liveError =
            'لم تُعلن المركبة عن PIDs مدعومة (أو لا تواصل مع ECU الآن) — '
            'ستُعاد المحاولة تلقائياً.';
        _liveDiscoveryRetryAt = now.add(const Duration(seconds: 15));
        _ecuCommunicating = false;
      } else {
        _liveError = null;
        _liveDiscoveryRetryAt = null;
      }
    }
    final supported = _liveSupportedPids!;
    final tick = _liveTickCount++;
    final pids = <int>[];
    for (final definition in PidCatalog.all) {
      final pid = definition.pid;
      if (!supported.contains(pid)) continue;
      final retryAt = _pidRetryAt[pid];
      if (retryAt != null && now.isBefore(retryAt)) continue;
      final tier = _safetyPids.contains(pid)
          ? PidTier.fast
          : _promotedPids.contains(pid) && definition.tier == PidTier.slow
              ? PidTier.medium
              : definition.tier;
      final due = switch (tier) {
        PidTier.fast => true,
        PidTier.medium => tick % 3 == 0,
        PidTier.slow => tick % 10 == 0,
        PidTier.once => tick == 0,
      };
      final favorite = _favoriteLiveKeys.contains(definition.seriesKey);
      if (due || (favorite && tick.isEven)) pids.add(pid);
    }
    final values = supported.isEmpty || pids.isEmpty
        ? <String, num>{}
        : await scanService.readLiveValues(
            pids,
            canProtocol: _liveIsCan,
            priority: CommandPriority.low,
          );
    _trackPidResponses(pids, values, now);
    if (tick.isEven) {
      final battery = await _readLiveMetric<double>(
        label: 'BATT',
        command: ObdCommands.battery,
        parse: (response) => double.tryParse(response.trim()),
        priority: CommandPriority.low,
      );
      if (battery != null) values[HealthSensorKeys.battery] = battery;
    }
    return values;
  }

  /// PID أعلنت المركبة دعمه ولا يرد 5 مرات متتالية: يُؤجَّل 5 د ثم 10 ثم
  /// حتى 30 د — لا يُطلب باستمرار بلا فائدة. أي رد يعيده فوراً.
  void _trackPidResponses(
      List<int> requested, Map<String, num> values, DateTime now) {
    for (final pid in requested) {
      final key = PidCatalog.of(pid)?.seriesKey;
      if (key == null) continue;
      if (values.containsKey(key)) {
        _pidMisses.remove(pid);
        _pidRetryAt.remove(pid);
        continue;
      }
      final misses = (_pidMisses[pid] ?? 0) + 1;
      _pidMisses[pid] = misses;
      if (misses % 5 == 0) {
        final minutes = min(30, 5 * (misses ~/ 5));
        _pidRetryAt[pid] = now.add(Duration(minutes: minutes));
      }
    }
  }

  Future<Map<String, num>> _readLiveValuesLegacy() async {
    final values = <String, num>{};
    final rpm = await _readLiveMetric<num>(
      label: 'RPM',
      command: '010C\r',
      parse: (response) =>
          ObdParser.parsePid(pid: 0x0C, response: response).value,
      priority: CommandPriority.low,
    );
    if (rpm != null) values[HealthSensorKeys.rpm] = rpm;
    final speed = await _readLiveMetric<num>(
      label: 'Speed',
      command: '010D\r',
      parse: (response) =>
          ObdParser.parsePid(pid: 0x0D, response: response).value,
      priority: CommandPriority.low,
    );
    if (speed != null) values[HealthSensorKeys.speed] = speed;
    final coolant = await _readLiveMetric<num>(
      label: 'حرارة التبريد',
      command: ObdCommands.readCoolantTemperature,
      parse: (response) =>
          ObdParser.parsePid(pid: 0x05, response: response).value,
      priority: CommandPriority.low,
    );
    if (coolant != null) values[HealthSensorKeys.coolant] = coolant;
    final battery = await _readLiveMetric<double>(
      label: 'BATT',
      command: ObdCommands.battery,
      parse: (response) =>
          double.tryParse(response.trim().replaceAll(RegExp(r'[^0-9.\-]'), '')),
      priority: CommandPriority.low,
    );
    if (battery != null) values[HealthSensorKeys.battery] = battery;
    return values;
  }

  /// استيعاب قيم دورة استطلاع واحدة: لوحة القيم، السلاسل الزمنية للصحة،
  /// التسجيل، ثم التوزيع على التنبيهات/الرحلات/خط الأساس/العدّاد.
  void _ingestLiveValues(Map<String, num> values, DateTime now) {
    for (final entry in values.entries) {
      final definition = PidCatalog.byKey(entry.key);
      final existing = _liveValues[entry.key];
      if (existing != null) {
        existing.update(entry.value, now);
      } else {
        _liveValues[entry.key] = LiveValue(
          key: entry.key,
          label: definition?.label ?? HealthSensorKeys.label(entry.key),
          unit: definition?.unit ?? HealthSensorKeys.unit(entry.key),
          value: entry.value,
          at: now,
          category: definition?.category ??
              (entry.key == HealthSensorKeys.battery
                  ? PidCategory.electrical
                  : null),
          pid: definition?.pid,
          source: entry.key == HealthSensorKeys.battery ? 'adapter' : 'ecu',
          decimals: definition?.decimals ?? 2,
        );
      }
    }

    _deriveCalculatedValues(values, now);

    _liveRpm = _fresh(HealthSensorKeys.rpm, now);
    _liveSpeed = _fresh(HealthSensorKeys.speed, now);
    _driveLock
      ..onTrip(tripLog.activeTrip?.id)
      ..onSpeed(moving: vehicleInMotion);
    _liveCoolant = _fresh(HealthSensorKeys.coolant, now);
    _liveBattery = _fresh(HealthSensorKeys.battery, now)?.toDouble();
    if (values.containsKey(HealthSensorKeys.stft)) {
      _liveStft = values[HealthSensorKeys.stft];
    }
    if (values.containsKey(HealthSensorKeys.ltft)) {
      _liveLtft = values[HealthSensorKeys.ltft];
    }
    if (values.isNotEmpty) _liveLastUpdate = now;

    if (_healthVehicleId != null) {
      for (final entry in values.entries) {
        final definition = PidCatalog.byKey(entry.key);
        final isHealthKey =
            definition?.key != null || entry.key == HealthSensorKeys.battery;
        if (!isHealthKey) continue;
        final last = _lastHealthQueued[entry.key];
        if (last != null && now.difference(last) < _healthReadingMinGap) {
          continue;
        }
        _lastHealthQueued[entry.key] = now;
        _queueHealthReading(_healthReading(
          key: entry.key,
          value: entry.value,
          pid: definition?.pid,
          source: entry.key == HealthSensorKeys.battery
              ? ObservationOrigin.adapter
              : ObservationOrigin.ecu,
        ));
      }
    }

    if (values.isEmpty) return;
    final sample =
        LiveSample(at: now.toUtc(), values: Map.unmodifiable(values));
    if (_liveRecording) {
      _recordedSamples.add(sample);
      if (_recordedSamples.length > _maxRecordedSamples) {
        _recordedSamples.removeAt(0);
      }
    }
    _onLiveSample(sample);
  }

  /// مفتاح القيمة المحسوبة: الضغط النسبي للمشعب (شحن التوربو إن موجب).
  static const String boostKey = 'boost_kpa';

  /// قيم محسوبة من قيم مقاسة في الدورة نفسها — تُعلَّم "محسوبة" ولا تدخل
  /// قواعد التنبيه ولا خط الأساس. لا قيم تقديرية بلا أساس (لا تقدير
  /// للاستهلاك من MAF لأن نوع الوقود غير معروف).
  void _deriveCalculatedValues(Map<String, num> values, DateTime now) {
    final map = values[HealthSensorKeys.map];
    final baro = values[HealthSensorKeys.barometric] ??
        _fresh(HealthSensorKeys.barometric, now) ??
        (_liveValues[HealthSensorKeys.barometric]
                    ?.isStaleAt(now, const Duration(minutes: 10)) ==
                false
            ? _liveValues[HealthSensorKeys.barometric]!.value
            : null);
    if (map == null || baro == null) return;
    final boost = map - baro;
    final existing = _liveValues[boostKey];
    if (existing != null) {
      existing.update(boost, now);
    } else {
      _liveValues[boostKey] = LiveValue(
        key: boostKey,
        label: 'الضغط النسبي للمشعب (محسوب)',
        unit: 'kPa',
        value: boost,
        at: now,
        category: PidCatalog.byKey(HealthSensorKeys.map)?.category,
        source: 'calculated',
        decimals: 0,
      );
    }
  }

  void _onLiveSample(LiveSample sample) {
    final vehicleId = _healthVehicleId;
    if (can(FleetPermission.recordTrips)) tripLog.onLiveSample(sample);
    baseline.onLiveSample(sample);
    if (vehicleId != null && vehicleId.startsWith('vehicle:')) {
      // مقارنة خط الأساس المحلي لنفس اللقطة (إن كان خط الأساس لهذه المركبة).
      final reference = baseline.vehicleId == vehicleId
          ? baseline.preliminary
          : const <PreliminaryComparisonItem>[];
      final evaluation =
          _liveAlerts.evaluateDetailed(vehicleId, sample, baseline: reference);
      for (final recovered in evaluation.recovered) {
        unawaited(notificationCenter.resolveCondition(vehicleId,
            dedupeKey: recovered.dedupeKey,
            note: recovered.note.isEmpty ? null : recovered.note));
      }
      // الحلقة (محتمل/مؤكد/مستمر/متصاعد/متعافٍ) ثم النشر عبر المركز الوحيد.
      final candidates = anomalyTracker.ingest(
        vehicleId,
        evaluation,
        values: sample.values,
        at: sample.at,
        activeDtcs: _dtcCodes,
        scanId: lastScanSessionId,
      );
      if (candidates.isNotEmpty) {
        unawaited(notificationCenter.postAll(candidates));
      }
      _maybeCheckBaselineDrift(vehicleId, sample.at);
    }
    final odometer = sample[HealthSensorKeys.odometer];
    if (odometer != null) {
      final reading = OdometerReading(
        km: odometer.toDouble(),
        source: OdometerSource.ecu,
        recordedAt: sample.at,
        note: 'PID 01A6',
      );
      if (odometerSync.acceptAutomaticReading(reading)) {
        unawaited(maintenanceCenter.recordOdometer(reading));
        // كل دورة حية تحمل القراءة: يُرسل التقدّم الفعلي فقط حتى لا تُزاحم
        // القراءات المتشابهة الرحلات في صندوق الإرسال المحدود.
        final last = _lastEcuOdometerSubmitted;
        if (last == null ||
            (reading.km - last.km).abs() >= 1 ||
            reading.recordedAt.difference(last.recordedAt) >=
                const Duration(minutes: 10)) {
          _lastEcuOdometerSubmitted = reading;
          _enqueueOdometer(reading);
        }
      }
    }
  }

  // ============================================================
  // تسجيل البيانات الحية
  // ============================================================

  static const int _maxRecordedSamples = 7200;
  static const String _liveRecordingsPrefix = 'live_recordings_v1.';
  bool _liveRecording = false;
  bool get liveRecording => _liveRecording;
  DateTime? _liveRecordingStartedAt;
  DateTime? get liveRecordingStartedAt => _liveRecordingStartedAt;
  final List<LiveSample> _recordedSamples = <LiveSample>[];
  int get liveRecordedSampleCount => _recordedSamples.length;
  List<Map<String, dynamic>> _liveRecordings = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> get liveRecordings =>
      List.unmodifiable(_liveRecordings);

  void startLiveRecording() {
    if (_liveRecording) return;
    if (!_liveEnabled) toggleLive(true);
    if (!_liveEnabled) return;
    _recordedSamples.clear();
    _liveRecording = true;
    _liveRecordingStartedAt = DateTime.now().toUtc();
    notifyListeners();
  }

  /// إنهاء التسجيل وحفظ ملخص (ونسخة مخفّضة من العينات) محلياً.
  Future<Map<String, dynamic>?> stopLiveRecording() async {
    if (!_liveRecording) return null;
    _liveRecording = false;
    final startedAt = _liveRecordingStartedAt ?? DateTime.now().toUtc();
    _liveRecordingStartedAt = null;
    final samples = List<LiveSample>.from(_recordedSamples);
    _recordedSamples.clear();
    notifyListeners();
    final vehicleId = _healthVehicleId;
    if (samples.isEmpty || vehicleId == null) return null;

    final stats = <String, Map<String, dynamic>>{};
    for (final sample in samples) {
      for (final entry in sample.values.entries) {
        final item = stats.putIfAbsent(entry.key, () {
          final definition = PidCatalog.byKey(entry.key);
          return <String, dynamic>{
            'label': definition?.label ?? HealthSensorKeys.label(entry.key),
            'unit': definition?.unit ?? HealthSensorKeys.unit(entry.key),
            'min': entry.value,
            'max': entry.value,
            'sum': 0.0,
            'count': 0,
          };
        });
        if (entry.value < (item['min'] as num)) item['min'] = entry.value;
        if (entry.value > (item['max'] as num)) item['max'] = entry.value;
        item['sum'] = (item['sum'] as double) + entry.value;
        item['count'] = (item['count'] as int) + 1;
      }
    }
    for (final item in stats.values) {
      item['avg'] = (item['sum'] as double) / (item['count'] as int);
      item.remove('sum');
    }
    final step = (samples.length / 600).ceil().clamp(1, samples.length);
    final recording = <String, dynamic>{
      'id': 'rec-${startedAt.microsecondsSinceEpoch}',
      'vehicleId': vehicleId,
      'startedAt': startedAt.toIso8601String(),
      'endedAt': samples.last.at.toIso8601String(),
      'sampleCount': samples.length,
      'firmware': firmwareLabel,
      'summary': stats,
      'samples': <Map<String, dynamic>>[
        for (var i = 0; i < samples.length; i += step) samples[i].toJson(),
      ],
      'downsampleStep': step,
    };
    _liveRecordings = _withRecording(recording, _liveRecordings);
    if (vehicleId.startsWith('vehicle:')) {
      unawaited(_enqueueSubmission(
        id: recording['id'] as String,
        kind: PendingSubmissionKind.liveRecording,
        vehicleId: vehicleId,
        payload: <String, dynamic>{
          ...recording,
          'recordingId': recording['id'],
        },
      ));
    }
    try {
      final prefs = await storage.prefs();
      // أثناء الانتظار قد تصبح [_liveRecordings] لمركبة أخرى أو فارغة: يُضاف
      // التسجيل إلى المحفوظ لمركبته نفسها. والمركبة المحذوفة لا يُكتب لها.
      if (!_deletedVehicles.contains(vehicleId)) {
        final key = '$_liveRecordingsPrefix$vehicleId';
        await prefs.loadString(key);
        final saved =
            _withRecording(recording, _decodeRecordings(prefs.getString(key)));
        if (_recordingsVehicleId == vehicleId) _liveRecordings = saved;
        await prefs.setString(key, jsonEncode(saved));
      }
    } catch (error) {
      log('LIVE: تعذر حفظ التسجيل: $error');
    }
    notifyListeners();
    return recording;
  }

  static List<Map<String, dynamic>> _withRecording(
          Map<String, dynamic> recording, List<Map<String, dynamic>> older) =>
      [recording, ...older].take(20).toList();

  List<Map<String, dynamic>> _decodeRecordings(String? raw) {
    try {
      final decoded = raw == null ? null : jsonDecode(raw);
      return [
        if (decoded is List)
          for (final item in decoded)
            if (item is Map) Map<String, dynamic>.from(item),
      ];
    } on FormatException catch (error) {
      log('LIVE: تسجيلات محفوظة تالفة: ${error.message}');
      return [];
    }
  }

  /// المركبة التي تُعرض تسجيلاتها الآن.
  String? get _recordingsVehicleId {
    final details = _vehicleDetails;
    return details == null ? _healthVehicleId : 'vehicle:${details.id.trim()}';
  }

  Future<void> loadLiveRecordings() =>
      _loadLiveRecordingsFor(_recordingsVehicleId);

  Future<void> _loadLiveRecordingsFor(String? vehicleId) async {
    // قد يُستدعى أثناء بناء الواجهة (didChangeDependencies): لا إشعار متزامن.
    await Future<void>.value();
    if (vehicleId == null) {
      if (_liveRecordings.isNotEmpty) {
        _liveRecordings = <Map<String, dynamic>>[];
        notifyListeners();
      }
      return;
    }
    try {
      final prefs = await storage.prefs();
      final raw = await prefs.loadString('$_liveRecordingsPrefix$vehicleId');
      // تغيّرت المركبة أثناء الانتظار: لا تُعرض تسجيلات السابقة تحتها.
      if (_recordingsVehicleId != vehicleId) return;
      _liveRecordings = _decodeRecordings(raw);
      notifyListeners();
    } catch (error) {
      log('LIVE: تعذر قراءة التسجيلات: $error');
    }
  }
}

extension _EmptyFallback on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
