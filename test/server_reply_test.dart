// مطابقة رد فريق الخادم: AUTHENTICATION_AND_FLEET_FRONTEND_CHANGES.md
// و LOGIN_FRONTEND_GUIDE.md. الخادم وهمي ويفرض القواعد المكتوبة فيهما.
import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/auth_controller.dart';
import 'package:drive_scope/data/account_storage.dart';
import 'package:drive_scope/data/pending_submission_queue.dart';
import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/session_http_client.dart';
import 'package:drive_scope/services/vehicle_claim_service.dart';
import 'package:drive_scope/services/vehicle_management_api.dart';
import 'package:drive_scope/vehicle_details_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_account_server.dart';

const _vin = '1HGCM82633A004352';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAccountServer server;
  late AuthController auth;

  /// سيارة على الخادم ← مالكها. null = خُزّنت قبل الحسابات.
  late Map<String, String?> owners;

  /// المعرّف الذي يعيده التسجيل.
  late String registeredAs;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    AccountStorage.reset();
    SharedPreferences.setMockInitialValues({});
    owners = {'old1': null};
    registeredAs = 'old1';
    server = FakeAccountServer(users: [FakeUser('u1', 'sara', 'p')])
      ..route = (request, user) async {
        final path = request.url.path.replaceFirst('/api/', '');
        if (user == null) {
          return FakeAccountServer.fail(401, 'UNAUTHENTICATED');
        }
        if (request.method == 'POST' && path == 'vehicles/') {
          owners[registeredAs] = user.id;
          return FakeAccountServer.ok({
            '_id': registeredAs,
            'vin': _vin,
            'vehicle_name': 'سيارتي',
            'createdAt': '2026-12-17T10:00:00Z',
            'updatedAt': '2026-12-17T10:00:00Z',
          }, 201);
        }
        final match = RegExp(r'^health/vehicles/([^/]+)/').firstMatch(path);
        if (match == null) return null;
        final id = Uri.decodeComponent(match[1]!).replaceFirst('vehicle:', '');
        return owners[id] == user.id
            ? FakeAccountServer.ok({'results': <Object>[], 'totalCount': 0})
            : FakeAccountServer.fail(404, 'VEHICLE_NOT_FOUND');
      };
  });

  Future<AppController> open({List<FakeUser>? users}) async {
    auth = AuthController(
        store: MemorySessionStore(),
        publicApi: HealthBackendApi(
            baseUrl: testBase, client: server.client(), maxRetries: 0),
        protectedApi: (auth) => HealthBackendApi(
            baseUrl: testBase,
            maxRetries: 0,
            client: SessionHttpClient(
                credentials: auth,
                accountId: auth.account?.id,
                baseUrl: testBase,
                inner: server.client())));
    await auth.restore();
    await auth.login(username: 'sara', password: 'p');
    final client = SessionHttpClient(
        credentials: auth,
        accountId: auth.activeAccountId,
        baseUrl: testBase,
        inner: server.client());
    return AppController(
      auth: auth,
      storage: AccountStorage(auth.activeAccountId),
      healthBackendApi:
          HealthBackendApi(baseUrl: testBase, client: client, maxRetries: 0),
      vehicleDetailsRepository: VehicleDetailsRepository(
          api: HttpVehicleManagementApi(baseUrl: testBase, client: client)),
      apiClient: client,
    );
  }

  PendingSubmission trip(String id) => PendingSubmission(
      id: id,
      kind: PendingSubmissionKind.trip,
      vehicleId: 'vehicle:old1',
      payload: {'trip_id': id, 'vehicleId': 'vehicle:old1'},
      createdAt: DateTime.utc(2026, 12, 17));

  const claim = VehicleClaim(id: 'old1', vin: _vin, name: 'سيارتي');

  Iterable<String> sent() => server.requests
      .where((r) => r.method == 'POST' || r.method == 'PUT')
      .map((r) => r.url.path.replaceFirst('/api/', ''))
      .where((p) => !p.startsWith('auth/'));

  group('سيارة سُجّلت قبل الحساب', () {
    test('تُربط أولاً بالمعرّف نفسه، ثم تصل رحلاتها المنتظرة', () async {
      final app = await open();
      await app.outbox.enqueue(trip('t1'));
      await app.vehicleClaims.add([claim]);
      await app.syncPendingSubmissions();
      expect(sent().first, 'vehicles/');
      expect(sent().last, contains('trips'));
      expect(app.outbox.items, isEmpty);
      expect(app.outbox.failed, isEmpty);
      expect(app.vehicleClaims.of('old1')!.state, VehicleClaimState.linked);
      expect(owners['old1'], 'u1');

      final before = sent().length;
      await app.syncPendingSubmissions();
      expect(sent().length, before, reason: 'لا يُعاد ربطها');
      app.dispose();
      auth.dispose();
    });

    test('رحلة رُفضت قبل الربط لا تضيع: تعود وتُرسل', () async {
      final app = await open();
      await app.outbox.enqueue(trip('t1'));
      await app.syncPendingSubmissions();
      expect(app.outbox.failed.single.id, 't1');
      await app.vehicleClaims.add([claim]);
      await app.syncPendingSubmissions();
      expect(app.outbox.failed, isEmpty);
      expect(app.outbox.items, isEmpty);
      app.dispose();
      auth.dispose();
    });

    test('بلا إنترنت: تنتظر هي ورحلاتها، وتنجو من إغلاق التطبيق', () async {
      final app = await open();
      await app.outbox.enqueue(trip('t1'));
      await app.vehicleClaims.add([claim]);
      server.offline = true;
      await app.syncPendingSubmissions();
      expect(app.vehicleClaims.isPending('vehicle:old1'), isTrue);
      expect(app.outbox.items.single.attempts, 0, reason: 'لم تُجرَّب');
      app.dispose();
      auth.dispose();

      server.offline = false;
      final again = await open();
      await again.syncPendingSubmissions();
      expect(again.vehicleClaims.isPending('vehicle:old1'), isFalse);
      expect(again.outbox.items, isEmpty);
      again.dispose();
      auth.dispose();
    });

    test('رقم الهيكل لحساب آخر: سيارة جديدة، ولا تُنسب إليها السجلات القديمة',
        () async {
      registeredAs = 'new9';
      owners['old1'] = 'someone';
      final app = await open();
      await app.outbox.enqueue(trip('t1'));
      await app.vehicleClaims.add([claim]);
      await app.syncPendingSubmissions();
      expect(app.vehicleClaims.of('old1')!.state, VehicleClaimState.separate);
      expect(app.outbox.failed.single.id, 't1', reason: 'محفوظة على الهاتف');
      expect(sent().where((p) => p.contains('new9')), isEmpty);
      app.dispose();
      auth.dispose();
    });

    test('الملاحظة تختفي بعد إغلاقها وتبقى مغلقة', () async {
      final app = await open();
      await app.vehicleClaims.add([claim]);
      await app.syncPendingSubmissions();
      await app.vehicleClaims.dismiss('vehicle:old1');
      app.dispose();
      auth.dispose();
      final again = await open();
      await again.vehicleClaims.load();
      expect(again.vehicleClaims.of('old1')!.dismissed, isTrue);
      again.dispose();
      auth.dispose();
    });
  });

  test('رمز منتهٍ على العداد: تجديد واحد وإعادة واحدة', () async {
    owners['old1'] = 'u1';
    final app = await open();
    server.access.clear();
    final refreshes = server.refreshes;
    await app.healthBackend
        .request('GET', 'health/vehicles/vehicle%3Aold1/odometer');
    expect(server.refreshes, refreshes + 1);
    expect(server.requests.where((r) => r.url.path.endsWith('/odometer')),
        hasLength(2));
    app.dispose();
    auth.dispose();
  });

  test('404 برمز = المورد غير متاح. بلا رمز = المسار غير منشور', () async {
    final app = await open();
    Future<HealthApiException> failure(String path) async {
      try {
        await app.healthBackend.request('GET', path);
      } on HealthApiException catch (error) {
        return error;
      }
      fail('لم يُرفض');
    }

    final hidden = await failure('health/vehicles/vehicle%3Aold1/trips');
    expect(hidden.isResourceNotFound, isTrue);
    expect(hidden.isEndpointUnavailable, isFalse);
    final missing = await failure('not/deployed');
    expect(missing.isResourceNotFound, isFalse);
    expect(missing.isEndpointUnavailable, isTrue);
    app.dispose();
    auth.dispose();
  });

  group('مساعد الأسطول', () {
    test('لا يرسل سياق الهاتف ولا قراءاته', () {
      final body = AssistantMessageRequest(
        vehicleId: 'fleet:f1',
        conversationId: 'c1',
        requestId: 'r1',
        message: 'أي السيارات أولاً؟',
        language: 'ar',
        source: 'fleet_dashboard',
        liveDataUnavailableReason: 'disconnected',
      ).toJson();
      expect(body['vehicleId'], 'fleet:f1');
      expect(body['context'], isEmpty);
      expect(
          jsonEncode(body['liveData']), '{"available":false,"reason":"fleet"}');
    });

    test('انتهت العضوية: تختفي محادثات الأسطول من الهاتف', () async {
      server.users['sara']!.memberships = [membershipJson('f1')];
      server.route = (request, user) async =>
          request.url.path.contains('/assistant/')
              ? FakeAccountServer.fail(404, 'FLEET_NOT_FOUND')
              : null;
      final app = await open();
      app.startServices();
      app.fleetAssistant.setVehicle('fleet:f1');
      server.users['sara']!.memberships = [];
      await app.fleetAssistant.loadConversations();
      await pumpEventQueue(times: 50);
      expect(app.fleetAssistant.vehicleId, isNull);
      app.dispose();
      auth.dispose();
    });
  });

  test('سيارة الأسطول: تنبيهات الصيانة والاتصال من الخادم وحده', () async {
    server.users['sara']!.memberships = [
      membershipJson('f1', vehicles: ['v1'])
    ];
    final app = await open();
    expect(app.serverAlerts('vehicle:v1'), isTrue);
    expect(app.serverAlerts('vehicle:old1'), isFalse, reason: 'سيارة شخصية');
    app.dispose();
    auth.dispose();
  });
}
