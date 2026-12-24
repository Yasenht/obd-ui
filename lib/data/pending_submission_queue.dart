/// طابور الإرسال المؤجل (Outbox) للبيانات المتجهة إلى الخادم.
///
/// يحفظ في SharedPreferences بمفتاح ذي إصدار ما لم يُرسل بعد (رحلات، دفعات
/// خط الأساس، قراءات العداد، التسجيلات الحية، خطة الصيانة، القدرات،
/// جلسات الفحص)، ثم يعيد إرسالها بترتيب FIFO عبر [PendingSubmissionQueue.flush].
///
/// قواعد عدم الفقد:
/// - لا يُحذف عنصر بصمت: نقطة نهاية غير منشورة تُبقيه مع تأجيل 24 ساعة؛
///   رفض البيانات (4xx غير قابل للإعادة) ينقله إلى قائمة [failed] الظاهرة
///   للواجهة مع رسالة الخطأ؛ الحذف النهائي فقط عبر [discard] (بتأكيد الواجهة).
/// - JSON التالف لا يُمسح: تُحفظ نسخته الخام في مفتاح احتياطي
///   (`<key>.corrupt_backup`) ويُبلَّغ عنه عبر [loadIssue].
/// - عند تجاوز الحد الأقصى يُقص الأقدم من العناصر غير الفاشلة فقط مع
///   رسالة تحذير في [warning].
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/health_backend_api.dart';
import 'account_storage.dart';
import 'health_record_repository.dart';

/// أنواع العناصر المعروفة (النوع نص حر حتى لا يكسر إضافة نوع جديد التخزين).
class PendingSubmissionKind {
  PendingSubmissionKind._();

  static const String trip = 'trip';

  /// `DELETE .../trips/{tripId}` — الحمولة `{trip_id}`.
  static const String tripDelete = 'tripDelete';
  static const String baseline = 'baseline';
  static const String odometer = 'odometer';
  static const String liveRecording = 'liveRecording';
  static const String maintenancePlan = 'maintenancePlan';
  static const String capabilities = 'capabilities';
  static const String scan = 'scan';
  static const String notification = 'notification';
  static const String notificationState = 'notificationState';
  static const String notificationPreferences = 'notificationPreferences';
  static const String alertThresholds = 'alertThresholds';
  static const String vehicleImage = 'vehicleImage';
  static const String sensorAnomaly = 'sensorAnomaly';
  static const String vehicleSpecs = 'vehicleSpecs';

  static String label(String kind) {
    switch (kind) {
      case trip:
        return 'ملخص رحلة';
      case tripDelete:
        return 'حذف رحلة';
      case baseline:
        return 'دفعة خط الأساس';
      case odometer:
        return 'قراءة العداد';
      case liveRecording:
        return 'تسجيل بيانات حية';
      case maintenancePlan:
        return 'خطة الصيانة';
      case capabilities:
        return 'قدرات الجهاز والمركبة';
      case scan:
        return 'جلسة فحص';
      case notification:
        return 'تنبيه مركبة';
      case notificationState:
        return 'حالة تنبيه (قراءة/إقرار)';
      case notificationPreferences:
        return 'تفضيلات التنبيهات';
      case alertThresholds:
        return 'حدود التنبيه الخاصة بالمركبة';
      case vehicleImage:
        return 'صورة المركبة';
      case sensorAnomaly:
        return 'سجل شذوذ حساس';
      case vehicleSpecs:
        return 'مواصفات المركبة';
      default:
        return kind;
    }
  }
}

class PendingSubmission {
  const PendingSubmission({
    required this.id,
    required this.kind,
    required this.vehicleId,
    required this.payload,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
    this.lastErrorKind,
    this.nextAttemptAt,
    this.failedAt,
  });

  /// معرّف ثابت (عادةً مفتاح التكرار نفسه: trip_id، collectionId...).
  final String id;
  final String kind;

  /// بصيغة `vehicle:<serverId>`.
  final String vehicleId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final int attempts;
  final String? lastError;

  /// اسم [HealthApiErrorKind] لآخر خطأ إن عُرف.
  final String? lastErrorKind;

  /// لا يُحاول قبل هذا الوقت؛ null = مستحق فوراً.
  final DateTime? nextAttemptAt;

  /// وقت نقله إلى قائمة الفشل (عناصر [PendingSubmissionQueue.failed] فقط).
  final DateTime? failedAt;

  bool isDueAt(DateTime now) =>
      nextAttemptAt == null || !now.toUtc().isBefore(nextAttemptAt!);

  PendingSubmission copyWith({
    String? kind,
    String? vehicleId,
    Map<String, dynamic>? payload,
    int? attempts,
    Object? lastError = _keep,
    Object? lastErrorKind = _keep,
    Object? nextAttemptAt = _keep,
    Object? failedAt = _keep,
  }) {
    return PendingSubmission(
      id: id,
      kind: kind ?? this.kind,
      vehicleId: vehicleId ?? this.vehicleId,
      payload: payload ?? this.payload,
      createdAt: createdAt,
      attempts: attempts ?? this.attempts,
      lastError:
          identical(lastError, _keep) ? this.lastError : lastError as String?,
      lastErrorKind: identical(lastErrorKind, _keep)
          ? this.lastErrorKind
          : lastErrorKind as String?,
      nextAttemptAt: identical(nextAttemptAt, _keep)
          ? this.nextAttemptAt
          : nextAttemptAt as DateTime?,
      failedAt:
          identical(failedAt, _keep) ? this.failedAt : failedAt as DateTime?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind,
        'vehicleId': vehicleId,
        'payload': payload,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'attempts': attempts,
        if (lastError != null) 'lastError': lastError,
        if (lastErrorKind != null) 'lastErrorKind': lastErrorKind,
        if (nextAttemptAt != null)
          'nextAttemptAt': nextAttemptAt!.toUtc().toIso8601String(),
        if (failedAt != null) 'failedAt': failedAt!.toUtc().toIso8601String(),
      };

  /// null لأي سجل ناقص (معرّف/نوع/مركبة/حمولة/وقت) بدل تخمين قيمه.
  static PendingSubmission? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final kind = raw['kind'];
    final vehicleId = raw['vehicleId'];
    final payload = raw['payload'];
    final createdAt = _date(raw['createdAt']);
    if (id is! String || id.isEmpty) return null;
    if (kind is! String || kind.isEmpty) return null;
    if (vehicleId is! String || vehicleId.isEmpty) return null;
    if (payload is! Map || createdAt == null) return null;
    final attempts = raw['attempts'];
    return PendingSubmission(
      id: id,
      kind: kind,
      vehicleId: vehicleId,
      payload: Map<String, dynamic>.from(payload),
      createdAt: createdAt,
      attempts: attempts is int && attempts >= 0 ? attempts : 0,
      lastError: raw['lastError'] is String ? raw['lastError'] as String : null,
      lastErrorKind: raw['lastErrorKind'] is String
          ? raw['lastErrorKind'] as String
          : null,
      nextAttemptAt: _date(raw['nextAttemptAt']),
      failedAt: _date(raw['failedAt']),
    );
  }

  static DateTime? _date(Object? raw) =>
      raw is String ? DateTime.tryParse(raw)?.toUtc() : null;
}

const Object _keep = Object();

/// تصنيف نتيجة فشل الإرسال.
enum _FailureAction { moveToFailed, deferUnavailable, backoff, backoffAndStop }

class PendingSubmissionQueue extends ChangeNotifier {
  PendingSubmissionQueue({
    Future<SharedPreferences> Function()? preferencesLoader,
    DateTime Function()? clock,
    this.maxItems = 300,
    this.baseBackoff = const Duration(seconds: 30),
    this.maxBackoff = const Duration(hours: 6),
    this.unavailableBackoff = const Duration(hours: 24),
  })  : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  static const int schemaVersion = 1;
  static const String storageKey = 'pending_submissions_v1.queue';
  static String backupKeyFor(String key) => '$key.corrupt_backup';

  final Future<SharedPreferences> Function() _preferencesLoader;
  final DateTime Function() _clock;

  /// الحد الأقصى لمجموع العناصر المعلّقة والفاشلة.
  final int maxItems;
  final Duration baseBackoff;
  final Duration maxBackoff;

  /// تأجيل العناصر حين تكون نقطة النهاية غير منشورة (404/405/501).
  final Duration unavailableBackoff;

  SharedPreferences? _prefs;
  Future<void>? _loading;
  bool _loaded = false;

  /// صحيح فقط بعد قراءة ناجحة للتخزين — شرط لأي كتابة (لا نكتب فوق
  /// بيانات لم نتمكن من قراءتها).
  bool _storageReady = false;
  bool _disposed = false;
  String? _loadIssue;
  String? _warning;
  Future<void> _writeQueue = Future<void>.value();
  Future<int>? _flushFuture;

  List<PendingSubmission> _pending = <PendingSubmission>[];
  List<PendingSubmission> _failed = <PendingSubmission>[];

  DateTime _now() => _clock().toUtc();

  // ============================================================
  // القراءة
  // ============================================================

  bool get isLoaded => _loaded;
  bool get flushing => _flushFuture != null;

  /// مشكلة في قراءة البيانات المحفوظة (الخام محفوظ احتياطياً) أو null.
  String? get loadIssue => _loadIssue;

  /// تحذير قص العناصر عند تجاوز الحد الأقصى، أو null.
  String? get warning => _warning;

  /// العناصر بانتظار الإرسال بترتيب FIFO.
  List<PendingSubmission> get items =>
      List<PendingSubmission>.unmodifiable(_pending);

  /// العناصر التي رفضها الخادم (تحقق 4xx) — تنتظر قرار المستخدم.
  List<PendingSubmission> get failed =>
      List<PendingSubmission>.unmodifiable(_failed);

  int get pendingCount => _pending.length;
  int get failedCount => _failed.length;

  void clearWarning() {
    if (_warning == null) return;
    _warning = null;
    _notify();
  }

  void clearLoadIssue() {
    if (_loadIssue == null) return;
    _loadIssue = null;
    _notify();
  }

  /// مدة التأجيل بعد [attempts] محاولة فاشلة مؤقتة: 30ث × 2^(n-1) حتى 6 ساعات.
  Duration backoffFor(int attempts) {
    if (attempts <= 1) return baseBackoff;
    final exponent = attempts - 1 > 20 ? 20 : attempts - 1;
    final ms = baseBackoff.inMilliseconds * (1 << exponent);
    return ms >= maxBackoff.inMilliseconds
        ? maxBackoff
        : Duration(milliseconds: ms);
  }

  // ============================================================
  // التحميل والحفظ
  // ============================================================

  Future<void> load() => _ensureLoaded();

  Future<void> _ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await _preferencesLoader();
      _prefs = prefs;
      final raw = await prefs.loadString(storageKey);
      if (raw != null && raw.isNotEmpty) await _decode(prefs, raw);
      _storageReady = true;
    } catch (error) {
      _loadIssue = 'تعذّرت قراءة قائمة الإرسال المؤجل: $error — '
          'ستُحفظ العناصر الجديدة في الذاكرة فقط حتى إعادة التشغيل.';
    } finally {
      _loaded = true;
      _notify();
    }
  }

  Future<void> _decode(SharedPreferences prefs, String raw) async {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      decoded = null;
    }
    if (decoded is! Map ||
        decoded['v'] != schemaVersion ||
        decoded['pending'] is! List ||
        decoded['failed'] is! List) {
      await prefs.setString(backupKeyFor(storageKey), raw);
      _loadIssue = 'قائمة الإرسال المؤجل المحفوظة تالفة أو بإصدار غير معروف؛ '
          'حُفظت نسختها الخام احتياطياً وبدأت قائمة جديدة.';
      return;
    }
    var skipped = 0;
    List<PendingSubmission> parse(List<dynamic> list) {
      final result = <PendingSubmission>[];
      final ids = <String>{};
      for (final item in list) {
        final parsed = PendingSubmission.fromJson(item);
        if (parsed == null || !ids.add(parsed.id)) {
          skipped++;
          continue;
        }
        result.add(parsed);
      }
      return result;
    }

    _pending = parse(decoded['pending'] as List);
    final pendingIds = _pending.map((item) => item.id).toSet();
    _failed = parse(decoded['failed'] as List)
        .where((item) => !pendingIds.contains(item.id))
        .toList();
    _pending.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (skipped > 0) {
      await prefs.setString(backupKeyFor(storageKey), raw);
      _loadIssue = 'تعذّرت قراءة $skipped عنصر من قائمة الإرسال المؤجل؛ '
          'حُفظت النسخة الخام احتياطياً.';
    }
  }

  /// كتابة تنتظر دورها: تحفظ القائمة كما تكون لحظة بدئها، فتكفي عن كل ما طُلب
  /// قبلها.
  Future<void>? _nextWrite;

  Future<void> _persist() {
    final prefs = _prefs;
    if (!_storageReady || prefs == null) return Future<void>.value();
    return _nextWrite ??= _writeQueue = _writeQueue.then((_) async {
      _nextWrite = null;
      try {
        await prefs.setString(
            storageKey,
            jsonEncode(<String, dynamic>{
              'v': schemaVersion,
              'pending': _pending.map((item) => item.toJson()).toList(),
              'failed': _failed.map((item) => item.toJson()).toList(),
            }));
      } catch (error) {
        _loadIssue = 'تعذّر حفظ قائمة الإرسال المؤجل: $error';
        _notify();
      }
    });
  }

  // ============================================================
  // الإضافة والإدارة
  // ============================================================

  /// يضيف عنصراً أو يستبدل حمولة عنصر بالمعرّف نفسه.
  ///
  /// - عنصر معلّق بالمعرّف نفسه: تُستبدل الحمولة ويبقى موضعه وجدول تأجيله.
  /// - عنصر فاشل بالمعرّف نفسه: الحمولة الجديدة قد تصلح الرفض، فيعود إلى
  ///   قائمة الانتظار بمحاولات مصفّرة.
  Future<void> enqueue(PendingSubmission submission) async {
    await _ensureLoaded();
    if (_disposed) return;
    final index = _pending.indexWhere((item) => item.id == submission.id);
    if (index >= 0) {
      _pending[index] = _pending[index].copyWith(
        kind: submission.kind,
        vehicleId: submission.vehicleId,
        payload: submission.payload,
      );
    } else {
      final failedIndex =
          _failed.indexWhere((item) => item.id == submission.id);
      if (failedIndex >= 0) {
        final previous = _failed.removeAt(failedIndex);
        _insertByCreatedAt(PendingSubmission(
          id: submission.id,
          kind: submission.kind,
          vehicleId: submission.vehicleId,
          payload: submission.payload,
          createdAt: previous.createdAt,
        ));
      } else {
        _insertByCreatedAt(submission.copyWith(
          attempts: 0,
          lastError: null,
          lastErrorKind: null,
          failedAt: null,
        ));
      }
      _enforceCap(protectId: submission.id);
    }
    _notify();
    await _persist();
  }

  /// يعيد عنصراً فاشلاً إلى قائمة الانتظار (مستحق فوراً).
  Future<bool> retryFailed(String id) async {
    await _ensureLoaded();
    final index = _failed.indexWhere((item) => item.id == id);
    if (index < 0 || _disposed) return false;
    final item = _failed.removeAt(index);
    _insertByCreatedAt(_due(item));
    _notify();
    await _persist();
    return true;
  }

  /// صارت السيارات [vehicleIds] متاحة للحساب: ما رُفض لأنها غير معروفة أو
  /// أُجّل يعود مستحقاً الآن.
  Future<void> release(Set<String> vehicleIds) async {
    await _ensureLoaded();
    if (_disposed) return;
    for (final item in List.of(_failed)) {
      if (vehicleIds.contains(item.vehicleId) &&
          item.lastErrorKind == 'notFound') {
        _failed.remove(item);
        _insertByCreatedAt(_due(item));
      }
    }
    for (var i = 0; i < _pending.length; i++) {
      if (vehicleIds.contains(_pending[i].vehicleId) &&
          _pending[i].nextAttemptAt != null) {
        _pending[i] = _due(_pending[i]);
      }
    }
    _notify();
    await _persist();
  }

  static PendingSubmission _due(PendingSubmission item) => item.copyWith(
        attempts: 0,
        lastError: null,
        lastErrorKind: null,
        nextAttemptAt: null,
        failedAt: null,
      );

  /// يحذف عنصراً نهائياً (معلّقاً أو فاشلاً). الواجهة مسؤولة عن التأكيد.
  Future<bool> discard(String id) async {
    await _ensureLoaded();
    if (_disposed) return false;
    final before = _pending.length + _failed.length;
    _pending.removeWhere((item) => item.id == id);
    _failed.removeWhere((item) => item.id == id);
    if (_pending.length + _failed.length == before) return false;
    _notify();
    await _persist();
    return true;
  }

  /// حُذفت المركبة نهائياً: لا يُرسل شيء باسمها بعد الآن.
  Future<void> discardVehicle(String vehicleId) async {
    await _ensureLoaded();
    if (_disposed) return;
    final before = _pending.length + _failed.length;
    _pending.removeWhere((item) => item.vehicleId == vehicleId);
    _failed.removeWhere((item) => item.vehicleId == vehicleId);
    if (_pending.length + _failed.length == before) return;
    _notify();
    await _persist();
  }

  void _insertByCreatedAt(PendingSubmission item) {
    var index = _pending.length;
    while (index > 0 && _pending[index - 1].createdAt.isAfter(item.createdAt)) {
      index--;
    }
    _pending.insert(index, item);
  }

  void _enforceCap({required String protectId}) {
    var overflow = _pending.length + _failed.length - maxItems;
    if (overflow <= 0) return;
    final trimmed = <PendingSubmission>[];
    for (var i = 0; i < _pending.length && overflow > 0;) {
      if (_pending[i].id == protectId) {
        i++;
        continue;
      }
      trimmed.add(_pending.removeAt(i));
      overflow--;
    }
    if (trimmed.isEmpty) {
      _warning = 'قائمة الإرسال المؤجل تجاوزت $maxItems عنصراً؛ '
          'راجع العناصر الفاشلة واحذف ما لا يلزم.';
      return;
    }
    final kinds = trimmed
        .map((item) => PendingSubmissionKind.label(item.kind))
        .toSet()
        .join('، ');
    _warning = 'تجاوزت قائمة الإرسال المؤجل $maxItems عنصراً: حُذف أقدم '
        '${trimmed.length} عنصر لم يُرسل بعد ($kinds).';
  }

  // ============================================================
  // الإرسال
  // ============================================================

  /// يرسل العناصر المستحقة بترتيب FIFO عبر [sender] ويعيد عدد الناجح.
  ///
  /// - النجاح: يُحذف العنصر (ما لم تُستبدل حمولته أثناء الإرسال).
  /// - [HealthApiErrorKind.endpointUnavailable]: يبقى مع تأجيل 24 ساعة،
  ///   إلا 404 برمز `NOT_FOUND`/`VEHICLE_NOT_FOUND` (مورد غير موجود، لا مسار
  ///   غير منشور) فينتقل إلى [failed].
  /// - [HealthApiErrorKind.validation] (أو HTTP 400/409/413/422): ينتقل إلى
  ///   [failed] مع الخطأ.
  /// - غير ذلك (شبكة، مهلة، 5xx، 401/403، استجابة غير صالحة، أي خطأ آخر):
  ///   تأجيل أُسّي حتى 6 ساعات؛ أخطاء الشبكة/المهلة توقف الدورة الحالية
  ///   لأن البقية ستفشل غالباً للسبب نفسه.
  ///
  /// [hold]: سيارة لم تُربط بالحساب بعد. عناصرها تنتظر بلا محاولة تفشل.
  ///
  /// استدعاء متزامن أثناء دورة جارية يعيد نتيجة الدورة الجارية نفسها.
  Future<int> flush(
    Future<void> Function(PendingSubmission submission) sender, {
    DateTime? now,
    bool Function(String vehicleId)? hold,
  }) async {
    final running = _flushFuture;
    if (running != null) return running;
    final future = _flush(sender, now, hold);
    _flushFuture = future;
    _notify();
    try {
      return await future;
    } finally {
      _flushFuture = null;
      _notify();
    }
  }

  /// أقل مدة بين حفظين أثناء إرسال قائمة طويلة.
  static const Duration _flushSaveInterval = Duration(seconds: 1);

  Future<int> _flush(
    Future<void> Function(PendingSubmission submission) sender,
    DateTime? now,
    bool Function(String vehicleId)? hold,
  ) async {
    await _ensureLoaded();
    final at = (now ?? _now()).toUtc();
    var sent = 0;
    Timer? save;
    for (final item in List<PendingSubmission>.of(_pending)) {
      if (_disposed) break;
      if (!item.isDueAt(at)) continue;
      if (hold?.call(item.vehicleId) ?? false) continue;
      if (!_pending.any((current) => identical(current, item))) continue;
      try {
        await sender(item);
        final index = _pending.indexWhere((p) => identical(p, item));
        if (index >= 0) _pending.removeAt(index);
        sent++;
      } catch (error) {
        final index = _pending.indexWhere((p) => identical(p, item));
        // استُبدلت الحمولة أو حُذف العنصر أثناء الإرسال: الحمولة الجديدة لم
        // تُجرَّب بعد، فلا تُعاقَب.
        if (index < 0) continue;
        final action = _classify(error);
        final attempts = item.attempts + 1;
        final message = error is HealthApiException
            ? error.message
            : error is HealthRepositoryException
                ? error.message
                : '$error';
        final kind = _kindName(error);
        switch (action) {
          case _FailureAction.moveToFailed:
            _pending.removeAt(index);
            _failed.add(item.copyWith(
              attempts: attempts,
              lastError: message,
              lastErrorKind: kind,
              nextAttemptAt: null,
              failedAt: at,
            ));
          case _FailureAction.deferUnavailable:
            _pending[index] = item.copyWith(
              attempts: attempts,
              lastError: message,
              lastErrorKind: kind,
              nextAttemptAt: at.add(unavailableBackoff),
            );
          case _FailureAction.backoff:
          case _FailureAction.backoffAndStop:
            _pending[index] = item.copyWith(
              attempts: attempts,
              lastError: message,
              lastErrorKind: kind,
              nextAttemptAt: at.add(backoffFor(attempts)),
            );
        }
        if (action == _FailureAction.backoffAndStop) {
          _notify();
          save ??= Timer(Duration.zero, () {});
          break;
        }
      }
      _notify();
      // القائمة كلها تُكتب في كل مرة، فتُجمع عناصر الثانية الواحدة. انقطاع
      // خلالها يعيد إرسال العنصر بمعرّفه نفسه فقط.
      if (!(save?.isActive ?? false)) {
        save = Timer(_flushSaveInterval, () => unawaited(_persist()));
      }
    }
    if (save != null) {
      save.cancel();
      await _persist();
    }
    return sent;
  }

  static _FailureAction _classify(Object error) {
    if (error is HealthApiException) {
      if (error.isResourceNotFound) return _FailureAction.moveToFailed;
      switch (error.kind) {
        case HealthApiErrorKind.validation:
          return _FailureAction.moveToFailed;
        case HealthApiErrorKind.endpointUnavailable:
          return _FailureAction.deferUnavailable;
        case HealthApiErrorKind.network:
        case HealthApiErrorKind.timeout:
          return _FailureAction.backoffAndStop;
        case HealthApiErrorKind.server:
        case HealthApiErrorKind.unauthorized:
        case HealthApiErrorKind.invalidResponse:
          return _FailureAction.backoff;
      }
    }
    if (error is HealthRepositoryException) {
      final status = error.statusCode;
      // 404 برمز: السيارة غير متاحة للحساب. بلا رمز: المسار غير منشور.
      if (status == 404 && error.code != null) {
        return _FailureAction.moveToFailed;
      }
      if (status == 404 || status == 405 || status == 501) {
        return _FailureAction.deferUnavailable;
      }
      if (status == 400 || status == 409 || status == 413 || status == 422) {
        return _FailureAction.moveToFailed;
      }
      if (status == null) return _FailureAction.backoffAndStop;
    }
    return _FailureAction.backoff;
  }

  static String? _kindName(Object error) {
    if (error is HealthApiException) {
      return error.isResourceNotFound ? 'notFound' : error.kind.name;
    }
    if (error is HealthRepositoryException && error.statusCode != null) {
      return error.statusCode == 404 && error.code != null
          ? 'notFound'
          : 'http${error.statusCode}';
    }
    return null;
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
