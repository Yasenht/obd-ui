// الأسطول: الصلاحيات، والحالات، والمتحكم، والبيانات البعيدة، وربطها بالتطبيق.
import 'dart:async';

import 'package:drive_scope/controllers/account_host.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/auth_controller.dart';
import 'package:drive_scope/controllers/fleet_controller.dart';
import 'package:drive_scope/data/account_storage.dart';
import 'package:drive_scope/models/account.dart';
import 'package:drive_scope/models/fleet.dart';
import 'package:drive_scope/models/vehicle_health.dart' show MaintenanceType;
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/services/access_policy.dart';
import 'package:drive_scope/services/fleet_api.dart';
import 'package:drive_scope/services/fleet_telemetry_reporter.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/session_http_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_account_server.dart';

const _vin = '1HGCM82633A004352';
final _now = DateTime.utc(2026, 12, 17, 12);

Map<String, dynamic> vehicleJson(String id,
        {String? name, Map<String, dynamic> extra = const {}}) =>
    {
      'vehicle': {
        '_id': id,
        'vin': _vin,
        'vehicle_name': name ?? 'سيارة $id',
        'make': 'Toyota',
        'model': 'Hilux',
        'year': 2020,
      },
      'plate': '5-$id',
      ...extra,
    };

UserAccount account({
  bool managed = false,
  List<Map<String, dynamic>> memberships = const [],
}) =>
    UserAccount.fromJson({
      'id': 'u1',
      'username': 'x',
      'accountType': managed ? 'fleet_managed' : 'personal',
      'status': 'active',
      'memberships': memberships,
    })!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    AccountStorage.reset();
    SharedPreferences.setMockInitialValues({});
  });

  group('الصلاحيات', () {
    test('بلا حساب وللمركبة الشخصية كل شيء كما كان', () {
      for (final policy in [
        AccessPolicy.resolve(null, 'v1'),
        AccessPolicy.resolve(account(), 'v1'),
        AccessPolicy.resolve(account(), null),
      ]) {
        expect(FleetPermission.values.every(policy.can), isTrue);
        expect(policy.blocked, isFalse);
      }
    });

    test('السائق: سياراته فقط، وبصلاحياته فقط', () {
      final driver = account(managed: true, memberships: [
        membershipJson('f1',
            role: 'driver',
            permissions: ['vehicle.view', 'live.view', 'fleet.users.manage'],
            vehicles: ['v1']),
      ]);
      final mine = AccessPolicy.resolve(driver, 'vehicle:v1');
      expect(mine.can(FleetPermission.viewLiveData), isTrue);
      expect(mine.can(FleetPermission.clearDtc), isFalse);
      expect(mine.can(FleetPermission.manageUsers), isFalse,
          reason: 'صلاحية فوق حد دور السائق تُهمل ولو أرسلها الخادم');
      expect(AccessPolicy.resolve(driver, 'v2').blocked, isTrue);
    });

    test('عضوية موقوفة لا تفتح شيئاً', () {
      final driver = account(managed: true, memberships: [
        membershipJson('f1',
            role: 'driver', vehicles: ['v1'], status: 'suspended'),
      ]);
      expect(AccessPolicy.resolve(driver, 'v1').blocked, isTrue);
      expect(AccessPolicy.resolve(driver, null).blocked, isTrue);
    });

    test('حساب شخصي عضو في أسطول: مركبته بلا قيد، ومركبة الأسطول بقيد', () {
      final person = account(memberships: [
        membershipJson('f1',
            role: 'viewer', permissions: ['vehicle.view'], vehicles: ['v1']),
      ]);
      expect(AccessPolicy.resolve(person, 'mine').can(FleetPermission.clearDtc),
          isTrue);
      expect(
          AccessPolicy.resolve(person, 'v1').can(FleetPermission.viewLiveData),
          isFalse);
    });

    test('قيم مجهولة من الخادم لا ترفع الصلاحية', () {
      final m = FleetMembership.fromJson({
        'fleetId': 'f',
        'role': 'super_admin',
        'permissions': ['everything', 'dtc.clear', 'vehicle.view'],
        'status': 'active',
      })!;
      expect(m.role, FleetRole.viewer);
      expect(m.permissions, {FleetPermission.viewVehicle});
      expect(m.vehicleIds, isEmpty);
    });

    test('حدود الأدوار والافتراضي', () {
      for (final role in FleetRole.values) {
        expect(
            FleetPermission.ceiling(role)
                .containsAll(FleetPermission.defaults(role)),
            isTrue);
      }
      for (final role in [
        FleetRole.manager, FleetRole.driver, FleetRole.viewer, //
      ]) {
        expect(
            FleetPermission.defaults(role).where((p) => p.sensitive), isEmpty);
      }
      // المشاهد لا يغيّر ولا يشغّل شيئاً.
      for (final permission in [
        FleetPermission.editVehicle, FleetPermission.updateOdometer,
        FleetPermission.runDiagnostics, FleetPermission.clearDtc,
        FleetPermission.createMaintenance, FleetPermission.recordTrips,
        FleetPermission.manageUsers, FleetPermission.manageVehicles,
        FleetPermission.manageAssignments, //
      ]) {
        expect(FleetPermission.ceiling(FleetRole.viewer),
            isNot(contains(permission)));
      }
      expect(FleetPermission.values.map((p) => p.code).toSet(),
          allPermissionCodes.toSet());
    });
  });

  group('حالة السيارة', () {
    FleetVehicleState state(Map<String, dynamic> extra) =>
        FleetVehicle.fromJson(vehicleJson('v', extra: extra))!.state(_now);
    String ago(Duration d) => _now.subtract(d).toIso8601String();

    test('الصمت ليس سلامة', () {
      expect(state({}), FleetVehicleState.unavailable);
      expect(state({'lastDataAt': ago(const Duration(minutes: 1))}),
          FleetVehicleState.unavailable,
          reason: 'بيانات بلا فحص أعطال لا تعني سليمة');
      expect(
          state(
              {'activeFaults': 0, 'lastDataAt': ago(const Duration(days: 3))}),
          FleetVehicleState.disconnected);
      expect(
          state(
              {'activeFaults': 0, 'lastDataAt': ago(const Duration(hours: 3))}),
          FleetVehicleState.healthy);
    });

    test('العطل الحرج يبقى حرجاً ولو انقطعت السيارة', () {
      expect(
          state({
            'activeFaults': 2,
            'criticalFaults': 1,
            'overdueMaintenance': 3,
            'lastDataAt': ago(const Duration(days: 30)),
          }),
          FleetVehicleState.critical);
      expect(state({'activeFaults': 1}), FleetVehicleState.warning);
      expect(state({'activeFaults': 0, 'overdueMaintenance': 1}),
          FleetVehicleState.maintenance);
    });

    test('الحركة لبيانات حية فقط، والموقع الفارغ يُرفض', () {
      final v = FleetVehicle.fromJson(vehicleJson('v', extra: {
        'motion': 'moving',
        'lastDataAt': ago(const Duration(hours: 2)),
        'location': {'lat': 0, 'lng': 0, 'at': ago(Duration.zero)},
      }))!;
      expect(v.motionNow(_now), FleetMotion.unknown);
      expect(v.location, isNull);
      for (final (age, expected) in [
        (const Duration(seconds: 30), DataFreshness.live),
        (const Duration(minutes: 5), DataFreshness.recent),
        (const Duration(hours: 5), DataFreshness.historical),
        (const Duration(days: 2), DataFreshness.stale),
      ]) {
        expect(DataFreshness.of(_now.subtract(age), _now), expected);
      }
      expect(DataFreshness.of(null, _now), DataFreshness.unavailable);
    });

    test('فترات التقارير: الأسبوع من السبت والنهاية غير مشمولة', () {
      final now = DateTime(2026, 12, 17, 15); // خميس
      expect(FleetPeriod.today.range(now),
          (DateTime(2026, 12, 17), DateTime(2026, 12, 18)));
      expect(FleetPeriod.week.range(now).$1, DateTime(2026, 12, 12));
      expect(FleetPeriod.week.range(DateTime(2026, 12, 19)).$1,
          DateTime(2026, 12, 19));
      expect(FleetPeriod.month.range(now).$1, DateTime(2026, 12));
      expect(FleetPeriod.year.range(now).$1, DateTime(2026));
    });

    test('الاستهلاك يحتاج مسافة كافية', () {
      FleetReportRow row(double? km, double? liters) => FleetReportRow.fromJson(
          {'vehicleId': 'v', 'distanceKm': km, 'fuelLiters': liters})!;
      expect(row(200, 20).consumption, 10);
      expect(row(5, 3).consumption, isNull);
      expect(row(200, null).consumption, isNull);
    });
  });

  // ---------------------------------------------------------------------
  late FakeAccountServer server;
  late AuthController auth;

  AuthController createAuth(MemorySessionStore store) => AuthController(
        store: store,
        publicApi: HealthBackendApi(
            baseUrl: testBase, client: server.client(), maxRetries: 0),
        protectedApi: (auth) => HealthBackendApi(
            baseUrl: testBase,
            maxRetries: 0,
            client: SessionHttpClient(
                credentials: auth,
                accountId: auth.account?.id,
                baseUrl: testBase,
                inner: server.client())),
      );

  Future<void> signIn(FakeUser user) async {
    server = FakeAccountServer(users: [user]);
    auth = createAuth(MemorySessionStore());
    await auth.restore();
    await auth.login(username: user.username, password: user.password);
  }

  FleetController fleetFor() => FleetController(
        api: FleetApi(HealthBackendApi(
            baseUrl: testBase,
            maxRetries: 0,
            client: SessionHttpClient(
                credentials: auth,
                accountId: auth.activeAccountId,
                baseUrl: testBase,
                inner: server.client()))),
        account: () => auth.account,
        refreshAccount: auth.refreshAccount,
        preferences: AccountStorage(auth.activeAccountId).prefs,
        clock: () => _now,
      );

  group('متحكم الأسطول', () {
    test('خدمة غير منشورة تُقال كما هي، بلا بيانات مختلقة', () async {
      await signIn(
          FakeUser('u1', 'owner', 'p', memberships: [membershipJson('f1')]));
      final fleet = fleetFor();
      await fleet.load();
      await fleet.refresh();
      expect(fleet.vehicles.unavailable, isTrue);
      expect(fleet.vehicles.data, isNull);
      expect(fleet.overview.data, isNull);
      fleet.dispose();
      auth.dispose();
    });

    test('الصفحات بلا تكرار، ونتيجة بحث قديم لا تظهر', () async {
      await signIn(
          FakeUser('u1', 'owner', 'p', memberships: [membershipJson('f1')]));
      final slow = Completer<void>();
      server.route = (request, _) async {
        if (!request.url.path.endsWith('/vehicles')) return null;
        final q = request.url.queryParameters;
        final offset = int.parse(q['offset']!);
        if (q['search'] == 'slow') await slow.future;
        if (q['search'] != null) {
          return FakeAccountServer.ok({
            'results': [vehicleJson(q['search']!)],
            'totalCount': 1
          });
        }
        return FakeAccountServer.ok({
          // العنصر 29 يتكرر بين الصفحتين (أضيفت سيارة بينهما).
          'results': [
            for (var i = offset == 0 ? 0 : 29; i < (offset == 0 ? 30 : 40); i++)
              vehicleJson('v$i'),
          ],
          'totalCount': 40,
        });
      };
      final fleet = fleetFor();
      await fleet.load();
      await fleet.loadVehicles();
      expect(fleet.vehicles.data!.items, hasLength(30));
      expect(fleet.vehicles.data!.more, isTrue);
      await fleet.loadVehicles(more: true);
      expect(
          fleet.vehicles.data!.items.map((v) => v.id).toSet(), hasLength(40));
      expect(fleet.vehicles.data!.items, hasLength(40));

      fleet.setQuery(search: 'slow');
      fleet.setQuery(search: 'fast');
      await pumpEventQueue();
      slow.complete();
      await pumpEventQueue();
      expect(fleet.vehicles.data!.items.single.id, 'fast');
      fleet.dispose();
      auth.dispose();
    });

    test('تبديل الأسطول: رد متأخر للسابق يُهمل', () async {
      await signIn(FakeUser('u1', 'owner', 'p', memberships: [
        membershipJson('f1'),
        membershipJson('f2'),
      ]));
      final gate = Completer<void>();
      server.route = (request, _) async {
        final path = request.url.path;
        if (!path.endsWith('/vehicles')) return null;
        if (path.contains('/f1/')) await gate.future;
        return FakeAccountServer.ok({
          'results': [vehicleJson(path.contains('/f1/') ? 'one' : 'two')]
        });
      };
      final fleet = fleetFor();
      await fleet.load();
      final old = fleet.loadVehicles();
      await pumpEventQueue();
      await fleet.select('f2');
      gate.complete();
      await old;
      expect(fleet.vehicles.data!.items.single.id, 'two');
      // عُرف أن «two» من f2: المالك يصل إليها بصلاحيات الأسطول.
      expect(fleet.accessTo('two').membership?.fleetId, 'f2');
      fleet.dispose();
      auth.dispose();
    });

    test('نسخة للعرض بلا إنترنت، بلا مواقع، ولهذا الحساب وحده', () async {
      await signIn(
          FakeUser('u1', 'owner', 'p', memberships: [membershipJson('f1')]));
      server.route =
          (request, _) async => request.url.path.endsWith('/vehicles')
              ? FakeAccountServer.ok({
                  'results': [
                    vehicleJson('v1', extra: {
                      'location': {
                        'lat': 32.1,
                        'lng': 13.2,
                        'at': _now.toIso8601String()
                      }
                    })
                  ]
                })
              : null;
      final fleet = fleetFor();
      await fleet.load();
      await fleet.loadVehicles();
      expect(fleet.vehicles.data!.items.single.location, isNotNull);
      await pumpEventQueue();
      fleet.dispose();

      server.offline = true;
      final again = fleetFor();
      await again.load();
      await again.loadVehicles();
      expect(again.vehicles.data!.items.single.id, 'v1');
      expect(again.vehicles.error!.kind, HealthApiErrorKind.network);
      expect(again.vehicles.data!.items.single.location, isNull);
      final all = await SharedPreferences.getInstance();
      expect(all.getKeys().map(all.get).join(), isNot(contains('32.1')));
      expect((await const AccountStorage('u2').prefs()).getKeys(), isEmpty);
      again.dispose();
      auth.dispose();
    });

    test('المدير لا يمنح ما لا يملك ولا يدير مديراً', () async {
      await signIn(FakeUser('m1', 'manager', 'p', memberships: [
        membershipJson('f1', role: 'manager', permissions: [
          'vehicle.view', 'live.view', 'fleet.users.manage', //
        ]),
      ]));
      final fleet = fleetFor();
      expect(fleet.creatableRoles, [FleetRole.driver, FleetRole.viewer]);
      expect(fleet.grantable(FleetRole.driver),
          {FleetPermission.viewVehicle, FleetPermission.viewLiveData});
      FleetMember member(String role) => FleetMember.fromJson({
            'memberId': 'x',
            'username': 'x',
            'role': role,
            'status': 'active',
            'permissions': <String>[],
          })!;
      expect(fleet.canManage(member('driver')), isTrue);
      expect(fleet.canManage(member('manager')), isFalse);
      expect(fleet.canManage(member('owner')), isFalse);
      fleet.dispose();
      auth.dispose();
    });

    test('تكرار إرسال الإنشاء يحمل المفتاح نفسه', () async {
      final user = FakeUser('u1', 'owner', 'p');
      await signIn(user);
      final keys = <String?>[];
      server.route = (request, _) async {
        if (request.method != 'POST') return null;
        keys.add(request.headers['Idempotency-Key']);
        if (keys.length == 1) throw http.ClientException('lost');
        user.memberships = [membershipJson('f9')];
        return FakeAccountServer.ok({'id': 'f9', 'name': 'x'}, 201);
      };
      final fleet = fleetFor();
      final id = FleetController.newRequestId('fleet');
      const draft = FleetDraft(name: 'x');
      await expectLater(
          fleet.create(draft, id), throwsA(isA<HealthApiException>()));
      expect(fleet.membership, isNull, reason: 'لا نجاح قبل تأكيد الخادم');
      await fleet.create(draft, id);
      expect(keys.toSet(), {id});
      expect(fleet.fleetId, 'f9');
      fleet.dispose();
      auth.dispose();
    });

    test('تنبيهات الأسطول: حالة واحدة لم تتغير = تنبيه واحد', () async {
      await signIn(
          FakeUser('u1', 'owner', 'p', memberships: [membershipJson('f1')]));
      Map<String, dynamic> alert(String id, int minute) => {
            'id': id,
            'vehicleId': 'vehicle:v1',
            'type': 'newFault',
            'severity': 'critical',
            'title': 'P0300',
            'body': 'x',
            'createdAt':
                _now.subtract(Duration(minutes: minute)).toIso8601String(),
            'dedupeKey': 'P0300',
          };
      server.route = (_, __) async =>
          FakeAccountServer.ok([alert('a', 30), alert('b', 5), alert('c', 60)]);
      final fleet = fleetFor();
      await fleet.loadAlerts();
      expect(fleet.alerts.data!.map((a) => a.id), ['b']);
      expect(server.requests.last.url.path, '/api/fleets/f1/vehicles/v1',
          reason: 'سيارة خارج الصفحة المحمّلة يُطلب اسمها');
      fleet.dispose();
      auth.dispose();
    });
  });

  group('البيانات البعيدة', () {
    late DateTime now;
    late List<Map<String, dynamic>> sent;
    Object? failure;
    late FleetTelemetryReporter reporter;

    setUp(() {
      now = _now;
      sent = [];
      failure = null;
      reporter = FleetTelemetryReporter(
        clock: () => now,
        preferences: SharedPreferences.getInstance,
        send: (fleet, vehicle, sample) async {
          if (failure case final error?) throw error;
          sent.add(sample);
        },
      );
    });

    FleetSample sample(double? speed, {int? faults}) => FleetSample(
          vehicleId: 'v1',
          at: now,
          speedKmh: speed,
          activeFaults: faults,
          location: FleetLocation(latitude: 32, longitude: 13, at: now),
        );

    test('لا إرسال لكل قراءة: 15 ثانية للمتحركة ودقيقتان للواقفة', () async {
      for (var i = 0; i < 30; i++) {
        await reporter.offer('f1', sample(60));
        now = now.add(const Duration(seconds: 2));
      }
      expect(sent.length, inInclusiveRange(3, 5));
      sent.clear();
      for (var i = 0; i < 120; i++) {
        await reporter.offer('f1', sample(0));
        now = now.add(const Duration(seconds: 2));
      }
      expect(sent.length, inInclusiveRange(2, 3));
    });

    test('توقف السيارة أو عطل جديد يُرسل فوراً', () async {
      await reporter.offer('f1', sample(0, faults: 0));
      now = now.add(const Duration(seconds: 6));
      await reporter.offer('f1', sample(0, faults: 1));
      now = now.add(const Duration(seconds: 6));
      await reporter.offer('f1', sample(50, faults: 1));
      expect(sent, hasLength(3));
    });

    test('الموقع بعد موافقة السائق فقط', () async {
      await reporter.offer('f1', sample(50));
      expect(sent.single, isNot(contains('location')));
      expect(sent.single['locationSharing'], isFalse);
      await reporter.setShareLocation(true);
      now = now.add(const Duration(seconds: 20));
      await reporter.offer('f1', sample(50));
      expect(sent.last['location'], containsPair('lat', 32));
      await reporter.setShareLocation(false);
      now = now.add(const Duration(seconds: 20));
      await reporter.offer('f1', sample(50));
      expect(sent.last, isNot(contains('location')));
    });

    test('تخزين الهاتف معطّل: لا خطأ ولا موقع', () async {
      final broken = FleetTelemetryReporter(
          send: (_, __, body) async => sent.add(body),
          preferences: () async => throw StateError('storage'),
          clock: () => now);
      await broken.load();
      expect(broken.shareLocation, isNull);
      await broken.offer('f1', sample(50));
      expect(sent.single, isNot(contains('location')));
      await broken.setShareLocation(false);
      expect(broken.shareLocation, isFalse);
      broken.dispose();
    });

    test('خادم لا يستقبل: صمت ساعات، لا إلحاح', () async {
      failure = const HealthApiException('x',
          kind: HealthApiErrorKind.endpointUnavailable, statusCode: 404);
      await reporter.offer('f1', sample(50));
      failure = null;
      now = now.add(const Duration(hours: 5));
      await reporter.offer('f1', sample(50));
      expect(sent, isEmpty);
      now = now.add(const Duration(hours: 2));
      await reporter.offer('f1', sample(50));
      expect(sent, hasLength(1));
    });
  });

  group('داخل التطبيق', () {
    Vehicle vehicle(String id) => Vehicle(
        id: id,
        vin: _vin,
        vehicleName: 'سيارة $id',
        createdAt: _now,
        updatedAt: _now);

    AppController appFor() {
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
        apiClient: client,
      );
    }

    test('السائق لا يفتح سيارة غيره، ولا ينفّذ ما لا يملكه', () async {
      await signIn(FakeUser('d1', 'driver', 'p', managed: true, memberships: [
        membershipJson('f1',
            role: 'driver',
            permissions: ['vehicle.view', 'live.view'],
            vehicles: ['v1']),
      ]));
      final app = appFor();
      app.selectVehicle(vehicle('v2'));
      expect(app.vehicleDetails, isNull);
      expect(app.vehicleDetailsError, AppController.permissionDenied);
      app.selectVehicle(vehicle('v1'));
      expect(app.vehicleDetails!.id, 'v1');

      expect(await app.clearFaultCodes(), isNull);
      expect(app.error, AppController.permissionDenied);
      expect(await app.readDtc(), isNull);
      expect(await app.runComprehensiveScan(), isNull);
      expect(
          await app.addMaintenanceRecord(
              type: MaintenanceType.maintenance, title: 'زيت'),
          isNull);
      expect(app.healthError, AppController.permissionDenied);
      app.dispose();
      auth.dispose();
    });

    test('خطة الصيانة: لا يرفعها من لا يملكها، ولا هاتف جديد فارغ', () async {
      await signIn(FakeUser('m1', 'manager', 'p', managed: true, memberships: [
        membershipJson('f1',
            role: 'driver', permissions: ['vehicle.view'], vehicles: ['v1']),
        membershipJson('f2',
            role: 'manager',
            permissions: ['vehicle.view', 'maintenance.create'],
            vehicles: ['v2']),
      ]));
      final app = appFor();
      expect(app.mayUploadMaintenancePlan('vehicle:v1'), isFalse);
      expect(app.maintenanceCenter.items, isEmpty);
      expect(app.mayUploadMaintenancePlan('vehicle:v2'), isFalse);
      app.dispose();
      auth.dispose();

      final personal = AppController();
      expect(personal.mayUploadMaintenancePlan('vehicle:v1'), isTrue,
          reason: 'بلا حساب: كما كان');
      personal.dispose();
    });

    test('سحب السيارة من السائق يغلقها فوراً', () async {
      final user = FakeUser('d1', 'driver', 'p', managed: true, memberships: [
        membershipJson('f1', role: 'driver', vehicles: ['v1', 'v2']),
      ]);
      await signIn(user);
      final app = appFor();
      auth.addListener(() {});
      app.selectVehicle(vehicle('v1'));
      await pumpEventQueue();
      // المتحكم يستمع للحساب بعد بدء الخدمات؛ هنا نصله مباشرة.
      user.memberships = [
        membershipJson('f1', role: 'driver', vehicles: ['v2'])
      ];
      await auth.refreshAccount();
      expect(app.access.blocked, isTrue);
      app.deselectVehicle();
      expect(app.vehicleDetails, isNull);
      await pumpEventQueue();
      expect(
          (await app.storage.prefs()).getString('selected_vehicle_v1'), isNull);
      app.dispose();
      auth.dispose();
    });

    test('عرض سيارة من الأسطول لا ينسب إليها قراءات الجهاز', () async {
      await signIn(
          FakeUser('u1', 'owner', 'p', memberships: [membershipJson('f1')]));
      final app = appFor();
      app.selectVehicle(vehicle('v1'), viewOnly: true);
      expect(app.viewOnly, isTrue);
      expect(app.canDiagnose, isFalse);
      await pumpEventQueue();
      expect(
          (await app.storage.prefs()).getBool('vehicle_view_only_v1'), isTrue,
          reason: 'يبقى بعد إعادة فتح التطبيق');
      await app.confirmDeviceInVehicle();
      expect(app.viewOnly, isFalse);
      app.selectVehicle(vehicle('v2'));
      expect(app.viewOnly, isFalse);
      app.dispose();
      auth.dispose();
    });

    testWidgets('تبديل الحساب يبني متحكماً جديداً بلا بيانات السابق',
        (tester) async {
      await tester.runAsync(() async {
        await signIn(FakeUser('u1', 'owner', 'p'));
        server.users['omar'] = FakeUser('u2', 'omar', 'q');
      });
      AppController? shown;
      final built = <AppController>[];
      await tester.pumpWidget(AccountHost(
        auth: auth,
        create: (_, __) {
          final app = appFor();
          built.add(app);
          return app;
        },
        child: Builder(builder: (context) {
          shown = AccountHost.maybeOf(context) == null ? null : built.last;
          return const SizedBox();
        }),
      ));
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump();
        }
      }

      await settle();
      expect(shown!.storage.accountId, 'u1');
      shown!.selectVehicle(vehicle('v1'));
      await settle();

      await tester.runAsync(() async {
        await auth.logout();
      });
      await settle();
      expect(shown!.storage.accountId, isNull);
      expect(shown!.vehicleDetails, isNull);

      await tester.runAsync(() => auth.login(username: 'omar', password: 'q'));
      await settle();
      expect(shown!.storage.accountId, 'u2');
      expect(shown!.vehicleDetails, isNull);
      expect(built.toSet(), hasLength(3));
      await tester.runAsync(() async {
        final mine = await const AccountStorage('u1').prefs();
        expect(mine.containsKey('selected_vehicle_v1'), isTrue);
        final other = await const AccountStorage('u2').prefs();
        expect(other.containsKey('selected_vehicle_v1'), isFalse);
      });

      // حذف الحساب يمسح بياناته بعد إغلاق متحكمه، ولا يمس الحساب الآخر.
      shown!.selectVehicle(vehicle('v2'));
      await settle();
      await tester.runAsync(() => auth.deleteAccount('q'));
      await settle();
      expect(shown!.storage.accountId, isNull);
      await tester.runAsync(() async {
        final all = await SharedPreferences.getInstance();
        final gone = const AccountStorage('u2').prefix;
        expect(all.getKeys().where((k) => k.startsWith(gone)), isEmpty);
        final mine = await const AccountStorage('u1').prefs();
        expect(mine.containsKey('selected_vehicle_v1'), isTrue);
      });

      // خروج عادي أبقى بيانات u1 أعلاه؛ والخروج مع المسح لا يبقي منها شيئاً.
      await tester.runAsync(() => auth.login(username: 'owner', password: 'p'));
      await settle();
      expect(shown!.storage.accountId, 'u1');
      await tester.runAsync(() => auth.logout(erase: true));
      await settle();
      await tester.runAsync(() async {
        final all = await SharedPreferences.getInstance();
        final gone = const AccountStorage('u1').prefix;
        expect(all.getKeys().where((k) => k.startsWith(gone)), isEmpty);
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      auth.dispose();
    });
  });
}
