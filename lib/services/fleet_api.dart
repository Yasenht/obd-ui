/// مسارات الأسطول على الخادم، فوق [HealthBackendApi.request].
///
/// **غير منشورة بعد** (2026-12-17): `fleets` يعيد 404. العقد الكامل في
/// AUTHENTICATION_AND_FLEET_MANAGEMENT_BACKEND_REQUIREMENTS.md. لا ترسل أي
/// دالة هنا دور المستخدم أو معرّفه: الخادم يعرفهما من الرمز.
library;

import '../models/account.dart';
import '../models/fleet.dart';
import 'health_backend_api.dart';

class FleetApi {
  const FleetApi(this._api);

  final HealthBackendApi _api;

  static String _enc(String id) => Uri.encodeComponent(id);
  static String _fleet(String id, [String suffix = '']) =>
      'fleets/${_enc(id)}${suffix.isEmpty ? '' : '/$suffix'}';

  static T _parsed<T extends Object>(T? value) =>
      value ??
      (throw const HealthApiException(
        'استجابة الخادم لا تحتوي بيانات الأسطول المتوقعة.',
        kind: HealthApiErrorKind.invalidResponse,
      ));

  static HealthApiPage<T> _page<T extends Object>(dynamic data,
          T? Function(Object? raw) parse, int limit, int offset) =>
      HealthApiPage<T>(
        items: HealthBackendApi.listOf(data).map(parse).nonNulls.toList(),
        limit: limit,
        offset: offset,
        totalCount: HealthBackendApi.totalCount(data),
      );

  // ---- الأسطول ----

  Future<Fleet> create(FleetDraft draft, {required String requestId}) async =>
      _parsed(Fleet.fromJson(await _api.request('POST', 'fleets',
          body: draft.toJson(), idempotencyKey: requestId)));

  Future<Fleet> get(String id) async =>
      _parsed(Fleet.fromJson(await _api.request('GET', _fleet(id))));

  Future<Fleet> update(Fleet fleet, FleetDraft draft) async =>
      _parsed(Fleet.fromJson(await _api.request('PATCH', _fleet(fleet.id),
          body: {...draft.toJson(), 'version': fleet.version})));

  Future<Map<String, dynamic>> overviewJson(String id) async =>
      HealthBackendApi.mapOf(await _api.request('GET', _fleet(id, 'overview')));

  // ---- السيارات ----

  Future<dynamic> vehiclesJson(
    String id, {
    required int limit,
    required int offset,
    String? search,
    FleetVehicleState? state,
  }) =>
      _api.request('GET', _fleet(id, 'vehicles'), query: {
        'limit': '$limit',
        'offset': '$offset',
        if (search != null && search.isNotEmpty) 'search': search,
        if (state != null) 'state': state.name,
      });

  static HealthApiPage<FleetVehicle> vehiclesPage(
          dynamic data, int limit, int offset) =>
      _page(data, FleetVehicle.fromJson, limit, offset);

  Future<FleetVehicle> vehicle(String id, String vehicleId) async =>
      _parsed(FleetVehicle.fromJson(await _api.request(
          'GET', _fleet(id, 'vehicles/${_enc(vehicleId)}'))));

  /// يربط مركبة مسجّلة أصلاً. الخادم يتحقق أنها لصاحب الطلب.
  Future<FleetVehicle> addVehicle(String id, String vehicleId,
          {String? plate, String? color, String? notes}) async =>
      _parsed(FleetVehicle.fromJson(await _api.request(
          'PUT', _fleet(id, 'vehicles/${_enc(vehicleId)}'),
          body: {'plate': plate, 'color': color, 'notes': notes})));

  Future<FleetVehicle> updateVehicle(String id, String vehicleId,
          {String? plate,
          String? color,
          String? notes,
          required bool operational}) async =>
      _parsed(FleetVehicle.fromJson(await _api
          .request('PATCH', _fleet(id, 'vehicles/${_enc(vehicleId)}'), body: {
        'plate': plate,
        'color': color,
        'notes': notes,
        'operationalStatus': operational ? 'in_service' : 'out_of_service',
      })));

  /// يفك الربط فقط: المركبة وسجلها يبقيان لمالكها.
  Future<void> removeVehicle(String id, String vehicleId) =>
      _api.request('DELETE', _fleet(id, 'vehicles/${_enc(vehicleId)}'));

  // ---- المستخدمون ----

  Future<HealthApiPage<FleetMember>> members(String id,
          {required int limit, required int offset, String? search}) async =>
      _page(
          await _api.request('GET', _fleet(id, 'members'), query: {
            'limit': '$limit',
            'offset': '$offset',
            if (search != null && search.isNotEmpty) 'search': search,
          }),
          FleetMember.fromJson,
          limit,
          offset);

  /// حساب بلا كلمة مرور: يختارها صاحبه بالرمز. null = فعّل حسابه من قبل
  /// (إعادة طلب سابق).
  Future<FleetInvitation?> createMember(String id, FleetMemberDraft draft,
      {required String requestId}) async {
    final data = await _api.request('POST', _fleet(id, 'members'),
        body: draft.toJson(), idempotencyKey: requestId);
    _parsed(FleetMember.fromJson(data));
    return _invitation(data);
  }

  static FleetInvitation? _invitation(dynamic data) =>
      FleetInvitation.fromJson(data is Map ? data['invitation'] : null);

  Future<FleetMember> updateMember(
    String id,
    String memberId, {
    required FleetRole role,
    required Set<FleetPermission> permissions,
    required Set<String>? vehicleIds,
  }) async =>
      _parsed(FleetMember.fromJson(await _api
          .request('PATCH', _fleet(id, 'members/${_enc(memberId)}'), body: {
        'role': role.name,
        'permissions': [for (final p in permissions) p.code],
        'allVehicles': vehicleIds == null,
        'vehicleIds': [...?vehicleIds],
      })));

  /// الإيقاف يلغي جلسات المستخدم فوراً على الخادم.
  Future<FleetMember> setMemberActive(
          String id, String memberId, bool active) async =>
      _parsed(FleetMember.fromJson(await _api.request(
          'POST',
          _fleet(id,
              'members/${_enc(memberId)}/${active ? 'activate' : 'suspend'}'))));

  /// يلغي كلمة المرور الحالية وجلساتها، ويعيد رمز دعوة جديداً. null = الحساب
  /// موقوف، فلا رمز له.
  Future<FleetInvitation?> resetMemberAccess(
          String id, String memberId) async =>
      _invitation(await _api.request(
          'POST', _fleet(id, 'members/${_enc(memberId)}/reset-access'),
          body: const {}));

  // ---- الإسناد ----

  Future<HealthApiPage<VehicleAssignment>> assignments(String id,
          {required int limit,
          required int offset,
          String? vehicleId,
          bool history = false}) async =>
      _page(
          await _api.request('GET', _fleet(id, 'assignments'), query: {
            'limit': '$limit',
            'offset': '$offset',
            if (vehicleId != null) 'vehicleId': vehicleId,
            'status': history ? 'ended' : 'current',
          }),
          VehicleAssignment.fromJson,
          limit,
          offset);

  Future<VehicleAssignment> assign(
    String id, {
    required String vehicleId,
    required String memberId,
    required DateTime startsAt,
    DateTime? endsAt,
    required String requestId,
  }) async =>
      _parsed(VehicleAssignment.fromJson(
          await _api.request('POST', _fleet(id, 'assignments'),
              body: {
                'vehicleId': vehicleId,
                'memberId': memberId,
                'startsAt': startsAt.toUtc().toIso8601String(),
                if (endsAt != null) 'endsAt': endsAt.toUtc().toIso8601String(),
              },
              idempotencyKey: requestId)));

  Future<void> endAssignment(String id, String assignmentId) =>
      _api.request('POST', _fleet(id, 'assignments/${_enc(assignmentId)}/end'));

  // ---- التنبيهات والتقارير والسجل ----

  Future<List<Map<String, dynamic>>> alerts(String id) async =>
      HealthBackendApi.listOf(await _api
          .request('GET', _fleet(id, 'alerts'), query: {'limit': '100'}));

  Future<FleetReport> report(String id, DateTime from, DateTime to) async =>
      FleetReport.fromJson(
          HealthBackendApi.mapOf(
              await _api.request('GET', _fleet(id, 'reports/summary'),
                  query: {
                    'from': from.toUtc().toIso8601String(),
                    'to': to.toUtc().toIso8601String(),
                  },
                  timeout: const Duration(seconds: 60))),
          from,
          to);

  Future<HealthApiPage<FleetAuditEntry>> audit(String id,
          {required int limit, required int offset}) async =>
      _page(
          await _api.request('GET', _fleet(id, 'audit'),
              query: {'limit': '$limit', 'offset': '$offset'}),
          FleetAuditEntry.fromJson,
          limit,
          offset);

  // ---- البيانات البعيدة ----

  /// لقطة واحدة من هاتف السائق. [sample] يحمل `sampleId` لمنع التكرار.
  Future<void> sendTelemetry(
          String id, String vehicleId, Map<String, dynamic> sample) =>
      _api.request('POST', _fleet(id, 'vehicles/${_enc(vehicleId)}/telemetry'),
          body: sample,
          idempotencyKey: textOrNull(sample['sampleId']),
          timeout: const Duration(seconds: 15));
}
