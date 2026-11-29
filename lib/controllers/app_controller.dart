import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ble_obd_service.dart';
import '../data/health_record_repository.dart';
import '../data/local_health_repository.dart';
import '../data/remote_health_repository.dart';
import '../history_repository.dart';
import '../models.dart';
import '../models/dtc_analysis.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_management.dart';
import '../obd_analysis_api.dart';
import '../obd_protocol.dart';
import '../services/dtc_analysis_service.dart';
import '../services/health_analysis_engine.dart';
import '../services/report_service.dart';
import '../services/vehicle_catalog.dart';
import '../services/vehicle_management_api.dart';
import '../vehicle_details_repository.dart';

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
  })  : vehicleDetailsRepository =
            vehicleDetailsRepository ?? VehicleDetailsRepository(),
        healthRepository = healthRepository ?? LocalHealthRecordRepository(),
        remoteHealthRepository =
            remoteHealthRepository ?? RemoteHealthRecordRepository(),
        bleService = bleService ?? BleObdService();

  final BleObdService bleService;
  final ObdAnalysisApi analysisApi = ObdAnalysisApi();
  final HistoryRepository historyRepository = HistoryRepository();
  final DtcAnalysisService dtcAnalysisService = DtcAnalysisService();
  final VehicleDetailsRepository vehicleDetailsRepository;
  final HealthRecordRepository healthRepository;
  final RemoteHealthRecordRepository remoteHealthRepository;
  final HealthAnalysisEngine healthEngine = const HealthAnalysisEngine();

  StreamSubscription<List<DiscoveredObdDevice>>? _scanSubscription;
  StreamSubscription<ObdConnectionStatus>? _statusSubscription;
  StreamSubscription<String>? _debugLogSubscription;
  Timer? _debugNotifyTimer;

  // ---- وضع العرض (فاتح/داكن/النظام) — محفوظ محلياً ----
  static const String _themekey = 'app_theme_mode_v1';
  ThemeMode _themeMode = ThemeMode.dark;
  ThemeMode get themeMode => _themeMode;

  // ---- معلومات المركبة (الماركة/الموديل/سنة الصنع) — محفوظة محلياً ----
  static const String _vehicleMakeKey = 'vehicle_make_v1';
  static const String _vehicleModelKey = 'vehicle_model_v1';
  static const String _vehicleYearKey = 'vehicle_year_v1';

  /// أصغر سنة مدعومة: 2005 وما قبلها لا تدعم الفحص (انظر [VehicleCatalog]).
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
    final prefs = await SharedPreferences.getInstance();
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

  List<Vehicle> _vehicleSearchResults = <Vehicle>[];
  List<Vehicle> get vehicleSearchResults =>
      List.unmodifiable(_vehicleSearchResults);

  bool _vehicleSearchLoading = false;
  bool get vehicleSearchLoading => _vehicleSearchLoading;

  bool _vehicleSearchPerformed = false;
  bool get vehicleSearchPerformed => _vehicleSearchPerformed;

  String? _vehicleSearchError;
  String? get vehicleSearchError => _vehicleSearchError;

  int? _vehicleSearchTotalCount;
  int? get vehicleSearchTotalCount => _vehicleSearchTotalCount;

  /// البحث عن مركبة مسجّلة برقم الهيكل أو اسم المركبة.
  Future<void> searchVehicles(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _vehicleSearchResults = <Vehicle>[];
      _vehicleSearchTotalCount = null;
      _vehicleSearchPerformed = false;
      _vehicleSearchError = 'أدخل رقم الهيكل أو اسم المركبة للبحث.';
      notifyListeners();
      return;
    }

    _vehicleSearchLoading = true;
    _vehicleSearchError = null;
    notifyListeners();

    try {
      final page = await vehicleDetailsRepository.search(trimmed);
      _vehicleSearchResults = page.results;
      _vehicleSearchTotalCount = page.totalCount;
      _vehicleSearchPerformed = true;
    } on VehicleApiException catch (error) {
      _vehicleSearchResults = <Vehicle>[];
      _vehicleSearchTotalCount = null;
      _vehicleSearchPerformed = true;
      _vehicleSearchError = error.message;
      log('VEHICLE SEARCH: فشل البحث عن "$trimmed": ${error.message}');
    } catch (error) {
      _vehicleSearchResults = <Vehicle>[];
      _vehicleSearchTotalCount = null;
      _vehicleSearchPerformed = true;
      _vehicleSearchError = 'تعذر البحث عن المركبات: $error';
      log('VEHICLE SEARCH: فشل البحث عن "$trimmed": $error');
    } finally {
      _vehicleSearchLoading = false;
      notifyListeners();
    }
  }

  /// مسح نتائج البحث ورسالته.
  void clearVehicleSearch() {
    _vehicleSearchResults = <Vehicle>[];
    _vehicleSearchTotalCount = null;
    _vehicleSearchPerformed = false;
    _vehicleSearchError = null;
    notifyListeners();
  }

  /// اختيار مركبة من نتائج البحث كمركبة حالية (دون إعادة تسجيلها).
  void selectVehicle(Vehicle vehicle) {
    _stopLive();
    _switchRegisteredHealthIdentity(vehicle.id);
    _dtcCodes = <String>[];
    _freezeFrameCodes = <String>[];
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
    );
    _vehicleDetailsError = null;
    notifyListeners();
    log('VEHICLE DETAILS: تم اختيار المركبة "${vehicle.vehicleName}" '
        '(VIN=${vehicle.vin}) من نتائج البحث');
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
    notifyListeners();
    try {
      final record = await vehicleDetailsRepository.register(
        name: trimmedName,
        vin: trimmedVin,
        vinSource: vinSource == 'device' ? 'device' : 'manual',
        make: make,
        model: model,
        year: year,
      );
      if (selectAfterSave) {
        _stopLive();
        _switchRegisteredHealthIdentity(record.id);
        _dtcCodes = <String>[];
        _freezeFrameCodes = <String>[];
        _hasReadDtc = false;
        _lastScanCompletedAt = null;
        _resetDtcAnalysis();
        _vehicleDetails = record;
        log('VEHICLE DETAILS: تم تسجيل المركبة "$trimmedName" '
            '(VIN=$trimmedVin، id=${record.id}) في قاعدة البيانات');
        unawaited(_syncHealthIdentity(allowDefault: _healthLoaded));
        if (_healthLoaded) unawaited(loadHealthData());
      }
      return record;
    } on VehicleApiException catch (error) {
      _vehicleDetailsError = error.message;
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

  Future<void> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_themekey);
    if (saved == 'light') {
      _themeMode = ThemeMode.light;
    } else if (saved == 'system') {
      _themeMode = ThemeMode.system;
    } else if (saved == 'dark') {
      _themeMode = ThemeMode.dark;
    }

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

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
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
      connected && _hasRegisteredVehicle && !vehicleUnsupported && !vinMismatch;

  bool _guardDiagnostics() {
    if (canDiagnose) return true;
    _error = !connected
        ? 'اتصل بجهاز التشخيص أولاً.'
        : !_hasRegisteredVehicle
            ? 'اختر مركبة مسجّلة أولاً.'
            : vinMismatch
                ? 'رقم الهيكل المقروء لا يطابق المركبة المختارة. اختر المركبة الصحيحة قبل متابعة الفحص.'
                : 'المركبة المختارة غير مدعومة للفحص.';
    notifyListeners();
    return false;
  }

  List<DiscoveredObdDevice> _devices = <DiscoveredObdDevice>[];
  List<DiscoveredObdDevice> get devices => List.unmodifiable(_devices);

  final List<String> _debugLogs = <String>[];
  List<String> get debugLogs => List.unmodifiable(_debugLogs);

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
    notifyListeners();
  }

  void log(String message) {
    debugPrint(message);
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

  String? _dtcAnalysisError;
  String? get dtcAnalysisError => _dtcAnalysisError;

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

  // ---- البيانات الحية عبر BLE (RPM/السرعة/حرارة التبريد/الجهد — كل 5 ثوانٍ) ----
  static const Duration _liveRefreshInterval = Duration(seconds: 5);
  Timer? _liveTimer;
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
  DateTime? _fuelTrimLastUpdate;
  DateTime? get fuelTrimLastUpdate => _fuelTrimLastUpdate;

  /// مجموع التعديلين (STFT + LTFT) كنسبة مئوية — مؤشر صحة خليط الوقود.
  num? get fuelTrimSum =>
      _liveStft == null || _liveLtft == null ? null : _liveStft! + _liveLtft!;

  bool _fuelTrimReading = false;
  bool get fuelTrimReading => _fuelTrimReading;

  // ---- API التحليل (fire-and-forget) ----
  bool get apiLoading => _apiLoading;
  bool _apiLoading = false;
  Map<String, dynamic>? _lastApiAnalysis;
  Map<String, dynamic>? get lastApiAnalysis => _lastApiAnalysis;
  String? _apiError;
  String? get apiError => _apiError;
  String _lastApiCommand = '';
  String get lastApiCommand => _lastApiCommand;
  String _lastApiRawResponse = '';
  String get lastApiRawResponse => _lastApiRawResponse;

  // ---- السجل ----
  List<InspectionRecord> _history = <InspectionRecord>[];
  List<InspectionRecord> get history => List.unmodifiable(_history);
  bool _historyLoading = true;
  bool get historyLoading => _historyLoading;

  Future<void> loadHistory() async {
    final records = await historyRepository.load();
    _history = records;
    _historyLoading = false;
    notifyListeners();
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

  void startServices() {
    if (_started) return;
    _started = true;

    _scanSubscription = bleService.scanResults.listen((devices) {
      _devices = devices;
      notifyListeners();
    });
    _statusSubscription = bleService.status.listen((status) {
      _status = status;
      notifyListeners();
      // انقطاع الاتصال يوقف قسم البيانات الحية تلقائياً (لا مثمن للطلب).
      if (status != ObdConnectionStatus.connected) _stopLive();
    });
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
        notifyListeners();
      });
    });

    unawaited(_requestRequiredPermissions());
  }

  Future<void> _requestRequiredPermissions() async {
    try {
      await bleService.requestPermissions();
    } catch (error) {
      _error = 'يجب منح الأذونات لاكتشاف الأجهزة: $error';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _scanSubscription?.cancel();
    _statusSubscription?.cancel();
    _debugLogSubscription?.cancel();
    _debugNotifyTimer?.cancel();
    _liveTimer?.cancel();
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
    await flushHealthReadings();
    await bleService.disconnect();
    _vin = null;
  }

  String get statusLabel {
    switch (_status) {
      case ObdConnectionStatus.scanning:
        return 'جارٍ البحث...';
      case ObdConnectionStatus.connecting:
        return 'جارٍ الاتصال...';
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
    // حارس الدعم: المركبة المختارة من سنوات لا تدعم OBD-II (2005 وما
    // قبلها) لا تُرسل إليها أوامر إطلاقاً — اتصال الجهاز وحده متاح.
    if (vehicleUnsupported) {
      _error = 'المركبة غير مدعومة: $vehicleLabel (سنة الصنع 2005 وما '
          'قبلها لا تستخدم بروتوكول OBD-II). تم منع إرسال الأوامر — '
          'اختر مركبة من سنة 2006 فأحدث من قسم «معلومات المركبة».';
      notifyListeners();
      return null;
    }

    if (!_connected) {
      _error = 'اتصل بجهاز BLE أولاً.';
      notifyListeners();
      return null;
    }

    // إرسال أمر BLE أحادي (لا يتزامن مع غيره) — انتظر انتهاء دورة
    // القراءة الحية أو قراءة تعديل الوقود كي لا يفشل أمر المستخدم
    // بخطأ "يوجد أمر آخر قيد التنفيذ". _liveTick/readFuelTrims يفحصان
    // _busy فيتوقفا أثناء هذا الأمر، فلا يوجد حلقة انتظار إلا هنا.
    var waited = Duration.zero;
    while ((_liveFetching || _fuelTrimReading) &&
        waited < const Duration(seconds: 15)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      waited += const Duration(milliseconds: 100);
    }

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

      // تحليل الرد عبر API: fire-and-forget في الخلفية — لا يحظر
      // `_busy` ولا انتظار رد BLE التالي.
      unawaited(_runApiAnalysis(command, response));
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

  /// تحليل الرد عبر API في الخلفية دون حجب دورة الأوامر.
  Future<void> _runApiAnalysis(String command, String response) async {
    final apiCommand =
        command.replaceAll(RegExp(r'[\r\n>]'), '').trim().toUpperCase();

    final cleanedResponse = response.replaceAll(RegExp(r'[\r\n>]'), ' ').trim();

    // أوامر الأعطال ("03"/"DTCS?"/"DTC?") تُحلَّل عبر
    // `POST /api/analyze/dtc` بمصفوفة الأكواد المستخرجة من الجهاز
    // (انظر [analyzeDtcCodes]) — لا تُرسَل إلى خدمة تحليل الردود.
    if (apiCommand == '03' ||
        apiCommand.startsWith('DTCS') ||
        apiCommand == 'DTC?') {
      return;
    }

    // أوامر الإعداد (AT...) بلا صيغة تحليل — تُستبعد قبل أي ترميز.
    if (apiCommand.isEmpty || apiCommand.startsWith('AT')) {
      return;
    }

    final apiResponse = ObdParser.toRawObdResponse(apiCommand, cleanedResponse);

    // رد فارغ أو خطأ من الجهاز: لا يُرسل شيء لخدمة التحليل (الترميز
    // نفسه يجري هنا لتسجيل ما سيُرسل فعلاً في سجل "API SEND").
    if (apiResponse.isEmpty || ObdParser.isError(response)) {
      log('API SKIP: command=$apiCommand '
          'reason=${apiResponse.isEmpty ? 'بلا صيغة ترميز' : 'رد خطأ'}');
      return;
    }

    log('API SEND: command=$apiCommand response=$apiResponse');

    _apiLoading = true;
    _apiError = null;
    _lastApiCommand = apiCommand;
    _lastApiRawResponse = apiResponse;
    notifyListeners();

    try {
      final analysis = await analysisApi.analyzeCommand(
        command: apiCommand,
        response: apiResponse,
      );
      _lastApiAnalysis = analysis;
    } catch (error) {
      _apiError = 'تعذر تحليل الرد عبر API: $error';
    } finally {
      _apiLoading = false;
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

  /// قراءة رقم الهيكل (VIN) — يعيد الرقم عند النجاح.
  /// قراءة VIN فقط قبل التسجيل، دون تغيير المركبة النشطة أو تسجيل فحص.
  Future<String?> readVinForRegistration() async {
    if (!connected ||
        _busy ||
        _healthScanning ||
        _liveFetching ||
        _fuelTrimReading) {
      return null;
    }
    _busy = true;
    notifyListeners();
    try {
      final response = await bleService.sendCommand(ObdCommands.vin,
          timeout: const Duration(seconds: 30));
      if (!connected || ObdParser.isError(response)) return null;
      final value =
          ObdParser.parsePlainVin(response) ?? ObdParser.parseVin(response);
      final normalized = VehicleVin.normalize(value);
      return VehicleVin.isValid(normalized) ? normalized : null;
    } catch (_) {
      return null;
    } finally {
      _busy = false;
      notifyListeners();
    }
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
          _error =
              'رقم الهيكل المقروء من الجهاز لا يطابق المركبة المختارة. اختر المركبة الصحيحة قبل متابعة الفحص.';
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
    final sessionVehicle = _vehicleDetails!;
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
    unawaited(_refreshMilStatus());

    _dtcCodes = codes;
    _hasReadDtc = true;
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

  /// قراءة أكواد الأعطال من إطار التجميد (وضع 02 — الأمر "02").
  ///
  /// الفيرموير v5 يرد بصيغة وضع 03 نفسها لكن بايت الوضع "42" بدل "43"
  /// (مثال كودين: "42 02 01 08 01 09" → P0108، P0109). الرد بايتي،
  /// لذا يُفك محلياً بـ [ObdParser.parseDtc] أولاً ثم تُرسل الأكواد
  /// المفكوكة (لا الرموز الخام مثل "42"/"02") إلى خدمة التحليل —
  /// نفس منهجية [readDtc].
  Future<String?> readDtcFreezeFrame() async {
    if (!_requireRegisteredVehicleForDiagnostics()) return null;
    final sessionVehicle = _vehicleDetails!;
    final stopwatch = Stopwatch()..start();
    log('DTC FLOW (02): ================= <start> =================');

    _resetDtcAnalysis();
    notifyListeners();

    final response = await executeCommand(
      'قراءة أكواد إطار التجميد (02)',
      ObdCommands.readFreezeFrame,
    );
    log('DTC FLOW (02): الرد الخام (${stopwatch.elapsedMilliseconds}ms): '
        '${response ?? "NULL"}');

    if (response == null) {
      log('DTC FLOW (02): ================= <end: فشل> ==================');
      return null;
    }
    if (_vehicleDetails?.id != sessionVehicle.id || vinMismatch) return null;

    if (ObdParser.isError(response)) {
      final trimmed = response.trim();
      log('DTC FLOW (02): ردّ بخطأ: "$trimmed"');
      _dtcCodes = <String>[];
      _hasReadDtc = false;
      _resetDtcAnalysis();
      _error = 'قراءة أكواد إطار التجميد: ردّ الجهاز "$trimmed". '
          'تأكد من تحميل الفيرموير v5 المحدّث (دعم الأمر "02") على الجهاز.';
      notifyListeners();
      log('DTC FLOW (02): ================= <end: ERROR> ==================');
      return null;
    }

    // فك محلي: الصيغة البايتية "42 ..." تُفك بـ parseDtc (الذي يقبل
    // بايتي الرد 43 و42 بنفس المنطق) قبل أي عرض أو إرسال للتحليل.
    final codes = ObdParser.parseDtc(response);
    log('DTC FLOW (02): أكواد مفكوكة محلياً: $codes');

    _dtcCodes = codes;
    _freezeFrameCodes = codes;
    _hasReadDtc = true;
    _lastScanCompletedAt = DateTime.now();
    _reportMilStatus = null;
    _lastScanLiveMetrics = _liveMetricsSnapshot();
    _error = null;
    notifyListeners();

    // لا نحظر عرض الأكواد المحلية بانتظار التحليل؛ الشاشة تعرض
    // حالة "جارٍ التحليل" ثم تُحدَّث تلقائياً عند وصول الاستجابة.
    final sessionId = 'scan-${DateTime.now().toUtc().microsecondsSinceEpoch}';
    unawaited(_refreshMilStatus());
    if (!_healthFirstScanActive) {
      await _persistDtcScan(
        codes: codes,
        response: response,
        mode: ScanMode.freezeFrame,
        freezeFrameCodes: codes,
        scanId: sessionId,
        registeredVehicleId: sessionVehicle.id,
        registeredVin: sessionVehicle.vin,
      );
    }
    unawaited(analyzeDtcCodes(codes,
        scanId: _healthFirstScanActive ? null : sessionId,
        vehicleId: sessionVehicle.id));
    log('DTC FLOW (02): ================= <end: نجاح> ==================');
    return response;
  }

  Future<String?> clearFaultCodes() async {
    final response = await executeCommand(
      'مسح أكواد الأعطال (DTCCLR)',
      ObdCommands.clearDtc,
    );
    if (response == null) return null;

    // ردّ الجهاز بخطأ: ذاكرة الأكواد لم تُمسح — لا نغيّر الحالة المحلية.
    if (ObdParser.isError(response)) {
      _error = 'فشل مسح الأكواد: ردّ الجهاز "${response.trim()}" — '
          'لم تُمسح ذاكرة الأكواد.';
      notifyListeners();
      return null;
    }

    // المسح نجح: القائمة المحلية (آخر قراءة) لم تعد تعبّر عن الوحدة.
    // ملاحظة: الفيرموير ينفّذ المسح فعلياً في process() بعد جاهزية OBD،
    // لذا يُنصح بقراءة الأكواد من جديد للتحقق من النتيجة.
    _dtcCodes = <String>[];
    _freezeFrameCodes = <String>[];
    _hasReadDtc = true;
    _resetDtcAnalysis();
    _error = null;
    notifyListeners();
    log('DTC CLEAR: الأمر "DTCCLR" نُفّذ — ذاكرة الأكواد مُمسحة');
    return response;
  }

  /// تحديث حالة MIL/جاهزية I/M من أمر "0101" — بلا إزعاج:
  /// أي فشل (لا رد/خطأ/مهلة) يُهمل بصمت لأنها بيانات مكمّلة
  /// للفحص ولا تمنع نتيجة الأكواد.
  Future<void> _refreshMilStatus() async {
    if (!canDiagnose) return;
    final scanTime = _lastScanCompletedAt;
    final vehicleId = _vehicleDetails?.id;
    try {
      final response = await bleService.sendCommand(
        ObdCommands.readMil,
        timeout: const Duration(seconds: 5),
      );
      if (ObdParser.isError(response)) return;
      final status = ObdParser.parseMilStatus(response);
      if (status != null) {
        _lastMilStatus = status;
        if (_lastScanCompletedAt == scanTime &&
            _vehicleDetails?.id == vehicleId) {
          _reportMilStatus = status;
        }
        log('REPORT: تحديث MIL — ${status.milOn ? 'مضاء' : 'مطفأ'}، '
            'أكواد: ${status.dtcCount}، غير مكتمل: '
            '${status.incompleteTests.length}');
        notifyListeners();
      }
    } catch (error) {
      log('REPORT: فشل قراءة MIL/I-M (مُهمَل): $error');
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
      supplementalData: {
        'معلومات المركبة': {
          'make': _vehicleDetails!.make,
          'model': _vehicleDetails!.model,
          'year': _vehicleDetails!.year,
          'name': _vehicleDetails!.name,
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

  /// توليد تقرير التشخيص PDF من آخر فحص فعلي وإقسامه.
  ///
  /// يعيد بايتات PDF عند النجاح (تُشارَك/تُحفَظ من الواجهة)،
  /// وnull عند غياب فحص سابق (بضبط [_reportError] برسالة عربية).
  ///
  /// قبل البناء يضمن وجود نتيجة تحليل الأعطال القادمة من
  /// `POST /api/analyze/dtc`: إن كان التحليل جارياً ننتظر
  /// انتهاءه، وإما نشغّله الآن وننتظره — فلا يُبنى المستند
  /// أبداً قبل وصول استجابة الخادم (أو فشلها الواضح).
  Future<Uint8List?> generateReportPdf({bool allowIncomplete = false}) async {
    if (_reportGenerating) return null;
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
            final completed =
                await dtcAnalysisService.completeCodes(_dtcCodes, _dtcAnalysis);
            if (_vehicleDetails?.id != reportVehicleId ||
                _lastScanCompletedAt != reportScanTime) {
              _reportError =
                  'تغيّرت المركبة أو جلسة الفحص أثناء تجهيز التقرير. أعد المحاولة.';
              return null;
            }
            _dtcAnalysis = completed;
          } catch (error) {
            _dtcAnalysisError = '$error';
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
      final bytes = await DiagnosticReportService().build(data);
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
  Future<void> analyzeDtcCodes(List<String> codes,
      {String? scanId, String? vehicleId}) async {
    final job = _runDtcAnalysis(codes,
        scanId: scanId, vehicleId: vehicleId ?? _vehicleDetails?.id);
    _dtcAnalysisJob = job;
    try {
      await job;
    } finally {
      if (identical(_dtcAnalysisJob, job)) _dtcAnalysisJob = null;
    }
  }

  Future<void> _runDtcAnalysis(List<String> codes,
      {String? scanId, String? vehicleId}) async {
    _dtcAnalysisLoading = true;
    _dtcAnalysisError = null;
    notifyListeners();

    try {
      final result = await dtcAnalysisService.analyzeCodes(codes);
      if (vehicleId != _vehicleDetails?.id) return;
      _dtcAnalysis = result;
      // تصل نتيجة التحليل بعد حفظ الرد الخام غالباً. نلحقها بآخر جلسة
      // مطابقة كي يُحفظ السبب والشرح مع الأكواد، محلياً أو عبر المستودع
      // البعيد عند تفعيله.
      if (scanId != null && vehicleId != null) {
        await _attachAnalysisToLatestDtcScan(codes, result, scanId, vehicleId);
      }
    } catch (error) {
      _dtcAnalysis = null;
      _dtcAnalysisError = error is DtcAnalysisException
          ? error.message
          : 'تعذر تحليل أكواد الأعطال: $error';
    } finally {
      _dtcAnalysisLoading = false;
      notifyListeners();
    }
  }

  void _resetDtcAnalysis() {
    _dtcAnalysis = null;
    _dtcAnalysisError = null;
    _dtcAnalysisLoading = false;
  }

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

  Future<void> _attachAnalysisToLatestDtcScan(
    List<String> codes,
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
      final expected = codes.map((code) => code.toUpperCase()).toSet();
      final scans = await healthRepository.getScans(vehicleId, limit: 10);
      final scan = scans.cast<DiagnosticScanSession?>().firstWhere(
            (item) =>
                item != null &&
                item.id == scanId &&
                item.succeeded &&
                item.dtcCodes
                        .map((code) => code.toUpperCase())
                        .toSet()
                        .length ==
                    expected.length &&
                item.dtcCodes
                    .map((code) => code.toUpperCase())
                    .toSet()
                    .containsAll(expected),
            orElse: () => null,
          );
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
  static const int _healthReadingBufferLimit = 16;
  static const Duration _healthReadingFlushInterval = Duration(seconds: 60);

  VehicleHealthProfile? _healthProfile;
  VehicleHealthProfile? get healthProfile => _healthProfile;

  List<DiagnosticScanSession> _healthScans = <DiagnosticScanSession>[];
  List<DiagnosticScanSession> get healthScans =>
      List.unmodifiable(_healthScans);

  List<DtcRecord> _healthDtcRecords = <DtcRecord>[];
  List<DtcRecord> get healthDtcRecords => List.unmodifiable(_healthDtcRecords);

  List<SensorReading> _healthReadings = <SensorReading>[];
  List<SensorReading> get healthReadings => List.unmodifiable(_healthReadings);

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
  String? _healthRemoteError;
  String? get healthRemoteError => _healthRemoteError;

  Future<bool> saveLatestHealthScanToServer() async {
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
        item.vehicleId == vehicleId && item.status == ScanStatus.completed);
    if (matching.isEmpty) {
      _healthRemoteError = 'لا توجد جلسة فحص مكتملة محفوظة لهذه المركبة.';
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
      return true;
    } catch (error) {
      _healthRemoteError = 'تعذر تأكيد حفظ الفحص على الخادم: $error';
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
      make: _vehicleMake,
      model: _vehicleModel,
      year: _vehicleYear,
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

  /// تحميل سجل الصحة وحساب التقييم. آمن للاستدعاء المتكرر.
  Future<void> loadHealthData({bool showLoading = true}) async {
    if (_healthLoading) return;
    String? loadingVehicleId;
    _healthLoading = true;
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
      _healthMaintenance = maintenance;
      _healthAssessment = healthEngine.analyze(
        vehicleId: vehicleId,
        scans: scans,
        dtcs: dtcs,
        readings: readings,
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
        unawaited(loadHealthData());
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
  Future<void> _persistDtcScan({
    required List<String> codes,
    required String response,
    required ScanMode mode,
    required String scanId,
    required String registeredVehicleId,
    required String registeredVin,
    List<String> freezeFrameCodes = const <String>[],
    List<DiagnosticRawRecord> extraRaw = const <DiagnosticRawRecord>[],
    List<EcuModuleInfo> modules = const <EcuModuleInfo>[],
    List<UnavailableFeature> unavailable = const <UnavailableFeature>[],
    DateTime? startedAt,
  }) async {
    try {
      await _syncHealthIdentity(allowDefault: true);
      final vehicleId = _healthVehicleId;
      if (vehicleId == null ||
          vehicleId != 'vehicle:$registeredVehicleId' ||
          _vehicleDetails?.id != registeredVehicleId ||
          vinMismatch) {
        return;
      }
      final now = DateTime.now().toUtc();
      final mil = _lastMilStatus;
      final raw = <DiagnosticRawRecord>[
        ...extraRaw,
        DiagnosticRawRecord(
          id: 'raw-${now.microsecondsSinceEpoch}-dtc',
          command: mode == ScanMode.freezeFrame ? '02' : '03',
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
        status: ScanStatus.completed,
        readOnly: true,
        adapterName: connectedDeviceName,
        vin: registeredVin,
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
        notes: 'جلسة قراءة فقط — لم يُنفَّذ أي مسح أو برمجة.',
      );

      await healthRepository.saveScan(scan);
      await healthRepository.recordDtcObservation(
        vehicleId: vehicleId,
        scanId: scanId,
        codes: codes,
        observedAt: now,
        source: ObservationOrigin.ecu,
        protocol: scan.protocol,
        raw: response,
        freezeFrameCodes: freezeFrameCodes,
      );
      await _touchHealthProfile(scanAt: now);
      await loadHealthData(showLoading: false);
    } on HealthRepositoryException catch (error) {
      _healthError = error.message;
      log('HEALTH: ${error.message}');
      notifyListeners();
    } catch (error) {
      _healthError = 'تعذر حفظ جلسة الفحص: $error';
      log('HEALTH: $error');
      notifyListeners();
    }
  }

  Future<void> _touchHealthProfile({DateTime? scanAt}) async {
    final profile = _healthProfile;
    if (profile == null) return;
    final now = DateTime.now().toUtc();
    final updated = profile.copyWith(
      displayName: _healthDisplayName(),
      vin: _vin ?? profile.vin,
      make: _vehicleMake ?? profile.make,
      model: _vehicleModel ?? profile.model,
      year: _vehicleYear ?? profile.year,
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

    final prefs = await SharedPreferences.getInstance();
    final key = '$_firstScanDonePrefix$vehicleId';
    if (prefs.getBool(key) == true) return;

    // مهلة قصيرة حتى يستقر الاتصال وتُتاح خصائص FFE1/FFE2.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!_connected || _healthScanning) return;

    if (await _performFirstConnectionScan()) await prefs.setBool(key, true);
  }

  Future<bool> _performFirstConnectionScan() async {
    if (_healthScanning || !canDiagnose) return false;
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
        if (mil != null) _lastMilStatus = mil;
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
      _healthReadings = [..._healthReadings, ...batch]
        ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
      if (_healthReadings.length > 4000) {
        _healthReadings =
            _healthReadings.sublist(_healthReadings.length - 4000);
      }
      _recomputeHealthAssessment();
      notifyListeners();
    } catch (error) {
      _healthError = 'تعذر حفظ قراءات الحساسات: $error';
      log('HEALTH: $error');
      notifyListeners();
    }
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

    final hasLaterScan = _healthScans.any((scan) =>
        scan.status == ScanStatus.completed &&
        (scan.completedAt ?? scan.startedAt).isAfter(record!.createdAt));
    if (!hasLaterScan) {
      _healthError =
          'يلزم إجراء فحص مكتمل بعد تسجيل الصيانة قبل التحقق من الإصلاح.';
      notifyListeners();
      return null;
    }

    final currentCodes = _healthDtcRecords
        .where((item) => item.activeInLatestScan)
        .map((item) => item.code)
        .toSet();
    final beforeCodes = record.dtcCodesBefore.toSet();
    final resolved = beforeCodes.difference(currentCodes).toList()..sort();
    final persisting = beforeCodes.intersection(currentCodes).toList()..sort();
    final added = currentCodes.difference(beforeCodes).toList()..sort();
    final scoreBefore = record.scoreBefore;
    final scoreAfter = _healthAssessment?.overallScore;

    RepairOutcome outcome;
    if (scoreBefore == null || scoreAfter == null) {
      outcome = RepairOutcome.insufficientData;
    } else if (added.isNotEmpty || scoreAfter < scoreBefore - 1) {
      outcome = RepairOutcome.worse;
    } else if (resolved.isNotEmpty || scoreAfter > scoreBefore + 1) {
      outcome = RepairOutcome.improved;
    } else {
      outcome = RepairOutcome.unchanged;
    }

    final verification = RepairVerification(
      verifiedAt: DateTime.now().toUtc(),
      outcome: outcome,
      scanId: _healthScans.isEmpty ? '' : _healthScans.first.id,
      scoreBefore: scoreBefore,
      scoreAfter: scoreAfter,
      confidenceAfter: _healthAssessment?.overallConfidence,
      resolvedCodes: resolved,
      persistingCodes: persisting,
      newCodes: added,
      notes: outcome == RepairOutcome.insufficientData
          ? 'لا تتوفر درجة قبل وبعد — يلزم فحص قبل الإصلاح وفحص لاحق.'
          : 'التحقق يعتمد على بيانات هذا الجهاز وقد يتأثر بمسح الأكواد أو دورة القيادة.',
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

  void toggleLive(bool enabled) {
    if (enabled && !_guardDiagnostics()) return;
    // المركبات غير المدعومة (≤ 2005) لا تُقرأ منها بيانات حية.
    if (enabled && vehicleUnsupported) {
      _error = 'المركبة غير مدعومة: $vehicleLabel — القراءة الحية '
          'متاحة لمركبات سنة 2006 فأحدث فقط.';
      notifyListeners();
      return;
    }
    _liveEnabled = enabled;
    notifyListeners();
    if (enabled) {
      unawaited(_liveTick());
      _liveTimer?.cancel();
      _liveTimer =
          Timer.periodic(_liveRefreshInterval, (_) => unawaited(_liveTick()));
    } else {
      _liveTimer?.cancel();
      _liveTimer = null;
    }
  }

  void _stopLive() {
    _liveTimer?.cancel();
    _liveTimer = null;
    _liveRpm = null;
    _liveSpeed = null;
    _liveCoolant = null;
    _liveBattery = null;
    _liveLastUpdate = null;
    unawaited(flushHealthReadings());
    if (_liveEnabled) {
      _liveEnabled = false;
      notifyListeners();
    }
  }

  Future<void> _liveTick() async {
    if (!canDiagnose ||
        !_liveEnabled ||
        _busy ||
        _liveFetching ||
        _fuelTrimReading ||
        vehicleUnsupported) {
      return;
    }
    _liveFetching = true;
    final activeId = _vehicleDetails!.id;
    notifyListeners();
    try {
      final rpm = await _readLiveMetric<num>(
        label: 'RPM',
        command: '010C\r',
        parse: (response) =>
            ObdParser.parsePid(pid: 0x0C, response: response).value,
      );
      if (!canDiagnose || !_liveEnabled || _vehicleDetails?.id != activeId) {
        return;
      }
      final speed = await _readLiveMetric<num>(
        label: 'Speed',
        command: '010D\r',
        parse: (response) =>
            ObdParser.parsePid(pid: 0x0D, response: response).value,
      );
      if (!canDiagnose || !_liveEnabled || _vehicleDetails?.id != activeId) {
        return;
      }
      final coolant = await _readLiveMetric<num>(
        label: 'حرارة التبريد',
        command: ObdCommands.readCoolantTemperature,
        parse: (response) =>
            ObdParser.parsePid(pid: 0x05, response: response).value,
      );
      if (!canDiagnose || !_liveEnabled || _vehicleDetails?.id != activeId) {
        return;
      }
      final double? battery = await _readLiveMetric<double>(
        label: 'BATT',
        command: ObdCommands.battery,
        parse: (response) => double.tryParse(
            response.trim().replaceAll(RegExp(r'[^0-9.\-]'), '')),
      );

      if (!canDiagnose || !_liveEnabled || _vehicleDetails?.id != activeId) {
        return;
      }

      // لا نعرض إلا قيماً ردّ بها الجهاز فعلاً — لا بيانات مصطنعة.
      _liveRpm = rpm;
      _liveSpeed = speed;
      _liveCoolant = coolant;
      _liveBattery = battery;
      _liveLastUpdate =
          rpm == null && speed == null && coolant == null && battery == null
              ? null
              : DateTime.now();

      // حفظ سلسلة زمنية محلية للتقييم الصحي — لا تُكتب إلا قيم
      // ردّ بها الجهاز فعلاً، وبمخزن مؤقت يقلل الكتابة على القرص.
      if (_healthVehicleId != null) {
        if (rpm != null) {
          _queueHealthReading(
            _healthReading(key: HealthSensorKeys.rpm, value: rpm, pid: 0x0C),
          );
        }
        if (speed != null) {
          _queueHealthReading(
            _healthReading(
                key: HealthSensorKeys.speed, value: speed, pid: 0x0D),
          );
        }
        if (coolant != null) {
          _queueHealthReading(
            _healthReading(
              key: HealthSensorKeys.coolant,
              value: coolant,
              pid: 0x05,
            ),
          );
        }
        if (battery != null) {
          _queueHealthReading(
            _healthReading(
              key: HealthSensorKeys.battery,
              value: battery,
              source: ObservationOrigin.adapter,
            ),
          );
        }
      }
      notifyListeners();
    } finally {
      _liveFetching = false;
      notifyListeners();
    }
  }

  Future<void> readFuelTrims() async {
    if (!canDiagnose ||
        _busy ||
        _liveFetching ||
        _fuelTrimReading ||
        vehicleUnsupported) {
      return;
    }
    _fuelTrimReading = true;
    notifyListeners();
    try {
      final stft = await _readLiveMetric<num>(
        label: 'STFT',
        command: ObdCommands.readStft,
        timeout: const Duration(seconds: 5),
        parse: (response) =>
            ObdParser.parsePid(pid: 0x06, response: response).value,
      );
      final ltft = await _readLiveMetric<num>(
        label: 'LTFT',
        command: ObdCommands.readLtft,
        timeout: const Duration(seconds: 5),
        parse: (response) =>
            ObdParser.parsePid(pid: 0x07, response: response).value,
      );

      // لا نعرض إلا قيماً ردّ بها الجهاز فعلاً — لا بيانات مصطنعة.
      if (stft == null && ltft == null) return;
      if (stft != null) _liveStft = stft;
      if (ltft != null) _liveLtft = ltft;
      _fuelTrimLastUpdate = DateTime.now();
      log('FUEL TRIM: STFT = $stft% • LTFT = $ltft% • SUM = $fuelTrimSum%');
      if (_healthVehicleId != null) {
        if (stft != null) {
          _queueHealthReading(
            _healthReading(key: HealthSensorKeys.stft, value: stft, pid: 0x06),
          );
        }
        if (ltft != null) {
          _queueHealthReading(
            _healthReading(key: HealthSensorKeys.ltft, value: ltft, pid: 0x07),
          );
        }
      }
      notifyListeners();
    } finally {
      _fuelTrimReading = false;
      notifyListeners();
    }
  }

  Future<T?> _readLiveMetric<T extends num>({
    required String label,
    required String command,
    required T? Function(String response) parse,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (!canDiagnose) return null;
    try {
      final response = await bleService.sendCommand(
        command,
        timeout: timeout,
      );
      final value = parse(response);
      if (value != null) log('LIVE: $label = $value');
      return value;
    } catch (error) {
      log('LIVE: تعذر قراءة $label: $error');
      return null;
    }
  }
}
