import 'package:flutter/foundation.dart';

import '../data/maintenance_plan_store.dart';
import '../models/maintenance_plan.dart';
import '../models/odometer.dart';
import 'maintenance_planner.dart';

/// يُستدعى عند تسجيل صيانة بند من الخطة، ليضيف التطبيق سجلاً في سجل
/// الصيانة الموحّد الموجود (`MaintenanceRecord`). لا يوجد سجل ثانٍ هنا.
typedef MaintenanceServiceLogger = Future<void> Function(
  MaintenancePlanItem item,
  double? km,
  DateTime at,
  String notes,
);

/// حالة مركز الصيانة لمركبة واحدة: الخطة، سجل العداد، والاستحقاقات.
///
/// كل الحسابات عبر [MaintenancePlanner] بالساعة المحقونة [clock]،
/// والتخزين عبر [MaintenancePlanStore]. لا تُخترع قيم: البنود بلا بيانات
/// كافية تظهر بحالة "بيانات غير كافية" مع الأسباب.
class MaintenanceCenterController extends ChangeNotifier {
  MaintenanceCenterController({
    required MaintenancePlanStore store,
    DateTime Function()? clock,
    Future<void> Function(
      MaintenancePlanItem item,
      double? km,
      DateTime at,
      String notes,
    )? onServiceLogged,
    bool Function()? manualOdometerAllowed,
    MaintenancePlanner planner = const MaintenancePlanner(),
  })  : _store = store,
        _clock = clock ?? DateTime.now,
        _onServiceLogged = onServiceLogged,
        _manualOdometerAllowed = manualOdometerAllowed,
        _planner = planner;

  final MaintenancePlanStore _store;
  final DateTime Function() _clock;
  final MaintenanceServiceLogger? _onServiceLogged;

  /// صلاحية تعديل العداد يدوياً على مركبة أسطول. قراءة السيارة نفسها لا تُمنع.
  final bool Function()? _manualOdometerAllowed;
  final MaintenancePlanner _planner;

  String? _vehicleId;
  bool _loading = false;
  String? _error;
  String? _odometerWarning;
  List<MaintenancePlanItem> _items = const <MaintenancePlanItem>[];
  List<OdometerReading> _odometerHistory = const <OdometerReading>[];
  List<MaintenanceDueStatus> _statuses = const <MaintenanceDueStatus>[];
  double? _averageDailyKm;
  int _loadToken = 0;
  int _idSequence = 0;
  bool _disposed = false;

  // ------------------------------------------------------------------
  // القراءة
  // ------------------------------------------------------------------

  /// بصيغة `vehicle:<serverId>`، أو null عند عدم وجود مركبة.
  String? get vehicleId => _vehicleId;
  bool get loading => _loading;
  String? get error => _error;

  /// تحذير عند تسجيل قراءة أقل من آخر قراءة موثوقة (حُفظت كما هي).
  String? get odometerWarning => _odometerWarning;

  /// كل البنود (المفعّلة والمعطّلة) بترتيب الإضافة.
  List<MaintenancePlanItem> get items => _items;

  /// البنود المعطّلة (لا تُحسب ولا تُرسل للإشعارات).
  List<MaintenancePlanItem> get disabledItems =>
      _items.where((item) => !item.enabled).toList(growable: false);

  /// حالات البنود المفعّلة مرتبة: متأخر، مستحق الآن، يقترب، ضمن الفترة،
  /// ثم بيانات غير كافية.
  List<MaintenanceDueStatus> get statuses => _statuses;

  /// سجل قراءات العداد (الأحدث أخيراً).
  List<OdometerReading> get odometerHistory => _odometerHistory;

  /// أحدث قراءة عداد مسجّلة (حسب الزمن)، أو null.
  OdometerReading? get currentOdometer =>
      _odometerHistory.isEmpty ? null : _odometerHistory.last;

  OdometerSource? get currentOdometerSource => currentOdometer?.source;

  /// متوسط المسافة اليومية من قراءات فعلية، أو null عند عدم الكفاية.
  double? get averageDailyKm => _averageDailyKm;

  /// هل سيُضاف تسجيل الصيانة إلى سجل الصيانة الموحّد للتطبيق.
  bool get logsToHistory => _onServiceLogged != null;

  /// ملخص للإشعارات: البنود القريبة/المستحقة/المتأخرة.
  List<MaintenanceDueSummary> get dueSoon => dueSoonSummary(_statuses);

  DateTime now() => _clock();

  MaintenancePlanItem? itemById(String itemId) {
    for (final item in _items) {
      if (item.id == itemId) return item;
    }
    return null;
  }

  MaintenanceDueStatus? statusFor(String itemId) {
    for (final status in _statuses) {
      if (status.item.id == itemId) return status;
    }
    return null;
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  void clearOdometerWarning() {
    if (_odometerWarning == null) return;
    _odometerWarning = null;
    _notify();
  }

  // ------------------------------------------------------------------
  // التحميل
  // ------------------------------------------------------------------

  Future<void> load(String vehicleId) async {
    final id = vehicleId.trim();
    if (id.isEmpty) {
      clear();
      return;
    }
    final token = ++_loadToken;
    if (_vehicleId != id) {
      _items = const <MaintenancePlanItem>[];
      _odometerHistory = const <OdometerReading>[];
      _odometerWarning = null;
    }
    _vehicleId = id;
    _loading = true;
    _error = null;
    _recompute();
    _notify();

    try {
      final snapshot = await _store.load(id);
      if (token != _loadToken) return;
      _items = List<MaintenancePlanItem>.unmodifiable(snapshot.items);
      _odometerHistory =
          List<OdometerReading>.unmodifiable(snapshot.odometerHistory);
      _error = snapshot.warnings.isEmpty ? null : snapshot.warnings.join('\n');
    } catch (error) {
      if (token != _loadToken) return;
      _error = 'تعذّر تحميل خطة الصيانة: $error';
    } finally {
      if (token == _loadToken) {
        _loading = false;
        _recompute();
        _notify();
      }
    }
  }

  /// يعيد حساب الاستحقاقات بالساعة الحالية (مثلاً عند تغيّر اليوم).
  void refresh() {
    _recompute();
    _notify();
  }

  /// يلغي المركبة الحالية (لا يحذف شيئاً من التخزين).
  void clear() {
    _loadToken++;
    _vehicleId = null;
    _loading = false;
    _error = null;
    _odometerWarning = null;
    _items = const <MaintenancePlanItem>[];
    _odometerHistory = const <OdometerReading>[];
    _recompute();
    _notify();
  }

  // ------------------------------------------------------------------
  // بنود الخطة
  // ------------------------------------------------------------------

  /// تحقق من بند قبل الحفظ. يعيد رسالة عربية أو null إن كان صالحاً.
  String? validateItem(MaintenancePlanItem item, {String? editingId}) {
    if (item.category == MaintenanceCategory.custom &&
        item.customTitle.trim().isEmpty) {
      return 'اكتب عنواناً للبند المخصّص.';
    }
    if (!item.hasInterval) {
      return 'حدّد فترة بالكيلومتر أو بالأشهر على الأقل.';
    }
    final intervalKm = item.intervalKm;
    if (intervalKm != null && (!intervalKm.isFinite || intervalKm <= 0)) {
      return 'فترة المسافة يجب أن تكون أكبر من صفر.';
    }
    final intervalMonths = item.intervalMonths;
    if (intervalMonths != null && intervalMonths <= 0) {
      return 'فترة الأشهر يجب أن تكون أكبر من صفر.';
    }
    final lastKm = item.lastServiceKm;
    if (lastKm != null && (!lastKm.isFinite || lastKm < 0)) {
      return 'عداد آخر صيانة لا يمكن أن يكون سالباً.';
    }
    final lastAt = item.lastServiceAt;
    if (lastAt != null &&
        maintenanceCalendarDate(lastAt)
            .isAfter(maintenanceCalendarDate(_clock()))) {
      return 'تاريخ آخر صيانة لا يمكن أن يكون في المستقبل.';
    }
    if (item.category != MaintenanceCategory.custom &&
        _items.any((existing) =>
            existing.id != (editingId ?? item.id) &&
            existing.category == item.category)) {
      return 'بند «${item.category.label}» موجود في الخطة بالفعل — '
          'عدّله بدلاً من إضافته مرة أخرى.';
    }
    return null;
  }

  MaintenancePlanItem _normalize(MaintenancePlanItem item, String vehicleId) {
    final lastAt = item.lastServiceAt;
    return item.copyWith(
      id: item.id.trim().isEmpty ? _newId() : item.id.trim(),
      vehicleId: vehicleId,
      customTitle: item.customTitle.trim(),
      notes: item.notes.trim(),
      lastServiceAt: lastAt == null ? null : maintenanceCalendarDate(lastAt),
      // قيمة أدخلها المستخدم دون مصدر صريح تُنسب للإدخال اليدوي.
      lastServiceOdometerSource: item.lastServiceKm == null
          ? null
          : item.lastServiceOdometerSource ?? OdometerSource.manual,
    );
  }

  String _newId() =>
      'mplan-${_clock().microsecondsSinceEpoch}-${_idSequence++}';

  Future<bool> addItem(MaintenancePlanItem item) async {
    final vehicleId = _requireVehicle();
    if (vehicleId == null) return false;
    final normalized = _normalize(item, vehicleId);
    if (_items.any((existing) => existing.id == normalized.id)) {
      return _fail('يوجد بند بالمعرّف نفسه في الخطة.');
    }
    final invalid = validateItem(normalized);
    if (invalid != null) return _fail(invalid);
    return _commitItems(vehicleId, [..._items, normalized]);
  }

  Future<bool> updateItem(MaintenancePlanItem item) async {
    final vehicleId = _requireVehicle();
    if (vehicleId == null) return false;
    final index = _items.indexWhere((existing) => existing.id == item.id);
    if (index < 0) return _fail('البند غير موجود في الخطة.');
    final normalized = _normalize(item, vehicleId);
    final invalid = validateItem(normalized, editingId: item.id);
    if (invalid != null) return _fail(invalid);
    final next = [..._items]..[index] = normalized;
    return _commitItems(vehicleId, next);
  }

  Future<bool> removeItem(String itemId) async {
    final vehicleId = _requireVehicle();
    if (vehicleId == null) return false;
    if (!_items.any((item) => item.id == itemId)) {
      return _fail('البند غير موجود في الخطة.');
    }
    return _commitItems(
      vehicleId,
      _items.where((item) => item.id != itemId).toList(),
    );
  }

  Future<bool> setItemEnabled(String itemId, bool enabled) async {
    final item = itemById(itemId);
    if (item == null) return _fail('البند غير موجود في الخطة.');
    if (item.enabled == enabled) return true;
    return updateItem(item.copyWith(enabled: enabled));
  }

  /// يضيف المجموعة الافتراضية العامة (فترات عامة، دون بيانات آخر صيانة).
  /// تُتجاهل الفئات الموجودة مسبقاً (مفعّلة أو معطّلة). يعيد عدد المضاف.
  Future<int> addSuggestedDefaults() async {
    final vehicleId = _requireVehicle();
    if (vehicleId == null) return 0;
    final existing = _items.map((item) => item.category).toSet();
    final added = <MaintenancePlanItem>[
      for (final category in MaintenanceCategory.defaultSet)
        if (!existing.contains(category))
          MaintenancePlanItem(
            id: _newId(),
            vehicleId: vehicleId,
            category: category,
            intervalKm: category.suggestedIntervalKm,
            intervalMonths: category.suggestedIntervalMonths,
          ),
    ];
    if (added.isEmpty) return 0;
    final ok = await _commitItems(vehicleId, [..._items, ...added]);
    return ok ? added.length : 0;
  }

  /// يسجّل تنفيذ صيانة بند: يحدّث عداد/تاريخ آخر صيانة ثم يستدعي
  /// `onServiceLogged` لإضافة سجل في سجل الصيانة الموحّد.
  ///
  /// [km] اختياري: عند غيابه يصبح عداد آخر صيانة غير معروف (لا يُستنتج).
  /// [kmSource] مصدر قيمة العداد؛ الافتراضي إدخال يدوي.
  Future<bool> markServiced(
    String itemId, {
    double? km,
    DateTime? at,
    String notes = '',
    OdometerSource? kmSource,
  }) async {
    final vehicleId = _requireVehicle();
    if (vehicleId == null) return false;
    final item = itemById(itemId);
    if (item == null) return _fail('البند غير موجود في الخطة.');
    if (km != null && (!km.isFinite || km < 0)) {
      return _fail('قراءة العداد يجب أن تكون رقماً غير سالب.');
    }
    final performedAt = at ?? _clock();
    final serviceDate = maintenanceCalendarDate(performedAt);
    if (serviceDate.isAfter(maintenanceCalendarDate(_clock()))) {
      return _fail('تاريخ الصيانة لا يمكن أن يكون في المستقبل.');
    }
    final updated = item.copyWith(
      lastServiceKm: km,
      lastServiceAt: serviceDate,
      lastServiceOdometerSource:
          km == null ? null : (kmSource ?? OdometerSource.manual),
    );
    final index = _items.indexWhere((existing) => existing.id == itemId);
    final next = [..._items]..[index] = updated;
    final saved = await _commitItems(vehicleId, next);
    if (!saved) return false;

    final logger = _onServiceLogged;
    if (logger != null) {
      try {
        await logger(updated, km, performedAt, notes.trim());
      } catch (error) {
        _error = 'تم تحديث خطة الصيانة، لكن تعذّرت إضافة العملية إلى سجل '
            'الصيانة: $error';
        _notify();
      }
    }
    return true;
  }

  // ------------------------------------------------------------------
  // العداد
  // ------------------------------------------------------------------

  /// يُدرج [reading] في سجل مرتب زمنياً (بعد كل ما سبقها أو ساواها)
  /// ويقصّ الأقدم عند تجاوز سعة التخزين.
  List<OdometerReading> _insertOdometer(
      List<OdometerReading> history, OdometerReading reading) {
    final list = [...history];
    var insertAt = list.length;
    while (insertAt > 0 &&
        list[insertAt - 1].recordedAt.isAfter(reading.recordedAt)) {
      insertAt--;
    }
    list.insert(insertAt, reading);
    final cap = _store.maxOdometerReadings;
    return List<OdometerReading>.unmodifiable(
      list.length > cap ? list.sublist(list.length - cap) : list,
    );
  }

  /// يسجّل قراءة عداد لمركبة محددة بمعرّفها `vehicle:<serverId>`.
  ///
  /// للمركبة المحمّلة حالياً يطابق [recordOdometer] تماماً. لغيرها (مثل
  /// مركبة سُجّلت للتو دون اختيارها) تُضاف القراءة إلى سجلها المخزّن مباشرة
  /// دون تغيير المركبة المعروضة.
  Future<bool> recordOdometerFor(
      String vehicleId, OdometerReading reading) async {
    final id = vehicleId.trim();
    if (id.isEmpty) return false;
    if (id == _vehicleId) return recordOdometer(reading);
    if (!reading.km.isFinite || reading.km < 0) {
      return _fail('قراءة العداد يجب أن تكون رقماً غير سالب.');
    }
    if (reading.km > kMaxOdometerKm) return _failImplausible();
    try {
      final snapshot = await _store.load(id);
      await _store.saveOdometerHistory(
          id, _insertOdometer(snapshot.odometerHistory, reading));
      return true;
    } catch (error) {
      _error = 'تعذّر حفظ قراءة العداد: $error';
      _notify();
      return false;
    }
  }

  /// يسجّل قراءة عداد (ECU أو يدوية أو تقديرية).
  ///
  /// - القيم السالبة/غير الرقمية تُرفض.
  /// - قراءة بنفس المصدر وفي نفس اليوم التقويمي لأحدث قراءة تحلّ محلها
  ///   (حتى لا تملأ القراءات الحية السجل المحدود بـ 200 قراءة).
  /// - قراءة أقل من آخر قراءة غير تقديرية سابقة تُحفظ كما هي مع تحذير
  ///   في [odometerWarning].
  Future<bool> recordOdometer(OdometerReading reading) async {
    final vehicleId = _requireVehicle();
    if (vehicleId == null) return false;
    if (reading.source == OdometerSource.manual &&
        !(_manualOdometerAllowed?.call() ?? true)) {
      return _fail('لا تملك صلاحية تحديث عداد هذه المركبة.');
    }
    if (!reading.km.isFinite || reading.km < 0) {
      return _fail('قراءة العداد يجب أن تكون رقماً غير سالب.');
    }
    if (reading.km > kMaxOdometerKm) return _failImplausible();

    final history = [..._odometerHistory];
    final latest = history.isEmpty ? null : history.last;
    final replaceLatest = latest != null &&
        latest.source == reading.source &&
        !reading.recordedAt.isBefore(latest.recordedAt) &&
        _sameDay(latest.recordedAt, reading.recordedAt);
    if (replaceLatest) history.removeLast();

    OdometerReading? reference;
    for (final previous in history.reversed) {
      if (previous.isEstimated) continue;
      if (previous.recordedAt.isAfter(reading.recordedAt)) continue;
      reference = previous;
      break;
    }
    if (reference != null && reading.km < reference.km) {
      _odometerWarning = 'القراءة الجديدة (${formatMaintenanceKm(reading.km)} '
          'كم) أقل من آخر قراءة موثوقة '
          '(${formatMaintenanceKm(reference.km)} كم، '
          '${reference.source.label}). حُفظت كما هي — تحقّق من صحتها.';
    } else {
      _odometerWarning = null;
    }

    final previous = _odometerHistory;
    final attempted = _insertOdometer(history, reading);
    _odometerHistory = attempted;
    _recompute();
    _notify();

    try {
      final saved = await _store.saveOdometerHistory(vehicleId, attempted);
      if (_vehicleId == vehicleId && identical(_odometerHistory, attempted)) {
        _odometerHistory = saved;
      }
      return true;
    } catch (error) {
      if (_vehicleId == vehicleId) {
        if (identical(_odometerHistory, attempted)) {
          _odometerHistory = previous;
          _recompute();
        }
        _error = 'تعذّر حفظ قراءة العداد: $error';
        _notify();
      }
      return false;
    }
  }

  /// سجل قراءات أي مركبة: من الذاكرة للمركبة المحمّلة، ومن التخزين لغيرها.
  /// null أثناء تحميل المركبة نفسها (السجل غير معروف بعد، لا «فارغ»).
  Future<List<OdometerReading>?> odometerHistoryFor(String vehicleId) async {
    if (vehicleId == _vehicleId) return _loading ? null : _odometerHistory;
    final stored = await _store.loadOdometerHistory(vehicleId);
    // اختيرت المركبة أثناء القراءة: نسختها في الذاكرة هي المرجع.
    if (vehicleId == _vehicleId) return _loading ? null : _odometerHistory;
    return stored.readings;
  }

  /// يثبّت القراءة المحسوبة من الرحلات بعد القراءة المرجعية [since]: تحل محل
  /// أي قراءة محسوبة سابقة بعد المرجع نفسه (لا تتراكم فوقها)، وnull يزيلها.
  ///
  /// آمنة للتكرار: النداء نفسه مرتين لا يغيّر شيئاً. القراءات المؤكدة (ECU
  /// واليدوية) لا تُمس. يعيد true إن تغيّر السجل.
  Future<bool> setTripEstimate(
    String vehicleId, {
    required DateTime since,
    OdometerReading? estimate,
  }) async {
    // المركبة المحمّلة تُعدَّل في الذاكرة مباشرة (بلا انتظار بين القراءة
    // والكتابة)، وغيرها في التخزين فقط.
    final active = vehicleId == _vehicleId;
    if (active && _loading) return false;
    // تقدير أقدم من مرجعه لا يُستبدل لاحقاً (فيتراكم): يُرفض من الأصل.
    if (estimate != null && estimate.recordedAt.isBefore(since)) return false;
    final history = active
        ? _odometerHistory
        : (await _store.loadOdometerHistory(vehicleId)).readings;
    if (!active && vehicleId == _vehicleId) return false;
    bool stale(OdometerReading reading) =>
        reading.isTripAccumulated && !reading.recordedAt.isBefore(since);
    final current = history.where(stale).toList();
    if (estimate == null
        ? current.isEmpty
        : current.length == 1 && current.single.sameAs(estimate)) {
      return false;
    }
    final kept = history.where((reading) => !stale(reading)).toList();
    final next = estimate == null
        ? List<OdometerReading>.unmodifiable(kept)
        : _insertOdometer(kept, estimate);
    if (active) {
      _odometerHistory = next;
      _recompute();
      _notify();
    }
    await _store.saveOdometerHistory(vehicleId, next);
    return true;
  }

  bool _sameDay(DateTime a, DateTime b) {
    final utc = _clock().isUtc;
    final x = utc ? a.toUtc() : a.toLocal();
    final y = utc ? b.toUtc() : b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  // ------------------------------------------------------------------
  // المزامنة المستقبلية
  // ------------------------------------------------------------------

  /// حمولة جاهزة لمزامنة مستقبلية مع الباك إند.
  Map<String, dynamic> toBackendPayload() => <String, dynamic>{
        'schema': 'maintenance_plan.v1',
        'vehicleId': _vehicleId,
        'generatedAt': _clock().toUtc().toIso8601String(),
        'items': [for (final item in _items) item.toJson()],
        'odometerHistory': [
          for (final reading in _odometerHistory) reading.toJson(),
        ],
      };

  // ------------------------------------------------------------------
  // داخلي
  // ------------------------------------------------------------------

  String? _requireVehicle() {
    final id = _vehicleId;
    if (id == null) {
      _error = 'لا توجد مركبة محددة لحفظ خطة الصيانة.';
      _notify();
    }
    return id;
  }

  bool _fail(String message) {
    _error = message;
    _notify();
    return false;
  }

  bool _failImplausible() => _fail('قراءة العداد أكبر من الحد المعقول '
      '(${formatMaintenanceKm(kMaxOdometerKm)} كم) — تحقّق منها.');

  Future<bool> _commitItems(
    String vehicleId,
    List<MaintenancePlanItem> next,
  ) async {
    final previous = _items;
    final attempted = List<MaintenancePlanItem>.unmodifiable(next);
    _items = attempted;
    _error = null;
    _recompute();
    _notify();
    try {
      await _store.saveItems(vehicleId, attempted);
      return true;
    } catch (error) {
      if (_vehicleId == vehicleId) {
        if (identical(_items, attempted)) {
          _items = previous;
          _recompute();
        }
        _error = 'تعذّر حفظ خطة الصيانة: $error';
        _notify();
      }
      return false;
    }
  }

  void _recompute() {
    _averageDailyKm = _planner.averageDailyKm(_odometerHistory);
    _statuses = List<MaintenanceDueStatus>.unmodifiable(
      _planner.evaluateAll(
        _items.where((item) => item.enabled),
        now: _clock(),
        currentOdometer: currentOdometer,
        averageDailyKm: _averageDailyKm,
      ),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
