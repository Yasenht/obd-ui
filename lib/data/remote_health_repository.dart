import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/vehicle_health.dart';
import 'health_record_repository.dart';

/// إعدادات خدمة سجل الصحة البعيدة.
///
/// غير مربوطة في التطبيق افتراضياً: التطبيق يستخدم
/// [LocalHealthRecordRepository] حتى تصبح نقاط النهاية هذه منشورة
/// ومُختبرة على الخادم. يمكن تفعيلها بحقن هذا المستودع في
/// `AppController.healthRepository`.
class HealthApiConfig {
  const HealthApiConfig({
    this.baseUrl = const String.fromEnvironment('HEALTH_API_BASE_URL',
        defaultValue: 'https://backend-obd.onrender.com/api'),
    this.bearerToken,
    // أطول من استيقاظ الخادم النائم (نحو 37 ثانية): لا إعادة محاولة هنا، فمهلة
    // أقصر تعني خطأً أمام المستخدم والخادم يكاد يجيب.
    this.timeout = const Duration(seconds: 60),
  });

  final String baseUrl;
  final String? bearerToken;
  final Duration timeout;
}

/// تنفيذ [HealthRecordRepository] فوق REST API.
///
/// الشكل المتوقع للاستجابة هو غلاف الباك إند الحالي:
/// `{"status": "success", "data": ..., "messages": [...]}`
/// مع قبول `data` المباشر أو المصفوفة العارية كخيار احتياطي.
///
/// كل المسارات تحت `/api/health/vehicles/:vehicleId/...` وتوثيقها
/// الكامل في `BACKEND_REQUIREMENTS.md`. لا تُرسل هذه الخدمة أي أمر
/// مسح أو برمجة؛ عملياتها قراءة/كتابة سجلات فقط.
class RemoteHealthRecordRepository implements HealthRecordRepository {
  RemoteHealthRecordRepository({
    HealthApiConfig config = const HealthApiConfig(),
    http.Client? client,
  })  : _config = config,
        _client = client ?? http.Client(),
        _ownsClient = client == null;

  final HealthApiConfig _config;
  final http.Client _client;
  final bool _ownsClient;

  Map<String, String> get _headers => <String, String>{
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'application/json',
        if (_config.bearerToken != null &&
            _config.bearerToken!.trim().isNotEmpty)
          'Authorization': 'Bearer ${_config.bearerToken!.trim()}',
      };

  String _vehiclePath(String vehicleId, [String suffix = '']) {
    final base = '/health/vehicles/${Uri.encodeComponent(vehicleId)}';
    return suffix.isEmpty ? base : '$base/$suffix';
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = _config.baseUrl.endsWith('/')
        ? _config.baseUrl.substring(0, _config.baseUrl.length - 1)
        : _config.baseUrl;
    final suffix = path.startsWith('/') ? path.substring(1) : path;
    final uri = Uri.parse('$base/$suffix');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query);
  }

  Future<dynamic> _request(
    Future<http.Response> Function() send, {
    bool allowNotFound = false,
    bool requireSuccessEnvelope = false,
  }) async {
    try {
      final response = await send().timeout(_config.timeout);
      final body = utf8.decode(response.bodyBytes, allowMalformed: true).trim();
      dynamic decoded;
      if (body.isNotEmpty) {
        try {
          decoded = jsonDecode(body);
        } catch (_) {
          decoded = null;
        }
      }

      if (response.statusCode == 404 && allowNotFound) return null;

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HealthRepositoryException(
          _errorMessage(decoded) ??
              'فشل طلب سجل الصحة (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
          code: _errorCode(decoded),
        );
      }
      if (decoded is Map && decoded['status'] == false) {
        throw HealthRepositoryException(
          _errorMessage(decoded) ?? 'رفض الخادم طلب سجل الصحة.',
          statusCode: response.statusCode,
        );
      }
      if (requireSuccessEnvelope &&
          (decoded is! Map ||
              decoded['status'] != true ||
              !decoded.containsKey('data'))) {
        throw HealthRepositoryException('استجابة الخادم لا تؤكد نجاح الطلب.',
            statusCode: response.statusCode);
      }
      if (decoded is Map && decoded.containsKey('data')) {
        return decoded['data'];
      }
      return decoded;
    } on HealthRepositoryException {
      rethrow;
    } on TimeoutException {
      throw const HealthRepositoryException(
        'انتهت مهلة الاتصال بخدمة سجل الصحة.',
      );
    } catch (error) {
      throw HealthRepositoryException(
        'تعذر الاتصال بخدمة سجل الصحة: $error',
      );
    }
  }

  static String? _errorCode(dynamic decoded) {
    final messages = decoded is Map ? decoded['messages'] : null;
    final first = messages is List ? messages.firstOrNull : null;
    final code = first is Map ? first['code'] : null;
    return code is String && code.isNotEmpty ? code : null;
  }

  String? _errorMessage(dynamic decoded) {
    if (decoded is! Map) return null;
    final messages = decoded['messages'];
    if (messages is List) {
      final text = messages
          .map((item) => item is Map
              ? (item['message'] ?? item['msg'] ?? '').toString().trim()
              : item?.toString().trim() ?? '')
          .where((item) => item.isNotEmpty)
          .join('، ');
      if (text.isNotEmpty) return text;
    }
    final message = decoded['message'] ?? decoded['error'];
    final text = message?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }

  List<Map<String, dynamic>> _maps(dynamic data) {
    if (data is List) {
      return data
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
    }
    if (data is Map) {
      final nested = data['results'] ?? data['items'] ?? data['records'];
      if (nested is List) return _maps(nested);
    }
    return const <Map<String, dynamic>>[];
  }

  List<Map<String, dynamic>> _checkedMaps(dynamic data) {
    if (data is List) {
      if (data.any((item) => item is! Map)) {
        throw const HealthRepositoryException(
            'استجابة السجل تحتوي عناصر غير صالحة.');
      }
      return _maps(data);
    }
    if (data is Map) {
      final nested = data['results'] ?? data['items'] ?? data['records'];
      if (nested is List) return _checkedMaps(nested);
    }
    throw const HealthRepositoryException(
        'استجابة السجل لا تحتوي قائمة صالحة.');
  }

  Map<String, dynamic> _map(dynamic data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const HealthRepositoryException(
      'استجابة خدمة سجل الصحة لا تحتوي كائناً متوقعاً.',
    );
  }

  @override
  Future<VehicleHealthProfile?> getProfile(String vehicleId,
      {bool strict = false}) async {
    final data = await _request(
      () => _client.get(_uri(_vehiclePath(vehicleId, 'profile')),
          headers: _headers),
      allowNotFound: true,
      requireSuccessEnvelope: strict,
    );
    if (data == null) return null;
    return VehicleHealthProfile.fromJson(_map(data));
  }

  @override
  Future<void> saveProfile(VehicleHealthProfile profile) async {
    await _request(
      () => _client.put(
        _uri(_vehiclePath(profile.id, 'profile')),
        headers: _headers,
        body: jsonEncode(profile.toJson()),
      ),
    );
  }

  @override
  Future<List<VehicleHealthProfile>> listProfiles() async {
    final data = await _request(
      () => _client.get(_uri('/health/vehicles/profiles'), headers: _headers),
    );
    return _maps(data)
        .map(VehicleHealthProfile.fromJson)
        .toList(growable: false);
  }

  @override
  Future<List<DiagnosticScanSession>> getScans(
    String vehicleId, {
    int limit = 100,
  }) async {
    final data = await _request(
      () => _client.get(
        _uri(
          _vehiclePath(vehicleId, 'scans'),
          <String, String>{'limit': '$limit'},
        ),
        headers: _headers,
      ),
    );
    return _maps(data)
        .map(DiagnosticScanSession.fromJson)
        .toList(growable: false);
  }

  @override
  Future<void> saveScan(DiagnosticScanSession scan) async {
    await _request(
      () => _client.post(
        _uri(_vehiclePath(scan.vehicleId, 'scans')),
        headers: _headers,
        body: jsonEncode(scan.toJson()),
      ),
    );
  }

  /// Read a single server record; null means the record/profile was not found.
  Future<Map<String, dynamic>?> getScanData(
      String vehicleId, String scanId) async {
    final data = await _request(
      () => _client.get(
          _uri(_vehiclePath(vehicleId, 'scans/${Uri.encodeComponent(scanId)}')),
          headers: _headers),
      allowNotFound: true,
      requireSuccessEnvelope: true,
    );
    return data == null ? null : _map(data);
  }

  Future<List<Map<String, dynamic>>> getScanPage(String vehicleId,
      {int limit = 20, int offset = 0}) async {
    final data = await _request(
        () => _client.get(
              _uri(_vehiclePath(vehicleId, 'scans'),
                  {'limit': '$limit', 'offset': '$offset'}),
              headers: _headers,
            ),
        requireSuccessEnvelope: true);
    return _checkedMaps(data);
  }

  Future<Map<String, dynamic>> updateScanAnalysis(String vehicleId,
      String scanId, String updatedAt, Map<String, dynamic> analysis) async {
    final data = await _request(
        () => _client.patch(
              _uri(_vehiclePath(
                  vehicleId, 'scans/${Uri.encodeComponent(scanId)}/analysis')),
              headers: {..._headers, 'If-Match': updatedAt},
              body: jsonEncode({'dtcAnalysis': analysis}),
            ),
        requireSuccessEnvelope: true);
    return _map(data);
  }

  /// The server returns its stored record; do not accept an empty success body.
  Future<Map<String, dynamic>> saveScanConfirmed(
    DiagnosticScanSession scan, {
    required Map<String, dynamic> vehicleSnapshot,
    required List<Map<String, dynamic>> sensorReadings,
  }) async {
    final response = await _client
        .post(
          _uri(_vehiclePath(scan.vehicleId, 'scans')),
          headers: _headers,
          body: jsonEncode({
            ...scan.toJson(),
            'vehicleSnapshot': vehicleSnapshot,
            'sensorReadings': sensorReadings
          }),
        )
        .timeout(_config.timeout);
    final String body = utf8.decode(response.bodyBytes, allowMalformed: true);
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      decoded = null;
    }
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded is! Map ||
        decoded['status'] != true ||
        decoded['data'] is! Map) {
      throw HealthRepositoryException(
          _errorMessage(decoded) ??
              'تعذر تأكيد حفظ الفحص على الخادم (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
          code: _errorCode(decoded));
    }
    final data = Map<String, dynamic>.from(decoded['data'] as Map);
    if (data['id'] != scan.id ||
        data['vehicleId'] != scan.vehicleId ||
        data['vin'] != scan.vin) {
      throw const HealthRepositoryException(
          'لم يطابق تأكيد الخادم هوية الفحص والمركبة.');
    }
    return data;
  }

  @override
  Future<List<DtcRecord>> getDtcRecords(String vehicleId,
      {bool strict = false}) async {
    final data = await _request(
      () => _client.get(
        _uri(_vehiclePath(vehicleId, 'dtcs')),
        headers: _headers,
      ),
      requireSuccessEnvelope: strict,
    );
    return (strict ? _checkedMaps(data) : _maps(data))
        .map(DtcRecord.fromJson)
        .toList(growable: false);
  }

  @override
  Future<List<DtcRecord>> recordDtcObservation({
    required String vehicleId,
    required String scanId,
    required List<String> codes,
    required DateTime observedAt,
    required ObservationOrigin source,
    String ecu = '',
    String protocol = '',
    String raw = '',
    List<String> freezeFrameCodes = const <String>[],
    DtcState state = DtcState.stored,
    Map<String, DtcState> states = const <String, DtcState>{},
    Map<String, String> ecuByCode = const <String, String>{},
    double? odometerKm,
  }) async {
    final data = await _request(
      () => _client.post(
        _uri(_vehiclePath(vehicleId, 'dtcs/observations')),
        headers: _headers,
        body: jsonEncode(<String, dynamic>{
          'scanId': scanId,
          'codes': codes,
          'observedAt': observedAt.toUtc().toIso8601String(),
          'source': source.name,
          'ecu': ecu,
          'protocol': protocol,
          'raw': raw,
          'freezeFrameCodes': freezeFrameCodes,
          'state': state.name,
          if (states.isNotEmpty)
            'states': states.map((code, value) => MapEntry(code, value.name)),
          if (ecuByCode.isNotEmpty) 'ecuByCode': ecuByCode,
          if (odometerKm != null) 'odometerKm': odometerKm,
        }),
      ),
    );
    return _maps(data).map(DtcRecord.fromJson).toList(growable: false);
  }

  @override
  Future<void> recordManualClear({
    required String vehicleId,
    required DateTime clearedAt,
  }) async {
    await _request(
      () => _client.post(
        _uri(_vehiclePath(vehicleId, 'dtcs/clear-events')),
        headers: _headers,
        body: jsonEncode(<String, dynamic>{
          'clearedAt': clearedAt.toUtc().toIso8601String(),
          'origin': 'user_via_app',
        }),
      ),
    );
  }

  @override
  Future<List<SensorReading>> getReadings(
    String vehicleId, {
    String? key,
    DateTime? since,
    int limit = 2000,
    bool strict = false,
  }) async {
    final data = await _request(
      () => _client.get(
        _uri(
          _vehiclePath(vehicleId, 'sensors'),
          <String, String>{
            if (key != null && key.isNotEmpty) 'key': key,
            if (since != null) 'since': since.toUtc().toIso8601String(),
            'limit': '$limit',
          },
        ),
        headers: _headers,
      ),
      requireSuccessEnvelope: strict,
    );
    return (strict ? _checkedMaps(data) : _maps(data))
        .map(SensorReading.fromJson)
        .toList(growable: false);
  }

  @override
  Future<void> addReadings(List<SensorReading> readings) async {
    if (readings.isEmpty) return;
    final byVehicle = <String, List<SensorReading>>{};
    for (final reading in readings) {
      byVehicle
          .putIfAbsent(reading.vehicleId, () => <SensorReading>[])
          .add(reading);
    }
    for (final entry in byVehicle.entries) {
      await _request(
        () => _client.post(
          _uri(_vehiclePath(entry.key, 'sensors')),
          headers: _headers,
          body: jsonEncode(<String, dynamic>{
            'readings': entry.value.map((item) => item.toJson()).toList(),
          }),
        ),
      );
    }
  }

  @override
  Future<List<MaintenanceRecord>> getMaintenance(String vehicleId,
      {bool strict = false}) async {
    final data = await _request(
      () => _client.get(
        _uri(_vehiclePath(vehicleId, 'maintenance')),
        headers: _headers,
      ),
      requireSuccessEnvelope: strict,
    );
    return (strict ? _checkedMaps(data) : _maps(data))
        .map(MaintenanceRecord.fromJson)
        .toList(growable: false);
  }

  @override
  Future<void> saveMaintenance(MaintenanceRecord record) async {
    await _request(
      () => _client.put(
        _uri(_vehiclePath(
          record.vehicleId,
          'maintenance/${Uri.encodeComponent(record.id)}',
        )),
        headers: _headers,
        body: jsonEncode(record.toJson()),
      ),
    );
  }

  @override
  Future<void> deleteMaintenance(String vehicleId, String recordId) async {
    await _request(
      () => _client.delete(
        _uri(_vehiclePath(
          vehicleId,
          'maintenance/${Uri.encodeComponent(recordId)}',
        )),
        headers: _headers,
      ),
    );
  }

  @override
  Future<void> migrate(
    String fromVehicleId,
    String toVehicleId, {
    VehicleHealthProfile? targetProfile,
  }) async {
    await _request(
      () => _client.post(
        _uri(_vehiclePath(toVehicleId, 'migrate')),
        headers: _headers,
        body: jsonEncode(<String, dynamic>{
          'fromVehicleId': fromVehicleId,
          'targetProfile': targetProfile?.toJson(),
        }),
      ),
    );
  }

  @override
  Future<void> deleteVehicleData(String vehicleId) async {
    await _request(
      () => _client.delete(
        _uri(_vehiclePath(vehicleId)),
        headers: _headers,
      ),
      allowNotFound: true,
    );
  }

  @override
  void dispose() {
    if (_ownsClient) _client.close();
  }
}
