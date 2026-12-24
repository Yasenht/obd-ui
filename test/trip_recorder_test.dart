import 'dart:convert';

import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/trip_recorder.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime t0 = DateTime.utc(2026, 11, 20, 8);
const String vehicle = 'vehicle:42';

LiveSample sample(
  num seconds, {
  num? speed,
  num? rpm,
  num? coolant,
  num? fuelRate,
  num? maf,
  num? odometer,
}) {
  return LiveSample(
    at: t0.add(Duration(milliseconds: (seconds * 1000).round())),
    values: <String, num>{
      if (speed != null) HealthSensorKeys.speed: speed,
      if (rpm != null) HealthSensorKeys.rpm: rpm,
      if (coolant != null) HealthSensorKeys.coolant: coolant,
      if (fuelRate != null) HealthSensorKeys.fuelRate: fuelRate,
      if (maf != null) HealthSensorKeys.maf: maf,
      if (odometer != null) HealthSensorKeys.odometer: odometer,
    },
  );
}

DateTime at(num seconds) =>
    t0.add(Duration(milliseconds: (seconds * 1000).round()));

TripRecorder started() => TripRecorder()..start(vehicle, t0, id: 'trip-1');

void main() {
  group('تكامل المسافة', () {
    test('60 كم/س ثابتة لمدة 60 ث ≈ 1.0 كم', () {
      final recorder = started();
      for (var s = 0; s <= 60; s++) {
        expect(recorder.addSample(sample(s, speed: 60, rpm: 2000)), isTrue);
      }
      final trip = recorder.stop(at(60), TripEndReason.userStopped);

      expect(trip.distanceKm, closeTo(1.0, 1e-9));
      expect(trip.distanceMethod, TripMethods.speedIntegration);
      expect(trip.averageSpeedKph, closeTo(60, 1e-9));
      expect(trip.maxSpeedKph, 60);
      expect(trip.durationSeconds, 60);
      expect(trip.movingSeconds, 60);
      expect(trip.engineRunSeconds, 60);
      expect(trip.idleSeconds, 0);
      expect(trip.sampleCount, 61);
      expect(trip.gapCount, 0);
      expect(trip.coverageRatio, closeTo(1.0, 1e-9));
      expect(trip.completeness, TripCompleteness.complete);
      expect(trip.completenessReasons, isEmpty);
      expect(trip.gpsAvailable, isFalse);
      expect(trip.gpsNote, isNotEmpty);
    });

    test('تكامل شبه منحرف لتسارع خطي', () {
      final recorder = started();
      for (var s = 0; s <= 10; s++) {
        recorder.addSample(sample(s, speed: 6 * s, rpm: 1500));
      }
      final trip = recorder.stop(at(10), TripEndReason.userStopped);
      // متوسط 30 كم/س × 10 ث.
      expect(trip.distanceKm, closeTo(30 * 10 / 3600, 1e-9));
      expect(trip.maxSpeedKph, 60);
    });

    test('الفجوات الأكبر من maxGap لا تُكامَل بل تُقدَّر، وتزيد gapCount', () {
      final recorder = started();
      for (var s = 0; s <= 10; s++) {
        recorder.addSample(sample(s, speed: 60, rpm: 2000));
      }
      for (var s = 30; s <= 60; s++) {
        recorder.addSample(sample(s, speed: 60, rpm: 2000));
      }
      final trip = recorder.stop(at(60), TripEndReason.userStopped);

      expect(trip.gapCount, 1);
      // المقاس كما كان؛ والفجوة (20 ث) تُقدَّر منفصلة عنه منذ DS-15.
      expect(trip.measuredDistanceKm, closeTo(60 * 40 / 3600, 1e-9));
      expect(trip.estimatedDistanceKm, closeTo(60 * 20 / 3600, 1e-9));
      expect(trip.distanceKm, closeTo(1.0, 1e-9));
      expect(trip.coverageRatio, closeTo(40 / 60, 1e-9));
      expect(trip.movingSeconds, 40);
      expect(trip.completeness, TripCompleteness.complete);
      expect(trip.completenessReasons.join(' '), contains('فجوات'));
    });

    test('فجوة تساوي maxGap تماماً تُكامَل', () {
      final recorder = started();
      for (var s = 0; s <= 60; s += 10) {
        recorder.addSample(sample(s, speed: 36, rpm: 1500));
      }
      final trip = recorder.stop(at(60), TripEndReason.userStopped);
      expect(trip.gapCount, 0);
      expect(trip.distanceKm, closeTo(0.6, 1e-9));
    });

    test('بلا قراءات سرعة تبقى المسافة null والرحلة مكتملة', () {
      final recorder = started();
      for (var s = 0; s <= 40; s += 2) {
        recorder.addSample(sample(s, rpm: 900, coolant: 90));
      }
      final trip = recorder.stop(at(40), TripEndReason.userStopped);
      expect(trip.distanceKm, isNull);
      expect(trip.averageSpeedKph, isNull);
      expect(trip.maxSpeedKph, isNull);
      expect(trip.completeness, TripCompleteness.complete);
      expect(trip.completenessReasons.join(' '), contains('سرعة'));
    });
  });

  group('ترتيب اللقطات', () {
    test('اللقطات خارج الترتيب أو المكررة أو قبل البداية تُتجاهل', () {
      final recorder = started();
      expect(recorder.addSample(sample(-5, speed: 10, rpm: 900)), isFalse);
      expect(recorder.addSample(sample(5, speed: 60, rpm: 2000)), isTrue);
      expect(recorder.addSample(sample(3, speed: 200, rpm: 2000)), isFalse);
      expect(recorder.addSample(sample(5, speed: 200, rpm: 2000)), isFalse);
      expect(recorder.addSample(sample(6, speed: 60, rpm: 2000)), isTrue);
      expect(recorder.sampleCount, 2);
      final trip = recorder.preview(at(6));
      expect(trip.maxSpeedKph, 60);
      expect(trip.isActive, isTrue);
      expect(trip.endedAt, isNull);
    });

    test('القيم غير المنطقية تُعامل كغير موجودة', () {
      final recorder = started();
      recorder.addSample(sample(0, speed: -3, rpm: 1000));
      recorder.addSample(sample(1, speed: double.nan, rpm: 1000));
      final trip = recorder.preview(at(1));
      expect(trip.maxSpeedKph, isNull);
      expect(trip.distanceKm, isNull);
    });
  });

  group('قواعد الاكتمال', () {
    TripRecorder steady(int seconds, {int step = 1}) {
      final recorder = started();
      for (var s = 0; s <= seconds; s += step) {
        recorder.addSample(sample(s, speed: 50, rpm: 1800));
      }
      return recorder;
    }

    test('أقل من 3 لقطات = غير كافية', () {
      final recorder = started();
      recorder.addSample(sample(0, speed: 50, rpm: 1800));
      recorder.addSample(sample(5, speed: 50, rpm: 1800));
      final trip = recorder.stop(at(60), TripEndReason.userStopped);
      expect(trip.completeness, TripCompleteness.insufficient);
    });

    test('مدة أقل من 30 ث = غير كافية', () {
      final trip = steady(20).stop(at(20), TripEndReason.userStopped);
      expect(trip.completeness, TripCompleteness.insufficient);
      expect(trip.completenessReasons.join(' '), contains('30'));
    });

    test('انقطاع الاتصال أو إغلاق التطبيق أو سبب مجهول = مكتملة مع ملاحظة', () {
      for (final reason in [
        TripEndReason.connectionLost,
        TripEndReason.appClosed,
        TripEndReason.unknown,
      ]) {
        final trip = steady(60).stop(at(60), reason);
        expect(trip.completeness, TripCompleteness.complete, reason: '$reason');
        expect(trip.hasMissingData, isTrue);
        expect(trip.endReason, reason);
      }
    });

    test('تغطية أقل من 90% = مكتملة مع ملاحظة', () {
      // آخر لقطة عند 40 ث والإيقاف عند 60 ث: تغطية 40/60.
      final trip = steady(40).stop(at(60), TripEndReason.userStopped);
      expect(trip.gapCount, 0);
      expect(trip.coverageRatio, closeTo(40 / 60, 1e-9));
      expect(trip.completeness, TripCompleteness.complete);
      expect(trip.hasMissingData, isTrue);
    });

    test('إيقاف المستخدم بتغطية كاملة = مكتملة', () {
      final trip =
          steady(120, step: 5).stop(at(120), TripEndReason.userStopped);
      expect(trip.completeness, TripCompleteness.complete);
    });
  });

  group('الخمول والظروف', () {
    test('خمول = rpm>0 وسرعة ≤ 0.5، مع تصنيف ظرف التشغيل', () {
      final recorder = started();
      for (var s = 0; s <= 40; s++) {
        recorder.addSample(sample(s, speed: 0, rpm: 800, coolant: 90));
      }
      final trip = recorder.stop(at(40), TripEndReason.userStopped);
      expect(trip.idleSeconds, 40);
      expect(trip.movingSeconds, 0);
      expect(trip.engineRunSeconds, 40);
      expect(trip.conditionSeconds['idle'], 40);
      expect(trip.coolantMaxC, 90);
      expect(trip.coolantAvgC, 90);
      expect(trip.distanceKm, 0);
    });
  });

  group('الوقود', () {
    test('الوقود المستهلك من تكامل fuel_rate فقط', () {
      final recorder = started();
      for (var s = 0; s <= 60; s++) {
        recorder
            .addSample(sample(s, speed: 60, rpm: 2000, fuelRate: 6, maf: 20));
      }
      final trip = recorder.stop(at(60), TripEndReason.userStopped);
      expect(trip.fuelUsedL, closeTo(0.1, 1e-9));
      // MAF موجود لكن لا يُحسب تقدير عند توفر معدل الوقود.
      expect(trip.fuelEstimateL, isNull);
      expect(trip.fuelEstimateMethod, isNull);
      expect(trip.fuelCoverageRatio, closeTo(1.0, 1e-9));
      expect(trip.toBackendPayload()['fuel']['used_method'],
          TripMethods.fuelRateIntegration);
    });

    test('تقدير MAF فقط عند غياب fuel_rate ويُعلَّم كتقدير', () {
      final recorder = started();
      for (var s = 0; s <= 60; s++) {
        recorder.addSample(sample(s, speed: 60, rpm: 2000, maf: 10));
      }
      final trip = recorder.stop(at(60), TripEndReason.userStopped);
      expect(trip.fuelUsedL, isNull);
      // 10 غ/ث × 60 ث = 600 غ هواء ÷ 14.7 ÷ 745 غ/ل.
      expect(trip.fuelEstimateL, closeTo(600 / 14.7 / 745, 1e-9));
      expect(trip.fuelEstimateMethod, TripMethods.mafStoichGasoline);
      expect(trip.hasFuelEstimateOnly, isTrue);
      final fuel = trip.toBackendPayload()['fuel'] as Map;
      expect(fuel['estimate_confidence'], 'low');
      expect(fuel['used_l'], isNull);
    });

    test('بلا fuel_rate ولا MAF يبقى الوقود null', () {
      final recorder = started();
      for (var s = 0; s <= 40; s++) {
        recorder.addSample(sample(s, speed: 40, rpm: 1500));
      }
      final trip = recorder.stop(at(40), TripEndReason.userStopped);
      expect(trip.fuelUsedL, isNull);
      expect(trip.fuelEstimateL, isNull);
      expect(trip.fuelCoverageRatio, isNull);
    });
  });

  group('الإنهاء التلقائي عند توقف المحرك', () {
    test('rpm == 0 مستمر لمدة 60 ث يُنهي الرحلة عند أول لقطة توقف', () {
      final recorder = started();
      for (var s = 0; s <= 50; s++) {
        recorder.addSample(sample(s, speed: 36, rpm: 1500));
      }
      var ended = false;
      var endedAt = 0;
      for (var s = 51; s <= 200; s++) {
        final live = sample(s, speed: 0, rpm: 0);
        recorder.addSample(live);
        if (s == 56) recorder.addDtcCodes(['p0420']);
        if (recorder.shouldAutoEnd(live)) {
          ended = true;
          endedAt = s;
          break;
        }
      }
      expect(ended, isTrue);
      expect(endedAt, 111);
      final trip = recorder.stop(at(endedAt), TripEndReason.engineOff);
      expect(trip.endedAt, at(51));
      expect(trip.durationSeconds, 51);
      expect(trip.engineRunSeconds, 51);
      expect(trip.completeness, TripCompleteness.complete);
      // الأكواد المضافة بعد نقطة التوقف لا تضيع عند الاقتطاع.
      expect(trip.dtcCodes, ['P0420']);
    });

    test('rpm > 0 يُعيد ضبط عدّاد التوقف', () {
      final recorder = started();
      recorder.addSample(sample(0, rpm: 0, speed: 0));
      recorder.addSample(sample(50, rpm: 0, speed: 0));
      recorder.addSample(sample(55, rpm: 900, speed: 0));
      final live = sample(100, rpm: 0, speed: 0);
      recorder.addSample(live);
      expect(recorder.shouldAutoEnd(live), isFalse);
      final later = sample(160, rpm: 0, speed: 0);
      recorder.addSample(later);
      expect(recorder.shouldAutoEnd(later), isTrue);
    });
  });

  group('الأكواد والقراءات غير الطبيعية والعداد', () {
    test('إزالة التكرار وتوحيد الأحرف', () {
      final recorder = started();
      recorder.addDtcCodes([' p0300 ', 'P0300', 'P0171']);
      recorder.addAbnormalReading('حرارة مرتفعة');
      recorder.addAbnormalReading('حرارة مرتفعة');
      final trip = recorder.preview(at(1));
      expect(trip.dtcCodes, ['P0300', 'P0171']);
      expect(trip.abnormalReadings, ['حرارة مرتفعة']);
    });

    test('العداد فقط إن قُدّم أو قُرئ قرب البداية/النهاية', () {
      final recorder = TripRecorder()
        ..start(vehicle, t0,
            odometer: OdometerReading(
                km: 1000, source: OdometerSource.manual, recordedAt: t0));
      for (var s = 0; s <= 40; s++) {
        recorder.addSample(sample(s, speed: 36, rpm: 1500));
      }
      final trip = recorder.stop(at(40), TripEndReason.userStopped);
      expect(trip.odometerStartKm, 1000);
      expect(trip.odometerStartSource, 'manual');
      // عداد النهاية = عداد البداية + مسافة الرحلة (0.4 كم)، كتقدير.
      expect(trip.odometerEndKm, closeTo(1000 + trip.distanceKm!, 1e-9));
      expect(trip.odometerEndSource, 'estimated');

      final unknown = started();
      for (var s = 0; s <= 40; s++) {
        unknown.addSample(sample(s, speed: 36, rpm: 1500));
      }
      final noOdometer = unknown.stop(at(40), TripEndReason.userStopped);
      expect(noOdometer.odometerStartKm, isNull);
      expect(noOdometer.odometerEndKm, isNull);
      expect(noOdometer.odometerDeltaKm, isNull);

      final ecu = started();
      for (var s = 0; s <= 40; s++) {
        ecu.addSample(sample(s,
            speed: 36, rpm: 1500, odometer: s == 0 || s == 40 ? 500 : null));
      }
      final ecuTrip = ecu.stop(at(40), TripEndReason.userStopped);
      expect(ecuTrip.odometerStartKm, 500);
      expect(ecuTrip.odometerStartSource, 'ecu');
      expect(ecuTrip.odometerEndKm, 500);
    });
  });

  group('اللقطة (Snapshot)', () {
    test('ذهاب وإياب عبر JSON يعطي نفس النتيجة', () {
      final reference = started();
      final first = started();
      for (var s = 0; s <= 30; s++) {
        final live =
            sample(s, speed: 30 + s, rpm: 1800, coolant: 80 + s / 10, maf: 8);
        reference.addSample(live);
        first.addSample(live);
      }
      first.addDtcCodes(['P0128']);
      reference.addDtcCodes(['P0128']);

      final encoded = jsonEncode(first.toSnapshot());
      final restored = TripRecorder.fromSnapshot(jsonDecode(encoded));
      expect(restored, isNotNull);
      expect(restored!.isActive, isTrue);
      expect(restored.tripId, 'trip-1');
      expect(restored.sampleCount, 31);

      for (var s = 31; s <= 70; s++) {
        final live = sample(s, speed: 60, rpm: 2000, coolant: 90, maf: 12);
        reference.addSample(live);
        restored.addSample(live);
      }
      final a = reference.stop(at(70), TripEndReason.userStopped).toJson();
      final b = restored.stop(at(70), TripEndReason.userStopped).toJson();
      expect(b, a);
    });

    test('الاستعادة بعد الإغلاق تُنهى كمكتملة (appClosed)', () {
      final recorder = started();
      for (var s = 0; s <= 120; s += 2) {
        recorder.addSample(sample(s, speed: 50, rpm: 1700));
      }
      final restored = TripRecorder.fromSnapshot(
          jsonDecode(jsonEncode(recorder.toSnapshot())))!;
      final trip =
          restored.stop(restored.lastSampleAt!, TripEndReason.appClosed);
      expect(trip.completeness, TripCompleteness.complete);
      expect(trip.endReason, TripEndReason.appClosed);
      expect(trip.endedAt, at(120));
    });

    test('اللقطة التالفة تعيد null', () {
      expect(TripRecorder.fromSnapshot(null), isNull);
      expect(TripRecorder.fromSnapshot('garbage'), isNull);
      expect(TripRecorder.fromSnapshot(<String, dynamic>{'v': 1}), isNull);
      expect(
          TripRecorder.fromSnapshot(<String, dynamic>{
            'v': 99,
            'kind': 'trip_recorder',
            'state': <String, dynamic>{},
          }),
          isNull);
    });
  });

  group('TripSummary JSON', () {
    test('ذهاب وإياب وحمولة الباك إند', () {
      final recorder = started();
      for (var s = 0; s <= 60; s++) {
        recorder.addSample(sample(s, speed: 60, rpm: 2000, coolant: 88));
      }
      final trip = recorder.stop(at(60), TripEndReason.userStopped);
      final decoded =
          TripSummary.fromJson(jsonDecode(jsonEncode(trip.toJson())));
      expect(decoded, isNotNull);
      expect(decoded!.toJson(), trip.toJson());

      final payload = trip.toBackendPayload();
      expect(payload['trip_id'], 'trip-1');
      expect(payload['vehicle_id'], vehicle);
      expect(payload['completeness'], 'complete');
      expect((payload['gps'] as Map)['available'], isFalse);
      expect((payload['fuel'] as Map)['used_l'], isNull);
    });

    test('المدخلات التالفة تعيد null ولا تُرقّى إلى مكتملة', () {
      expect(TripSummary.fromJson(null), isNull);
      expect(TripSummary.fromJson(<String, dynamic>{'id': 'x'}), isNull);
      final weird = TripSummary.fromJson(<String, dynamic>{
        'id': 'x',
        'vehicleId': vehicle,
        'startedAt': t0.toIso8601String(),
        'durationSeconds': 10,
        'completeness': 'bogus',
      });
      expect(weird!.completeness, TripCompleteness.insufficient);
    });

    test('رحلة محفوظة سابقاً كجزئية تُقرأ مكتملة ويبقى سبب النقص', () {
      final old = TripSummary.fromJson(<String, dynamic>{
        'id': 'x',
        'vehicleId': vehicle,
        'startedAt': t0.toIso8601String(),
        'durationSeconds': 600,
        'completeness': 'partial',
        'completenessReasons': ['انتهى التسجيل: انقطع الاتصال بالجهاز.'],
      })!;
      expect(old.completeness, TripCompleteness.complete);
      expect(old.hasMissingData, isTrue);
    });

    test('المجاميع تستثني الرحلات غير الكافية', () {
      TripSummary trip(String id, TripCompleteness c, double? km) =>
          TripSummary(
            id: id,
            vehicleId: vehicle,
            startedAt: t0,
            endedAt: at(60),
            durationSeconds: 60,
            distanceKm: km,
            completeness: c,
          );
      final totals = TripTotals.of([
        trip('a', TripCompleteness.complete, 10),
        trip('b', TripCompleteness.partial, 2.5),
        trip('c', TripCompleteness.insufficient, 100),
        trip('d', TripCompleteness.partial, null),
      ]);
      expect(totals.distanceKm, closeTo(12.5, 1e-9));
      expect(totals.countedTrips, 3);
      expect(totals.insufficientCount, 1);
      expect(totals.tripsWithDistance, 2);
      expect(totals.label, contains('الجزئية'));
    });
  });
}
