// DS-15: مسافة الرحلة كانت تضيع عند تباعد القراءات عن 10 ثوانٍ.
import 'package:drive_scope/data/trip_store.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/trip_location.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/screens/trips_screen.dart' show formatTripKm;
import 'package:drive_scope/services/trip_fuel_consumption_calculator.dart';
import 'package:drive_scope/services/trip_gap_estimator.dart';
import 'package:drive_scope/services/trip_log_controller.dart';
import 'package:drive_scope/services/trip_odometer_update_handler.dart';
import 'package:drive_scope/services/trip_recorder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final t0 = DateTime.utc(2026, 12, 22, 8);
DateTime at(num s) => t0.add(Duration(milliseconds: (s * 1000).round()));
LiveSample drive(num s, num speed, {num? fuelRate}) =>
    LiveSample(at: at(s), values: {
      HealthSensorKeys.speed: speed,
      HealthSensorKeys.rpm: 2000,
      if (fuelRate != null) HealthSensorKeys.fuelRate: fuelRate,
    });

/// شمالاً: درجة العرض نحو 111.195 كم.
TripLocationPoint north(num s, double km) =>
    TripLocationPoint(at: at(s), latitude: 32 + km / 111.195, longitude: 13);

/// رحلة 60 كم/س فيها انقطاع من [from] إلى [to].
TripSummary withGap(num from, num to,
    {num speed = 60, num after = 60, bool odometer = false}) {
  final r = TripRecorder()
    ..start('vehicle:1', t0,
        id: 't',
        odometer: odometer
            ? OdometerReading(
                km: 1000,
                recordedAt: t0,
                source: OdometerSource.values
                    .firstWhere((s) => s != OdometerSource.estimated))
            : null);
  for (var s = 0; s <= from; s += 5) {
    r.addSample(drive(s, s == from ? speed : 60));
  }
  for (var s = to; s <= to + 60; s += 5) {
    r.addSample(drive(s, s == to ? after : 60));
  }
  return r.stop(at(to + 60), TripEndReason.userStopped);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<TripSummary> background(Duration? interval) async {
    var now = t0;
    final log = TripLogController(
      store: TripStore(),
      clock: () => now,
      alwaysAutoRecord: true,
      readInterval: interval == null ? null : () => interval,
    );
    await log.load('vehicle:1');
    // الفيرموير القديم في الخلفية: 10 ث انتظار + زمن القراءة نفسها.
    for (var s = 0.0; s <= 1200; s += 10.6) {
      now = at(s);
      log.onLiveSample(drive(s, 60));
    }
    final trip = (await log.stopTrip())!;
    log.dispose();
    return trip;
  }

  test('20 دقيقة في الخلفية بالفيرموير القديم: 20 كم مقاسة لا صفر', () async {
    final trip = await background(const Duration(seconds: 10));
    expect(trip.distanceKm, closeTo(20, 0.3));
    expect(trip.gapCount, 0);
    expect(trip.estimatedDistanceKm, 0, reason: 'قراءة بطيئة عمداً: مقاسة');
    expect(trip.completenessReasons, isEmpty);
    // وبلا معرفة الفترة: لا تضيع، لكنها تُعلَّم تقديراً.
    final unknown = await background(null);
    expect(unknown.distanceKm, closeTo(20, 0.3));
    expect(unknown.measuredDistanceKm, 0);
  });

  test('الحد المقبول لا يتجاوز 30 ث مهما كانت الفترة', () async {
    var now = t0;
    final log = TripLogController(
        store: TripStore(),
        clock: () => now,
        alwaysAutoRecord: true,
        readInterval: () => const Duration(minutes: 5));
    await log.load('vehicle:1');
    for (final s in [0, 30, 61]) {
      now = at(s);
      log.onLiveSample(drive(s, 60));
    }
    expect(log.activeTrip!.gapCount, 1);
    log.dispose();
  });

  group('تقدير الانقطاع القصير', () {
    test('متحركة قبله وبعده: متوسط السرعتين، منفصلاً ومُعلناً', () {
      final trip = withGap(60, 100, speed: 60, after: 90);
      expect(trip.estimatedDistanceKm, closeTo(75 * 40 / 3600, 1e-9));
      expect(trip.hasEstimatedDistance, isTrue);
      expect(trip.completenessReasons.first, contains('قُدّرت'));
      expect(formatTripKm(trip), startsWith('≈'));
      expect(trip.hasMissingData, isTrue);
    });

    test('واقفة عند أحد الطرفين أو أطول من دقيقة: لا تقدير', () {
      for (final trip in [
        withGap(60, 100, speed: 0),
        withGap(60, 100, after: 0),
        withGap(60, 125),
      ]) {
        expect(trip.estimatedDistanceKm, 0);
        expect(trip.distanceGaps, hasLength(1));
        expect(trip.completenessReasons.first, contains('لم تُحتسب'));
        expect(formatTripKm(trip), isNot(startsWith('≈')));
      }
    });
  });

  group('تقدير الانقطاع الأطول من الموقع', () {
    test('خط بين موقعين ناقصاً ما قيس، والعداد يتبعه', () {
      // انقطاع 60..300 ث: 4 كم بسرعة 60.
      final trip = withGap(60, 300, odometer: true);
      final before = trip.distanceKm!;
      final result = TripGapEstimator.applyRoute(trip, [
        for (var s = 0; s <= 55; s += 5) north(s, s / 60),
        for (var s = 305; s <= 360; s += 5) north(s, s / 60),
      ]);
      expect(result.estimatedDistanceKm, closeTo(4, 0.02));
      expect(result.distanceKm, closeTo(before + 4, 0.02));
      expect(result.distanceGaps, isEmpty);
      expect(result.odometerEndKm, closeTo(1000 + result.distanceKm!, 1e-6));
      expect(result.completenessReasons.first, contains('قُدّرت'));
      expect(
          const TripOdometerUpdateHandler()
              .evaluate(result, now: at(400))
              .trip!
              .km,
          closeTo(result.distanceKm!, 1e-9));
    });

    test('مواقع لا تكفي أو غير معقولة: لا مسافة مخترعة', () {
      final trip = withGap(60, 300);
      for (final (name, points) in [
        ('بلا مسار', <TripLocationPoint>[]),
        ('لا موقع بعده', [north(50, 0), north(55, 0.1)]),
        ('موقع قديم والسيارة تتحرك', [north(5, 0), north(302, 4)]),
        ('أول موقع متأخر', [north(58, 0), north(345, 4)]),
        ('تذبذب وقوف', [north(58, 0), north(302, 0.1)]),
        ('قفزة خاطئة', [north(58, 0), north(302, 60)]),
      ]) {
        expect(TripGapEstimator.applyRoute(trip, points).distanceKm,
            trip.distanceKm,
            reason: name);
      }
      final long = withGap(60, 60 + 31 * 60);
      expect(
          TripGapEstimator.applyRoute(long, [north(58, 0), north(1922, 20)])
              .estimatedDistanceKm,
          0);
    });
  });

  test('الوقود لا يُقسم على المسافة المقدَّرة', () {
    TripSummary trip(double estimated) => TripSummary(
          id: 't',
          vehicleId: 'vehicle:1',
          startedAt: t0,
          endedAt: at(1200),
          durationSeconds: 1200,
          distanceKm: 20 + estimated,
          estimatedDistanceKm: estimated,
          distanceCoverageRatio: .9,
          fuelUsedL: 1.6,
          fuelCoverageRatio: .9,
          sampleCount: 100,
          completeness: TripCompleteness.complete,
        );
    const calculator = TripFuelConsumptionCalculator();
    final plain = calculator.calculate(trip(0));
    final bridged = calculator.calculate(trip(5));
    expect(plain.litersPer100Km, closeTo(8, 1e-9));
    expect(bridged.litersPer100Km, plain.litersPer100Km);
  });

  test('الحفظ والاستعادة، والرحلات القديمة كما هي', () {
    final r = TripRecorder()..start('vehicle:1', t0, id: 't');
    for (final s in [0, 5, 40, 45, 200, 205]) {
      r.addSample(drive(s, 60));
    }
    final copy = TripRecorder.fromSnapshot(r.toSnapshot())!;
    final trip = copy.stop(at(205), TripEndReason.appClosed);
    expect(trip.toJson(), r.stop(at(205), TripEndReason.appClosed).toJson());
    expect(trip.distanceGaps, hasLength(1));
    expect(TripSummary.fromJson(trip.toJson())!.toJson(), trip.toJson());

    final old = trip.toJson()
      ..remove('estimatedDistanceKm')
      ..remove('distanceGaps')
      ..['distanceKm'] = 7.5;
    final loaded = TripSummary.fromJson(old)!;
    expect(loaded.distanceKm, 7.5);
    expect(loaded.hasEstimatedDistance, isFalse);
  });
}
