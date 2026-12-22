// خادم حسابات وأسطول داخل الاختبار، بالعقد المقترح نفسه.
//
// يفرض القواعد في مكانها الصحيح (الخادم)، فيُختبر التطبيق ضد رفض حقيقي لا ضد
// ردود ثابتة. بيانات اختبار معزولة: لا يعمل منها شيء في التطبيق نفسه.
import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/data/session_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const testBase = 'https://api.example.test/api';

class MemorySessionStore implements SessionStore {
  MemorySessionStore([this.session]);

  StoredSession? session;
  int writes = 0;

  @override
  Future<StoredSession?> read() async => session;
  @override
  Future<void> write(StoredSession value) async {
    session = StoredSession.decode(value.encode());
    writes++;
  }

  @override
  Future<void> clear() async => session = null;
}

class FakeUser {
  FakeUser(this.id, this.username, this.password,
      {this.email,
      this.verified = true,
      this.status = 'active',
      this.managed = false,
      this.mustChange = false,
      this.canCreate = true,
      List<Map<String, dynamic>>? memberships})
      : memberships = memberships ?? [];

  final String id;
  String username;
  String password;
  String? email;
  bool verified;
  String status;
  final bool managed;
  bool mustChange;
  bool canCreate;
  List<Map<String, dynamic>> memberships;

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'displayName': 'مستخدم $username',
        'accountType': managed ? 'fleet_managed' : 'personal',
        'status': status,
        'email': email,
        'emailVerified': verified,
        'phone': '+218912345678',
        'mustChangePassword': mustChange,
        'canCreateFleet': canCreate,
        'memberships': memberships,
      };
}

class FakeAccountServer {
  FakeAccountServer({List<FakeUser> users = const []})
      : users = {for (final u in users) u.username: u};

  final Map<String, FakeUser> users;

  /// رمز وصول ← مستخدم. رمز غير موجود هنا مرفوض.
  final Map<String, String> access = {};
  final Map<String, String> refresh = {};
  final List<http.BaseRequest> requests = [];
  int refreshes = 0;
  int _next = 0;
  String code = '583921';
  int attemptsLeft = 5;
  int accessSeconds = 900;
  bool offline = false;

  /// مسار حذف الحساب: مقترح في TASK-001، وغير موجود على الخادم الحي بعد.
  bool supportsDeletion = true;

  /// اسم المستخدم ← رمز دعوته بلا شرطات. null = خادم أقدم من الدعوات.
  Map<String, String>? invitations = {};

  /// الخادم نائم: لا يرد على شيء حتى يكتمل.
  Completer<void>? asleep;
  final Map<String, FakeUser> _challenges = {};

  /// مسارات إضافية: يعيد null ليكمل الخادم.
  Future<http.Response?> Function(http.Request request, FakeUser? user)? route;

  http.Client client() => MockClient(_handle);

  static http.Response ok(Object? data, [int status = 200]) =>
      http.Response(jsonEncode({'status': true, 'data': data}), status,
          headers: {'content-type': 'application/json; charset=utf-8'});

  static http.Response fail(int status, String code,
          {String? field,
          Map<String, dynamic>? data,
          Map<String, String> headers = const {}}) =>
      http.Response(
          jsonEncode({
            'status': false,
            'messages': [
              {'code': code, 'message': code, if (field != null) 'field': field}
            ],
            if (data != null) 'data': data,
          }),
          status,
          headers: {
            'content-type': 'application/json; charset=utf-8',
            ...headers
          });

  Map<String, dynamic> grant(FakeUser user) {
    final id = ++_next;
    access['a$id'] = user.username;
    refresh['r$id'] = user.username;
    return {
      'accessToken': 'a$id',
      'refreshToken': 'r$id',
      'accessExpiresIn': accessSeconds,
      'account': user.toJson(),
    };
  }

  Map<String, dynamic> challenge(FakeUser user) {
    final id = 'ch${++_next}';
    _challenges
      ..clear()
      ..[id] = user;
    attemptsLeft = 5;
    return {
      'challengeId': id,
      'maskedEmail': 'y•••@example.test',
      'expiresIn': 300,
      'resendIn': 60,
    };
  }

  void revokeAll(String username) {
    access.removeWhere((_, u) => u == username);
    refresh.removeWhere((_, u) => u == username);
  }

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    if (offline) throw http.ClientException('offline');
    await asleep?.future;
    final path = request.url.path.replaceFirst('/api/', '');
    final body = request.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    final token = request.headers['Authorization']?.replaceFirst('Bearer ', '');
    final user = users[access[token]];

    switch ((request.method, path)) {
      case ('GET', 'health/healthz'):
        return http.Response('{"ok":true}', 200);
      case ('GET', 'auth/username-availability'):
        return ok({
          'available':
              !users.containsKey(request.url.queryParameters['username'])
        });
      case ('POST', 'auth/register'):
        if (users.containsKey(body['username'])) {
          return fail(409, 'USERNAME_TAKEN', field: 'username');
        }
        if (users.values.any((u) => u.email == body['email'])) {
          return fail(409, 'EMAIL_TAKEN', field: 'email');
        }
        final created = FakeUser('u${users.length + 1}',
            body['username'] as String, body['password'] as String,
            email: body['email'] as String?,
            verified: false,
            status: 'pending_verification');
        users[created.username] = created;
        return ok(challenge(created), 201);
      case ('POST', 'auth/email/verify'):
      case ('POST', 'auth/password/verify'):
        final owner = _challenges[body['challengeId']];
        if (owner == null) return fail(404, 'CHALLENGE_NOT_FOUND');
        if (attemptsLeft == 0) return fail(429, 'OTP_LOCKED');
        if (body['code'] != code) {
          attemptsLeft--;
          return fail(422, 'OTP_INVALID', data: {'attemptsLeft': attemptsLeft});
        }
        _challenges.clear();
        if (path.startsWith('auth/password')) {
          return ok({'resetToken': 'reset-${owner.username}'});
        }
        owner
          ..verified = true
          ..status = 'active';
        return ok({'verified': true});
      case ('POST', 'auth/otp/resend'):
      case ('POST', 'auth/email/change'):
        final owner = _challenges[body['challengeId']];
        if (owner == null) return fail(404, 'CHALLENGE_NOT_FOUND');
        if (body['email'] != null) owner.email = body['email'] as String;
        return ok(challenge(owner));
      case ('POST', 'auth/login'):
        final found = users[body['username']];
        if (found == null || found.password != body['password']) {
          return fail(401, 'INVALID_CREDENTIALS');
        }
        if (found.status == 'pending_verification') {
          return fail(403, 'EMAIL_NOT_VERIFIED', data: challenge(found));
        }
        if (found.status != 'active') {
          return fail(
              403,
              found.status == 'suspended'
                  ? 'ACCOUNT_SUSPENDED'
                  : 'ACCOUNT_DISABLED');
        }
        return ok(grant(found));
      case ('POST', 'auth/invitations/accept') when invitations != null:
        final invited = users[body['username']];
        if (invited == null || invitations![invited.username] != body['code']) {
          return fail(422, 'INVITATION_INVALID');
        }
        invitations!.remove(invited.username);
        invited
          ..password = body['newPassword'] as String
          ..mustChange = false;
        return ok(grant(invited));
      case ('POST', 'auth/refresh'):
        refreshes++;
        final owner = users[refresh.remove(body['refreshToken'])];
        if (owner == null) return fail(401, 'SESSION_REVOKED');
        if (owner.status == 'suspended') return fail(403, 'ACCOUNT_SUSPENDED');
        return ok(grant(owner));
      case ('POST', 'auth/logout'):
        refresh.remove(body['refreshToken']);
        return ok(null);
      case ('POST', 'auth/password/forgot'):
        final found = users.values
            .where((u) =>
                u.verified &&
                (u.username == body['identifier'] ||
                    u.email == body['identifier']))
            .firstOrNull;
        final result = challenge(found ?? FakeUser('x', 'x', 'x'));
        return ok({...result, 'maskedEmail': null});
      case ('POST', 'auth/password/reset'):
        final name = '${body['resetToken']}'.replaceFirst('reset-', '');
        final found = users[name];
        if (found == null) return fail(422, 'RESET_TOKEN_INVALID');
        found.password = body['newPassword'] as String;
        revokeAll(name);
        return ok(null);
    }

    if (token != null && user == null) return fail(401, 'TOKEN_EXPIRED');
    if (user != null && user.mustChange && path != 'auth/password/change') {
      return fail(403, 'PASSWORD_CHANGE_REQUIRED');
    }
    if (path.startsWith('auth/') && user == null) {
      return fail(401, 'UNAUTHENTICATED');
    }
    switch ((request.method, path)) {
      case ('GET', 'auth/me'):
        return ok(user!.toJson());
      case ('DELETE', 'auth/me') when supportsDeletion:
        if (body['password'] != user!.password) {
          return fail(422, 'WRONG_PASSWORD');
        }
        if (user.memberships.any((m) => m['role'] == 'owner')) {
          return fail(409, 'ACCOUNT_OWNS_FLEET');
        }
        revokeAll(user.username);
        users.remove(user.username);
        return ok(null);
      case ('POST', 'auth/logout-all'):
        revokeAll(user!.username);
        return ok(null);
      case ('POST', 'auth/password/change'):
        if (body['currentPassword'] != user!.password) {
          return fail(422, 'WRONG_PASSWORD');
        }
        user
          ..password = body['newPassword'] as String
          ..mustChange = false;
        revokeAll(user.username);
        return ok(grant(user));
    }
    return await route?.call(request, user) ??
        http.Response(
            '{"status":false,"messages":[{"message":"Not Found"}]}', 404);
  }
}

Map<String, dynamic> membershipJson(
  String fleetId, {
  String role = 'owner',
  List<String>? permissions,
  List<String>? vehicles,
  String status = 'active',
  String? name,
}) =>
    {
      'fleetId': fleetId,
      'fleetName': name ?? 'أسطول $fleetId',
      'role': role,
      'permissions': permissions ?? allPermissionCodes,
      'allVehicles': vehicles == null,
      if (vehicles != null) 'vehicleIds': vehicles,
      'status': status,
    };

const allPermissionCodes = [
  'vehicle.view', 'vehicle.edit', 'odometer.update', 'diagnostics.run',
  'dtc.read', 'dtc.clear', 'live.view', 'diagnostics.history',
  'health.history', 'maintenance.view', 'maintenance.create', 'trips.record',
  'routes.view', 'fuel.view', 'assistant.use', 'reports.generate',
  'garage.use', 'fleet.users.manage', 'fleet.vehicles.manage',
  'fleet.assignments.manage', 'fleet.stats.view', 'fleet.reports.export',
  'fleet.audit.view', //
];
