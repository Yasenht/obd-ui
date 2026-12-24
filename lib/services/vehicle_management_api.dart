import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/vehicle_management.dart';

/// خطأ موحّد من واجهة إدارة المركبات.
///
/// يحمل [statusCode] إن كان الخطأ قادماً من الخادم، و[isConflict]
/// مفيد لتمييز VIN مكرر (409) عن بقية الأخطاء.
class VehicleApiException implements Exception {
  const VehicleApiException(
    this.message, {
    this.statusCode,
    this.messages = const <String>[],
    this.code,
  });

  final String message;
  final int? statusCode;
  final List<String> messages;

  /// رمز الخطأ الأول إن أرسله الخادم.
  final String? code;

  bool get isConflict => statusCode == 409;
  bool get isNotFound => statusCode == 404;
  bool get isValidationError => statusCode == 400;

  @override
  String toString() => message;
}

/// عقد خدمة إدارة المركبات — قابل للتنفيذ عبر HTTP أو عبر بديل
/// وهمي في الاختبارات، دون ربط الواجهة بتفاصيل الشبكة.
abstract interface class VehicleManagementApi {
  /// `POST /api/vehicles/`
  Future<Vehicle> registerVehicle({
    required String vin,
    required String vehicleName,
    String? make,
    String? model,
    int? year,
  });

  /// `GET /api/vehicles/search/`
  Future<PagedResult<Vehicle>> searchVehicles(VehicleSearchQuery query);

  /// `POST /api/vehicles/:id/telemetry/`
  Future<VehicleTelemetry> storeTelemetry(
    String vehicleId, {
    required double speed,
    required double batteryVoltage,
    DateTime? recordedAt,
  });

  /// `GET /api/vehicles/:id/telemetry/`
  Future<PagedResult<VehicleTelemetry>> getTelemetry(
    String vehicleId, {
    VehicleTelemetryQuery query = const VehicleTelemetryQuery(),
  });

  /// `GET /api/vehicles/:id/` — المركبة مع أحدث قراءة تليمترية.
  Future<VehicleWithLatestTelemetry> getVehicle(String vehicleId);
}

/// مزامنة المواصفات الموسّعة للمركبة (الجيل، المحرك، الوقود...).
///
/// واجهة منفصلة عن [VehicleManagementApi] حتى لا يتغير العقد القائم: نقطة
/// النهاية `PUT /api/vehicles/:id/specs/` مقترحة في
/// VEHICLE_CATALOG_BACKEND_REQUIREMENTS.md، وما دامت غير منشورة يعيد الخادم
/// 404 فتبقى المواصفات محلية ويعيد صندوق الإرسال المحاولة لاحقاً.
abstract interface class VehicleSpecsRemote {
  /// `PUT /api/vehicles/:id/specs/` — استبدال كامل ومتكرر بأمان.
  Future<void> updateVehicleSpecs(
      String vehicleId, Map<String, dynamic> specs);
}

/// حذف مركبة وعرض مركبات الحساب (TASK-009).
///
/// واجهة منفصلة للسبب نفسه: المساران غير منشورين على كل خادم بعد.
abstract interface class VehicleDeletionRemote {
  /// `DELETE /api/vehicles/:id/` — نهائي، لمالك المركبة وحده.
  Future<void> deleteVehicle(String vehicleId);

  /// `GET /api/vehicles/?owned=true` — مركبات الحساب نفسه بلا كلمة بحث.
  Future<PagedResult<Vehicle>> ownedVehicles({int offset, int limit});
}

/// تنفيذ [VehicleManagementApi] فوق REST API الخاص بالباك إند.
class HttpVehicleManagementApi
    implements VehicleManagementApi, VehicleSpecsRemote, VehicleDeletionRemote {
  HttpVehicleManagementApi({
    this.baseUrl = 'https://backend-obd.onrender.com/api',
    // أطول من استيقاظ الخادم النائم (نحو 37 ثانية): لا إعادة محاولة هنا، فمهلة
    // أقصر تعني خطأً أمام المستخدم والخادم يكاد يجيب.
    this.timeout = const Duration(seconds: 60),
    http.Client? client,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final String baseUrl;
  final Duration timeout;
  final http.Client _client;
  final bool _ownsClient;

  static const Map<String, String> _headers = {
    'Content-Type': 'application/json; charset=utf-8',
    'Accept': 'application/json',
  };

  /// إغلاق عميل HTTP إن كان مملوكاً لهذه الخدمة.
  void close() {
    if (_ownsClient) _client.close();
  }

  @override
  Future<Vehicle> registerVehicle({
    required String vin,
    required String vehicleName,
    String? make,
    String? model,
    int? year,
  }) async {
    final normalizedVin = VehicleVin.normalize(vin);
    final normalizedName = vehicleName.trim();

    if (!VehicleVin.isValid(normalizedVin)) {
      throw const VehicleApiException(
        'رقم الهيكل VIN يجب أن يكون 17 محرفاً أبجدياً رقمياً '
        '(بدون I أو O أو Q).',
        statusCode: 400,
      );
    }
    if (normalizedName.isEmpty) {
      throw const VehicleApiException(
        'اسم المركبة مطلوب.',
        statusCode: 400,
      );
    }

    final data = await _post(
      _uri('vehicles/'),
      <String, dynamic>{
        'vin': normalizedVin,
        'vehicle_name': normalizedName,
        if (make != null) 'make': make.trim(),
        if (model != null) 'model': model.trim(),
        if (year != null) 'year': year,
      },
    );
    return Vehicle.fromJson(data);
  }

  @override
  Future<PagedResult<Vehicle>> searchVehicles(VehicleSearchQuery query) async {
    if (!query.hasSearchTerm) {
      throw const VehicleApiException(
        'يجب تحديد كلمة بحث أو رقم هيكل أو اسم مركبة.',
        statusCode: 400,
      );
    }

    final data = await _get(
      _uri('vehicles/search/', query.toQueryParameters()),
    );
    return PagedResult<Vehicle>.fromJson(data, Vehicle.fromJson);
  }

  @override
  Future<VehicleTelemetry> storeTelemetry(
    String vehicleId, {
    required double speed,
    required double batteryVoltage,
    DateTime? recordedAt,
  }) async {
    _requireVehicleId(vehicleId);

    if (!speed.isFinite || !batteryVoltage.isFinite) {
      throw const VehicleApiException(
        'قيم التليمترية يجب أن تكون أرقاماً صالحة.',
        statusCode: 400,
      );
    }

    final data = await _post(
      _uri('vehicles/${Uri.encodeComponent(vehicleId)}/telemetry/'),
      <String, dynamic>{
        'speed': speed,
        'batteryVoltage': batteryVoltage,
        if (recordedAt != null)
          'recordedAt': recordedAt.toUtc().toIso8601String(),
      },
    );
    return VehicleTelemetry.fromJson(data);
  }

  @override
  Future<PagedResult<VehicleTelemetry>> getTelemetry(
    String vehicleId, {
    VehicleTelemetryQuery query = const VehicleTelemetryQuery(),
  }) async {
    _requireVehicleId(vehicleId);

    final data = await _get(
      _uri(
        'vehicles/${Uri.encodeComponent(vehicleId)}/telemetry/',
        query.toQueryParameters(),
      ),
    );
    return PagedResult<VehicleTelemetry>.fromJson(
      data,
      VehicleTelemetry.fromJson,
    );
  }

  @override
  Future<VehicleWithLatestTelemetry> getVehicle(String vehicleId) async {
    _requireVehicleId(vehicleId);

    final data = await _get(
      _uri('vehicles/${Uri.encodeComponent(vehicleId)}/'),
    );
    return VehicleWithLatestTelemetry.fromJson(data);
  }

  @override
  Future<void> updateVehicleSpecs(
      String vehicleId, Map<String, dynamic> specs) async {
    _requireVehicleId(vehicleId);
    await _request(
      () => _client.put(
        _uri('vehicles/${Uri.encodeComponent(vehicleId)}/specs/'),
        headers: _headers,
        body: jsonEncode(<String, dynamic>{'specs': specs}),
      ),
    );
  }

  @override
  Future<void> deleteVehicle(String vehicleId) async {
    _requireVehicleId(vehicleId);
    await _request(
      () => _client.delete(
        _uri('vehicles/${Uri.encodeComponent(vehicleId)}/'),
        headers: _headers,
      ),
    );
  }

  @override
  Future<PagedResult<Vehicle>> ownedVehicles(
      {int offset = 0, int limit = 50}) async {
    final data = await _get(_uri('vehicles/', <String, String>{
      'owned': 'true',
      'offset': '$offset',
      'limit': '$limit',
      'includeTotalCount': 'true',
    }));
    return PagedResult<Vehicle>.fromJson(data, Vehicle.fromJson);
  }

  void _requireVehicleId(String vehicleId) {
    if (vehicleId.trim().isEmpty) {
      throw const VehicleApiException(
        'معرّف المركبة مطلوب.',
        statusCode: 400,
      );
    }
  }

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final suffix = path.startsWith('/') ? path.substring(1) : path;
    final uri = Uri.parse('$base/$suffix');
    if (queryParameters == null || queryParameters.isEmpty) return uri;
    return uri.replace(queryParameters: queryParameters);
  }

  Future<Map<String, dynamic>> _get(Uri uri) {
    return _request(() => _client.get(uri, headers: _headers));
  }

  Future<Map<String, dynamic>> _post(
    Uri uri,
    Map<String, dynamic> body,
  ) {
    return _request(
      () => _client.post(uri, headers: _headers, body: jsonEncode(body)),
    );
  }

  Future<Map<String, dynamic>> _request(
    Future<http.Response> Function() send,
  ) async {
    try {
      final response = await send().timeout(timeout);
      if (response.statusCode == 204) return const <String, dynamic>{};
      final decoded = _decodeBody(response);

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['status'] != true) {
        throw _exceptionFrom(decoded, response.statusCode);
      }

      final data = _asMap(decoded['data']);
      if (data == null) {
        throw VehicleApiException(
          'استجابة إدارة المركبات لا تحتوي على حقل data صالح.',
          statusCode: response.statusCode,
        );
      }
      return data;
    } on TimeoutException {
      throw const VehicleApiException(
        'انتهت مهلة طلب إدارة المركبات. تحقق من الاتصال وأعد المحاولة.',
      );
    } on http.ClientException {
      throw const VehicleApiException(
        'تعذر الاتصال بخدمة إدارة المركبات. تحقق من الإنترنت وأعد المحاولة.',
      );
    } on FormatException {
      throw const VehicleApiException(
        'استجابة خدمة إدارة المركبات ليست JSON صالحاً.',
      );
    } on VehicleApiException {
      rethrow;
    } catch (error) {
      throw VehicleApiException(
        'تعذر إكمال طلب إدارة المركبات: $error',
      );
    }
  }

  Map<String, dynamic> _decodeBody(http.Response response) {
    final text = utf8.decode(response.bodyBytes).trim();
    if (text.isEmpty) return const <String, dynamic>{};

    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('استجابة API يجب أن تكون كائناً JSON.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  VehicleApiException _exceptionFrom(
    Map<String, dynamic> decoded,
    int statusCode,
  ) {
    final messages = <String>[];
    String? code;

    void addMessage(dynamic value) {
      final text = value?.toString().trim();
      if (text == null || text.isEmpty || messages.contains(text)) return;
      messages.add(text);
    }

    final rawMessages = decoded['messages'];
    if (rawMessages is List) {
      for (final item in rawMessages) {
        if (item is Map) {
          addMessage(item['message'] ?? item['msg']);
          code ??= item['code']?.toString();
        } else {
          addMessage(item);
        }
      }
    }
    addMessage(decoded['message']);

    final message = messages.isEmpty
        ? 'فشل طلب إدارة المركبات (HTTP $statusCode).'
        : messages.join('\n');

    return VehicleApiException(
      message,
      statusCode: statusCode,
      messages: List<String>.unmodifiable(messages),
      code: code,
    );
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }
}
