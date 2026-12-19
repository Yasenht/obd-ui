import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/pending_submission_queue.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/odometer_ledger.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/data/maintenance_plan_store.dart';
import 'package:drive_scope/data/trip_store.dart';
import 'package:drive_scope/screens/maintenance_center_screen.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/maintenance_center_controller.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:drive_scope/services/user_last_active_tracker.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/odometer_sync_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بلوتوث خامل (محاكاة برمجية فقط، لا جهاز فعلي).
class _IdleBle extends BleObdService {
  _IdleBle({this.connected = false});

  final bool connected;

  @override
  Stream<ObdConnectionStatus> get status => connected
      ? Stream.value(ObdConnectionStatus.connected)
      : const Stream.empty();
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<String> sendCommand(String command,
          {Duration timeout = const Duration(seconds: 30),
          CommandPriority priority = CommandPriority.normal}) async =>
      'NO DATA';
}

const car = 'vehicle:veh_1';

Vehicle vehicle(String id, String vin) => Vehicle(
      id: id,
      vin: vin,
      vehicleName: 'Car $id',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
final car1 = vehicle('veh_1', '1G1JC5444R7252367');
final car2 = vehicle('veh_2', '1HGCM82633A004352');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('المتحكم: رحلة ← عداد ← خادم', () {
    late List<http.Request> requests;
    late bool online;
    late int failFirst;
    late Map<String, Object?> backend;
    late http.Response? Function(http.Request request) respond;
    final controllers = <AppController>[];

    setUp(() {
      requests = [];
      online = true;
      failFirst = 0;
      backend = {};
      respond = (_) => null;
    });
    tearDown(() {
      for (final c in controllers) {
        c.dispose();
      }
      controllers.clear();
    });

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 60));

    Future<AppController> launch({bool connected = false}) async {
      final client = MockClient((request) async {
        if (!online) throw http.ClientException('offline');
        requests.add(request);
        final custom = respond(request);
        if (custom != null) return custom;
        if (request.method == 'POST' &&
            request.url.path.endsWith('/trips') &&
            failFirst > 0) {
          failFirst--;
          return http.Response('{"status":false}', 503);
        }
        Object? data;
        for (final entry in backend.entries) {
          if (request.method == 'GET' && request.url.path.endsWith(entry.key)) {
            data = entry.value;
          }
        }
        return http.Response(jsonEncode({'status': true, 'data': data}), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      });
      final controller = AppController(
        bleService: _IdleBle(connected: connected),
        healthRepository: LocalHealthRecordRepository(),
        remoteHealthRepository: RemoteHealthRecordRepository(client: client),
        healthBackendApi: HealthBackendApi(
            baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
        systemNotifier: NoopSystemNotifier(),
        backgroundHost: NoopBackgroundMonitorHost(supported: false),
        vehicleImageFiles: MemoryImageFileStore(),
      )..startServices();
      controllers.add(controller);
      controller.selectVehicle(car1);
      await settle();
      return controller;
    }

    void close(AppController controller) {
      controllers.remove(controller);
      controller.dispose();
    }

    /// 60 كم/س طوال دقيقتين = 2 كم (قراءات محاكاة، لا مركبة فعلية).
    Future<TripSummary> drive(AppController controller) async {
      expect(controller.tripLog.startTrip(), isTrue);
      final start = DateTime.now().toUtc();
      for (var s = 1; s <= 121; s += 5) {
        controller.tripLog.onLiveSample(LiveSample(
          at: start.add(Duration(seconds: s)),
          values: const {
            HealthSensorKeys.rpm: 2000,
            HealthSensorKeys.speed: 60
          },
        ));
      }
      final trip = await controller.tripLog.stopTrip();
      await settle();
      return trip!;
    }

    Future<void> initial(AppController controller, double km) async {
      await controller.maintenanceCenter.recordOdometer(OdometerReading(
        km: km,
        source: OdometerSource.manual,
        recordedAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
      ));
      await settle();
    }

    Iterable<http.Request> posts(String suffix) => requests
        .where((r) => r.method == 'POST' && r.url.path.endsWith(suffix));

    /// انقضاء مهلة إعادة المحاولة (بدل انتظارها فعلياً).
    Future<void> expireBackoff() async {
      final prefs = await SharedPreferences.getInstance();
      final queue =
          jsonDecode(prefs.getString(PendingSubmissionQueue.storageKey)!)
              as Map<String, dynamic>;
      for (final item in queue['pending'] as List) {
        (item as Map).remove('nextAttemptAt');
      }
      await prefs.setString(
          PendingSubmissionQueue.storageKey, jsonEncode(queue));
    }

    test('رحلة منتهية تحدّث العداد وتُرسل مرة واحدة بمفتاحها', () async {
      final c = await launch();
      await initial(c, 129204);
      final trip = await drive(c);
      expect(trip.distanceKm, closeTo(2, 0.05));
      final odometer = c.maintenanceCenter.currentOdometer!;
      expect(odometer.km, closeTo(129204 + trip.distanceKm!, 1e-6));
      expect(odometer.source, OdometerSource.estimated);
      expect(c.activeOdometer, same(odometer));

      // حدث الانتهاء نفسه مكرراً.
      c.tripLog.onTripCompleted!(trip);
      c.tripLog.onTripCompleted!(trip);
      await settle();
      expect(c.maintenanceCenter.currentOdometer!.km, odometer.km);

      final sent = posts('/odometer')
          .where((r) => r.body.contains('trip-accumulated'))
          .toList();
      expect(sent, hasLength(1));
      expect(sent.single.headers['Idempotency-Key'], startsWith('odo-'));
      expect(jsonDecode(sent.single.body)['source'], 'estimated');
      // أي إعادة إرسال للرحلة تحمل المفتاح نفسه.
      expect(posts('/trips').map((r) => r.headers['Idempotency-Key']).toSet(),
          {trip.id});
      expect(c.odometerSyncState(car), OdometerSyncState.synced);
    });

    test('التسجيل التلقائي مفعّل افتراضياً: قيادة بلا ضغط زر تحدّث العداد',
        () async {
      final c = await launch(connected: true);
      expect(c.tripLog.autoRecord, isTrue);
      await initial(c, 1000);
      final start = DateTime.now().toUtc();
      void sample(int s, int rpm, int speed) => c.tripLog.onLiveSample(
              LiveSample(at: start.add(Duration(seconds: s)), values: {
            HealthSensorKeys.rpm: rpm,
            HealthSensorKeys.speed: speed
          }));
      for (var s = 1; s <= 121; s += 5) {
        sample(s, 2000, 60);
      }
      expect(c.tripLog.isRecording, isTrue);
      // المحرك متوقف أكثر من دقيقة: تنتهي الرحلة وحدها.
      for (var s = 126; s <= 196; s += 5) {
        sample(s, 0, 0);
      }
      await settle();
      expect(c.tripLog.isRecording, isFalse);
      final trip = c.tripLog.trips.single;
      expect(c.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + trip.distanceKm!, 1e-6));
    });

    test('إيقاف محفوظ من إصدار سابق يُتجاهل: التسجيل تلقائي دائماً', () async {
      SharedPreferences.setMockInitialValues({TripStore.autoRecordKey: false});
      final c = await launch(connected: true);
      expect(c.tripLog.autoRecord, isTrue);
      expect(c.tripRoutes.enabled, isTrue);
      c.tripLog.onLiveSample(LiveSample(
          at: DateTime.now().toUtc(),
          values: const {
            HealthSensorKeys.rpm: 2000,
            HealthSensorKeys.speed: 60
          }));
      expect(c.tripLog.isRecording, isTrue);
    });

    test('رحلتان متتاليتان ثم إعادة تشغيل', () async {
      final c = await launch();
      await initial(c, 1000);
      final a = await drive(c);
      // الرحلة الثانية تبدأ بعد نهاية الأولى الزمنية.
      final b = TripSummary(
        id: 'trip-b',
        vehicleId: car,
        startedAt: a.endedAt!.add(const Duration(seconds: 5)),
        endedAt: a.endedAt!.add(const Duration(minutes: 5)),
        durationSeconds: 295,
        distanceKm: 3.25,
        completeness: TripCompleteness.complete,
      );
      await c.odometerSync.applyTrip(b);
      final expected = 1000 + a.distanceKm! + 3.25;
      expect(c.maintenanceCenter.currentOdometer!.km, closeTo(expected, 1e-6));
      close(c);

      final again = await launch();
      expect(
          again.maintenanceCenter.currentOdometer!.km, closeTo(expected, 1e-6));
    });

    test('بلا إنترنت: العداد يتحدّث محلياً وينتظر، ثم يُرسل مرة عند العودة',
        () async {
      online = false;
      final c = await launch();
      await initial(c, 1000);
      final trip = await drive(c);
      expect(c.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + trip.distanceKm!, 1e-6));
      expect(c.odometerSyncState(car), OdometerSyncState.pending);
      expect(requests, isEmpty);
      close(c);

      // إعادة تشغيل وما زال بلا إنترنت: لا يُفقد شيء.
      final offline = await launch();
      expect(offline.outbox.items.map((i) => i.id), contains(trip.id));
      expect(offline.odometerSyncState(car), OdometerSyncState.pending);
      close(offline);

      await expireBackoff();
      online = true;
      final back = await launch();
      await back.syncPendingSubmissions();
      await settle();
      expect(back.outbox.items.where((i) => i.id == trip.id), isEmpty);
      expect(
          posts('/odometer').where((r) => r.body.contains('trip-accumulated')),
          hasLength(1));
      expect(back.odometerSyncState(car), OdometerSyncState.synced);
      expect(back.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + trip.distanceKm!, 1e-6));
    });

    test('فشل الخادم ثم إعادة الإرسال: نفس المفتاح ولا تضاعف', () async {
      failFirst = 1;
      final c = await launch();
      await initial(c, 1000);
      final trip = await drive(c);
      expect(c.outbox.items.map((i) => i.id), contains(trip.id));
      close(c);
      await expireBackoff();
      final back = await launch();
      await back.syncPendingSubmissions();
      await settle();
      final keys =
          posts('/trips').map((r) => r.headers['Idempotency-Key']).toList();
      expect(keys.length, greaterThanOrEqualTo(2));
      expect(keys.toSet(), {trip.id});
      expect(back.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + trip.distanceKm!, 1e-6));
    });

    test('إغلاق التطبيق أثناء رحلة: تُستعاد مكتملة وتُضاف مرة', () async {
      final c = await launch();
      await initial(c, 1000);
      c.tripLog.startTrip();
      final start = DateTime.now().toUtc();
      for (var s = 1; s <= 121; s += 5) {
        c.tripLog.onLiveSample(LiveSample(
            at: start.add(Duration(seconds: s)),
            values: const {
              HealthSensorKeys.rpm: 2000,
              HealthSensorKeys.speed: 60
            }));
      }
      await c.tripLog.flush();
      close(c);
      await settle();

      final again = await launch();
      final recovered = again.tripLog.trips.single;
      expect(recovered.completeness, TripCompleteness.complete);
      expect(again.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + recovered.distanceKm!, 1e-6));
      close(again);
      final third = await launch();
      expect(third.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + recovered.distanceKm!, 1e-6));
    });

    test('رحلة حُفظت قبل إغلاق مفاجئ ولم تصل العداد: تُستكمل', () async {
      await MaintenancePlanStore().saveOdometerHistory(car, [
        OdometerReading(
            km: 500,
            source: OdometerSource.manual,
            recordedAt: DateTime.utc(2026, 11, 1)),
      ]);
      await TripStore().saveTrip(TripSummary(
        id: 'lost',
        vehicleId: car,
        startedAt: DateTime.utc(2026, 11, 2, 8),
        endedAt: DateTime.utc(2026, 11, 2, 9),
        durationSeconds: 3600,
        distanceKm: 40,
        completeness: TripCompleteness.complete,
      ));
      final c = await launch();
      expect(c.maintenanceCenter.currentOdometer!.km, closeTo(540, 1e-6));
    });

    test('حذف رحلة من السجل لا يخصم مسافتها من العداد', () async {
      final c = await launch();
      await initial(c, 1000);
      final trip = await drive(c);
      expect(await c.tripLog.deleteTrip(trip.id), isTrue);
      await settle();
      expect(c.tripLog.trips, isEmpty);
      expect(c.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + trip.distanceKm!, 1e-6));
    });

    test('حذف رحلة لم تُرسل بعد: يُلغى إرسالها ويُطلب حذفها من الخادم',
        () async {
      online = false;
      final c = await launch();
      await initial(c, 1000);
      final trip = await drive(c);
      expect(c.outbox.items.map((i) => i.id), contains(trip.id));
      expect(await c.tripLog.deleteTrip(trip.id), isTrue);
      await settle();
      expect(c.outbox.items.map((i) => i.id), isNot(contains(trip.id)));
      expect(c.outbox.items.map((i) => i.id),
          contains(AppController.tripDeleteSubmissionId(trip.id)));
      close(c);

      await expireBackoff();
      online = true;
      final back = await launch();
      await back.syncPendingSubmissions();
      await settle();
      expect(posts('/trips'), isEmpty);
      final deletes = requests.where((r) => r.method == 'DELETE').toList();
      expect(deletes, hasLength(1));
      expect(deletes.single.url.path,
          endsWith('/trips/${Uri.encodeComponent(trip.id)}'));
      expect(back.outbox.items, isEmpty);
      expect(back.outbox.failed, isEmpty);
      expect(back.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + trip.distanceKm!, 1e-6));
    });

    test('409 TRIP_DELETED: الرحلة تُحذف محلياً بصمت', () async {
      respond = (request) => request.method == 'POST' &&
              request.url.path.endsWith('/trips')
          ? http.Response(
              jsonEncode({
                'status': false,
                'messages': [
                  {'code': 'TRIP_DELETED', 'message': 'Trip was deleted'}
                ],
              }),
              409,
              headers: {'content-type': 'application/json; charset=utf-8'})
          : null;
      final c = await launch();
      await initial(c, 1000);
      final trip = await drive(c);
      await c.syncPendingSubmissions();
      await settle();
      expect(posts('/trips'), isNotEmpty);
      expect(c.outbox.items.where((i) => i.id == trip.id), isEmpty);
      expect(c.outbox.failed, isEmpty);
      expect(c.tripLog.trips.where((t) => t.id == trip.id), isEmpty);
      expect(c.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + trip.distanceKm!, 1e-6));
    });

    test('مزامنة since: حذف من جهاز آخر يُزيل الرحلة، والمؤشر وقت الخادم',
        () async {
      final c = await launch();
      await initial(c, 1000);
      final trip = await drive(c);
      await c.syncPendingSubmissions();
      close(c);

      const received = '2026-12-12T09:49:21.020Z';
      backend['/trips'] = {
        'results': [
          {'trip_id': trip.id, 'deleted': true, 'received_at': received},
        ],
        'totalCount': 1,
      };
      requests.clear();
      final second = await launch();
      final sinceSent = requests
          .where((r) => r.method == 'GET' && r.url.path.endsWith('/trips'))
          .map((r) => r.url.queryParameters['since'])
          .toList();
      expect(sinceSent, ['1970-01-01T00:00:00.000Z']);
      expect(second.tripLog.trips, isEmpty);
      expect(second.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + trip.distanceKm!, 1e-6));
      // لا طلب حذف جديد لما حذفه الخادم.
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
      close(second);

      requests.clear();
      await launch();
      expect(
          requests
              .where((r) => r.method == 'GET' && r.url.path.endsWith('/trips'))
              .map((r) => r.url.queryParameters['since']),
          [received]);
    });

    test('قيمة الخادم تحل محل المحلية؛ km: null تُبقي المحلية', () async {
      final at = DateTime.now().toUtc().subtract(const Duration(days: 1));
      final reference = OdometerReading(
          km: 1000, source: OdometerSource.manual, recordedAt: at);
      await MaintenancePlanStore().saveOdometerHistory(car, [reference]);
      backend['/odometer'] = {
        'km': 1035.7,
        'source': 'estimated',
        'reference': reference.toJson(),
        'accumulatedKm': 35.7,
        'appliedTripIds': ['other-phone'],
        'version': 1797068960982,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      };
      final c = await launch();
      expect(c.maintenanceCenter.currentOdometer!.km, closeTo(1035.7, 1e-6));
      close(c);

      SharedPreferences.setMockInitialValues({});
      await MaintenancePlanStore().saveOdometerHistory(car, [reference]);
      backend['/odometer'] = {
        'km': null,
        'source': null,
        'reference': null,
        'accumulatedKm': 0,
        'appliedTripIds': [],
        'version': 1,
      };
      final local = await launch();
      expect(local.maintenanceCenter.currentOdometer!.km, 1000);
    });

    test('تبديل المركبات: كل عداد لمركبته', () async {
      final c = await launch();
      await initial(c, 1000);
      final trip = await drive(c);
      c.selectVehicle(car2);
      await settle();
      expect(c.maintenanceCenter.currentOdometer, isNull);
      expect(c.activeOdometer, isNull);
      await initial(c, 70000);
      expect(c.maintenanceCenter.currentOdometer!.km, 70000);
      c.selectVehicle(car1);
      await settle();
      expect(c.maintenanceCenter.currentOdometer!.km,
          closeTo(1000 + trip.distanceKm!, 1e-6));
    });

    test('الخادم: رحلة من جهاز آخر عبر الواجهات الموجودة', () async {
      final end = DateTime.now().toUtc().subtract(const Duration(minutes: 5));
      backend['/trips'] = {
        'results': [
          TripSummary(
            id: 'other-phone',
            vehicleId: car,
            startedAt: end.subtract(const Duration(minutes: 20)),
            endedAt: end,
            durationSeconds: 1200,
            distanceKm: 12.5,
            completeness: TripCompleteness.complete,
          ).toBackendPayload(),
        ],
        'totalCount': 1,
      };
      await MaintenancePlanStore().saveOdometerHistory(car, [
        OdometerReading(
            km: 500,
            source: OdometerSource.manual,
            recordedAt: end.subtract(const Duration(days: 1))),
      ]);
      final c = await launch();
      expect(c.maintenanceCenter.currentOdometer!.km, closeTo(512.5, 1e-6));
      // رحلة جهاز آخر لا تُعرض كرحلة مسجّلة هنا ولا تُعاد إرسالها.
      expect(c.tripLog.trips, isEmpty);
      expect(posts('/trips'), isEmpty);
    });

    test('رسالة العودة تنتظر استعادة المركبة وعدادها عند الإقلاع', () async {
      final first = await launch();
      await initial(first, 1000);
      close(first);
      requests.clear();
      final client = MockClient((_) async => http.Response(
          jsonEncode({'status': true, 'data': null}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'}));
      final c = AppController(
        bleService: _IdleBle(),
        healthRepository: LocalHealthRecordRepository(),
        remoteHealthRepository: RemoteHealthRecordRepository(client: client),
        healthBackendApi: HealthBackendApi(
            baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
        systemNotifier: NoopSystemNotifier(),
        backgroundHost: NoopBackgroundMonitorHost(supported: false),
        vehicleImageFiles: MemoryImageFileStore(),
      );
      controllers.add(c);
      c.startServices();
      expect(c.canShowWelcomeBack, isFalse);
      await settle();
      expect(c.canShowWelcomeBack, isTrue);
      final context = c.welcomeBackContext(WelcomeBackReturn(
          lastActiveAt: DateTime.utc(2026),
          inactiveFor: const Duration(days: 3),
          variation: 0));
      expect(context.vehicleName, 'Car veh_1');
      expect(context.odometer!.km, 1000);
    });

    test('تعارض يظهر في حالة المزامنة حتى يُحل', () async {
      final c = await launch();
      await initial(c, 5000);
      expect(
          c.odometerSync.acceptAutomaticReading(OdometerReading(
              km: 4000,
              source: OdometerSource.ecu,
              recordedAt: DateTime.now().toUtc())),
          isFalse);
      await settle();
      expect(c.odometerSyncState(car), OdometerSyncState.conflict);
      await c.odometerSync.keepCurrent(car);
      expect(c.odometerSyncState(car), isNot(OdometerSyncState.conflict));
    });
  });

  group('الواجهة', () {
    Widget app(AppController controller, Widget home, {bool english = false}) =>
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light(),
            locale: Locale(english ? 'en' : 'ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: home,
          ),
        );

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    Future<AppController> seeded(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'maintenance_center.v1.odometer.$car': jsonEncode([
          OdometerReading(
                  km: 129204,
                  source: OdometerSource.manual,
                  recordedAt: DateTime.utc(2026, 11, 1))
              .toJson(),
        ]),
      });
      final controller = AppController();
      await controller.maintenanceCenter.load(car);
      await controller.odometerSync.applyTrip(TripSummary(
        id: 'a',
        vehicleId: car,
        startedAt: DateTime.utc(2026, 11, 2, 8),
        endedAt: DateTime.utc(2026, 11, 2, 9),
        durationSeconds: 3600,
        distanceKm: 35.7,
        completeness: TripCompleteness.complete,
      ));
      return controller;
    }

    for (final english in [false, true]) {
      testWidgets(
          'سجل التحديثات: السابق والفرق والمصدر (${english ? 'en' : 'ar'})',
          (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final controller = await seeded(tester);
        await tester.pumpWidget(app(controller,
            const Scaffold(body: OdometerUpdateHistory(vehicleId: car)),
            english: english));
        await settle(tester);
        expect(find.text(english ? 'Recorded trip' : 'رحلة مسجّلة'),
            findsOneWidget);
        expect(find.textContaining('129,239.7'), findsOneWidget);
        expect(find.textContaining('+35.7'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      });
    }

    testWidgets('مركز الصيانة يعرض العداد المحسوب ويفتح السجل', (tester) async {
      final controller = await seeded(tester);
      await tester.pumpWidget(app(
          controller,
          MaintenanceCenterScreen(
              controller: controller.maintenanceCenter, history: const [])));
      await settle(tester);
      expect(find.textContaining('129,240'), findsWidgets);
      expect(find.textContaining('35.7 كم من رحلات'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('odometer-history')));
      await settle(tester);
      expect(find.byType(OdometerUpdateHistory), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    testWidgets('إنقاص كبير يطلب التأكيد والسبب؛ الإلغاء لا يغيّر',
        (tester) async {
      final now = DateTime.utc(2026, 12, 1);
      final center = MaintenanceCenterController(
          store: MaintenancePlanStore(), clock: () => now);
      await center.load(car);
      await center.recordOdometer(OdometerReading(
          km: 129500,
          source: OdometerSource.manual,
          recordedAt: now.subtract(const Duration(days: 2))));
      final controller = AppController();
      await tester.pumpWidget(app(
          controller,
          MaintenanceCenterScreen(
              controller: center,
              history: const [],
              updateOdometerOnOpen: true)));
      await settle(tester);

      Future<void> enter(String value) async {
        await tester.enterText(find.byType(TextField), value);
        await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
        await settle(tester);
      }

      await enter('9999999');
      expect(find.textContaining('الحد المعقول'), findsOneWidget);
      await enter('90000');
      expect(find.text('إنقاص قراءة العداد؟'), findsOneWidget);
      await tester.tap(find.text('إلغاء').last);
      await settle(tester);
      expect(center.currentOdometer!.km, 129500);

      await tester.tap(find.text('تحديث يدوي'));
      await settle(tester);
      await enter('90000');
      await tester.tap(find.text('استبدال لوحة العدادات'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('odometer-decrease-confirm')));
      await settle(tester);
      expect(center.currentOdometer!.km, 90000);
      expect(center.currentOdometer!.note, 'استبدال لوحة العدادات');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      controller.dispose();
      center.dispose();
    });

    testWidgets('أي إنقاص يتطلب سبباً؛ «سبب آخر» يتطلب نصاً', (tester) async {
      final now = DateTime.utc(2026, 12, 1);
      final center = MaintenanceCenterController(
          store: MaintenancePlanStore(), clock: () => now);
      await center.load(car);
      await center.recordOdometer(OdometerReading(
          km: 129500,
          source: OdometerSource.manual,
          recordedAt: now.subtract(const Duration(days: 2))));
      final controller = AppController();
      await tester.pumpWidget(app(
          controller,
          MaintenanceCenterScreen(
              controller: center,
              history: const [],
              updateOdometerOnOpen: true)));
      await settle(tester);

      await tester.enterText(find.byType(TextField), '129495');
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
      await settle(tester);
      expect(find.text('إنقاص قراءة العداد؟'), findsOneWidget);
      FilledButton confirm() => tester.widget<FilledButton>(
          find.byKey(const ValueKey('odometer-decrease-confirm')));
      expect(confirm().onPressed, isNull);

      await tester.tap(find.text('سبب آخر'));
      await settle(tester);
      expect(confirm().onPressed, isNull);
      await tester.enterText(
          find.byKey(const ValueKey('odometer-decrease-other')), 'Typo fixed');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('odometer-decrease-confirm')));
      await settle(tester);
      expect(center.currentOdometer!.km, 129495);
      expect(center.currentOdometer!.source, OdometerSource.manual);
      expect(center.currentOdometer!.note, 'Typo fixed');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      controller.dispose();
      center.dispose();
    });

    testWidgets('التعارض: شرح وزر الإبقاء على الحالية', (tester) async {
      final controller = await seeded(tester);
      await controller.maintenanceCenter.load(car);
      controller.odometerSync.acceptAutomaticReading(OdometerReading(
          km: 100,
          source: OdometerSource.ecu,
          recordedAt: DateTime.utc(2026, 12, 1)));
      await tester.pumpWidget(app(controller,
          const Scaffold(body: OdometerUpdateHistory(vehicleId: car))));
      await settle(tester);
      expect(find.textContaining('فلم تُطبَّق'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('odometer-conflict-keep')));
      await settle(tester);
      expect(find.textContaining('فلم تُطبَّق'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  });
}
