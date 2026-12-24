/// عميل الخادم للقدرات الجديدة في سجل صحة المركبة:
/// التحليل متعدد الجلسات، درجة الصحة، خط الأساس، خطة الصيانة، العداد،
/// الرحلات، التسجيلات الحية، الإشعارات، قدرات الجهاز، وبيانات التقارير.
///
/// حفظ جلسات الفحص وسجلات DTC والحساسات والصيانة يبقى في
/// `RemoteHealthRecordRepository` — هذا العميل لا يكرره.
///
/// الاصطلاحات (مطابقة للمستودع البعيد الحالي):
/// - العنوان الأساسي من `--dart-define=HEALTH_API_BASE_URL` (افتراضياً
///   `https://backend-obd.onrender.com/api`).
/// - غلاف النجاح `{"status": true, "data": ...}`، والخطأ
///   `{"status": false, "messages": [{"message": "..."}]}`.
/// - `vehicleId` بصيغة `vehicle:<serverId>` ويُرمَّز في المسار.
///
/// لا يستدعي التطبيق Gemini أو أي نموذج ذكاء اصطناعي مباشرة ولا يحمل مفاتيحه:
/// كل تحليل ذكي يمر عبر الخادم.
///
/// نقاط النهاية غير المنشورة (404/405/501) تظهر كخطأ
/// [HealthApiErrorKind.endpointUnavailable] — لا تُعرض نتائج محاكاة أبداً.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../data/remote_health_repository.dart';
import '../models/ai_usage.dart';
import '../models/garage_model.dart';
import '../models/backend_analysis.dart';
import '../models/baseline.dart';
import '../models/odometer.dart';
import '../models/vehicle_image.dart';

/// تصنيف أخطاء الخادم لتعرضها الواجهة وتقرر طابور الإرسال المؤجل.
enum HealthApiErrorKind {
  /// 404/405/501: نقطة النهاية غير منشورة على الخادم بعد.
  endpointUnavailable,

  /// تعذّر الاتصال (لا إنترنت، DNS، TLS...).
  network,

  /// انتهت المهلة (أو HTTP 408).
  timeout,

  /// 5xx أو 429.
  server,

  /// 400/409/413/422 وبقية 4xx: البيانات مرفوضة — إعادة الإرسال كما هي لن تنجح.
  validation,

  /// 401/403.
  unauthorized,

  /// 2xx لكن الغلاف لا يؤكد النجاح أو البيانات ليست بالشكل المتوقع.
  invalidResponse,
}

class HealthApiException implements Exception {
  const HealthApiException(
    this.message, {
    required this.kind,
    this.statusCode,
    this.retryable = false,
    this.code,
    this.serverMessages = const <String>[],
    this.fieldErrors = const <String, String>{},
    this.retryAfter,
    this.details = const <String, dynamic>{},
  });

  /// رسالة عربية جاهزة للعرض.
  final String message;
  final HealthApiErrorKind kind;
  final int? statusCode;

  /// هل تفيد إعادة المحاولة التلقائية (شبكة/مهلة/5xx/429).
  final bool retryable;

  /// رمز الخطأ الأول من `messages[].code` إن أرسله الخادم.
  final String? code;
  final List<String> serverMessages;

  /// أخطاء الحقول من `messages[].field` (اسم الحقل → الرمز أو النص).
  final Map<String, String> fieldErrors;

  /// مدة الانتظار من `Retry-After` (429/503).
  final Duration? retryAfter;

  /// `data` المرافقة للخطأ، مثل تحدي تأكيد البريد مع `EMAIL_NOT_VERIFIED`.
  final Map<String, dynamic> details;

  /// رفض قد يكون سببه حد الذكاء الاصطناعي. null = سبب آخر.
  AiRefusal? get refusal => switch (statusCode) {
        429 => AiRefusal.limit,
        final status? when status >= 500 && status != 501 => AiRefusal.service,
        _ => null,
      };

  /// المسار غير منشور على الخادم (404/405/501 بلا رمز مورد مفقود).
  bool get isEndpointUnavailable =>
      kind == HealthApiErrorKind.endpointUnavailable && !isResourceNotFound;

  /// المسار موجود لكن المورد غير موجود أو ليس للحساب: 404 **برمز**. ما بلا رمز
  /// يعني أن المسار غير منشور (AUTHENTICATION_AND_FLEET_FRONTEND_CHANGES.md §2).
  bool get isResourceNotFound => statusCode == 404 && code != null;

  /// `409 TRIP_DELETED`: الرحلة حُذفت (من أي جهاز) وتبقى محذوفة.
  bool get isTripDeleted => statusCode == 409 && code == 'TRIP_DELETED';

  @override
  String toString() => message;
}

/// صفحة من قائمة مرقّمة. [totalCount] null إن لم يرسله الخادم.
class HealthApiPage<T> {
  const HealthApiPage({
    required this.items,
    required this.limit,
    required this.offset,
    this.totalCount,
  });

  final List<T> items;
  final int limit;
  final int offset;
  final int? totalCount;

  /// null عند غياب [totalCount] وامتلاء الصفحة (غير معروف).
  bool? get hasMore {
    final total = totalCount;
    if (total != null) return offset + items.length < total;
    return items.length < limit ? false : null;
  }
}

class HealthBackendApi {
  HealthBackendApi({
    http.Client? client,
    String? baseUrl,
    this.bearerToken,
    this.timeout = const Duration(seconds: 30),
    this.analysisTimeout = const Duration(seconds: 120),
    this.maxRetries = 2,
    this.assistantFirstByteTimeout = const Duration(seconds: 30),
    this.assistantIdleTimeout = const Duration(seconds: 45),
    Future<void> Function(Duration)? sleep,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        baseUrl = baseUrl ?? const HealthApiConfig().baseUrl,
        _sleep = sleep ?? _defaultSleep;

  final http.Client _client;
  final bool _ownsClient;
  final String baseUrl;
  final String? bearerToken;
  final Duration timeout;

  /// مهلة طلبات التحليل الذكي/حساب الدرجة (أطول).
  final Duration analysisTimeout;

  /// عدد المحاولات الإضافية بعد الأولى (التأخير 1ث، 2ث، 4ث...).
  final int maxRetries;

  /// بث رد المساعد: أقصى انتظار لبدء الاستجابة.
  final Duration assistantFirstByteTimeout;

  /// بث رد المساعد: أقصى صمت بين سطرين (الخادم يرسل نبضة كل 15 ث).
  final Duration assistantIdleTimeout;
  final Future<void> Function(Duration) _sleep;

  /// أقصى انتظار يُقبل من ترويسة Retry-After.
  static const Duration maxRetryAfter = Duration(seconds: 30);

  final Map<String, Future<_ApiResult>> _inFlight =
      <String, Future<_ApiResult>>{};

  static Future<void> _defaultSleep(Duration duration) =>
      Future<void>.delayed(duration);

  void close() {
    if (_ownsClient) _client.close();
  }

  // ==================================================================
  // التحليل متعدد الجلسات
  // ==================================================================

  /// `POST health/vehicles/{v}/analysis/multi-session`.
  ///
  /// [payload] من `buildMultiSessionPayload`. [requestId] يُرسل كـ
  /// `Idempotency-Key`. قد يعيد الخادم نتيجة مكتملة (200) أو مهمة معلّقة
  /// (202) تحمل `analysisId` يُستعلم عنها عبر [getAnalysis].
  Future<MultiSessionAnalysisResult> submitMultiSessionAnalysis({
    required String vehicleId,
    required Map<String, dynamic> payload,
    required String requestId,
  }) async {
    final key = _requireKey(requestId, 'requestId');
    final payloadRequestId = payload['requestId'];
    if (payloadRequestId != null && '$payloadRequestId' != key) {
      throw const HealthApiException(
        'معرّف الطلب في الحمولة لا يطابق مفتاح التكرار.',
        kind: HealthApiErrorKind.validation,
      );
    }
    _requirePayloadVehicle(payload, vehicleId);
    final data = await _send(
      'POST',
      _vehiclePath(vehicleId, 'analysis/multi-session'),
      body: <String, dynamic>{...payload, 'requestId': key},
      idempotencyKey: key,
      timeout: analysisTimeout,
    );
    return MultiSessionAnalysisResult.fromJson(_requireMap(data));
  }

  /// `GET health/vehicles/{v}/analysis/{analysisId}`.
  Future<MultiSessionAnalysisResult> getAnalysis(
      String vehicleId, String analysisId) async {
    final id = _requireKey(analysisId, 'analysisId');
    final data = await _send(
      'GET',
      _vehiclePath(vehicleId, 'analysis/${Uri.encodeComponent(id)}'),
    );
    return MultiSessionAnalysisResult.fromJson(_requireMap(data));
  }

  /// `GET health/vehicles/{v}/analysis?limit=&offset=` (الأحدث أولاً).
  Future<HealthApiPage<MultiSessionAnalysisResult>> listAnalyses(
    String vehicleId, {
    int limit = 20,
    int offset = 0,
  }) async {
    _requirePaging(limit, offset);
    final data = await _send(
      'GET',
      _vehiclePath(vehicleId, 'analysis'),
      query: <String, String>{'limit': '$limit', 'offset': '$offset'},
    );
    return HealthApiPage<MultiSessionAnalysisResult>(
      items: _listOf(data)
          .map(MultiSessionAnalysisResult.fromJson)
          .toList(growable: false),
      limit: limit,
      offset: offset,
      totalCount: _totalCount(data),
    );
  }

  // ==================================================================
  // درجة الصحة
  // ==================================================================

  /// `POST health/vehicles/{v}/health-score/evaluate`.
  Future<RemoteHealthScore> evaluateHealthScore({
    required String vehicleId,
    required String requestId,
    String? latestScanId,
  }) async {
    final key = _requireKey(requestId, 'requestId');
    final data = await _send(
      'POST',
      _vehiclePath(vehicleId, 'health-score/evaluate'),
      body: <String, dynamic>{
        'requestId': key,
        if (latestScanId != null && latestScanId.trim().isNotEmpty)
          'latestScanId': latestScanId.trim(),
      },
      idempotencyKey: key,
      timeout: analysisTimeout,
    );
    return RemoteHealthScore.fromJson(_requireMap(data));
  }

  /// `GET health/vehicles/{v}/health-score` — null إن لم تُحسب درجة بعد
  /// (`data: null`).
  Future<RemoteHealthScore?> getHealthScore(String vehicleId) async {
    final data =
        await _send('GET', _vehiclePath(vehicleId, 'health-score'));
    if (data == null) return null;
    return RemoteHealthScore.fromJson(_requireMap(data));
  }

  /// `GET health/vehicles/{v}/health-score/history?limit=` (الأقدم أولاً).
  Future<List<HealthScorePoint>> getHealthScoreHistory(
    String vehicleId, {
    int limit = 30,
  }) async {
    _requirePaging(limit, 0);
    final data = await _send(
      'GET',
      _vehiclePath(vehicleId, 'health-score/history'),
      query: <String, String>{'limit': '$limit'},
    );
    final points = <HealthScorePoint>[
      for (final item in _listOf(data))
        if (HealthScorePoint.fromJson(item) case final HealthScorePoint p) p,
    ]..sort((a, b) => a.at.compareTo(b.at));
    return List<HealthScorePoint>.unmodifiable(points);
  }

  // ==================================================================
  // خط الأساس
  // ==================================================================

  /// `POST health/vehicles/{v}/baseline/collections`.
  ///
  /// [batchJson] من `BaselineCollectionBatch.toJson()`؛ `collectionId`
  /// إلزامي ويُرسل كـ `Idempotency-Key`. يعيد `data` الخادم إن كان كائناً.
  Future<Map<String, dynamic>?> submitBaselineCollection(
    String vehicleId,
    Map<String, dynamic> batchJson,
  ) async {
    final key = _requireKey(batchJson['collectionId'], 'collectionId');
    _requirePayloadVehicle(batchJson, vehicleId);
    final data = await _send(
      'POST',
      _vehiclePath(vehicleId, 'baseline/collections'),
      body: batchJson,
      idempotencyKey: key,
    );
    return _optionalMap(data);
  }

  /// `GET health/vehicles/{v}/baseline` — null إن أعاد الخادم `data: null`.
  Future<BaselineComparison?> getBaseline(String vehicleId) async {
    final data = await _send('GET', _vehiclePath(vehicleId, 'baseline'));
    if (data == null) return null;
    return BaselineComparison.fromJson(_requireMap(data));
  }

  // ==================================================================
  // خطة الصيانة والعداد
  // ==================================================================

  /// `PUT health/vehicles/{v}/maintenance-plan` — الحمولة من
  /// `MaintenanceCenterController.toBackendPayload()`.
  Future<Map<String, dynamic>?> putMaintenancePlan(
    String vehicleId,
    Map<String, dynamic> payload,
  ) async {
    _requirePayloadVehicle(payload, vehicleId);
    final data = await _send(
      'PUT',
      _vehiclePath(vehicleId, 'maintenance-plan'),
      body: payload,
    );
    return _optionalMap(data);
  }

  /// `GET health/vehicles/{v}/maintenance-plan` — البيانات الخام (عناصرها
  /// تُقرأ بـ `MaintenancePlanItem.fromJson`)، أو null إن لم تُحفظ خطة.
  Future<Map<String, dynamic>?> getMaintenancePlan(String vehicleId) async {
    final data =
        await _send('GET', _vehiclePath(vehicleId, 'maintenance-plan'));
    if (data == null) return null;
    return _requireMap(data);
  }

  /// `POST health/vehicles/{v}/odometer` — مفتاح التكرار مشتق من القراءة.
  Future<Map<String, dynamic>?> submitOdometer(
    String vehicleId,
    OdometerReading reading,
  ) async {
    if (!reading.km.isFinite || reading.km < 0) {
      throw const HealthApiException(
        'قراءة العداد غير صالحة.',
        kind: HealthApiErrorKind.validation,
      );
    }
    final body = reading.toJson();
    final data = await _send(
      'POST',
      _vehiclePath(vehicleId, 'odometer'),
      body: body,
      idempotencyKey: odometerIdempotencyKey(vehicleId, reading),
    );
    return _optionalMap(data);
  }

  /// مفتاح ثابت لقراءة عداد واحدة (يُستخدم أيضاً كمعرّف في الطابور).
  static String odometerIdempotencyKey(
          String vehicleId, OdometerReading reading) =>
      'odo-${_fnv1a('$vehicleId|${reading.recordedAt.toUtc().toIso8601String()}'
          '|${reading.km}|${reading.source.name}')}';

  // ==================================================================
  // الرحلات والتسجيلات الحية
  // ==================================================================

  /// `POST health/vehicles/{v}/trips` — الحمولة من
  /// `TripSummary.toBackendPayload()`؛ `trip_id` (أو `id`) مفتاح التكرار.
  Future<Map<String, dynamic>?> submitTrip(
    String vehicleId,
    Map<String, dynamic> tripPayload,
  ) async {
    final key = _requireKey(
        tripPayload['trip_id'] ?? tripPayload['id'], 'trip_id');
    _requirePayloadVehicle(tripPayload, vehicleId);
    final data = await _send(
      'POST',
      _vehiclePath(vehicleId, 'trips'),
      body: tripPayload,
      idempotencyKey: key,
    );
    return _optionalMap(data);
  }

  /// `GET health/vehicles/{v}/trips?limit=&offset=[&since=]` — عناصر خام
  /// بصيغة حمولة الإرسال (snake_case).
  ///
  /// مع [since] (وقت خادم بمنطقة زمنية، عادةً أكبر `received_at` سابق): كل
  /// رحلة أُنشئت أو عُدّلت أو حُذفت منذه، الأقدم أولاً؛ الحذف عنصر
  /// `{trip_id, deleted: true, received_at}`.
  Future<HealthApiPage<Map<String, dynamic>>> listTrips(
    String vehicleId, {
    int limit = 20,
    int offset = 0,
    String? since,
  }) async {
    _requirePaging(limit, offset);
    if (since != null && !_hasZone(since)) {
      throw const HealthApiException(
        'وقت المزامنة يجب أن يتضمن المنطقة الزمنية.',
        kind: HealthApiErrorKind.validation,
      );
    }
    final data = await _send(
      'GET',
      _vehiclePath(vehicleId, 'trips'),
      query: <String, String>{
        if (since != null) 'since': since,
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    return HealthApiPage<Map<String, dynamic>>(
      items: _listOf(data),
      limit: limit,
      offset: offset,
      totalCount: _totalCount(data),
    );
  }

  static bool _hasZone(String time) =>
      RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(time.trim()) &&
      DateTime.tryParse(time.trim()) != null;

  /// `DELETE health/vehicles/{v}/trips/{tripId}` — آمن للتكرار: رحلة لم
  /// يستلمها الخادم أو حُذفت سابقاً تعيد 200 أيضاً.
  Future<void> deleteTrip(String vehicleId, String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty || id.length > 200) {
      throw const HealthApiException(
        'معرّف الرحلة غير صالح.',
        kind: HealthApiErrorKind.validation,
      );
    }
    await _send(
        'DELETE', _vehiclePath(vehicleId, 'trips/${Uri.encodeComponent(id)}'));
  }

  /// `GET health/vehicles/{v}/odometer` — قيمة العداد كما يحسبها الخادم
  /// (المرجع). null إن لم يُرسل الخادم بيانات.
  Future<ServerOdometer?> getOdometer(String vehicleId) async {
    final data = await _send('GET', _vehiclePath(vehicleId, 'odometer'));
    if (data == null) return null;
    final parsed = ServerOdometer.fromJson(data);
    if (parsed == null) {
      throw const HealthApiException(
        'استجابة العداد من الخادم غير صالحة.',
        kind: HealthApiErrorKind.invalidResponse,
      );
    }
    return parsed;
  }

  /// `POST health/vehicles/{v}/live-recordings`. يُعاد الإرسال تلقائياً
  /// فقط إن حملت الحمولة `recordingId` (أو `id`) كمفتاح تكرار.
  Future<Map<String, dynamic>?> submitLiveRecording(
    String vehicleId,
    Map<String, dynamic> payload,
  ) async {
    _requirePayloadVehicle(payload, vehicleId);
    final rawKey = payload['recordingId'] ?? payload['id'];
    final data = await _send(
      'POST',
      _vehiclePath(vehicleId, 'live-recordings'),
      body: payload,
      idempotencyKey: rawKey == null ? null : _requireKey(rawKey, 'recordingId'),
    );
    return _optionalMap(data);
  }

  // ==================================================================
  // الإشعارات
  // ==================================================================

  /// `GET health/vehicles/{v}/notifications?since=` — عناصر خام تُمرَّر
  /// إلى `NotificationCenter.ingestBackend`.
  Future<List<Map<String, dynamic>>> getNotifications(
    String vehicleId, {
    DateTime? since,
  }) async {
    final data = await _send(
      'GET',
      _vehiclePath(vehicleId, 'notifications'),
      query: <String, String>{
        if (since != null) 'since': since.toUtc().toIso8601String(),
      },
    );
    return _listOf(data);
  }

  /// `PATCH health/vehicles/{v}/notifications/{id}` بجسم `{read: true}`.
  Future<void> markNotificationRead(
      String vehicleId, String notificationId) async {
    final id = _requireKey(notificationId, 'notificationId');
    await _send(
      'PATCH',
      _vehiclePath(vehicleId, 'notifications/${Uri.encodeComponent(id)}'),
      body: const <String, dynamic>{'read': true},
      idempotent: true,
    );
  }

  /// `POST health/vehicles/{v}/notifications` — حفظ تنبيه اكتُشف محلياً في
  /// سجل إشعارات المركبة على الخادم. مفتاح التكرار = معرّف التنبيه، فإعادة
  /// الإرسال آمنة.
  Future<Map<String, dynamic>?> submitNotification(
    String vehicleId,
    Map<String, dynamic> payload,
  ) async {
    _requirePayloadVehicle(payload, vehicleId);
    final id = _requireKey(payload['id'], 'id');
    final data = await _send(
      'POST',
      _vehiclePath(vehicleId, 'notifications'),
      body: payload,
      idempotencyKey: 'notification:$id',
    );
    return _optionalMap(data);
  }

  /// `PATCH health/vehicles/{v}/notifications/{id}` بحالة القراءة/الإقرار/
  /// الحل. الحقول الغائبة لا تُرسل (لا تُمسح على الخادم).
  Future<void> updateNotificationState(
    String vehicleId,
    String notificationId, {
    bool? read,
    DateTime? acknowledgedAt,
    DateTime? resolvedAt,
  }) async {
    final id = _requireKey(notificationId, 'notificationId');
    final body = <String, dynamic>{
      if (read != null) 'read': read,
      if (acknowledgedAt != null)
        'acknowledgedAt': acknowledgedAt.toUtc().toIso8601String(),
      if (resolvedAt != null)
        'resolvedAt': resolvedAt.toUtc().toIso8601String(),
    };
    if (body.isEmpty) return;
    await _send(
      'PATCH',
      _vehiclePath(vehicleId, 'notifications/${Uri.encodeComponent(id)}'),
      body: body,
      idempotent: true,
    );
  }

  /// `PATCH health/vehicles/{v}/notifications` — تحديث حالة عدة تنبيهات
  /// بطلب واحد (تعليم الكل كمقروء مثلاً). كل عنصر: `id` + حقول اختيارية
  /// `read`/`acknowledgedAt`/`resolvedAt`. الحد 200 عنصر للطلب.
  Future<void> updateNotificationStates(
    String vehicleId,
    List<Map<String, dynamic>> updates,
  ) async {
    final valid = <Map<String, dynamic>>[
      for (final update in updates)
        if ('${update['id'] ?? ''}'.trim().isNotEmpty) update,
    ];
    if (valid.isEmpty) return;
    for (var i = 0; i < valid.length; i += 200) {
      await _send(
        'PATCH',
        _vehiclePath(vehicleId, 'notifications'),
        body: <String, dynamic>{
          'updates': valid.sublist(i, (i + 200).clamp(0, valid.length)),
        },
        idempotent: true,
      );
    }
  }

  /// `GET health/vehicles/{v}/notification-preferences` (null = لا شيء محفوظ).
  Future<Map<String, dynamic>?> getNotificationPreferences(
      String vehicleId) async {
    final data =
        await _send('GET', _vehiclePath(vehicleId, 'notification-preferences'));
    return _optionalMap(data);
  }

  /// `PUT health/vehicles/{v}/notification-preferences`.
  Future<Map<String, dynamic>?> putNotificationPreferences(
    String vehicleId,
    Map<String, dynamic> payload,
  ) async {
    _requirePayloadVehicle(payload, vehicleId);
    final data = await _send(
      'PUT',
      _vehiclePath(vehicleId, 'notification-preferences'),
      body: payload,
    );
    return _optionalMap(data);
  }

  /// `GET health/vehicles/{v}/alert-thresholds` — حدود خاصة بالمركبة
  /// (مواصفات الشركة المصنّعة أو ما حفظه المستخدم). null = لا شيء.
  Future<Map<String, dynamic>?> getAlertThresholds(String vehicleId) async {
    final data =
        await _send('GET', _vehiclePath(vehicleId, 'alert-thresholds'));
    return _optionalMap(data);
  }

  /// `PUT health/vehicles/{v}/alert-thresholds` — حدود ضبطها المستخدم.
  Future<Map<String, dynamic>?> putAlertThresholds(
    String vehicleId,
    Map<String, dynamic> payload,
  ) async {
    _requirePayloadVehicle(payload, vehicleId);
    final data = await _send(
      'PUT',
      _vehiclePath(vehicleId, 'alert-thresholds'),
      body: payload,
    );
    return _optionalMap(data);
  }

  // ==================================================================
  // شذوذ الحساسات (حلقات لا قراءات) والنطاقات المرجعية
  // ==================================================================

  /// `PUT health/vehicles/{v}/sensor-anomalies/{anomalyId}` — إنشاء أو تحديث
  /// حلقة شذوذ (upsert). المعرّف في المسار هو مفتاح التكرار.
  Future<Map<String, dynamic>?> upsertSensorAnomaly(
    String vehicleId,
    Map<String, dynamic> record,
  ) async {
    _requirePayloadVehicle(record, vehicleId);
    final id = _requireKey(record['id'], 'id');
    final data = await _send(
      'PUT',
      _vehiclePath(vehicleId, 'sensor-anomalies/${Uri.encodeComponent(id)}'),
      body: record,
    );
    return _optionalMap(data);
  }

  /// `GET health/vehicles/{v}/sensor-anomalies?since=&status=&limit=` —
  /// سجل الشذوذ (من أجهزة أخرى أيضاً) للمساعد والتحليل التاريخي.
  Future<List<Map<String, dynamic>>> getSensorAnomalies(
    String vehicleId, {
    DateTime? since,
    String? status,
    int limit = 100,
  }) async {
    _requirePaging(limit, 0);
    final data = await _send(
      'GET',
      _vehiclePath(vehicleId, 'sensor-anomalies'),
      query: <String, String>{
        if (since != null) 'since': since.toUtc().toIso8601String(),
        if (status != null) 'status': status,
        'limit': '$limit',
      },
    );
    return _listOf(data);
  }

  /// `POST health/vehicles/{v}/sensor-reference/suggest` — نطاقات مرجعية
  /// وحدود مقترحة يولّدها الخادم (Gemini على الخادم، لا في التطبيق) لهذه
  /// المركبة. null = لا اقتراح. القيم تُتحقق وتُقيَّد على الجهاز قبل أي
  /// استخدام (`AlertThresholds.fromAiSuggestion`).
  Future<Map<String, dynamic>?> suggestSensorReference(
    String vehicleId,
    Map<String, dynamic> payload,
  ) async {
    _requirePayloadVehicle(payload, vehicleId);
    final data = await _send(
      'POST',
      _vehiclePath(vehicleId, 'sensor-reference/suggest'),
      body: payload,
      idempotencyKey: 'sensor-reference:$vehicleId',
      timeout: analysisTimeout,
    );
    final map = _optionalMap(data);
    if (map == null) return null;
    final reported = map['vehicleId'] ?? map['vehicle_id'];
    if (reported != null && '$reported' != vehicleId) {
      throw const HealthApiException(
        'اقتراح النطاقات يخص مركبة أخرى.',
        kind: HealthApiErrorKind.invalidResponse,
      );
    }
    return map;
  }

  // ==================================================================
  // صورة المركبة المخصصة
  // ==================================================================

  /// أقصى حجم صورة يُرسل (الخادم يفرض الحد نفسه).
  static const int maxVehicleImageBytes = 2 * 1024 * 1024;

  /// `GET health/vehicles/{v}/image` — null إن لم تكن هناك صورة مخصصة.
  Future<RemoteVehicleImage?> getVehicleImage(String vehicleId) async {
    try {
      final data = await _send('GET', _vehiclePath(vehicleId, 'image'));
      if (data == null) return null;
      final image = RemoteVehicleImage.fromJson(data, vehicle: vehicleId);
      if (image == null) {
        throw const HealthApiException(
          'بيانات صورة المركبة من الخادم غير صالحة.',
          kind: HealthApiErrorKind.invalidResponse,
        );
      }
      return image;
    } on HealthApiException catch (error) {
      if (error.isResourceNotFound) return null;
      rethrow;
    }
  }

  /// `PUT health/vehicles/{v}/image` (multipart: الحقل `image` JPEG +
  /// `sha256`). PUT يستبدل الصورة المخصصة الحالية؛ مفتاح التكرار = البصمة.
  Future<RemoteVehicleImage> uploadVehicleImage(
    String vehicleId,
    Uint8List jpeg, {
    required String sha256,
  }) async {
    final path = _vehiclePath(vehicleId, 'image');
    if (jpeg.isEmpty || jpeg.length > maxVehicleImageBytes) {
      throw const HealthApiException(
        'حجم الصورة خارج الحد المسموح.',
        kind: HealthApiErrorKind.validation,
      );
    }
    final uri = _uri(path, null);
    final key = 'vehicle-image:$vehicleId:$sha256';
    final result = await _withRetry(
      () async {
        final http.Response response;
        try {
          final request = http.MultipartRequest('PUT', uri)
            ..headers.addAll(_headers(idempotencyKey: key))
            ..fields['sha256'] = sha256
            ..files.add(http.MultipartFile.fromBytes(
              'image',
              jpeg,
              filename: 'vehicle.jpg',
              contentType: http.MediaType('image', 'jpeg'),
            ));
          response = await _client
              .send(request)
              .then(http.Response.fromStream)
              .timeout(timeout);
        } on TimeoutException {
          throw const _RetryableFailure(HealthApiException(
            'انتهت مهلة رفع الصورة. أعد المحاولة لاحقاً.',
            kind: HealthApiErrorKind.timeout,
            retryable: true,
          ));
        } on Exception catch (error) {
          throw _RetryableFailure(HealthApiException(
            'تعذّر الاتصال بالخادم لرفع الصورة. ($error)',
            kind: HealthApiErrorKind.network,
            retryable: true,
          ));
        }
        return _interpret(response);
      },
      canRetry: true,
    );
    final image = RemoteVehicleImage.fromJson(result.data, vehicle: vehicleId);
    if (image == null || (image.sha256 != null && image.sha256 != sha256)) {
      throw const HealthApiException(
        'لم يؤكد الخادم حفظ الصورة نفسها.',
        kind: HealthApiErrorKind.invalidResponse,
      );
    }
    return image;
  }

  /// `DELETE health/vehicles/{v}/image` — استعادة الصورة الافتراضية.
  Future<void> deleteVehicleImage(String vehicleId) async {
    try {
      await _send('DELETE', _vehiclePath(vehicleId, 'image'));
    } on HealthApiException catch (error) {
      // لا صورة مخصصة أصلاً: الهدف متحقق.
      if (error.isResourceNotFound) return;
      rethrow;
    }
  }

  /// تنزيل صورة مخصصة. ترويسة التفويض تُرسل فقط لنفس مضيف الخادم؛ الروابط
  /// الموقّعة على مضيف آخر (تخزين سحابي) تُطلب بلا رمز. HTTPS فقط، وحجم
  /// محدود، ونوع محتوى صورة.
  Future<Uint8List> downloadVehicleImage(Uri url) async {
    if (url.scheme != 'https') {
      throw const HealthApiException(
        'رابط الصورة غير آمن.',
        kind: HealthApiErrorKind.validation,
      );
    }
    final sameHost = Uri.tryParse(baseUrl)?.host == url.host;
    final headers = <String, String>{
      'Accept': 'image/jpeg,image/png,image/webp',
      if (sameHost && (bearerToken?.trim().isNotEmpty ?? false))
        'Authorization': 'Bearer ${bearerToken!.trim()}',
    };
    final http.Response response;
    try {
      response = await _client.get(url, headers: headers).timeout(timeout);
    } on TimeoutException {
      throw const HealthApiException('انتهت مهلة تنزيل الصورة.',
          kind: HealthApiErrorKind.timeout, retryable: true);
    } on Exception catch (error) {
      throw HealthApiException('تعذّر تنزيل الصورة. ($error)',
          kind: HealthApiErrorKind.network, retryable: true);
    }
    final type = response.headers['content-type'] ?? '';
    if (response.statusCode != 200 ||
        !type.startsWith('image/') ||
        response.bodyBytes.isEmpty ||
        response.bodyBytes.length > maxVehicleImageBytes * 2) {
      throw HealthApiException(
        'تعذّر تنزيل صورة المركبة (HTTP ${response.statusCode}).',
        kind: response.statusCode == 401 || response.statusCode == 403
            ? HealthApiErrorKind.unauthorized
            : HealthApiErrorKind.invalidResponse,
        statusCode: response.statusCode,
      );
    }
    return response.bodyBytes;
  }

  // ==================================================================
  // القدرات والتقارير
  // ==================================================================

  /// `PUT health/vehicles/{v}/capabilities` (قدرات الفيرموير/ECU المكتشفة).
  Future<Map<String, dynamic>?> putCapabilities(
    String vehicleId,
    Map<String, dynamic> payload,
  ) async {
    _requirePayloadVehicle(payload, vehicleId);
    final data = await _send(
      'PUT',
      _vehiclePath(vehicleId, 'capabilities'),
      body: payload,
    );
    return _optionalMap(data);
  }

  /// `GET health/vehicles/{v}/report-data?scanIds=a,b` (نقطة نهاية اختيارية).
  Future<Map<String, dynamic>?> getReportData(
    String vehicleId, {
    List<String> scanIds = const <String>[],
  }) async {
    final ids = scanIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final data = await _send(
      'GET',
      _vehiclePath(vehicleId, 'report-data'),
      query: <String, String>{if (ids.isNotEmpty) 'scanIds': ids.join(',')},
    );
    if (data == null) return null;
    return _requireMap(data);
  }

  // ==================================================================
  // المساعد الذكي للمركبة (AI Vehicle Assistant)
  // ==================================================================
  //
  // كل المسارات تحت `health/vehicles/{v}/assistant/...` مثل بقية واجهات
  // الصحة: هوية المركبة في المسار تتيح للخادم التحقق من الملكية قبل أي
  // بحث عن محادثة، وتمنع خلط محادثات مركبتين. كل استجابة يُتحقق من أنها
  // تخص المركبة (والمحادثة) المطلوبة قبل قبولها. العقد الكامل في
  // `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md`.

  /// `POST health/vehicles/{v}/assistant/conversations`.
  Future<AssistantConversation> createAssistantConversation({
    required String vehicleId,
    required String requestId,
    required String language,
    String? title,
    String? source,
  }) async {
    final key = _requireKey(requestId, 'requestId');
    final cleanTitle = _assistantTitle(title, required: false);
    final data = await _send(
      'POST',
      _assistantPath(vehicleId, 'conversations'),
      body: <String, dynamic>{
        'requestId': key,
        'vehicleId': vehicleId.trim(),
        'language': language,
        if (cleanTitle != null) 'title': cleanTitle,
        if (source != null && source.trim().isNotEmpty) 'source': source.trim(),
      },
      idempotencyKey: key,
    );
    return _assistantConversation(data, vehicleId);
  }

  /// `GET health/vehicles/{v}/assistant/conversations?limit=&offset=&q=`
  /// (الأحدث نشاطاً أولاً). [query] بحث في العناوين/المحتوى إن دعمه الخادم.
  Future<HealthApiPage<AssistantConversation>> listAssistantConversations(
    String vehicleId, {
    int limit = 20,
    int offset = 0,
    String? query,
  }) async {
    _requirePaging(limit, offset);
    final q = query?.trim() ?? '';
    final data = await _send(
      'GET',
      _assistantPath(vehicleId, 'conversations'),
      query: <String, String>{
        'limit': '$limit',
        'offset': '$offset',
        if (q.isNotEmpty) 'q': q.length > 100 ? q.substring(0, 100) : q,
      },
    );
    final items = <AssistantConversation>[];
    for (final item in _listOf(data)) {
      items.add(_assistantConversation(item, vehicleId));
    }
    return HealthApiPage<AssistantConversation>(
      items: List<AssistantConversation>.unmodifiable(items),
      limit: limit,
      offset: offset,
      totalCount: _totalCount(data),
    );
  }

  /// `GET health/vehicles/{v}/assistant/conversations/{c}`.
  Future<AssistantConversation> getAssistantConversation(
      String vehicleId, String conversationId) async {
    final data = await _send(
      'GET',
      _assistantPath(vehicleId,
          'conversations/${Uri.encodeComponent(_requireKey(conversationId, 'conversationId'))}'),
    );
    final conversation = _assistantConversation(data, vehicleId);
    if (conversation.id != conversationId.trim()) {
      throw _assistantMismatch();
    }
    return conversation;
  }

  /// `PATCH health/vehicles/{v}/assistant/conversations/{c}` بجسم `{title}`.
  Future<AssistantConversation> renameAssistantConversation(
    String vehicleId,
    String conversationId,
    String title,
  ) async {
    final id = _requireKey(conversationId, 'conversationId');
    final data = await _send(
      'PATCH',
      _assistantPath(vehicleId, 'conversations/${Uri.encodeComponent(id)}'),
      body: <String, dynamic>{'title': _assistantTitle(title, required: true)},
      idempotent: true,
    );
    final conversation = _assistantConversation(data, vehicleId);
    if (conversation.id != id) throw _assistantMismatch();
    return conversation;
  }

  /// `DELETE health/vehicles/{v}/assistant/conversations/{c}` — حذف نهائي
  /// (الواجهة تطلب تأكيداً صريحاً قبل الاستدعاء).
  Future<void> deleteAssistantConversation(
      String vehicleId, String conversationId) async {
    final id = _requireKey(conversationId, 'conversationId');
    await _send(
      'DELETE',
      _assistantPath(vehicleId, 'conversations/${Uri.encodeComponent(id)}'),
    );
  }

  /// `GET health/vehicles/{v}/assistant/conversations/{c}/messages?limit=&offset=`
  /// (الأحدث أولاً؛ الواجهة تعكس الترتيب للعرض).
  Future<HealthApiPage<AssistantMessage>> listAssistantMessages(
    String vehicleId,
    String conversationId, {
    int limit = 50,
    int offset = 0,
  }) async {
    _requirePaging(limit, offset);
    final id = _requireKey(conversationId, 'conversationId');
    final data = await _send(
      'GET',
      _assistantPath(
          vehicleId, 'conversations/${Uri.encodeComponent(id)}/messages'),
      query: <String, String>{'limit': '$limit', 'offset': '$offset'},
    );
    final messages = <AssistantMessage>[];
    for (final item in _listOf(data)) {
      final message = AssistantMessage.fromJson(item);
      if (message == null) continue;
      messages.add(_checkAssistantMessage(message, vehicleId, id));
    }
    return HealthApiPage<AssistantMessage>(
      items: List<AssistantMessage>.unmodifiable(messages),
      limit: limit,
      offset: offset,
      totalCount: _totalCount(data),
    );
  }

  /// `POST health/vehicles/{v}/assistant/conversations/{c}/messages` بلا بث.
  ///
  /// قد يعيد الخادم الرد مكتملاً (200) أو حالة معلّقة (202) يُستعلم عنها
  /// عبر [getAssistantRequest]. `requestId` هو مفتاح التكرار: إعادة الإرسال
  /// بنفس المعرّف تعيد النتيجة نفسها ولا تنشئ رسالة مكررة.
  Future<AssistantExchange> sendAssistantMessage(
      AssistantMessageRequest request) async {
    final data = await _send(
      'POST',
      _assistantPath(request.vehicleId,
          'conversations/${Uri.encodeComponent(request.conversationId)}/messages'),
      body: request.toJson(),
      idempotencyKey: request.requestId,
      timeout: analysisTimeout,
    );
    return _checkExchange(
      AssistantExchange.fromJson(_requireMap(data),
          requestId: request.requestId),
      request.vehicleId,
      request.conversationId,
    );
  }

  /// `POST health/vehicles/{v}/assistant/conversations/{c}/messages/stream`
  /// (Server-Sent Events). إن أجاب الخادم بـ JSON عادي بدل البث تُحوَّل
  /// النتيجة إلى أحداث مكافئة؛ 404/405/501 تظهر كخطأ
  /// [HealthApiErrorKind.endpointUnavailable] ليعود المستدعي إلى
  /// [sendAssistantMessage] بنفس `requestId`.
  ///
  /// إلغاء الاشتراك يقطع الاتصال (AbortableRequest).
  Stream<AssistantStreamEvent> streamAssistantMessage(
          AssistantMessageRequest request) =>
      _assistantStream(
        _assistantPath(request.vehicleId,
            'conversations/${Uri.encodeComponent(request.conversationId)}/messages/stream'),
        request.toJson(),
        requestId: request.requestId,
        vehicleId: request.vehicleId,
        conversationId: request.conversationId,
      );

  /// `POST health/vehicles/{v}/assistant/messages/{m}/regenerate`.
  Future<AssistantExchange> regenerateAssistantMessage({
    required String vehicleId,
    required String conversationId,
    required String messageId,
    required String requestId,
    required String language,
  }) async {
    final key = _requireKey(requestId, 'requestId');
    final data = await _send(
      'POST',
      _assistantPath(vehicleId,
          'messages/${Uri.encodeComponent(_requireKey(messageId, 'messageId'))}/regenerate'),
      body: _regenerateBody(vehicleId, conversationId, key, language),
      idempotencyKey: key,
      timeout: analysisTimeout,
    );
    return _checkExchange(
        AssistantExchange.fromJson(_requireMap(data), requestId: key),
        vehicleId,
        conversationId);
  }

  /// `POST health/vehicles/{v}/assistant/messages/{m}/regenerate/stream`.
  Stream<AssistantStreamEvent> streamRegenerateAssistantMessage({
    required String vehicleId,
    required String conversationId,
    required String messageId,
    required String requestId,
    required String language,
  }) {
    final key = _requireKey(requestId, 'requestId');
    return _assistantStream(
      _assistantPath(vehicleId,
          'messages/${Uri.encodeComponent(_requireKey(messageId, 'messageId'))}/regenerate/stream'),
      _regenerateBody(vehicleId, conversationId, key, language),
      requestId: key,
      vehicleId: vehicleId,
      conversationId: conversationId,
    );
  }

  /// `POST health/vehicles/{v}/assistant/messages/{m}/feedback`.
  Future<void> submitAssistantFeedback({
    required String vehicleId,
    required String conversationId,
    required String messageId,
    required AssistantFeedbackType type,
    String? comment,
  }) async {
    final id = _requireKey(messageId, 'messageId');
    final text = sanitizeUserText(comment, maxLength: 1000);
    await _send(
      'POST',
      _assistantPath(vehicleId, 'messages/${Uri.encodeComponent(id)}/feedback'),
      body: <String, dynamic>{
        'vehicleId': vehicleId.trim(),
        'conversationId': _requireKey(conversationId, 'conversationId'),
        'messageId': id,
        'feedbackType': type.wireName,
        if (text != null) 'comment': text,
      },
      idempotencyKey:
          'fb-${_fnv1a('$vehicleId|$id|${type.wireName}|${text ?? ''}')}',
    );
  }

  /// `GET health/vehicles/{v}/assistant/suggestions?language=&source=&conversationId=`.
  Future<List<AssistantSuggestion>> getAssistantSuggestions(
    String vehicleId, {
    required String language,
    String? source,
    String? conversationId,
  }) async {
    final data = await _send(
      'GET',
      _assistantPath(vehicleId, 'suggestions'),
      query: <String, String>{
        'language': language,
        if (source != null && source.isNotEmpty) 'source': source,
        if (conversationId != null && conversationId.isNotEmpty)
          'conversationId': conversationId,
      },
    );
    List<dynamic>? raw;
    if (data is List) {
      raw = data;
    } else if (data is Map) {
      final nested =
          data['suggestions'] ?? data['results'] ?? data['items'] ?? data['questions'];
      if (nested is List) raw = nested;
    }
    if (raw == null) {
      throw const HealthApiException(
        'استجابة الخادم لا تحتوي قائمة اقتراحات صالحة.',
        kind: HealthApiErrorKind.invalidResponse,
      );
    }
    return List<AssistantSuggestion>.unmodifiable(<AssistantSuggestion>[
      for (final item in raw)
        if (AssistantSuggestion.fromJson(item) case final AssistantSuggestion s)
          s,
    ]);
  }

  /// `GET health/vehicles/{v}/assistant/requests/{requestId}`.
  Future<AssistantRequestStatus> getAssistantRequest(
      String vehicleId, String requestId) async {
    final key = _requireKey(requestId, 'requestId');
    final data = await _send(
      'GET',
      _assistantPath(vehicleId, 'requests/${Uri.encodeComponent(key)}'),
    );
    final status = AssistantRequestStatus.fromJson(_requireMap(data),
        requestId: key);
    if (status.requestId != key) throw _assistantMismatch();
    final message = status.message;
    if (message != null) _checkAssistantMessage(message, vehicleId, null);
    return status;
  }

  /// `POST health/vehicles/{v}/assistant/requests/{requestId}/cancel`.
  /// null إن لم يُعد الخادم حالة (`data: null`).
  Future<AssistantRequestStatus?> cancelAssistantRequest(
      String vehicleId, String requestId) async {
    final key = _requireKey(requestId, 'requestId');
    final data = await _send(
      'POST',
      _assistantPath(vehicleId, 'requests/${Uri.encodeComponent(key)}/cancel'),
      body: <String, dynamic>{'requestId': key},
      idempotent: true,
    );
    if (data == null) return null;
    return AssistantRequestStatus.fromJson(_requireMap(data), requestId: key);
  }

  // ------------------------------------------------- assistant helpers

  String _assistantPath(String vehicleId, String suffix) {
    // HTTPS إلزامي لكل حركة المساعد (§17).
    if (!Uri.parse(baseUrl).isScheme('https')) {
      throw const HealthApiException(
        'الاتصال بالمساعد الذكي يتطلب عنوان خادم HTTPS.',
        kind: HealthApiErrorKind.validation,
        code: 'HTTPS_REQUIRED',
      );
    }
    // محادثات الأسطول بنفس العقد تحت `fleets/{id}`؛ الخادم يتحقق من العضوية
    // ومن السيارات المسموحة قبل جمع أي سياق.
    final scope = vehicleId.trim();
    if (scope.startsWith('fleet:') && scope.length > 'fleet:'.length) {
      return 'fleets/${Uri.encodeComponent(scope.substring(6))}'
          '/assistant/$suffix';
    }
    return _vehiclePath(vehicleId, 'assistant/$suffix');
  }

  static Map<String, dynamic> _regenerateBody(String vehicleId,
          String conversationId, String requestId, String language) =>
      <String, dynamic>{
        'vehicleId': vehicleId.trim(),
        'conversationId': _requireKey(conversationId, 'conversationId'),
        'requestId': requestId,
        'language': language,
      };

  static HealthApiException _assistantMismatch() => const HealthApiException(
        'رد الخادم يخص مركبة أو محادثة أخرى — تم تجاهله.',
        kind: HealthApiErrorKind.invalidResponse,
        code: 'CONTEXT_MISMATCH',
      );

  static AssistantConversation _assistantConversation(
      dynamic data, String vehicleId) {
    final conversation = AssistantConversation.fromJson(_requireMap(data));
    if (conversation == null) {
      throw const HealthApiException(
        'استجابة الخادم لا تحتوي محادثة صالحة.',
        kind: HealthApiErrorKind.invalidResponse,
      );
    }
    if (conversation.vehicleId != vehicleId.trim()) throw _assistantMismatch();
    return conversation;
  }

  static AssistantMessage _checkAssistantMessage(
      AssistantMessage message, String vehicleId, String? conversationId) {
    if (message.vehicleId != vehicleId.trim() ||
        (conversationId != null && message.conversationId != conversationId)) {
      throw _assistantMismatch();
    }
    return message;
  }

  static AssistantExchange _checkExchange(
      AssistantExchange exchange, String vehicleId, String conversationId) {
    if (exchange.conversationId != null &&
        exchange.conversationId != conversationId) {
      throw _assistantMismatch();
    }
    final user = exchange.userMessage;
    final assistant = exchange.assistantMessage;
    if (user != null) _checkAssistantMessage(user, vehicleId, conversationId);
    if (assistant != null) {
      _checkAssistantMessage(assistant, vehicleId, conversationId);
    }
    return exchange;
  }

  static String? _assistantTitle(String? raw, {required bool required}) {
    final text = sanitizeUserText(raw, maxLength: 120);
    if (text == null && required) {
      throw const HealthApiException(
        'عنوان المحادثة مطلوب (حتى 120 حرفاً).',
        kind: HealthApiErrorKind.validation,
      );
    }
    return text;
  }

  /// نص من المستخدم: حذف محارف التحكم، دمج المسافات الطويلة، وحد أقصى.
  static String? sanitizeUserText(String? raw, {required int maxLength}) {
    if (raw == null) return null;
    final text = raw
        .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'), '')
        .trim();
    if (text.isEmpty) return null;
    return text.length > maxLength ? text.substring(0, maxLength) : text;
  }

  /// قارئ Server-Sent Events لطلب POST واحد. لا يعيد المحاولة: البث لا
  /// يُعاد تشغيله؛ الاسترداد (استعلام حالة الطلب ثم الإرسال بلا بث بنفس
  /// `requestId`) مسؤولية المستدعي.
  Stream<AssistantStreamEvent> _assistantStream(
    String path,
    Map<String, dynamic> body, {
    required String requestId,
    required String vehicleId,
    required String conversationId,
  }) {
    final uri = _uri(path, null);
    final abort = Completer<void>();
    StreamSubscription<String>? lines;
    late final StreamController<AssistantStreamEvent> out;

    void finish([Object? error]) {
      if (out.isClosed) return;
      if (error != null) out.addError(error);
      out.close();
      if (!abort.isCompleted) abort.complete();
      unawaited(lines?.cancel());
    }

    bool accept(AssistantStreamEvent event) {
      final id = event.requestId;
      if (id != null && id != requestId) return false; // حدث لطلب آخر
      try {
        final message = event.message;
        if (message != null) {
          _checkAssistantMessage(message, vehicleId, conversationId);
        }
        final user = event.userMessage;
        if (user != null) _checkAssistantMessage(user, vehicleId, conversationId);
        if (event.conversationId != null &&
            event.conversationId != conversationId) {
          throw _assistantMismatch();
        }
      } on HealthApiException catch (error) {
        finish(error);
        return false;
      }
      return true;
    }

    Future<void> start() async {
      final http.StreamedResponse response;
      try {
        final request =
            http.AbortableRequest('POST', uri, abortTrigger: abort.future)
              ..headers.addAll(
                  _headers(idempotencyKey: requestId, hasBody: true))
              ..headers['Accept'] = 'text/event-stream'
              ..bodyBytes = utf8.encode(jsonEncode(body));
        response =
            await _client.send(request).timeout(assistantFirstByteTimeout);
      } on TimeoutException {
        finish(const HealthApiException(
          'لم يبدأ الخادم الرد في الوقت المحدد.',
          kind: HealthApiErrorKind.timeout,
          retryable: true,
        ));
        return;
      } on http.RequestAbortedException {
        finish();
        return;
      } on Exception catch (error) {
        finish(HealthApiException(
          'تعذّر الاتصال بالخادم. تحقق من الإنترنت وأعد المحاولة. ($error)',
          kind: HealthApiErrorKind.network,
          retryable: true,
        ));
        return;
      }
      if (out.isClosed) return;

      final contentType =
          (response.headers['content-type'] ?? '').toLowerCase();
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          !contentType.contains('text/event-stream')) {
        // خطأ، أو خادم أجاب بـ JSON عادي (لا يدعم البث لهذا الطلب).
        try {
          final full =
              await http.Response.fromStream(response).timeout(analysisTimeout);
          final data = _interpret(full).data;
          final exchange = _checkExchange(
              AssistantExchange.fromJson(_requireMap(data),
                  requestId: requestId),
              vehicleId,
              conversationId);
          if (out.isClosed) return;
          out.add(AssistantStreamEvent(
            type: AssistantStreamEventType.ack,
            requestId: exchange.requestId,
            conversationId: conversationId,
            userMessage: exchange.userMessage,
            userMessageId: exchange.userMessage?.id,
            assistantMessageId: exchange.assistantMessage?.id,
          ));
          final assistant = exchange.assistantMessage;
          if (assistant != null &&
              assistant.status == AssistantMessageStatus.completed) {
            out.add(AssistantStreamEvent(
                type: AssistantStreamEventType.message,
                requestId: exchange.requestId,
                message: assistant));
          } else {
            out.add(AssistantStreamEvent(
                type: AssistantStreamEventType.status,
                requestId: exchange.requestId,
                stage: exchange.status.name));
          }
          out.add(AssistantStreamEvent(
              type: AssistantStreamEventType.done,
              requestId: exchange.requestId));
          finish();
        } on _RetryableFailure catch (failure) {
          finish(failure.exception);
        } on HealthApiException catch (error) {
          finish(error);
        } on TimeoutException {
          finish(const HealthApiException(
            'انتهت مهلة انتظار رد الخادم.',
            kind: HealthApiErrorKind.timeout,
            retryable: true,
          ));
        } on Exception catch (error) {
          finish(HealthApiException(
            'انقطع الاتصال أثناء استلام الرد. ($error)',
            kind: HealthApiErrorKind.network,
            retryable: true,
          ));
        }
        return;
      }

      String? eventName;
      final data = StringBuffer();
      var hasData = false;
      var terminal = false;

      void dispatch() {
        if (!hasData && eventName == null) return;
        final name = eventName ?? 'message';
        final text = data.toString();
        eventName = null;
        data.clear();
        hasData = false;
        Object? decoded;
        if (text.isNotEmpty) {
          try {
            decoded = jsonDecode(text);
          } on FormatException {
            finish(const HealthApiException(
              'حدث بث غير صالح من الخادم.',
              kind: HealthApiErrorKind.invalidResponse,
              code: 'INVALID_STREAM_EVENT',
            ));
            return;
          }
        }
        final event = AssistantStreamEvent.parse(name, decoded);
        if (event == null || !accept(event) || out.isClosed) return;
        out.add(event);
        if (event.type == AssistantStreamEventType.done ||
            event.type == AssistantStreamEventType.error) {
          terminal = true;
          finish();
        }
      }

      lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(assistantIdleTimeout)
          .listen(
        (line) {
          if (line.isEmpty) {
            dispatch();
            return;
          }
          if (line.startsWith(':')) return; // نبضة إبقاء الاتصال
          final colon = line.indexOf(':');
          final field = colon < 0 ? line : line.substring(0, colon);
          var value = colon < 0 ? '' : line.substring(colon + 1);
          if (value.startsWith(' ')) value = value.substring(1);
          if (field == 'event') {
            eventName = value.trim();
          } else if (field == 'data') {
            if (hasData) data.write('\n');
            data.write(value);
            hasData = true;
          }
        },
        onError: (Object error) {
          if (out.isClosed) return;
          finish(error is TimeoutException
              ? const HealthApiException(
                  'توقف الخادم عن الإرسال أثناء الرد.',
                  kind: HealthApiErrorKind.timeout,
                  code: 'STREAM_IDLE_TIMEOUT',
                  retryable: true,
                )
              : HealthApiException(
                  'انقطع البث أثناء استلام الرد. ($error)',
                  kind: HealthApiErrorKind.network,
                  code: 'STREAM_INTERRUPTED',
                  retryable: true,
                ));
        },
        onDone: () {
          dispatch();
          if (terminal || out.isClosed) return;
          finish(const HealthApiException(
            'انتهى البث قبل اكتمال الرد.',
            kind: HealthApiErrorKind.network,
            code: 'STREAM_INCOMPLETE',
            retryable: true,
          ));
        },
        cancelOnError: true,
      );
    }

    out = StreamController<AssistantStreamEvent>(
      onListen: () => unawaited(start()),
      onCancel: () async {
        if (!abort.isCompleted) abort.complete();
        await lines?.cancel();
      },
    );
    return out.stream;
  }

  // ==================================================================
  // نواة الطلبات
  // ==================================================================

  String _vehiclePath(String vehicleId, String suffix) {
    final id = vehicleId.trim();
    if (!id.startsWith('vehicle:') || id.length <= 'vehicle:'.length) {
      throw const HealthApiException(
        'هذه المركبة غير مسجّلة على الخادم بعد — اختر مركبة مسجّلة.',
        kind: HealthApiErrorKind.validation,
      );
    }
    return 'health/vehicles/${Uri.encodeComponent(id)}/$suffix';
  }

  // ---- المرآب الافتراضي (3D_VIRTUAL_GARAGE_BACKEND_REQUIREMENTS.md) ----
  //
  // النقطتان غير موجودتين على الخادم الحالي، ولا تُستدعيان إلا بعد تفعيل
  // GARAGE_MODEL_API (انظر GarageModelRemote).

  /// وصف المركبة للمطابقة فقط: بلا VIN ولا معرّف مركبة ولا مستخدم.
  static Map<String, String> _garageQuery(GarageVehicleQuery query) => {
        if (query.make != null) 'make': query.make!,
        if (query.model != null) 'model': query.model!,
        if (query.year != null) 'year': '${query.year}',
        if (query.generationId != null) 'generationId': query.generationId!,
        if (query.trim != null) 'trim': query.trim!,
        if (query.bodyType != null) 'bodyType': query.bodyType!.code,
        if (query.market != null) 'market': query.market!,
      };

  Future<List<Object?>> fetchGarageModels(GarageVehicleQuery query) async =>
      garageModelsIn(await fetchGarageCatalog(query)) ?? const [];

  /// رد الفهرس كما وصل (`data`)، لنافذة «عرض سياراتي» التي تشرح شكله.
  Future<dynamic> fetchGarageCatalog(GarageVehicleQuery query) =>
      _send('GET', 'garage/models/', query: _garageQuery(query));

  /// قائمة السجلات في رد الفهرس، أو null إن لم يكن الرد بشكل مفهوم:
  /// `data.models` كما في الوثيقة، أو قائمة مباشرة، أو `items`/`results`.
  static List<Object?>? garageModelsIn(Object? data) {
    final models = data is List
        ? data
        : data is Map
            ? data['models'] ?? data['items'] ?? data['results']
            : null;
    return models is List ? models : null;
  }

  Future<void> requestGarageModel(GarageVehicleQuery query) async {
    final body = _garageQuery(query);
    await _send('POST', 'garage/model-requests/',
        body: body, idempotencyKey: 'garage-${_fnv1a(jsonEncode(body))}');
  }

  // ---- الحسابات والأسطول ----

  /// طلب عام على الغلاف والأخطاء وإعادة المحاولة نفسها. تستخدمه `AuthApi`
  /// و`FleetApi` حتى لا يتكرر عميل HTTP. [path] نسبي إلى `/api`.
  ///
  /// كلمات المرور والرموز لا تُرسل إلا عبر HTTPS.
  Future<dynamic> request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    String? idempotencyKey,
    Duration? timeout,
    bool? idempotent,
  }) {
    if (!Uri.parse(baseUrl).isScheme('https')) {
      throw const HealthApiException(
        'الحسابات والأسطول تتطلب عنوان خادم HTTPS.',
        kind: HealthApiErrorKind.validation,
        code: 'HTTPS_REQUIRED',
      );
    }
    return _send(method, path,
        query: query,
        body: body,
        idempotencyKey: idempotencyKey,
        timeout: timeout,
        idempotent: idempotent);
  }

  /// مساعدات القراءة المتسامحة نفسها، لعملاء [request].
  static List<Map<String, dynamic>> listOf(dynamic data) => _listOf(data);
  static Map<String, dynamic> mapOf(dynamic data) => _requireMap(data);
  static int? totalCount(dynamic data) => _totalCount(data);

  Uri _uri(String path, Map<String, String>? query) {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final uri = Uri.parse('$base/$path');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query);
  }

  Map<String, String> _headers({String? idempotencyKey, bool hasBody = false}) {
    final token = bearerToken?.trim();
    return <String, String>{
      'Accept': 'application/json',
      if (hasBody) 'Content-Type': 'application/json; charset=utf-8',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
    };
  }

  /// يرسل الطلب ويعيد `data` من الغلاف بعد التحقق منه.
  ///
  /// - إعادة المحاولة فقط إن كان الطلب idempotent (GET/PUT/DELETE أو
  ///   [idempotent]) أو حمل [idempotencyKey]، وفقط لأخطاء الشبكة/المهلة/
  ///   5xx/429.
  /// - الطلبات المتطابقة (الطريقة + العنوان + مفتاح التكرار أو الجسم)
  ///   الجارية في الوقت نفسه تتشارك Future واحداً.
  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    String? idempotencyKey,
    Duration? timeout,
    bool? idempotent,
  }) async {
    final uri = _uri(path, query);
    String? encoded;
    if (body != null) {
      try {
        encoded = jsonEncode(body);
      } catch (_) {
        throw const HealthApiException(
          'تعذّر ترميز البيانات المرسلة إلى الخادم.',
          kind: HealthApiErrorKind.validation,
        );
      }
    }
    final canRetry = idempotencyKey != null ||
        (idempotent ??
            (method == 'GET' || method == 'PUT' || method == 'DELETE'));
    final dedupeKey = '$method $uri '
        '${idempotencyKey ?? (encoded == null ? '' : '#${_fnv1a(encoded)}')}';

    final existing = _inFlight[dedupeKey];
    if (existing != null) return (await existing).data;

    final future = _withRetry(
      () => _attempt(method, uri, encoded, idempotencyKey,
          timeout ?? this.timeout),
      canRetry: canRetry,
    );
    _inFlight[dedupeKey] = future;
    try {
      return (await future).data;
    } finally {
      if (identical(_inFlight[dedupeKey], future)) {
        _inFlight.remove(dedupeKey);
      }
    }
  }

  Future<_ApiResult> _withRetry(
    Future<_ApiResult> Function() attempt, {
    required bool canRetry,
  }) async {
    var retries = 0;
    while (true) {
      try {
        return await attempt();
      } on _RetryableFailure catch (failure) {
        if (!canRetry || retries >= maxRetries) throw failure.exception;
        final backoff = Duration(seconds: 1 << retries);
        final hinted = failure.retryAfter;
        // حد يومي مثلاً: الإعادة بعد ثوانٍ مرفوضة حتماً.
        if (hinted != null && hinted > const Duration(minutes: 10)) {
          throw failure.exception;
        }
        final wait = hinted != null && hinted > backoff
            ? (hinted > maxRetryAfter ? maxRetryAfter : hinted)
            : backoff;
        retries++;
        await _sleep(wait);
      }
    }
  }

  Future<_ApiResult> _attempt(
    String method,
    Uri uri,
    String? body,
    String? idempotencyKey,
    Duration timeout,
  ) async {
    final http.Response response;
    try {
      final request = http.Request(method, uri)
        ..headers.addAll(_headers(
          idempotencyKey: idempotencyKey,
          hasBody: body != null,
        ));
      if (body != null) request.bodyBytes = utf8.encode(body);
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on TimeoutException {
      throw const _RetryableFailure(HealthApiException(
        'انتهت مهلة الاتصال بالخادم. أعد المحاولة لاحقاً.',
        kind: HealthApiErrorKind.timeout,
        retryable: true,
      ));
    } on Exception catch (error) {
      // ClientException وأخطاء المقبس/TLS: لا اتصال فعلي بالخادم.
      throw _RetryableFailure(HealthApiException(
        'تعذّر الاتصال بالخادم. تحقق من الإنترنت وأعد المحاولة. ($error)',
        kind: HealthApiErrorKind.network,
        retryable: true,
      ));
    }
    return _interpret(response);
  }

  _ApiResult _interpret(http.Response response) {
    final status = response.statusCode;
    final text = utf8.decode(response.bodyBytes, allowMalformed: true).trim();
    dynamic decoded;
    var jsonValid = false;
    if (text.isNotEmpty) {
      try {
        decoded = jsonDecode(text);
        jsonValid = true;
      } on FormatException {
        decoded = null;
      }
    }

    if (status >= 200 && status < 300) {
      if (status == 204 && text.isEmpty) return const _ApiResult(null);
      if (!jsonValid ||
          decoded is! Map ||
          decoded['status'] != true ||
          !decoded.containsKey('data')) {
        if (decoded is Map && decoded['status'] == false) {
          final messages = _serverMessages(decoded);
          throw HealthApiException(
            messages.isEmpty
                ? 'رفض الخادم الطلب.'
                : messages.join('، '),
            kind: HealthApiErrorKind.validation,
            statusCode: status,
            code: _serverCode(decoded),
            serverMessages: messages,
          );
        }
        throw HealthApiException(
          'استجابة الخادم لا تؤكد نجاح الطلب (HTTP $status).',
          kind: HealthApiErrorKind.invalidResponse,
          statusCode: status,
        );
      }
      return _ApiResult(decoded['data']);
    }

    final messages = _serverMessages(decoded);
    final code = _serverCode(decoded);
    final serverText = messages.isEmpty ? null : messages.join('، ');
    final fields = _fieldErrors(decoded);
    final details = decoded is Map && decoded['data'] is Map
        ? Map<String, dynamic>.from(decoded['data'] as Map)
        : const <String, dynamic>{};
    final retryAfter = _retryAfter(response.headers['retry-after']);

    if (status == 404 || status == 405 || status == 501) {
      throw HealthApiException(
        status == 404 && code != null && serverText != null
            ? serverText
            : 'هذه الميزة غير متاحة على الخادم بعد (HTTP $status).',
        kind: HealthApiErrorKind.endpointUnavailable,
        statusCode: status,
        code: code,
        serverMessages: messages,
      );
    }
    if (status == 401 || status == 403) {
      throw HealthApiException(
        serverText ??
            'غير مصرّح: يلزم تسجيل الدخول أو لا تملك صلاحية على هذه المركبة.',
        kind: HealthApiErrorKind.unauthorized,
        statusCode: status,
        code: code,
        serverMessages: messages,
        fieldErrors: fields,
        details: details,
      );
    }
    if (status == 408) {
      throw _RetryableFailure(HealthApiException(
        'انتهت مهلة الطلب لدى الخادم. أعد المحاولة لاحقاً.',
        kind: HealthApiErrorKind.timeout,
        statusCode: status,
        retryable: true,
      ));
    }
    if (status == 429 || status >= 500) {
      throw _RetryableFailure(
        HealthApiException(
          status == 429
              ? 'تجاوزت حد الطلبات المسموح على الخادم. أعد المحاولة لاحقاً.'
              : 'خطأ في الخادم (HTTP $status). أعد المحاولة لاحقاً.',
          kind: HealthApiErrorKind.server,
          statusCode: status,
          retryable: true,
          code: code,
          serverMessages: messages,
          retryAfter: retryAfter,
          details: details,
        ),
        retryAfter: retryAfter,
      );
    }
    throw HealthApiException(
      serverText ?? 'رفض الخادم البيانات المرسلة (HTTP $status).',
      kind: HealthApiErrorKind.validation,
      statusCode: status,
      code: code,
      serverMessages: messages,
      fieldErrors: fields,
      details: details,
    );
  }

  static Map<String, String> _fieldErrors(dynamic decoded) {
    final messages = decoded is Map ? decoded['messages'] : null;
    if (messages is! List) return const <String, String>{};
    final result = <String, String>{};
    for (final item in messages) {
      if (item is! Map || item['field'] == null) continue;
      final text = '${item['code'] ?? item['message'] ?? ''}'.trim();
      if (text.isNotEmpty) result.putIfAbsent('${item['field']}', () => text);
    }
    return result;
  }

  static List<String> _serverMessages(dynamic decoded) {
    if (decoded is! Map) return const <String>[];
    final result = <String>[];
    void add(Object? value) {
      final text = value?.toString().trim();
      if (text != null && text.isNotEmpty && !result.contains(text)) {
        result.add(text);
      }
    }

    final messages = decoded['messages'];
    if (messages is List) {
      for (final item in messages) {
        add(item is Map ? (item['message'] ?? item['msg']) : item);
      }
    }
    if (result.isEmpty) add(decoded['message'] ?? decoded['error']);
    return List<String>.unmodifiable(result);
  }

  static String? _serverCode(dynamic decoded) {
    if (decoded is! Map) return null;
    final messages = decoded['messages'];
    if (messages is List) {
      for (final item in messages) {
        if (item is Map && item['code'] != null) {
          final code = '${item['code']}'.trim();
          if (code.isNotEmpty) return code;
        }
      }
    }
    final code = decoded['code']?.toString().trim();
    return code == null || code.isEmpty ? null : code;
  }

  static Duration? _retryAfter(String? header) {
    final seconds = int.tryParse(header?.trim() ?? '');
    if (seconds == null || seconds < 0) return null;
    return Duration(seconds: seconds);
  }

  // ------------------------------------------------------------ helpers

  static String _requireKey(Object? raw, String field) {
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty) {
      throw HealthApiException(
        'الحقل $field مطلوب لإرسال الطلب.',
        kind: HealthApiErrorKind.validation,
      );
    }
    return text;
  }

  static void _requirePayloadVehicle(
      Map<String, dynamic> payload, String vehicleId) {
    final raw = payload['vehicleId'] ?? payload['vehicle_id'];
    if (raw != null && '$raw' != vehicleId.trim()) {
      throw const HealthApiException(
        'هوية المركبة في البيانات لا تطابق المركبة المختارة.',
        kind: HealthApiErrorKind.validation,
      );
    }
  }

  static void _requirePaging(int limit, int offset) {
    if (limit < 1 || limit > 500 || offset < 0) {
      throw const HealthApiException(
        'معاملات الترقيم غير صالحة.',
        kind: HealthApiErrorKind.validation,
      );
    }
  }

  static Map<String, dynamic> _requireMap(dynamic data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const HealthApiException(
      'استجابة الخادم لا تحتوي الكائن المتوقع.',
      kind: HealthApiErrorKind.invalidResponse,
    );
  }

  static Map<String, dynamic>? _optionalMap(dynamic data) =>
      data is Map ? Map<String, dynamic>.from(data) : null;

  /// يقبل مصفوفة عارية أو `{results|items|records: [...]}`؛ يتجاهل العناصر
  /// غير الكائنية.
  static List<Map<String, dynamic>> _listOf(dynamic data) {
    List<dynamic>? list;
    if (data is List) {
      list = data;
    } else if (data is Map) {
      final nested = data['results'] ?? data['items'] ?? data['records'];
      if (nested is List) list = nested;
    }
    if (list == null) {
      throw const HealthApiException(
        'استجابة الخادم لا تحتوي قائمة صالحة.',
        kind: HealthApiErrorKind.invalidResponse,
      );
    }
    return List<Map<String, dynamic>>.unmodifiable(<Map<String, dynamic>>[
      for (final item in list)
        if (item is Map) Map<String, dynamic>.from(item),
    ]);
  }

  static int? _totalCount(dynamic data) {
    if (data is! Map) return null;
    final raw = data['totalCount'] ?? data['total_count'] ?? data['total'];
    if (raw is num && raw >= 0) return raw.toInt();
    if (raw is String) return int.tryParse(raw);
    return null;
  }

  /// FNV-1a 32-bit — ثابت عبر التشغيلات والمنصات (بإزاحات بدل الضرب حتى
  /// يبقى صحيحاً على الويب أيضاً).
  static String _fnv1a(String input) {
    var hash = 0x811c9dc5;
    for (final unit in utf8.encode(input)) {
      hash ^= unit;
      hash = (hash +
              (hash << 1) +
              (hash << 4) +
              (hash << 7) +
              (hash << 8) +
              (hash << 24)) &
          0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}

class _ApiResult {
  const _ApiResult(this.data);
  final dynamic data;
}

class _RetryableFailure implements Exception {
  const _RetryableFailure(this.exception, {this.retryAfter});
  final HealthApiException exception;
  final Duration? retryAfter;
}
