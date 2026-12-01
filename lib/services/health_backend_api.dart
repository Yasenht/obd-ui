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

import 'package:http/http.dart' as http;

import '../data/remote_health_repository.dart';
import '../models/backend_analysis.dart';
import '../models/baseline.dart';
import '../models/odometer.dart';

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

  bool get isEndpointUnavailable =>
      kind == HealthApiErrorKind.endpointUnavailable;

  /// المسار موجود لكن المورد غير موجود (404 مع `code: NOT_FOUND`).
  bool get isResourceNotFound => statusCode == 404 && code == 'NOT_FOUND';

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

  /// `GET health/vehicles/{v}/trips?limit=&offset=` — عناصر خام بصيغة
  /// حمولة الإرسال (snake_case).
  Future<HealthApiPage<Map<String, dynamic>>> listTrips(
    String vehicleId, {
    int limit = 20,
    int offset = 0,
  }) async {
    _requirePaging(limit, offset);
    final data = await _send(
      'GET',
      _vehiclePath(vehicleId, 'trips'),
      query: <String, String>{'limit': '$limit', 'offset': '$offset'},
    );
    return HealthApiPage<Map<String, dynamic>>(
      items: _listOf(data),
      limit: limit,
      offset: offset,
      totalCount: _totalCount(data),
    );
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

    if (status == 404 || status == 405 || status == 501) {
      throw HealthApiException(
        status == 404 && code == 'NOT_FOUND' && serverText != null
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
        ),
        retryAfter: _retryAfter(response.headers['retry-after']),
      );
    }
    throw HealthApiException(
      serverText ?? 'رفض الخادم البيانات المرسلة (HTTP $status).',
      kind: HealthApiErrorKind.validation,
      statusCode: status,
      code: code,
      serverMessages: messages,
    );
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
