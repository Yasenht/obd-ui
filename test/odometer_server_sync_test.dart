// ODOMETER_SYNCHRONIZATION_FRONTEND_CHANGES.md: حذف الرحلات، مزامنة `since`،
// قيمة العداد من الخادم، التصحيح النزولي، ورموز الأخطاء.
import 'dart:convert';

import 'package:drive_scope/data/maintenance_plan_store.dart';
import 'package:drive_scope/data/pending_submission_queue.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/odometer_ledger.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/maintenance_center_controller.dart';
import 'package:drive_scope/services/odometer_conflict_resolver.dart';
import 'package:drive_scope/services/odometer_synchronization_service.dart';
import 'package:drive_scope/services/trip_odometer_update_handler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const car = 'vehicle:veh_42';
const prefix = 'https://api.example.test/api/health/vehicles/vehicle%3Aveh_42';
final t0 = DateTime.utc(2026, 12, 10, 8);

http.Response json(Object? body, int status) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> ok(Object? data) => {'status': true, 'data': data};

Map<String, dynamic> error(String code) => {
      'status': false,
      'messages': [
        {'code': code, 'message': code}
      ],
    };

HealthBackendApi api(MockClient client) => HealthBackendApi(
      client: client,
      baseUrl: 'https://api.example.test/api/',
      maxRetries: 0,
      sleep: (_) async {},
    );

OdometerReading reading(double km,
        {OdometerSource source = OdometerSource.manual,
        Duration at = Duration.zero,
        String note = ''}) =>
    OdometerReading(km: km, source: source, recordedAt: t0.add(at), note: note);

AppliedTrip applied(String id, double km,
        {Duration start = const Duration(hours: 1),
        Duration length = const Duration(hours: 1)}) =>
    AppliedTrip(
        id: id,
        km: km,
        startedAt: t0.add(start),
        endedAt: t0.add(start + length));

TripSummary trip(String id,
        {double km = 10, Duration start = const Duration(hours: 1)}) =>
    TripSummary(
      id: id,
      vehicleId: car,
      startedAt: t0.add(start),
      endedAt: t0.add(start + const Duration(hours: 1)),
      durationSeconds: 3600,
      distanceKm: km,
      completeness: TripCompleteness.complete,
    );

Map<String, dynamic> remote(TripSummary t, {String? receivedAt}) => {
      ...jsonDecode(jsonEncode(t.toBackendPayload())) as Map<String, dynamic>,
      if (receivedAt != null) 'received_at': receivedAt,
    };

ServerOdometer server({
  double? km,
  OdometerReading? reference,
  OdometerSource source = OdometerSource.estimated,
  List<String> applied = const [],
  int version = 1,
}) =>
    ServerOdometer.fromJson({
      'km': km,
      'source': km == null ? null : source.name,
      'reference': reference?.toJson(),
      'accumulatedKm': 0,
      'appliedTripIds': applied,
      'version': version,
      'updatedAt': t0.add(const Duration(days: 1)).toIso8601String(),
    })!;

class Rig {
  Rig() {
    maintenance = MaintenanceCenterController(
        store: MaintenancePlanStore(), clock: () => now);
    sync = OdometerSynchronizationService(
        maintenance: maintenance, clock: () => now)
      ..start();
  }

  DateTime now = t0.add(const Duration(days: 2));
  late final MaintenanceCenterController maintenance;
  late final OdometerSynchronizationService sync;

  double? get km => maintenance.currentOdometer?.km;

  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await Future<void>.delayed(Duration.zero);
      await sync.reconcile(car);
    }
  }

  Future<void> record(OdometerReading value) async {
    await maintenance.recordOdometer(value);
    await settle();
  }

  void dispose() {
    sync.dispose();
    maintenance.dispose();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('الواجهات الجديدة', () {
    test('DELETE رحلة بمسار مرمّز، وآمن للتكرار', () async {
      final calls = <http.Request>[];
      final client = MockClient((request) async {
        calls.add(request);
        return json(ok({'tripId': 'trip a/1', 'deleted': true}), 200);
      });
      await api(client).deleteTrip(car, 'trip a/1');
      await api(client).deleteTrip(car, 'trip a/1');
      expect(calls.map((r) => r.method).toSet(), {'DELETE'});
      expect(calls.first.url.toString(), '$prefix/trips/trip%20a%2F1');
    });

    test('معرّف رحلة فارغ أو أطول من 200 حرف يُرفض قبل الإرسال', () async {
      var called = false;
      final client = MockClient((_) async {
        called = true;
        return json(ok(null), 200);
      });
      for (final id in [' ', 'x' * 201]) {
        await expectLater(
            api(client).deleteTrip(car, id),
            throwsA(isA<HealthApiException>().having(
                (e) => e.kind, 'kind', HealthApiErrorKind.validation)));
      }
      expect(called, isFalse);
    });

    test('since يُرسل كما هو، وبلا منطقة زمنية يُرفض', () async {
      late Uri url;
      final client = MockClient((request) async {
        url = request.url;
        return json(
            ok({
              'results': [
                {'trip_id': 'a', 'deleted': true, 'received_at': 'x'}
              ],
              'totalCount': 1
            }),
            200);
      });
      final page = await api(client).listTrips(car,
          since: '2026-12-11T09:00:00.000Z', limit: 100, offset: 0);
      expect(url.queryParameters['since'], '2026-12-11T09:00:00.000Z');
      expect(url.queryParameters['limit'], '100');
      expect(page.items.single['deleted'], isTrue);
      await expectLater(
          api(client).listTrips(car, since: '2026-12-11T09:00:00'),
          throwsA(isA<HealthApiException>()));
    });

    test('GET odometer: القيمة بالكسور، وnull بلا قراءة مؤكدة', () async {
      var body = ok({
        'km': 129239.7,
        'source': 'estimated',
        'reference': {
          'km': 129204,
          'source': 'manual',
          'recordedAt': '2026-12-10T08:00:00.000Z'
        },
        'accumulatedKm': 35.7,
        'appliedTripIds': ['trip-a', 'trip-b'],
        'version': 1797068960982,
        'updatedAt': '2026-12-12T09:49:20.982Z',
      });
      final client = MockClient((_) async => json(body, 200));
      final value = (await api(client).getOdometer(car))!;
      expect(value.km, 129239.7);
      expect(value.source, OdometerSource.estimated);
      expect(value.reference!.km, 129204);
      expect(value.appliedTripIds, {'trip-a', 'trip-b'});
      expect(value.version, 1797068960982);
      expect(value.hasValue, isTrue);

      body = ok({
        'km': null,
        'source': null,
        'reference': null,
        'accumulatedKm': 0,
        'appliedTripIds': [],
        'version': 5,
      });
      final empty = (await api(client).getOdometer(car))!;
      expect(empty.hasValue, isFalse);
      expect(empty.km, isNull);
    });

    test('تعديل رحلة بالمعرّف نفسه: 200 نجاح', () async {
      final client = MockClient(
          (_) async => json(ok({'tripId': 'trip-a'}), 200));
      final result = await api(client)
          .submitTrip(car, {'trip_id': 'trip-a', 'vehicle_id': car});
      expect(result!['tripId'], 'trip-a');
    });

    test('404 برمز مورد مفقود ليس «غير منشور»؛ 404 بلا رمز يبقى كذلك',
        () async {
      for (final code in ['VEHICLE_NOT_FOUND', 'NOT_FOUND']) {
        final client = MockClient((_) async => json(error(code), 404));
        await expectLater(
            api(client).getOdometer(car),
            throwsA(isA<HealthApiException>()
                .having((e) => e.isResourceNotFound, 'notFound', isTrue)
                .having((e) => e.isEndpointUnavailable, 'unavailable',
                    isFalse)));
      }
      final client = MockClient((_) async => http.Response('', 404));
      await expectLater(
          api(client).getOdometer(car),
          throwsA(isA<HealthApiException>()
              .having((e) => e.isEndpointUnavailable, 'unavailable', isTrue)));
    });

    test('409 TRIP_DELETED يُميَّز', () async {
      final client = MockClient((_) async => json(error('TRIP_DELETED'), 409));
      await expectLater(
          api(client).submitTrip(car, {'trip_id': 'a'}),
          throwsA(isA<HealthApiException>()
              .having((e) => e.isTripDeleted, 'deleted', isTrue)));
    });
  });

  group('صندوق الإرسال', () {
    final now = DateTime.utc(2026, 12, 12, 10);

    PendingSubmission item(String id) => PendingSubmission(
          id: id,
          kind: PendingSubmissionKind.tripDelete,
          vehicleId: car,
          payload: {'trip_id': id},
          createdAt: now,
        );

    test('404 VEHICLE_NOT_FOUND ينتقل إلى الفاشلة؛ 404 بلا رمز يؤجَّل',
        () async {
      final q = PendingSubmissionQueue(clock: () => now);
      await q.enqueue(item('a'));
      await q.enqueue(item('b'));
      await q.flush((submission) async => throw HealthApiException('x',
          kind: HealthApiErrorKind.endpointUnavailable,
          statusCode: 404,
          code: submission.id == 'a' ? 'VEHICLE_NOT_FOUND' : null));
      expect(q.failed.single.id, 'a');
      expect(q.failed.single.lastErrorKind, 'notFound');
      expect(q.items.single.id, 'b');
      expect(q.items.single.lastErrorKind, 'endpointUnavailable');
      expect(PendingSubmissionKind.label(PendingSubmissionKind.tripDelete),
          'حذف رحلة');
    });
  });

  group('قواعد الخادم في الحساب المحلي', () {
    const resolver = OdometerConflictResolver();

    test('قراءة أقل تصبح مرجعاً فقط إن كانت يدوية ومعها سبب', () {
      final base = reading(1000);
      expect(
          resolver.referenceOf([base, reading(900, at: const Duration(hours: 1))]),
          same(base));
      expect(
          resolver.referenceOf([
            base,
            reading(900,
                source: OdometerSource.ecu, at: const Duration(hours: 1))
          ]),
          same(base));
      final justified =
          reading(900, at: const Duration(hours: 1), note: 'Cluster replaced');
      expect(resolver.referenceOf([base, justified]), same(justified));
      // التاريخ الأحدث وحده لا يكفي، والترتيب الزمني لا ترتيب السجل.
      final higher = reading(1100, at: const Duration(hours: 2));
      expect(resolver.referenceOf([higher, base]), same(higher));
    });

    test('رحلة بدأت قبل المرجع تضيف 0 حتى لو انتهت بعده', () {
      final ref = reading(1000, at: const Duration(hours: 1, minutes: 30));
      final result = resolver.contributions(ref, [
        applied('before', 20),
        applied('after', 5, start: const Duration(hours: 2)),
      ]);
      expect(result, {'after': 5});
    });

    test('الرحلات المتداخلة تُحسب مرة بأطول مسافة، والمحذوفة تبقى محسوبة', () {
      final ref = reading(1000);
      final result = resolver.contributions(ref, [
        applied('phoneA', 22),
        applied('phoneB', 22.4, start: const Duration(hours: 1, minutes: 5)),
        applied('later', 3, start: const Duration(hours: 4)),
        applied('gone', 7, start: const Duration(hours: 6))
            .copyWith(removed: true),
      ]);
      expect(result, {'phoneB': 22.4, 'later': 3, 'gone': 7});
    });

    test('رحلة من الخادم بلا ended_at: started_at + duration_s', () {
      const handler = TripOdometerUpdateHandler();
      final raw = remote(trip('x', km: 12))..remove('ended_at');
      final parsed = handler.fromBackend(raw,
          vehicleId: car, now: t0.add(const Duration(days: 1)))!;
      expect(parsed.endedAt, t0.add(const Duration(hours: 2)));
      final noDistance = remote(trip('y'))
        ..['distance'] = <String, dynamic>{};
      expect(
          handler.fromBackend(noDistance,
              vehicleId: car, now: t0.add(const Duration(days: 1))),
          isNull);
    });
  });

  group('الخدمة: مزامنة since وقيمة الخادم', () {
    Future<Rig> rig() async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.maintenance.load(car);
      await r.settle();
      await r.record(reading(1000));
      return r;
    }

    test('حذف من جهاز آخر لا يخصم من العداد، والمؤشر يُحفظ', () async {
      final r = await rig();
      await r.sync.applyTrip(trip('a', km: 10));
      await r.sync.applyTrip(trip('b', km: 5, start: const Duration(hours: 3)));
      expect(r.km, closeTo(1015, 1e-6));
      await r.sync.mergeRemote(car,
          deletedTripIds: ['a'],
          authoritative: true,
          tripsCursor: '2026-12-12T09:49:21.020Z');
      expect(r.km, closeTo(1015, 1e-6));
      expect(await r.sync.tripsCursorOf(car), '2026-12-12T09:49:21.020Z');
      // لا تعود حتى لو أعادتها إعادة معالجة محلية.
      await r.sync.catchUp(car, [trip('a', km: 10)]);
      expect(r.km, closeTo(1015, 1e-6));
    });

    test('تعديل من جهاز آخر يستبدل النسخة المحلية ويضيف الفرق فقط', () async {
      final r = await rig();
      await r.sync.applyTrip(trip('a', km: 10));
      await r.sync.mergeRemote(car,
          trips: [remote(trip('a', km: 12), receivedAt: 'x')],
          authoritative: true);
      expect(r.km, closeTo(1012, 1e-6));
      expect(r.sync.historyFor(car).first.cause, OdometerUpdateCause.tripEdited);
      // إرسال محلي معلّق للرحلة نفسها: نسختنا تبقى (ستصل بعده وتفوز).
      await r.sync.mergeRemote(car,
          trips: [remote(trip('a', km: 15), receivedAt: 'y')],
          authoritative: true,
          keepLocalTripIds: {'a'});
      expect(r.km, closeTo(1012, 1e-6));
    });

    test('قيمة الخادم تحل محل المحلية، مع رحلات محلية لم يعتمدها', () async {
      final r = await rig();
      await r.sync.applyTrip(trip('a', km: 10));
      expect(r.km, closeTo(1010, 1e-6));
      // الخادم حسب الرحلة a بمسافة أدق (مثلاً من هاتف آخر).
      await r.sync.applyServerOdometer(
          car, server(km: 1010.4, reference: reading(1000), applied: ['a']));
      expect(r.km, closeTo(1010.4, 1e-6));
      expect(r.sync.serverOdometerOf(car)!.version, 1);
      // رحلة محلية لم تصل الخادم بعد تُضاف فوق قيمته.
      await r.sync.applyTrip(trip('b', km: 2, start: const Duration(hours: 3)));
      expect(r.km, closeTo(1012.4, 1e-6));
      // الحذف لا يغيّر العداد، قبل أن يصل الخادم...
      await r.sync.removeTrip(trip('a', km: 10));
      expect(r.km, closeTo(1012.4, 1e-6));
      // ...ولا بعد أن يخصمها الخادم من قيمته.
      await r.sync.applyServerOdometer(
          car, server(km: 1000, reference: reading(1000)));
      expect(r.km, closeTo(1012, 1e-6));
    });

    test('km: null من الخادم يُبقي القيمة المحلية', () async {
      final r = await rig();
      await r.sync.applyTrip(trip('a', km: 10));
      await r.sync.applyServerOdometer(car, server());
      expect(r.km, closeTo(1010, 1e-6));
    });

    test('قراءة محلية أحدث لم تصل الخادم: الحساب المحلي حتى يعتمدها',
        () async {
      final r = await rig();
      await r.sync.applyServerOdometer(
          car, server(km: 1000, reference: reading(1000),
              source: OdometerSource.manual));
      await r.record(reading(1200, at: const Duration(hours: 5)));
      expect(r.km, 1200);
    });

    test('مرجع الخادم (تصحيح نزولي بسبب) يُستورد ويصبح المرجع', () async {
      final r = await rig();
      final corrected = reading(950,
          at: const Duration(hours: 5), note: 'Instrument cluster replaced');
      await r.sync.applyServerOdometer(
          car,
          server(
              km: 950,
              reference: corrected,
              source: OdometerSource.manual,
              version: 2));
      expect(r.km, 950);
      expect(r.maintenance.odometerHistory.any(corrected.sameAs), isTrue);
    });

    test('تحذير ODOMETER_DECREASED يُحفظ على سطر القراءة كمعلومة', () async {
      final r = await rig();
      final lower =
          reading(990, at: const Duration(hours: 5), note: 'Typo fixed');
      await r.record(lower);
      final id = HealthBackendApi.odometerIdempotencyKey(car, lower);
      await r.sync
          .noteSubmissionWarning(car, id, kOdometerDecreasedWarning);
      final record = r.sync
          .historyFor(car)
          .firstWhere((record) => record.submissionId == id);
      expect(record.warning, kOdometerDecreasedWarning);
      expect(OdometerUpdateRecord.fromJson(record.toJson())!.warning,
          kOdometerDecreasedWarning);
    });
  });
}
