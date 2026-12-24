/// مركز الإشعارات داخل التطبيق (مواصفة §13) — بلا إشعارات نظام تشغيل.
///
/// يستقبل مرشّحات من `LocalAlertRules`/`LiveAlertEvaluator` أو حمولات الخادم،
/// ويطبّق:
/// - منع التكرار: نفس `dedupeKey` لنفس المركبة داخل فترة تهدئة حسب النوع.
/// - حدّ المعدّل: 5 تنبيهات غير حرجة كحد أقصى لكل مركبة خلال 10 دقائق
///   متحركة؛ الحرجة تتجاوز حدّ المعدّل لكن لا تتجاوز منع التكرار.
/// - تفضيلات المستخدم: الأنواع المعطّلة لا تُنشر.
/// - تنبيهات "الحالة" ([VehicleNotification.conditionKey]): لا يتكرر تنبيه
///   حالة قائمة غير محلولة إلا إن تصاعدت خطورتها؛ وبعد تعافٍ مؤكد
///   ([resolveCondition]) يُسمح بتنبيه جديد إن عادت الحالة.
/// - التنبيهات الحرجة تبقى "نشطة" حتى تُحل أو يُقرّ بها المستخدم
///   ([acknowledge]).
///
/// التخزين في SharedPreferences بمفاتيح ذات إصدار. أي JSON تالف لا يُمسح
/// بصمت: تُحفظ نسخته الخام في مفتاح احتياطي (`*.corrupt_backup`) ويُبلَّغ
/// عنه عبر [NotificationCenter.loadIssue].
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/account_storage.dart';
import '../models/vehicle_notification.dart';

class NotificationCenter extends ChangeNotifier {
  NotificationCenter({
    DateTime Function()? clock,
    Future<SharedPreferences> Function()? preferencesLoader,
    this.historyCap = 300,
    this.rateLimitCount = 5,
    this.rateLimitWindow = const Duration(minutes: 10),
    this.dismissedCap = 500,
  })  : _clock = clock ?? DateTime.now,
        _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const String storagePrefix = 'vehicle_notifications_v1';
  static const String itemsKey = '$storagePrefix.items';
  static const String preferencesKey = '$storagePrefix.preferences';
  static const String dedupeLedgerKey = '$storagePrefix.dedupe';
  static const String dismissedKey = '$storagePrefix.dismissed_backend_ids';

  /// المفتاح الذي تُحفظ فيه النسخة الخام لأي مفتاح تعذّرت قراءته.
  static String backupKeyFor(String key) => '$key.corrupt_backup';

  /// فترة التهدئة الافتراضية لكل نوع.
  static Duration cooldownFor(VehicleNotificationType type) {
    switch (type) {
      case VehicleNotificationType.newFault:
      case VehicleNotificationType.recurringFault:
      case VehicleNotificationType.criticalFault:
      case VehicleNotificationType.faultStatusChanged:
        return const Duration(hours: 6);
      case VehicleNotificationType.lowFuel:
      case VehicleNotificationType.highOilTemp:
      case VehicleNotificationType.highCoolantTemp:
      case VehicleNotificationType.lowBatteryVoltage:
      case VehicleNotificationType.highBatteryVoltage:
      case VehicleNotificationType.chargingSystemSuspected:
      case VehicleNotificationType.abnormalReading:
        return const Duration(minutes: 30);
      case VehicleNotificationType.maintenanceUpcoming:
      case VehicleNotificationType.maintenanceOverdue:
        return const Duration(hours: 24);
      case VehicleNotificationType.deviceDisconnected:
      case VehicleNotificationType.vehicleCommunicationLost:
      case VehicleNotificationType.tripCompleted:
        return const Duration(minutes: 10);
      case VehicleNotificationType.healthScoreDropped:
      case VehicleNotificationType.baselineDeviation:
        return const Duration(hours: 24);
    }
  }

  static final Duration _maxCooldown = VehicleNotificationType.values
      .map(cooldownFor)
      .reduce((a, b) => a > b ? a : b);

  final DateTime Function() _clock;
  final Future<SharedPreferences> Function() _preferencesLoader;
  final int historyCap;
  final int rateLimitCount;
  final Duration rateLimitWindow;
  final int dismissedCap;

  SharedPreferences? _prefs;
  Future<void>? _loading;
  bool _loaded = false;

  /// صحيح فقط بعد قراءة ناجحة للتخزين — شرط لأي كتابة.
  bool _storageReady = false;
  bool _disposed = false;
  String? _loadIssue;
  Future<void> _writeQueue = Future<void>.value();

  /// الأحدث أولاً.
  List<VehicleNotification> _items = <VehicleNotification>[];
  final Map<VehicleNotificationType, bool> _enabled =
      <VehicleNotificationType, bool>{};

  /// `<vehicle>|<dedupeKey>` → آخر وقت نشر (UTC). يبقى بعد حذف التنبيه
  /// حتى لا يعيد الحذف تفعيل تنبيه ما زال داخل فترة التهدئة.
  final Map<String, DateTime> _lastPosted = <String, DateTime>{};

  /// أوقات النشر غير الحرج لكل مركبة (في الذاكرة فقط؛ نافذة 10 دقائق).
  final Map<String, List<DateTime>> _recentPosts = <String, List<DateTime>>{};

  /// معرّفات تنبيهات الخادم التي حذفها المستخدم — حتى لا تعود في المزامنة.
  final List<String> _dismissedBackendIds = <String>[];

  final StreamController<VehicleNotification> _postedController =
      StreamController<VehicleNotification>.broadcast();
  final StreamController<List<VehicleNotification>> _changedController =
      StreamController<List<VehicleNotification>>.broadcast();

  /// كل تنبيه محلي قُبل فعلاً (بعد منع التكرار) — لقناة التسليم (إشعار
  /// النظام/الصوت/الاهتزاز) ولرفع السجل إلى الخادم.
  Stream<VehicleNotification> get posted => _postedController.stream;

  /// تنبيهات تغيّرت حالتها (قراءة، إقرار، حل) — لإلغاء إشعار النظام
  /// المقابل ولمزامنة الحالة مع الخادم.
  Stream<List<VehicleNotification>> get changed => _changedController.stream;

  DateTime _now() => _clock().toUtc();

  // ============================================================
  // القراءة
  // ============================================================

  bool get isLoaded => _loaded;

  /// وصف مشكلة في قراءة البيانات المحفوظة (البيانات الأصلية محفوظة في
  /// مفتاح احتياطي) — `null` عند عدم وجود مشكلة.
  String? get loadIssue => _loadIssue;

  void clearLoadIssue() {
    if (_loadIssue == null) return;
    _loadIssue = null;
    _notify();
  }

  /// كل التنبيهات، الأحدث أولاً.
  List<VehicleNotification> get notifications =>
      List<VehicleNotification>.unmodifiable(_items);

  int get unreadCount => _items.where((n) => !n.read).length;

  /// تنبيهات المركبة + تنبيهات مستوى الجهاز (vehicleId = null).
  List<VehicleNotification> forVehicle(String vehicleId) =>
      List<VehicleNotification>.unmodifiable(
          _items.where((n) => _matchesVehicle(n, vehicleId)));

  int unreadFor(String vehicleId) =>
      _items.where((n) => !n.read && _matchesVehicle(n, vehicleId)).length;

  static bool _matchesVehicle(VehicleNotification n, String? vehicleId) =>
      vehicleId == null || n.vehicleId == null || n.vehicleId == vehicleId;

  VehicleNotification? byId(String id) {
    for (final n in _items) {
      if (n.id == id) return n;
    }
    return null;
  }

  /// التنبيهات الحرجة النشطة (غير محلولة وغير مُقرّ بها)، الأحدث أولاً.
  /// مع [vehicleId] تُقصر على تلك المركبة ومستوى الجهاز.
  List<VehicleNotification> activeCritical({String? vehicleId}) =>
      List<VehicleNotification>.unmodifiable(_items
          .where((n) => n.isActiveCritical && _matchesVehicle(n, vehicleId)));

  /// تنبيهات مرتفعة/حرجة لم تُحل ولم يُقر بها — لتذكير التصعيد.
  List<VehicleNotification> get unresolvedHighPriority =>
      List<VehicleNotification>.unmodifiable(_items.where((n) =>
          n.severity.rank >= NotificationSeverity.high.rank &&
          !n.isResolved &&
          !n.isAcknowledged));

  /// حالة التفعيل لكل الأنواع (الافتراضي مفعّل).
  Map<VehicleNotificationType, bool> get enabled =>
      Map<VehicleNotificationType, bool>.unmodifiable(
        <VehicleNotificationType, bool>{
          for (final type in VehicleNotificationType.values)
            type: _enabled[type] ?? true,
        },
      );

  bool isEnabled(VehicleNotificationType type) => _enabled[type] ?? true;

  // ============================================================
  // التحميل والحفظ
  // ============================================================

  /// تحميل الحالة المحفوظة — آمن للاستدعاء أكثر من مرة.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final SharedPreferences prefs;
    try {
      prefs = _prefs ??= await _preferencesLoader();
    } catch (error) {
      // التخزين غير متاح: نعمل في الذاكرة فقط ولا نكتب أبداً (حتى لا نكتب
      // فوق بيانات محفوظة لم نتمكن من قراءتها).
      debugPrint('NotificationCenter: storage unavailable: $error');
      _loadIssue = 'تعذّر الوصول إلى التخزين المحلي للتنبيهات؛ لن تُحفظ '
          'التنبيهات الجديدة في هذه الجلسة.';
      _loaded = true;
      _notify();
      return;
    }
    final issues = <String>[];

    final rawItems = await _readJson<List>(prefs, itemsKey, issues);
    final items = <VehicleNotification>[];
    var dropped = 0;
    if (rawItems is List) {
      for (final entry in rawItems) {
        final parsed = VehicleNotification.fromJson(entry);
        if (parsed == null) {
          dropped++;
        } else {
          items.add(parsed);
        }
      }
    }
    if (dropped > 0) {
      await _backup(prefs, itemsKey);
      issues.add('تعذّرت قراءة $dropped تنبيه محفوظ');
    }

    final rawPrefs = await _readJson<Map>(prefs, preferencesKey, issues);
    final enabled = <VehicleNotificationType, bool>{};
    if (rawPrefs is Map) {
      for (final entry in rawPrefs.entries) {
        final type = VehicleNotificationTypeX.tryParse(entry.key);
        if (type != null && entry.value is bool) {
          enabled[type] = entry.value as bool;
        }
      }
    }

    final rawDedupe = await _readJson<Map>(prefs, dedupeLedgerKey, issues);
    final lastPosted = <String, DateTime>{};
    if (rawDedupe is Map) {
      for (final entry in rawDedupe.entries) {
        final at = DateTime.tryParse('${entry.value}');
        if (at != null) lastPosted['${entry.key}'] = at.toUtc();
      }
    }

    final rawDismissed = await _readJson<List>(prefs, dismissedKey, issues);
    final dismissed = <String>[
      if (rawDismissed is List)
        for (final id in rawDismissed)
          if (id is String) id,
    ];

    // دمج مع أي تغييرات حدثت في الذاكرة قبل اكتمال التحميل (لا يُتوقع عادةً
    // لأن كل الطفرات تنتظر load، لكنه يحمي من الكتابة فوق بيانات محفوظة).
    final known = _items.map((n) => n.id).toSet();
    _items = <VehicleNotification>[
      ..._items,
      ...items.where((n) => !known.contains(n.id)),
    ];
    _sortAndCap();
    for (final entry in enabled.entries) {
      _enabled.putIfAbsent(entry.key, () => entry.value);
    }
    for (final entry in lastPosted.entries) {
      _lastPosted.putIfAbsent(entry.key, () => entry.value);
    }
    _dismissedBackendIds.insertAll(0, dismissed);
    _pruneLedger(_now());

    if (issues.isNotEmpty) {
      _loadIssue = '${issues.join('؛ ')}. احتُفظ بنسخة احتياطية من البيانات '
          'الأصلية ولم تُحذف.';
    }
    _storageReady = true;
    _loaded = true;
    _notify();
  }

  /// يقرأ JSON من نوع [T] (List أو Map). أي نص لا يُحلَّل أو من نوع غير
  /// متوقع يُنسخ خاماً إلى المفتاح الاحتياطي قبل أي كتابة لاحقة.
  Future<Object?> _readJson<T>(
    SharedPreferences prefs,
    String key,
    List<String> issues,
  ) async {
    final raw = await prefs.loadString(key);
    if (raw == null || raw.isEmpty) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = null;
    }
    if (decoded is T) return decoded;
    // لا نمسح بصمت: نحفظ النص الخام قبل أي كتابة لاحقة على المفتاح.
    await prefs.setString(backupKeyFor(key), raw);
    issues.add(_issueLabel(key));
    return null;
  }

  Future<void> _backup(SharedPreferences prefs, String key) async {
    final raw = prefs.getString(key);
    if (raw != null) await prefs.setString(backupKeyFor(key), raw);
  }

  static String _issueLabel(String key) {
    switch (key) {
      case itemsKey:
        return 'تعذّرت قراءة سجل التنبيهات المحفوظ';
      case preferencesKey:
        return 'تعذّرت قراءة تفضيلات التنبيهات (أُعيدت للافتراضي)';
      default:
        return 'تعذّرت قراءة بيانات منع تكرار التنبيهات';
    }
  }

  Future<void> _ensureLoaded() => _loaded ? Future<void>.value() : load();

  /// يكتب الحالة الحالية. لا يرمي أخطاء — الحالة في الذاكرة تبقى صحيحة
  /// حتى لو فشلت الكتابة. لا يكتب شيئاً إن لم يكتمل تحميل ناجح.
  Future<void> _persist() {
    final prefs = _prefs;
    if (!_storageReady || prefs == null) return Future<void>.value();
    final completer = Completer<void>();
    _writeQueue = _writeQueue.then((_) async {
      try {
        await prefs.setString(
          itemsKey,
          jsonEncode(_items.map((n) => n.toJson()).toList(growable: false)),
        );
        await prefs.setString(
          preferencesKey,
          jsonEncode(<String, bool>{
            for (final entry in _enabled.entries) entry.key.name: entry.value,
          }),
        );
        await prefs.setString(
          dedupeLedgerKey,
          jsonEncode(<String, String>{
            for (final entry in _lastPosted.entries)
              entry.key: entry.value.toIso8601String(),
          }),
        );
        await prefs.setString(dismissedKey, jsonEncode(_dismissedBackendIds));
      } catch (error) {
        debugPrint('NotificationCenter: persist failed: $error');
      } finally {
        completer.complete();
      }
    });
    return completer.future;
  }

  // ============================================================
  // النشر
  // ============================================================

  static String _vehicleBucket(String? vehicleId) => vehicleId ?? '';

  static String _ledgerKey(VehicleNotification n) =>
      '${_vehicleBucket(n.vehicleId)}|${n.dedupeKey}';

  void _pruneLedger(DateTime now) {
    _lastPosted.removeWhere((_, at) => now.difference(at) > _maxCooldown);
    for (final list in _recentPosts.values) {
      list.removeWhere((at) => now.difference(at) >= rateLimitWindow);
    }
    _recentPosts.removeWhere((_, list) => list.isEmpty);
  }

  /// سبب الكبت للمرشّح لو نُشر الآن، أو `null` إن كان سيُقبل.
  /// متزامن ويفترض أن الحالة محمّلة.
  String? _suppressionReason(VehicleNotification n, DateTime now) {
    if (!isEnabled(n.type)) return 'disabled';
    if (_items.any((item) => item.id == n.id)) return 'duplicate-id';
    final condition = n.conditionKey;
    if (condition != null &&
        _items.any((item) =>
            item.conditionKey == condition &&
            item.vehicleId == n.vehicleId &&
            !item.isResolved &&
            item.severity.rank >= n.severity.rank)) {
      // الحالة نفسها ما زالت قائمة بالخطورة نفسها أو أعلى: لا تكرار.
      return 'condition-active';
    }
    // حدث واحد بوصفين (كود عطل وشذوذ حساس للحالة نفسها): الثاني لا يُكرر
    // التنبيه ما دام الأول قائماً بخطورة مساوية أو أعلى.
    if (_items.any((item) =>
        item.vehicleId == n.vehicleId &&
        !item.isResolved &&
        item.severity.rank >= n.severity.rank &&
        ((item.conditionKey != null &&
                n.relatedConditionKeys.contains(item.conditionKey)) ||
            (condition != null &&
                item.relatedConditionKeys.contains(condition))))) {
      return 'related-condition-active';
    }
    final last = _lastPosted[_ledgerKey(n)];
    if (last != null && now.difference(last) < cooldownFor(n.type)) {
      return 'cooldown';
    }
    if (n.severity != NotificationSeverity.critical) {
      final recent = _recentPosts[_vehicleBucket(n.vehicleId)] ?? const [];
      final inWindow =
          recent.where((at) => now.difference(at) < rateLimitWindow).length;
      if (inWindow >= rateLimitCount) return 'rate-limit';
    }
    return null;
  }

  /// نشر مرشّح. يعيد `false` إن كُبت (نوع معطّل، داخل فترة التهدئة،
  /// تجاوز حد المعدّل، أو معرّف مكرر).
  Future<bool> post(VehicleNotification notification) async {
    await _ensureLoaded();
    if (_disposed) return false;
    final accepted = _accept(notification);
    if (!accepted) return false;
    _notify();
    _emitPosted(notification);
    await _persist();
    return true;
  }

  /// نشر عدة مرشّحات بكتابة واحدة. يعيد عدد المنشور فعلاً.
  Future<int> postAll(Iterable<VehicleNotification> notifications) async {
    final list = notifications.toList(growable: false);
    if (list.isEmpty) return 0;
    await _ensureLoaded();
    if (_disposed) return 0;
    final accepted = <VehicleNotification>[];
    for (final item in list) {
      if (_accept(item)) accepted.add(item);
    }
    if (accepted.isNotEmpty) {
      _notify();
      accepted.forEach(_emitPosted);
      await _persist();
    }
    return accepted.length;
  }

  void _emitPosted(VehicleNotification n) {
    if (!_postedController.isClosed) _postedController.add(n);
  }

  void _emitChanged(List<VehicleNotification> items) {
    if (items.isNotEmpty && !_changedController.isClosed) {
      _changedController.add(List<VehicleNotification>.unmodifiable(items));
    }
  }

  /// فحص وقبول متزامن (لا `await` بين الفحص والإدراج — لا سباقات).
  bool _accept(VehicleNotification n) {
    final now = _now();
    _pruneLedger(now);
    if (_suppressionReason(n, now) != null) return false;
    _lastPosted[_ledgerKey(n)] = now;
    if (n.severity != NotificationSeverity.critical) {
      _recentPosts
          .putIfAbsent(_vehicleBucket(n.vehicleId), () => <DateTime>[])
          .add(now);
    }
    _items = <VehicleNotification>[n, ..._items];
    _sortAndCap();
    return true;
  }

  /// دمج تنبيهات واردة من الخادم. تُفرض `origin = backend`، ويُمنع
  /// التكرار بالمعرّف (بما فيها ما حذفه المستخدم سابقاً). الأنواع المعطّلة
  /// في التفضيلات تُتجاهل. لا يُطبَّق حد المعدّل — الخادم صاحب القرار.
  /// يعيد عدد التنبيهات المضافة.
  Future<int> ingestBackend(List<Map<String, dynamic>> json) async {
    await _ensureLoaded();
    if (_disposed) return 0;
    final now = _now();
    final existing = _items.map((n) => n.id).toSet()
      ..addAll(_dismissedBackendIds);
    final added = <VehicleNotification>[];
    for (final raw in json) {
      final parsed = VehicleNotification.fromJson(
        raw,
        forceOrigin: NotificationOrigin.backend,
        fallbackCreatedAt: now,
      );
      if (parsed == null) continue;
      if (existing.contains(parsed.id)) continue;
      if (!isEnabled(parsed.type)) continue;
      existing.add(parsed.id);
      added.add(parsed);
      final key = _ledgerKey(parsed);
      final previous = _lastPosted[key];
      if (previous == null || parsed.createdAt.isAfter(previous)) {
        _lastPosted[key] =
            parsed.createdAt.isAfter(now) ? now : parsed.createdAt;
      }
    }
    if (added.isEmpty) return 0;
    _items = <VehicleNotification>[...added, ..._items];
    _sortAndCap();
    _notify();
    await _persist();
    return added.length;
  }

  void _sortAndCap() {
    _items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (_items.length > historyCap) {
      _items = _items.sublist(0, historyCap);
    }
  }

  // ============================================================
  // التفضيلات والإدارة
  // ============================================================

  Future<void> setEnabled(VehicleNotificationType type, bool value) async {
    await _ensureLoaded();
    if (_disposed || isEnabled(type) == value) return;
    _enabled[type] = value;
    _notify();
    await _persist();
  }

  Future<void> markRead(String id) async {
    await _ensureLoaded();
    final changed = _markRead((n) => n.id == id);
    if (changed.isEmpty || _disposed) return;
    _notify();
    _emitChanged(changed);
    await _persist();
  }

  /// تعليم الكل كمقروء؛ مع [vehicleId] يشمل تنبيهات المركبة ومستوى الجهاز.
  Future<void> markAllRead({String? vehicleId}) async {
    await _ensureLoaded();
    final changed = _markRead((n) => _matchesVehicle(n, vehicleId));
    if (changed.isEmpty || _disposed) return;
    _notify();
    _emitChanged(changed);
    await _persist();
  }

  /// يعلّم المطابق غير المقروء كمقروء. يعيد ما تغيّر.
  List<VehicleNotification> _markRead(
      bool Function(VehicleNotification n) test) {
    return _transform(
        (n) => !n.read && test(n) ? n.copyWith(read: true) : null);
  }

  /// يطبّق [update] على كل عنصر؛ `null` = بلا تغيير. يعيد العناصر المحدّثة.
  List<VehicleNotification> _transform(
      VehicleNotification? Function(VehicleNotification n) update) {
    final changed = <VehicleNotification>[];
    final next = <VehicleNotification>[];
    for (final n in _items) {
      final updated = update(n);
      if (updated == null) {
        next.add(n);
      } else {
        changed.add(updated);
        next.add(updated);
      }
    }
    if (changed.isNotEmpty) _items = next;
    return changed;
  }

  /// إقرار المستخدم بتنبيه (يُعلَّم مقروءاً أيضاً). التنبيه الحرج المُقرّ
  /// به لا يبقى ثابتاً في الواجهة، لكنه يبقى في السجل.
  Future<void> acknowledge(String id) async {
    await _ensureLoaded();
    if (_disposed) return;
    final now = _now();
    final changed = _transform((n) => n.id == id && !n.isAcknowledged
        ? n.copyWith(read: true, acknowledgedAt: now)
        : null);
    if (changed.isEmpty) return;
    _notify();
    _emitChanged(changed);
    await _persist();
  }

  /// تعافٍ مؤكد لحالة: يُعلَّم كل تنبيه غير محلول للمركبة يطابق
  /// [conditionKey] أو [dedupeKey] كمحلول، ويُفرَّغ سجل التهدئة لمفاتيحه
  /// حتى يُنبَّه من جديد إن عادت الحالة (الحماية من التذبذب مسؤولية
  /// المُقيِّم عبر العتبات المتباعدة وعدد القراءات). يعيد ما حُلّ.
  Future<List<VehicleNotification>> resolveCondition(
    String? vehicleId, {
    String? conditionKey,
    String? dedupeKey,
    String? note,
  }) async {
    if (conditionKey == null && dedupeKey == null) {
      return const <VehicleNotification>[];
    }
    await _ensureLoaded();
    if (_disposed) return const <VehicleNotification>[];
    final now = _now();
    final changed = _transform((n) {
      if (n.isResolved || n.vehicleId != vehicleId) return null;
      final matches =
          (conditionKey != null && n.conditionKey == conditionKey) ||
              (dedupeKey != null && n.dedupeKey == dedupeKey);
      return matches ? n.copyWith(resolvedAt: now, resolutionNote: note) : null;
    });
    final bucket = _vehicleBucket(vehicleId);
    if (dedupeKey != null) _lastPosted.remove('$bucket|$dedupeKey');
    for (final n in changed) {
      _lastPosted.remove('$bucket|${n.dedupeKey}');
    }
    if (changed.isEmpty && dedupeKey == null) return changed;
    _notify();
    _emitChanged(changed);
    await _persist();
    return changed;
  }

  /// حذف تنبيه من السجل. الحذف يُطبَّق على الذاكرة فوراً (متزامناً عند
  /// اكتمال التحميل) حتى لا يبقى عنصر `Dismissible` في الشجرة.
  Future<void> delete(String id) async {
    if (!_loaded) await load();
    final index = _items.indexWhere((n) => n.id == id);
    if (index < 0 || _disposed) return;
    final removed = _items[index];
    _items = List<VehicleNotification>.of(_items)..removeAt(index);
    if (removed.origin == NotificationOrigin.backend) _rememberDismissed(id);
    _notify();
    await _persist();
  }

  /// حذف الكل؛ مع [vehicleId] يشمل تنبيهات المركبة ومستوى الجهاز.
  /// سجل منع التكرار يبقى كما هو.
  Future<void> clearAll({String? vehicleId}) async {
    await _ensureLoaded();
    final removed = _items.where((n) => _matchesVehicle(n, vehicleId)).toList();
    if (removed.isEmpty || _disposed) return;
    final removedIds = removed.map((n) => n.id).toSet();
    _items = _items.where((n) => !removedIds.contains(n.id)).toList();
    for (final n in removed) {
      if (n.origin == NotificationOrigin.backend) _rememberDismissed(n.id);
    }
    _notify();
    await _persist();
  }

  /// حُذفت المركبة نهائياً: تنبيهاتها وحدها، وتبقى تنبيهات الجهاز.
  Future<void> removeVehicle(String vehicleId) async {
    await _ensureLoaded();
    if (_disposed || !_items.any((n) => n.vehicleId == vehicleId)) return;
    _items = _items.where((n) => n.vehicleId != vehicleId).toList();
    _notify();
    await _persist();
  }

  void _rememberDismissed(String id) {
    _dismissedBackendIds.remove(id);
    _dismissedBackendIds.insert(0, id);
    if (_dismissedBackendIds.length > dismissedCap) {
      _dismissedBackendIds.removeRange(
          dismissedCap, _dismissedBackendIds.length);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_postedController.close());
    unawaited(_changedController.close());
    super.dispose();
  }
}
