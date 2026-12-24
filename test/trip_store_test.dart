import 'dart:convert';

import 'package:drive_scope/data/trip_store.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/trip_log_controller.dart';
import 'package:drive_scope/services/trip_recorder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final DateTime t0 = DateTime.utc(2026, 11, 20, 8);
const String vehicleA = 'vehicle:1';
const String vehicleB = 'vehicle:2';

TripSummary trip(
  String id, {
  String vehicleId = vehicleA,
  int startOffsetMinutes = 0,
  TripCompleteness completeness = TripCompleteness.complete,
  double? km = 1,
}) {
  final start = t0.add(Duration(minutes: startOffsetMinutes));
  return TripSummary(
    id: id,
    vehicleId: vehicleId,
    startedAt: start,
    endedAt: start.add(const Duration(minutes: 5)),
    endReason: TripEndReason.userStopped,
    durationSeconds: 300,
    distanceKm: km,
    completeness: completeness,
  );
}

LiveSample live(int seconds, {num speed = 50, num rpm = 1800}) => LiveSample(
      at: t0.add(Duration(seconds: seconds)),
      values: <String, num>{
        HealthSensorKeys.speed: speed,
        HealthSensorKeys.rpm: rpm,
      },
    );

Future<void> settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('TripStore', () {
    test('حفظ وتحميل الرحلات الأحدث أولاً ومجزأة حسب المركبة', () async {
      final store = TripStore();
      await store.saveTrip(trip('old', startOffsetMinutes: 0));
      await store.saveTrip(trip('new', startOffsetMinutes: 60));
      await store.saveTrip(trip('other', vehicleId: vehicleB));

      final a = await store.loadTrips(vehicleA);
      expect(a.trips.map((t) => t.id), ['new', 'old']);
      expect(a.warning, isNull);
      final b = await store.loadTrips(vehicleB);
      expect(b.trips.map((t) => t.id), ['other']);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().every((key) => key.startsWith('trip_log_v1.')),
          isTrue);
    });

    test('الاستبدال بالمعرّف نفسه والحذف', () async {
      final store = TripStore();
      await store.saveTrip(trip('x', km: 1));
      await store.saveTrip(trip('x', km: 2));
      var loaded = await store.loadTrips(vehicleA);
      expect(loaded.trips, hasLength(1));
      expect(loaded.trips.single.distanceKm, 2);

      expect(await store.deleteTrip(vehicleA, 'x'), isTrue);
      expect(await store.deleteTrip(vehicleA, 'x'), isFalse);
      loaded = await store.loadTrips(vehicleA);
      expect(loaded.trips, isEmpty);
    });

    test('الحد الأقصى للرحلات يحتفظ بالأحدث', () async {
      final store = TripStore(maxTripsPerVehicle: 5);
      for (var i = 0; i < 8; i++) {
        await store.saveTrip(trip('t$i', startOffsetMinutes: i * 10));
      }
      final loaded = await store.loadTrips(vehicleA);
      expect(loaded.trips.map((t) => t.id), ['t7', 't6', 't5', 't4', 't3']);
    });

    test('الحد الافتراضي 200 رحلة', () {
      expect(TripStore().maxTripsPerVehicle, 200);
    });

    test('JSON تالف بالكامل يُنسخ احتياطياً ولا يُمسح بصمت', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        TripStore.tripsKey(vehicleA): '{not json',
      });
      final store = TripStore();
      final loaded = await store.loadTrips(vehicleA);
      expect(loaded.trips, isEmpty);
      expect(loaded.backedUp, isTrue);
      expect(loaded.warning, isNotNull);

      final prefs = await SharedPreferences.getInstance();
      final backup =
          jsonDecode(prefs.getString(TripStore.tripsBackupKey(vehicleA))!)
              as List;
      expect(backup, contains('{not json'));

      // الحفظ بعد ذلك يعمل والنسخة الاحتياطية تبقى.
      await store.saveTrip(trip('fresh'));
      expect((await store.loadTrips(vehicleA)).trips.single.id, 'fresh');
      expect(prefs.getString(TripStore.tripsBackupKey(vehicleA)), isNotNull);
    });

    test('السجلات التالفة تُتخطّى وتُنسخ احتياطياً والسليمة تبقى', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        TripStore.tripsKey(vehicleA): jsonEncode(<Object?>[
          trip('good').toJson(),
          <String, dynamic>{'id': 'broken'},
          42,
        ]),
      });
      final store = TripStore();
      final loaded = await store.loadTrips(vehicleA);
      expect(loaded.trips.map((t) => t.id), ['good']);
      expect(loaded.skippedEntries, 2);

      final prefs = await SharedPreferences.getInstance();
      final backup =
          jsonDecode(prefs.getString(TripStore.tripsBackupKey(vehicleA))!)
              as List;
      expect(backup, hasLength(2));

      // التحميل مرة أخرى نظيف ولا يكرر النسخة الاحتياطية.
      final again = await store.loadTrips(vehicleA);
      expect(again.skippedEntries, 0);
      expect(
          (jsonDecode(prefs.getString(TripStore.tripsBackupKey(vehicleA))!)
                  as List)
              .length,
          2);
    });

    test('لقطة الرحلة الجارية: حفظ وتحميل ومسح مع الفهرس', () async {
      final store = TripStore();
      final recorder = TripRecorder()..start(vehicleA, t0, id: 'live');
      for (var s = 0; s <= 10; s++) {
        recorder.addSample(live(s));
      }
      await store.saveInProgress(vehicleA, recorder.toSnapshot());
      expect(await store.inProgressVehicleIds(), [vehicleA]);

      final loaded = await store.loadInProgress(vehicleA);
      expect(loaded.corrupted, isFalse);
      final restored = TripRecorder.fromSnapshot(loaded.snapshot);
      expect(restored, isNotNull);
      expect(restored!.sampleCount, 11);

      await store.clearInProgress(vehicleA);
      expect(await store.inProgressVehicleIds(), isEmpty);
      expect((await store.loadInProgress(vehicleA)).snapshot, isNull);
    });

    test('لقطة جارية تالفة تُنقل للنسخة الاحتياطية', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        TripStore.inProgressKey(vehicleA): 'garbage{',
        TripStore.inProgressIndexKey: jsonEncode([vehicleA]),
      });
      final store = TripStore();
      final loaded = await store.loadInProgress(vehicleA);
      expect(loaded.corrupted, isTrue);
      expect(loaded.snapshot, isNull);
      expect(await store.inProgressVehicleIds(), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(TripStore.inProgressBackupKey(vehicleA)),
          contains('garbage{'));
    });

    test('إعداد التسجيل التلقائي محفوظ', () async {
      final store = TripStore();
      expect(await store.loadAutoRecord(), isNull);
      await store.saveAutoRecord(true);
      expect(await TripStore().loadAutoRecord(), isTrue);
    });
  });

  group('TripLogController', () {
    test('التسجيل التلقائي يبدأ مع rpm>0 وينتهي بتوقف المحرك المستمر',
        () async {
      final store = TripStore();
      final controller = TripLogController(store: store, clock: () => t0);
      final completed = <TripSummary>[];
      controller.onTripCompleted = completed.add;
      await controller.load(vehicleA);
      await controller.setAutoRecord(true);

      controller.onLiveSample(live(0, rpm: 0, speed: 0));
      expect(controller.isRecording, isFalse);

      for (var s = 1; s <= 60; s++) {
        controller.onLiveSample(live(s));
      }
      expect(controller.isRecording, isTrue);
      expect(controller.activeTrip!.isActive, isTrue);

      for (var s = 61; s <= 125; s++) {
        controller.onLiveSample(live(s, rpm: 0, speed: 0));
      }
      await settle();

      expect(controller.isRecording, isFalse);
      expect(completed, hasLength(1));
      final done = completed.single;
      expect(done.endReason, TripEndReason.engineOff);
      expect(done.startedAt, t0.add(const Duration(seconds: 1)));
      expect(done.endedAt, t0.add(const Duration(seconds: 61)));
      expect(done.completeness, TripCompleteness.complete);
      expect(controller.trips.single.id, done.id);
      expect((await store.loadTrips(vehicleA)).trips.single.id, done.id);
      expect(await store.inProgressVehicleIds(), isEmpty);
      controller.dispose();
    });

    test('الإيقاف اليدوي لا يتبعه بدء تلقائي حتى يتوقف المحرك', () async {
      final controller = TripLogController(store: TripStore(), clock: () => t0);
      await controller.load(vehicleA);
      await controller.setAutoRecord(true);
      for (var s = 0; s <= 40; s++) {
        controller.onLiveSample(live(s));
      }
      expect(controller.isRecording, isTrue);
      final stopped = await controller.stopTrip();
      expect(stopped!.endReason, TripEndReason.userStopped);

      controller.onLiveSample(live(41));
      expect(controller.isRecording, isFalse);
      controller.onLiveSample(live(42, rpm: 0, speed: 0));
      controller.onLiveSample(live(50));
      expect(controller.isRecording, isTrue);
      controller.dispose();
    });

    test('بعد إنهاء يدوي: اتصال جديد بالجهاز يعيد التسجيل التلقائي', () async {
      final controller = TripLogController(
          store: TripStore(), clock: () => t0, alwaysAutoRecord: true);
      await controller.load(vehicleA);
      controller.onLiveSample(live(1));
      expect(controller.isRecording, isTrue);
      await controller.stopTrip();
      controller.onLiveSample(live(2));
      expect(controller.isRecording, isFalse, reason: 'أنهاها المستخدم');
      controller.onDeviceConnected();
      controller.onLiveSample(live(3));
      expect(controller.isRecording, isTrue);
      controller.dispose();
    });

    test('انقطاع الاتصال يُنهي الرحلة كمكتملة', () async {
      var now = t0;
      final controller =
          TripLogController(store: TripStore(), clock: () => now);
      await controller.load(vehicleA);
      expect(controller.startTrip(), isTrue);
      expect(controller.startTrip(), isFalse);
      for (var s = 0; s <= 60; s++) {
        controller.onLiveSample(live(s));
      }
      now = t0.add(const Duration(seconds: 90));
      final summary = await controller.onConnectionLost();
      expect(summary!.endReason, TripEndReason.connectionLost);
      expect(summary.completeness, TripCompleteness.complete);
      expect(summary.endedAt, t0.add(const Duration(seconds: 60)));
      expect(controller.totals.completeCount, 1);
      expect(controller.totals.partialCount, 0);
      controller.dispose();
    });

    test('رحلة مقطوعة من جلسة سابقة تُستعاد كمكتملة (appClosed)', () async {
      final store = TripStore();
      final first = TripLogController(store: store, clock: () => t0);
      await first.load(vehicleA);
      first.startTrip();
      for (var s = 0; s <= 90; s++) {
        first.onLiveSample(live(s));
      }
      // إغلاق مفاجئ: dispose يحفظ اللقطة ولا يُنهي الرحلة.
      first.dispose();
      await settle();
      expect(await store.inProgressVehicleIds(), [vehicleA]);

      final second = TripLogController(store: store, clock: () => t0);
      final completed = <TripSummary>[];
      second.onTripCompleted = completed.add;
      await second.load(vehicleA);

      expect(completed, hasLength(1));
      expect(completed.single.endReason, TripEndReason.appClosed);
      expect(completed.single.completeness, TripCompleteness.complete);
      expect(completed.single.sampleCount, 91);
      expect(second.trips.single.id, completed.single.id);
      expect(second.warning, contains('استُعيدت'));
      expect(await store.inProgressVehicleIds(), isEmpty);
      second.dispose();
    });

    test('تغيير المركبة أثناء التسجيل يُنهي الرحلة كمكتملة', () async {
      final store = TripStore();
      final controller = TripLogController(store: store, clock: () => t0);
      await controller.load(vehicleA);
      controller.startTrip();
      for (var s = 0; s <= 60; s++) {
        controller.onLiveSample(live(s));
      }
      await controller.load(vehicleB);
      expect(controller.isRecording, isFalse);
      expect(controller.trips, isEmpty);
      final a = await store.loadTrips(vehicleA);
      expect(a.trips.single.endReason, TripEndReason.unknown);
      expect(a.trips.single.completeness, TripCompleteness.complete);
      controller.dispose();
    });

    test('بلا مركبة لا يُسجَّل شيء', () async {
      final controller = TripLogController(store: TripStore(), clock: () => t0);
      await controller.load(null);
      await controller.setAutoRecord(true);
      controller.onLiveSample(live(0));
      expect(controller.isRecording, isFalse);
      expect(controller.startTrip(), isFalse);
      controller.dispose();
    });
  });
}
