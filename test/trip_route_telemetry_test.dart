import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/maintenance_plan_store.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/data/trip_route_storage.dart';
import 'package:drive_scope/data/trip_store.dart';
import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/trip_location.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/services/assistant_context_builder.dart';
import 'package:drive_scope/services/background_monitor_host.dart';
import 'package:drive_scope/services/freematics_gnss_service.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:drive_scope/services/trip_disconnect_handler.dart';
import 'package:drive_scope/services/trip_fuel_consumption_calculator.dart';
import 'package:drive_scope/services/trip_log_controller.dart';
import 'package:drive_scope/services/trip_recorder.dart';
import 'package:drive_scope/services/trip_route_tracking_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const car = 'vehicle:veh_1';
final t0 = DateTime.utc(2026, 12, 1, 8);

/// نقطة على بُعد [north] متراً تقريباً شمال نقطة البداية (بيانات اختبار).
TripLocationPoint pt(int seconds, double north, {double lng = 10}) =>
    TripLocationPoint(
      at: t0.add(Duration(seconds: seconds)),
      latitude: 20 + north / 111195,
      longitude: lng,
    );

LiveSample live(DateTime at,
        {num? rpm = 2000, num? speed = 60, Map<String, num>? extra}) =>
    LiveSample(at: at, values: {
      if (rpm != null) HealthSensorKeys.rpm: rpm,
      if (speed != null) HealthSensorKeys.speed: speed,
      ...?extra,
    });

/// جهاز محاكى: يرد على أوامر الموقع كما يرد الفيرموير.
class _FakeGnss {
  Map<String, String> values = {
    'LAT': '20.000000',
    'LNG': '10.000000',
    'SAT': '9',
    'SPD': '50',
    'ALT': '120',
    'CRS': '270',
  };
  final sent = <String>[];
  Object? error;
  Future<String> call(String command) async {
    sent.add(command);
    if (error != null) throw error!;
    return values[command] ?? 'ERROR';
  }
}

class _FailingStorage extends MemoryTripRouteStorage {
  bool fail = true;
  @override
  Future<void> append(
      String vehicleId, String tripId, List<TripLocationPoint> points) {
    if (fail) throw const FileSystemException('full');
    return super.append(vehicleId, tripId, points);
  }
}

class _Ble extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  final sent = <String>[];
  final priorities = <String, CommandPriority>{};
  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  FirmwareInfo? get firmwareInfo =>
      FirmwareInfo.parseVersion('FW=telelogger 5.2.0;BLEP=2')!
          .withCapabilities('BLEP=2;GNSS=1;CMDS=VER?,CAP?,STAT?,OBD,OBDH;'
              'OBDMODES=01,02,03,07,0A');
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async => null;
  @override
  Future<String> sendCommand(String command,
      {Duration timeout = const Duration(seconds: 30),
      CommandPriority priority = CommandPriority.normal}) async {
    final c = command.replaceAll('\r', '').trim();
    sent.add(c);
    priorities[c] = priority;
    return switch (c) {
      'LAT' => '20.123456',
      'LNG' => '10.654321',
      'BATT' => '13.9',
      'OBD 0100' => '41 00 00 18 00 00',
      'OBD 010C' => '41 0C 1F 40',
      'OBD 010D' => '41 0D 3C',
      _ => 'NO DATA',
    };
  }

  @override
  Future<void> dispose() => states.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('TripRouteFilter', () {
    List<TripLocationPoint> run(List<TripLocationPoint> input) {
      final filter = TripRouteFilter();
      return [for (final p in input) ...filter.add(p)];
    }

    test('إحداثيات غير صالحة تُرفض', () {
      TripLocationPoint bad(double lat, double lng) =>
          TripLocationPoint(at: t0, latitude: lat, longitude: lng);
      expect(run([bad(0, 0), bad(95, 10), bad(10, 200), bad(double.nan, 1)]),
          isEmpty);
    });

    test('موقع لا يتغير لا يُعتمد كبداية؛ وعند تغيّره تُسجَّل البداية', () {
      expect(run([pt(0, 0), pt(5, 0), pt(10, 0)]), isEmpty);
      final points = run([pt(0, 0), pt(5, 0), pt(10, 60), pt(15, 120)]);
      expect(
          points.map((p) => p.at), [pt(0, 0).at, pt(10, 0).at, pt(15, 0).at]);
    });

    test('موقع قديم بعيد لا يصبح بداية', () {
      // آخر موقع قبل فقد الإشارة على بعد 50 كم، ثم الموقع الصحيح.
      final points = run([pt(0, 50000), pt(5, 0), pt(10, 60)]);
      expect(points.map((p) => p.at), [pt(5, 0).at, pt(10, 0).at]);
    });

    test('التكرار والوقوف والترتيب العكسي لا تضيف نقاطاً', () {
      final points = run([
        pt(0, 0),
        pt(5, 60),
        pt(10, 60),
        pt(15, 63),
        pt(8, 300),
        pt(20, 120),
      ]);
      expect(points, hasLength(3));
    });

    test('قفزة مفردة تُرفض، وثلاث قراءات متوافقة تُعتمد', () {
      expect(
          run([pt(0, 0), pt(5, 60), pt(10, 9000), pt(15, 180)]), hasLength(3));
      final moved = run([
        pt(0, 0),
        pt(5, 60),
        pt(10, 90000),
        pt(15, 90060),
        pt(20, 90120),
      ]);
      expect(moved.last.at, pt(20, 0).at);
      // ولا يُرسم خط عبر القفزة.
      expect(TripRoute(moved).gapCount, 1);
    });
  });

  group('TripRoute', () {
    test('انقطاع حقيقي يفصل المسار، والوقوف الطويل لا', () {
      final stopped = TripRoute([pt(0, 0), pt(5, 60), pt(605, 100)]);
      expect(stopped.gapCount, 0);
      final tunnel = TripRoute([pt(0, 0), pt(5, 60), pt(125, 2000)]);
      expect(tunnel.gapCount, 1);
      expect(tunnel.segments.map((s) => s.length), [2, 1]);
      expect(TripRoute(const []).isEmpty, isTrue);
      expect(TripRoute([pt(0, 0)]).isDrawable, isFalse);
    });

    test('المسافة على الأرض صحيحة', () {
      expect(pt(0, 0).distanceTo(pt(5, 1000)), closeTo(1000, 1));
    });
  });

  group('FileTripRouteStorage', () {
    late Directory dir;
    late FileTripRouteStorage storage;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('routes');
      storage = FileTripRouteStorage(baseDirectory: () async => dir);
    });
    tearDown(() => dir.delete(recursive: true));

    test('إلحاق تدريجي، وسطر أخير ناقص لا يفسد الباقي', () async {
      await storage.append(car, 'trip-1', [pt(0, 0), pt(5, 60)]);
      await storage.append(car, 'trip-1', [pt(10, 120)]);
      final file = dir
          .listSync(recursive: true)
          .whereType<File>()
          .singleWhere((f) => f.path.endsWith('trip-1.jsonl'));
      file.writeAsStringSync('[17646', mode: FileMode.append);
      final points = await storage.read(car, 'trip-1');
      expect(points, hasLength(3));
      expect(points.last.latitude, pt(10, 120).latitude);
    });

    test('نقاط مكررة أو بترتيب عكسي تُتجاهل عند القراءة', () async {
      await storage.append(car, 'a', [pt(0, 0), pt(5, 60)]);
      await storage.append(car, 'a', [pt(0, 0), pt(5, 60), pt(10, 120)]);
      expect(await storage.read(car, 'a'), hasLength(3));
    });

    test('عزل المركبات، والحذف، والمسارات اليتيمة', () async {
      await storage.append(car, 'a', [pt(0, 0)]);
      await storage.append(car, 'b', [pt(0, 0)]);
      await storage.append('vehicle:other', 'a', [pt(0, 500)]);
      await storage.retainOnly(car, {'a'});
      expect(await storage.read(car, 'b'), isEmpty);
      expect(await storage.read(car, 'a'), hasLength(1));
      await storage.delete(car, 'a');
      expect(await storage.read(car, 'a'), isEmpty);
      expect(await storage.read('vehicle:other', 'a'), hasLength(1));
      await storage.deleteVehicle('vehicle:other');
      expect(await storage.read('vehicle:other', 'a'), isEmpty);
    });

    test('معرّف رحلة غير آمن يُرفض', () async {
      expect(
          () => storage.append(car, '../x', [pt(0, 0)]), throwsArgumentError);
    });

    test('رحلة طويلة: 6000 نقطة تُحفظ وتُقرأ', () async {
      for (var i = 0; i < 600; i++) {
        await storage.append(car, 'long', [
          for (var j = 0; j < 10; j++)
            pt((i * 10 + j) * 5, (i * 10 + j) * 60.0),
        ]);
      }
      expect(await storage.read(car, 'long'), hasLength(6000));
    });
  });

  group('FreematicsGNSSService', () {
    test('يقرأ الموقع، والإضافات بالتناوب', () async {
      final device = _FakeGnss();
      final gnss = FreematicsGNSSService(send: device.call);
      final points = [
        for (var i = 0; i < 4; i++) (await gnss.read())!,
      ];
      expect(points.first.latitude, 20);
      expect(points.first.longitude, 10);
      expect(gnss.status, GnssStatus.fix);
      expect(points[0].satellites, 9);
      expect(points[1].speedKph, 50);
      expect(points[2].altitudeM, 120);
      expect(points[3].headingDeg, 270);
      // ثلاثة أوامر لكل قراءة لا أكثر.
      expect(device.sent, hasLength(12));
    });

    test('بلا إشارة: ERROR أو صفر، ثم انتظار قبل السؤال مجدداً', () async {
      var now = t0;
      final device = _FakeGnss()..values = {};
      final gnss = FreematicsGNSSService(send: device.call, clock: () => now);
      expect(await gnss.read(), isNull);
      expect(gnss.status, GnssStatus.noFix);
      expect(await gnss.read(), isNull);
      expect(device.sent, hasLength(1));
      now = now.add(const Duration(seconds: 16));
      device.values = {'LAT': '0.000000', 'LNG': '0.000000'};
      expect(await gnss.read(), isNull);
      now = now.add(const Duration(seconds: 16));
      device.values = {'LAT': '20.5', 'LNG': '10.5'};
      expect(await gnss.read(), isNotNull);
    });

    test('مهلة أو انشغال لا يرمي ولا يستنتج غياب الوحدة', () async {
      final device = _FakeGnss()..error = TimeoutException('x');
      final gnss = FreematicsGNSSService(send: device.call);
      expect(await gnss.read(), isNull);
      expect(gnss.status, GnssStatus.unknown);
    });

    test('قراءتان متباعدتان لخط الطول والعرض تُهملان', () async {
      var now = t0;
      final gnss = FreematicsGNSSService(
        clock: () => now,
        send: (c) async {
          now = now.add(const Duration(seconds: 1));
          return '20.5';
        },
      );
      expect(await gnss.read(), isNull);
    });

    test('الإحداثيات لا تظهر في سجل البلوتوث', () {
      expect(BleObdService.redactLocation('32.887209'), '[location]');
      expect(BleObdService.redactLocation('#a:-13.191338'), '[location]');
      expect(BleObdService.redactLocation('13.90'), '13.90');
      expect(BleObdService.redactLocation('41 0C 1F 40'), '41 0C 1F 40');
    });
  });

  group('TripRouteTrackingService', () {
    late _FakeGnss device;
    late MemoryTripRouteStorage storage;
    late DateTime now;
    TripRouteTrackingService service({TripRouteStorage? store}) =>
        TripRouteTrackingService(
          gnss: FreematicsGNSSService(send: device.call, clock: () => now),
          storage: store ?? storage,
          clock: () => now,
        );
    setUp(() {
      device = _FakeGnss();
      storage = MemoryTripRouteStorage();
      now = t0;
    });

    Future<void> drive(TripRouteTrackingService s, int steps,
        {String trip = 'trip-1'}) async {
      for (var i = 0; i < steps; i++) {
        device.values['LAT'] =
            pt(0, now.difference(t0).inSeconds * 15.0).latitude.toString();
        await s.poll(vehicleId: car, tripId: trip);
        now = now.add(const Duration(seconds: 5));
      }
    }

    test('بلا موافقة: لا أوامر موقع ولا تخزين', () async {
      final s = service();
      await s.load();
      expect(s.consent, isNull);
      await drive(s, 5);
      expect(device.sent, isEmpty);
      expect(storage.files, isEmpty);
      await s.setEnabled(false);
      await drive(s, 5);
      expect(device.sent, isEmpty);
    });

    test('الموافقة محفوظة، وسحبها يوقف التسجيل', () async {
      final s = service();
      await s.setEnabled(true);
      final again = service();
      await again.load();
      expect(again.enabled, isTrue);
      await drive(again, 4);
      final sent = device.sent.length;
      await again.setEnabled(false);
      await drive(again, 4);
      expect(device.sent, hasLength(sent));
    });

    test('فاصل زمني بين القراءات مهما تكررت الدورات', () async {
      final s = service();
      await s.setEnabled(true);
      for (var i = 0; i < 10; i++) {
        await s.poll(vehicleId: car, tripId: 'trip-1');
        now = now.add(const Duration(seconds: 1));
      }
      expect(device.sent.where((c) => c == 'LAT'), hasLength(2));
    });

    test('حفظ على دفعات أثناء الرحلة، وملخص عند نهايتها', () async {
      final s = service();
      await s.setEnabled(true);
      await drive(s, 12);
      expect(storage.files, isNotEmpty, reason: 'قبل نهاية الرحلة');
      final info = await s.finish(car, 'trip-1');
      expect(info!.pointCount, 12);
      expect(info.isComplete, isTrue);
      expect(s.activeTripId, isNull);
    });

    test('إغلاق مفاجئ: ما حُفظ يبقى ويُلخَّص في التشغيل التالي', () async {
      final s = service();
      await s.setEnabled(true);
      await drive(s, 13);
      // بلا finish: عملية جديدة تقرأ الملف.
      final info = await service().finish(car, 'trip-1');
      expect(info!.pointCount, greaterThanOrEqualTo(10));
    });

    test('فشل الكتابة لا يفقد النقاط', () async {
      final failing = _FailingStorage();
      final s = service(store: failing);
      await s.setEnabled(true);
      await drive(s, 12);
      failing.fail = false;
      expect((await s.finish(car, 'trip-1'))!.pointCount, 12);
    });

    test('ما بعد نهاية الرحلة لا يُنسب إليها', () async {
      final s = service();
      await s.setEnabled(true);
      await drive(s, 12);
      final info = await s.finish(car, 'trip-1',
          endedAt: t0.add(const Duration(seconds: 25)));
      expect(info!.pointCount, 6);
    });

    test('كل رحلة بمسارها، وانقطاع الإشارة يظهر فراغاً', () async {
      final s = service();
      await s.setEnabled(true);
      await drive(s, 5, trip: 'a');
      final b0 = now;
      await drive(s, 4, trip: 'b');
      device.values = {};
      for (var i = 0; i < 30; i++) {
        await s.poll(vehicleId: car, tripId: 'b');
        now = now.add(const Duration(seconds: 5));
      }
      device.values = {'LNG': '10.000000'};
      await drive(s, 4, trip: 'b');
      final b = await s.finish(car, 'b');
      expect(b!.gapCount, 1);
      final a = await s.loadRoute(car, 'a');
      expect(a.points.last.at.isBefore(b0), isTrue);
      expect(a.points, hasLength(5));
    });

    test('رحلة بلا أي موقع: لا مسار ولا اختلاق', () async {
      device.values = {};
      final s = service();
      await s.setEnabled(true);
      await drive(s, 0);
      for (var i = 0; i < 5; i++) {
        await s.poll(vehicleId: car, tripId: 'x');
        now = now.add(const Duration(seconds: 20));
      }
      expect(await s.finish(car, 'x'), isNull);
    });
  });

  group('العداد والوقود في الرحلة', () {
    TripRecorder start({OdometerReading? odometer, String? fuelType}) =>
        TripRecorder()
          ..start(car, t0,
              odometer: odometer, fuelType: fuelType, id: 'trip-x');
    DateTime at(int s) => t0.add(Duration(seconds: s));
    OdometerReading reading(double km, OdometerSource source) =>
        OdometerReading(
            km: km,
            source: source,
            recordedAt: t0.subtract(const Duration(days: 9)));

    test('129,204 + 35.7 = 129,239.7 وقراءة البداية ثابتة', () {
      final r = start(odometer: reading(129204, OdometerSource.manual));
      // 71.4 كم/س لنصف ساعة = 35.7 كم.
      for (var s = 0; s <= 1800; s += 5) {
        r.addSample(live(at(s), speed: 71.4));
      }
      final trip = r.stop(at(1800), TripEndReason.engineOff);
      expect(trip.odometerStartKm, 129204);
      expect(trip.odometerStartSource, 'manual');
      expect(trip.odometerEndKm, closeTo(129239.7, 1e-6));
      final stored = TripSummary.fromJson(jsonDecode(jsonEncode(trip)))!;
      expect(stored.odometerStartKm, 129204);
      expect(stored.odometerEndKm, closeTo(129239.7, 1e-6));
    });

    test('عداد ECU المباشر يتقدّم على المحفوظ', () {
      final r = start(odometer: reading(129204, OdometerSource.manual));
      for (var s = 0; s <= 60; s += 5) {
        r.addSample(
            live(at(s), extra: {HealthSensorKeys.odometer: 129300 + s / 60}));
      }
      final trip = r.stop(at(60), TripEndReason.userStopped);
      expect(trip.odometerStartKm, 129300);
      expect(trip.odometerStartSource, 'ecu');
      expect(trip.odometerEndKm, 129301);
      expect(trip.odometerEndSource, 'ecu');
    });

    TripSummary fuelTrip(List<num?> levels, {String? fuelType}) {
      final r = start(fuelType: fuelType);
      for (var i = 0; i < levels.length; i++) {
        r.addSample(live(at(i * 5), extra: {
          if (levels[i] != null) HealthSensorKeys.fuelLevel: levels[i]!
        }));
      }
      return r.stop(at((levels.length - 1) * 5), TripEndReason.userStopped);
    }

    test('مستوى الخزان: وسيط أول وآخر القراءات، لا قيمة شاذة', () {
      final trip = fuelTrip([
        65, 65, 80, 64, 65, //
        ...List.filled(10, 62),
        60, 60, 41, 60, 60,
      ]);
      expect(trip.fuelStartPct, 65);
      expect(trip.fuelEndPct, 60);
      expect(trip.refuelDetected, isFalse);
    });

    test('تعبئة الوقود أثناء الرحلة تُرصد', () {
      final trip = fuelTrip([...List.filled(8, 20), ...List.filled(8, 90)]);
      expect(trip.refuelDetected, isTrue);
      expect(trip.fuelStartPct, 20);
      expect(trip.fuelEndPct, 90);
    });

    test('حساس غير مدعوم: null لا صفر', () {
      final trip = fuelTrip(List.filled(10, null));
      expect(trip.fuelStartPct, isNull);
      expect(trip.fuelEndPct, isNull);
    });

    test('اللقطة المحفوظة تحمل الوقود ونوعه (استعادة بعد إغلاق)', () {
      final r = start(fuelType: 'diesel');
      for (var s = 0; s <= 60; s += 5) {
        r.addSample(live(at(s), extra: {HealthSensorKeys.fuelLevel: 50}));
      }
      final restored =
          TripRecorder.fromSnapshot(jsonDecode(jsonEncode(r.toSnapshot())))!;
      final trip = restored.stop(at(60), TripEndReason.appClosed);
      expect(trip.fuelStartPct, 50);
      expect(trip.fuelType, 'diesel');
    });

    TripSummary trip({
      double? used,
      double? estimate,
      double? km = 35.7,
      double fuelCoverage = .95,
      double distanceCoverage = .95,
      String? fuelType,
    }) =>
        TripSummary(
          id: 't',
          vehicleId: car,
          startedAt: t0,
          endedAt: at(1800),
          durationSeconds: 1800,
          distanceKm: km,
          distanceCoverageRatio: distanceCoverage,
          fuelUsedL: used,
          fuelEstimateL: estimate,
          fuelCoverageRatio: fuelCoverage,
          fuelType: fuelType,
          completeness: TripCompleteness.complete,
        );
    const calculator = TripFuelConsumptionCalculator();

    test('3 ل على 35.7 كم ≈ 8.4 ل/100 كم (محسوب)', () {
      final result = calculator.calculate(trip(used: 3));
      expect(result.provenance, TripFuelProvenance.calculated);
      expect(result.litersPer100Km, closeTo(8.4, 0.01));
      expect(result.reliability, TripFuelReliability.good);
    });

    test('تقدير MAF منخفض الثقة للبنزين، ومرفوض للديزل', () {
      final petrol =
          calculator.calculate(trip(estimate: 3, fuelType: 'petrol'));
      expect(petrol.provenance, TripFuelProvenance.estimated);
      expect(petrol.reliability, TripFuelReliability.low);
      for (final type in ['diesel', 'ev', 'cng']) {
        final other = calculator.calculate(trip(estimate: 3, fuelType: type));
        expect(other.provenance, TripFuelProvenance.unavailable, reason: type);
        expect(other.liters, isNull);
      }
    });

    test('بلا حساس: غير متوفر، ولا معدل لرحلة قصيرة أو تغطية مختلفة', () {
      expect(calculator.calculate(trip()).reason,
          TripFuelUnavailableReason.noSensor);
      expect(
          calculator.calculate(trip(used: .1, km: .5)).litersPer100Km, isNull);
      expect(
          calculator.calculate(trip(used: 1, fuelCoverage: .4)).litersPer100Km,
          isNull);
    });

    test('رحلات قديمة بلا الحقول الجديدة تُقرأ كما هي', () {
      final old = TripSummary.fromJson({
        'id': 'old',
        'vehicleId': car,
        'startedAt': t0.toIso8601String(),
        'endedAt': at(600).toIso8601String(),
        'durationSeconds': 600,
        'distanceKm': 5,
        'completeness': 'complete',
        'gpsAvailable': false,
      })!;
      expect(old.route, isNull);
      expect(old.fuelStartPct, isNull);
      expect(old.odometerStartKm, isNull);
      expect(old.distanceKm, 5);
    });
  });

  group('إنهاء الرحلة عند فقد التواصل', () {
    test('TripDisconnectHandler: العابر لا يُنهي، والمؤكد مرة واحدة', () {
      fakeAsync((async) {
        var confirmed = 0;
        var excused = false;
        final handler = TripDisconnectHandler(
          grace: const Duration(minutes: 2),
          onConfirmed: () => confirmed++,
          isExcused: () => excused,
          clock: () => t0.add(async.elapsed),
        );
        handler.seen();
        async.elapse(const Duration(seconds: 110));
        handler.seen();
        async.elapse(const Duration(seconds: 110));
        expect(confirmed, 0);
        // فحص شامل طويل: صمت متوقع.
        excused = true;
        async.elapse(const Duration(minutes: 10));
        expect(confirmed, 0);
        excused = false;
        async.elapse(const Duration(minutes: 3));
        expect(confirmed, 1);
        async.elapse(const Duration(minutes: 30));
        expect(confirmed, 1);
        handler.seen();
        handler.stop();
        async.elapse(const Duration(minutes: 30));
        expect(confirmed, 1);
        expect(async.pendingTimers, isEmpty);
      });
    });

    Future<TripLogController> recording({
      bool connected = true,
      Duration grace = const Duration(milliseconds: 80),
      List<TripSummary>? completed,
    }) async {
      final c = TripLogController(
        store: TripStore(),
        silenceGrace: grace,
        isDeviceConnected: () => connected,
      );
      c.onTripCompleted = completed?.add;
      await c.load(car);
      c.startTrip();
      return c;
    }

    Future<void> feed(TripLogController c, {num speed = 60}) async {
      final start = DateTime.now().toUtc();
      for (var s = 0; s <= 60; s += 5) {
        c.onLiveSample(live(start.add(Duration(seconds: s)), speed: speed));
      }
    }

    test('فقد البلوتوث المؤكد: مكتملة عند آخر قراءة، وإشعار واحد', () async {
      final completed = <TripSummary>[];
      final c = await recording(connected: false, completed: completed);
      await feed(c);
      final last = c.lastSampleAt;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(c.isRecording, isFalse);
      expect(completed, hasLength(1));
      expect(completed.single.endReason, TripEndReason.connectionLost);
      expect(completed.single.completeness, TripCompleteness.complete);
      expect(completed.single.endedAt!.millisecondsSinceEpoch,
          last!.millisecondsSinceEpoch);
      expect(await c.onConnectionLost(), isNull);
      expect(completed, hasLength(1));
      c.dispose();
    });

    test('صمت المركبة: مكتملة، والنقص يُذكر إن كانت تسير', () async {
      for (final (speed, missing) in [
        (60, true),
        (0, false),
      ]) {
        SharedPreferences.setMockInitialValues({});
        final completed = <TripSummary>[];
        final c = await recording(completed: completed);
        await feed(c, speed: speed);
        await Future<void>.delayed(const Duration(milliseconds: 250));
        expect(completed.single.endReason, TripEndReason.ecuConnectionLost);
        expect(completed.single.completeness, TripCompleteness.complete);
        expect(completed.single.hasMissingData, missing, reason: '$speed');
        c.dispose();
      }
    });

    test('جهد الجهاز وحده لا يُبقي الرحلة مفتوحة', () async {
      final completed = <TripSummary>[];
      final c = await recording(completed: completed);
      await feed(c);
      final last = c.lastSampleAt;
      for (var i = 0; i < 20; i++) {
        c.onLiveSample(LiveSample(
            at: DateTime.now().toUtc().add(Duration(minutes: 5 + i)),
            values: const {HealthSensorKeys.battery: 12.6}));
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      expect(completed.single.endedAt!.millisecondsSinceEpoch,
          last!.millisecondsSinceEpoch);
      c.dispose();
    });

    test('عودة القراءات قبل المهلة تُكمل الرحلة نفسها', () async {
      final c = await recording(grace: const Duration(seconds: 5));
      await feed(c);
      final id = c.activeTrip!.id;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      c.onLiveSample(
          live(DateTime.now().toUtc().add(const Duration(seconds: 100))));
      expect(c.activeTrip!.id, id);
      expect(c.activeTrip!.gapCount, 1);
      c.dispose();
    });

    test('الرحلة تبقى محفوظة حتى لو فشل إثراؤها', () async {
      final c = await recording(grace: const Duration(seconds: 5));
      c.onFinalizing = (_) => throw StateError('route');
      await feed(c);
      final trip = (await c.stopTrip())!;
      expect((await TripStore().loadTrips(car)).trips.single.id, trip.id);
      c.dispose();
    });

    test('أسباب الانتهاء الجديدة تُحفظ وتُقرأ', () {
      for (final reason in TripEndReason.values) {
        final stored = TripSummary.fromJson(TripSummary(
          id: 'x',
          vehicleId: car,
          startedAt: t0,
          endedAt: t0.add(const Duration(minutes: 5)),
          durationSeconds: 300,
          endReason: reason,
        ).toJson())!;
        expect(stored.endReason, reason);
        expect(reason.label, isNotEmpty);
      }
    });
  });

  group('المتحكم: رحلة كاملة', () {
    late _Ble ble;
    late MemoryTripRouteStorage routes;
    late List<http.Request> requests;
    late bool online;

    Future<void> settle([int ms = 60]) =>
        Future<void>.delayed(Duration(milliseconds: ms));

    Future<AppController> launch() async {
      ble = _Ble();
      final client = MockClient((request) async {
        if (!online) throw http.ClientException('offline');
        requests.add(request);
        return http.Response(jsonEncode({'status': true, 'data': null}), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      });
      final c = AppController(
        bleService: ble,
        healthRepository: LocalHealthRecordRepository(),
        remoteHealthRepository: RemoteHealthRecordRepository(client: client),
        healthBackendApi: HealthBackendApi(
            baseUrl: 'https://api.test/api', client: client, maxRetries: 0),
        systemNotifier: NoopSystemNotifier(),
        backgroundHost: NoopBackgroundMonitorHost(supported: false),
        vehicleImageFiles: MemoryImageFileStore(),
        tripRouteStorage: routes,
      )..startServices();
      await c.monitoringSettings.load();
      c.selectVehicle(Vehicle(
        id: 'veh_1',
        vin: '1G1JC5444R7252367',
        vehicleName: 'Car',
        createdAt: t0,
        updatedAt: t0,
      ));
      ble.states.add(ObdConnectionStatus.connected);
      await settle();
      return c;
    }

    setUp(() {
      routes = MemoryTripRouteStorage();
      requests = [];
      online = true;
    });

    Future<void> seedOdometer() =>
        MaintenancePlanStore().saveOdometerHistory(car, [
          OdometerReading(
              km: 129204,
              source: OdometerSource.manual,
              recordedAt: DateTime.utc(2026, 1, 1)),
        ]);

    void feed(AppController c) {
      final start = DateTime.now().toUtc();
      for (var s = 1; s <= 121; s += 5) {
        c.tripLog.onLiveSample(live(start.add(Duration(seconds: s))));
      }
    }

    test('فصل مقصود: تُحفظ الرحلة ويُحدَّث العداد مرة واحدة', () async {
      await seedOdometer();
      final c = await launch();
      c.tripLog.startTrip();
      feed(c);
      await c.disconnect();
      ble.states.add(ObdConnectionStatus.disconnected);
      await settle(150);
      final trip = c.tripLog.trips.single;
      expect(trip.endReason, TripEndReason.deviceDisconnected);
      expect(trip.odometerStartKm, 129204);
      expect(trip.odometerEndKm, closeTo(129204 + trip.distanceKm!, 1e-6));
      expect(c.maintenanceCenter.currentOdometer!.km,
          closeTo(trip.odometerEndKm!, 1e-6));
      // أحداث انقطاع مكررة.
      ble.states.add(ObdConnectionStatus.disconnected);
      await c.tripLog.onConnectionLost();
      c.tripLog.onTripCompleted!(trip);
      await settle();
      expect(c.tripLog.trips, hasLength(1));
      expect(c.maintenanceCenter.currentOdometer!.km,
          closeTo(trip.odometerEndKm!, 1e-6));
      c.dispose();
    });

    for (final status in [
      ObdConnectionStatus.reconnecting,
      ObdConnectionStatus.disconnected,
      ObdConnectionStatus.error,
    ]) {
      test('انقطاع مفاجئ (${status.name}) يُنهي الرحلة فوراً ويحفظها',
          () async {
        final c = await launch();
        c.tripLog.startTrip();
        feed(c);
        final id = c.tripLog.activeTrip!.id;
        final last = c.tripLog.lastSampleAt!;
        ble.states.add(status);
        await Future<void>.delayed(Duration.zero);
        expect(c.tripLog.isRecording, isFalse);

        // قراءة كانت في الطريق لا تبدأ رحلة جديدة والجهاز منقطع.
        c.tripLog.onLiveSample(live(DateTime.now().toUtc()));
        expect(c.tripLog.isRecording, isFalse);

        await settle(150);
        final trip = c.tripLog.trips.single;
        expect(trip.id, id);
        expect(trip.endReason, TripEndReason.connectionLost);
        expect(trip.completeness, TripCompleteness.complete);
        expect(trip.endedAt!.millisecondsSinceEpoch,
            last.millisecondsSinceEpoch);
        expect((await TripStore().loadTrips(car)).trips, hasLength(1));

        // عاد الاتصال والمحرك يعمل: رحلة جديدة مستقلة.
        ble.states.add(ObdConnectionStatus.connected);
        await settle();
        c.tripLog.onLiveSample(live(DateTime.now().toUtc()));
        expect(c.tripLog.isRecording, isTrue);
        expect(c.tripLog.activeTrip!.id, isNot(id));
        c.dispose();
      });
    }

    test('الموقع يُقرأ ضمن الدورة الحية: أثناء رحلة تلقائياً وبأولوية منخفضة',
        () async {
      final c = await launch();
      await settle();
      for (var i = 0; i < 4 && !c.tripLog.isRecording; i++) {
        await c.monitor.sensorTick();
      }
      expect(c.tripLog.isRecording, isTrue, reason: 'التسجيل التلقائي');
      await c.monitor.sensorTick();
      expect(ble.sent, containsAllInOrder(['LAT', 'LNG']));
      expect(ble.priorities['LAT'], CommandPriority.low);
      // انتهت الرحلة: لا قراءة موقع.
      await c.tripLog.stopTrip();
      final asked = ble.sent.where((x) => x == 'LAT').length;
      await c.monitor.sensorTick();
      expect(ble.sent.where((x) => x == 'LAT').length, asked);
      c.dispose();
    });

    test('المسار يُربط بالرحلة، ويُحذف معها، ولا تخرج إحداثياته', () async {
      await seedOdometer();
      final c = await launch();
      c.tripLog.startTrip();
      final id = c.tripLog.activeTrip!.id;
      final now = DateTime.now().toUtc();
      await routes.append(car, id, [
        for (var i = 1; i <= 5; i++)
          TripLocationPoint(
              at: now.add(Duration(seconds: i * 5)),
              latitude: 33.123456 + i / 1000,
              longitude: 12.654321),
      ]);
      feed(c);
      final trip = (await c.tripLog.stopTrip())!;
      await settle();
      expect(trip.route!.pointCount, 5);
      expect(c.tripLog.trips.single.route!.pointCount, 5);
      expect((await TripStore().loadTrips(car)).trips.single.route, isNotNull);

      final sent = requests
          .where((r) => r.url.path.endsWith('/trips') && r.method == 'POST')
          .toList();
      expect(sent, isNotEmpty);
      final gps = jsonDecode(sent.last.body)['gps'] as Map;
      expect(gps['available'], isTrue);
      expect(gps['point_count'], 5);
      for (final request in requests) {
        expect(request.body, isNot(contains('33.12')));
        expect(request.body, isNot(contains('12.65')));
      }
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        expect('${prefs.get(key)}', isNot(contains('12.654321')));
      }
      final attachment =
          const AssistantContextBuilder(language: 'ar').tripAttachment(trip);
      expect(jsonEncode(attachment.inline), isNot(contains('oute')));

      await c.tripLog.deleteTrip(id);
      await settle();
      expect(routes.files, isEmpty);
      c.dispose();
    });

    test('بلا إنترنت: الرحلة والمسار محلياً، والرحلة تنتظر الإرسال', () async {
      online = false;
      final c = await launch();
      c.tripLog.startTrip();
      final id = c.tripLog.activeTrip!.id;
      feed(c);
      await c.tripLog.stopTrip();
      await settle();
      expect(c.outbox.items.map((i) => i.id), contains(id));
      c.dispose();
    });

    test('إغلاق مفاجئ أثناء رحلة: تُستعاد بمسارها وعدادها', () async {
      await seedOdometer();
      final first = await launch();
      first.tripLog.startTrip();
      final id = first.tripLog.activeTrip!.id;
      final now = DateTime.now().toUtc();
      feed(first);
      await first.tripLog.flush();
      await routes.append(car, id, [
        for (var i = 1; i <= 3; i++)
          TripLocationPoint(
              at: now.add(Duration(seconds: i * 5)),
              latitude: 33.1 + i / 1000,
              longitude: 12.6),
      ]);
      first.dispose();
      await settle();
      final again = await launch();
      await settle(120);
      final trip = again.tripLog.trips.single;
      expect(trip.id, id);
      expect(trip.endReason, TripEndReason.appClosed);
      expect(trip.route!.pointCount, 3);
      expect(trip.odometerStartKm, 129204);
      expect(again.maintenanceCenter.currentOdometer!.km,
          closeTo(129204 + trip.distanceKm!, 1e-6));
      again.dispose();
    });
  });
}
