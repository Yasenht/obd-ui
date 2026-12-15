import 'dart:convert';

import 'package:drive_scope/data/maintenance_plan_store.dart';
import 'package:drive_scope/data/odometer_ledger_store.dart';
import 'package:drive_scope/models/maintenance_plan.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/odometer_ledger.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/services/local_alert_rules.dart';
import 'package:drive_scope/services/maintenance_center_controller.dart';
import 'package:drive_scope/services/notification_center.dart';
import 'package:drive_scope/services/odometer_conflict_resolver.dart';
import 'package:drive_scope/services/odometer_synchronization_service.dart';
import 'package:drive_scope/services/trip_odometer_update_handler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const car = 'vehicle:car';
const other = 'vehicle:other';
final t0 = DateTime.utc(2026, 12, 1, 8);

TripSummary trip(
  String id, {
  double? km = 35.7,
  String vehicleId = car,
  Duration start = const Duration(hours: 1),
  Duration length = const Duration(hours: 1),
  bool ended = true,
  TripCompleteness completeness = TripCompleteness.complete,
}) =>
    TripSummary(
      id: id,
      vehicleId: vehicleId,
      startedAt: t0.add(start),
      endedAt: ended ? t0.add(start + length) : null,
      durationSeconds: length.inSeconds,
      distanceKm: km,
      completeness: completeness,
    );

OdometerReading reading(double km,
        {OdometerSource source = OdometerSource.manual,
        Duration at = Duration.zero,
        String note = ''}) =>
    OdometerReading(km: km, source: source, recordedAt: t0.add(at), note: note);

/// مخزن يفشل حفظه عند الطلب (إغلاق/امتلاء أثناء المعالجة).
class _FlakyStore extends OdometerLedgerStore {
  bool fail = false;

  @override
  Future<void> save(String vehicleId, OdometerLedger ledger) {
    if (fail) throw StateError('disk full');
    return super.save(vehicleId, ledger);
  }
}

class Rig {
  Rig({OdometerLedgerStore? store, this.start = true}) {
    maintenance = MaintenanceCenterController(
        store: MaintenancePlanStore(), clock: () => now);
    sync = OdometerSynchronizationService(
      maintenance: maintenance,
      store: store,
      clock: () => now,
      onSubmit: (vehicleId, id, reading) async =>
          submitted.add((vehicleId, id, reading)),
    );
    if (start) sync.start();
  }

  final bool start;
  DateTime now = t0.add(const Duration(days: 2));
  late final MaintenanceCenterController maintenance;
  late final OdometerSynchronizationService sync;
  final submitted = <(String, String, OdometerReading)>[];

  double? get km => maintenance.currentOdometer?.km;

  /// ينتظر المستمع (بلا مؤقتات): كل العمليات مسلسلة في طابور الخدمة.
  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await Future<void>.delayed(Duration.zero);
      await sync.reconcile(car);
    }
  }

  Future<void> load([String vehicleId = car]) async {
    await maintenance.load(vehicleId);
    await settle();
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

  Future<Rig> rig({double? initial = 129204}) async {
    final r = Rig();
    addTearDown(r.dispose);
    await r.load();
    if (initial != null) await r.record(reading(initial));
    return r;
  }

  group('إضافة مسافة الرحلة', () {
    test('129,204 + 35.7 = 129,239.7 كقراءة تقديرية', () async {
      final r = await rig();
      expect(await r.sync.applyTrip(trip('a')), isNull);
      expect(r.km, closeTo(129239.7, 1e-6));
      expect(r.maintenance.currentOdometerSource, OdometerSource.estimated);
      expect(r.maintenance.currentOdometer!.isTripAccumulated, isTrue);
      expect(r.maintenance.currentOdometer!.recordedAt, trip('a').endedAt);
      // القراءة المرجعية محفوظة كما أدخلها المستخدم.
      expect(r.maintenance.odometerHistory.first.km, 129204);
    });

    test('كل مصادر القراءة المرجعية تقبل الإضافة', () async {
      for (final source in OdometerSource.values) {
        SharedPreferences.setMockInitialValues({});
        final r = await rig(initial: null);
        await r.record(reading(1000, source: source));
        await r.sync.applyTrip(trip('a', km: 10));
        expect(r.km, closeTo(1010, 1e-6), reason: source.name);
      }
    });

    test('رحلات متتالية تُجمع بلا تقريب', () async {
      final r = await rig(initial: 1000);
      for (var i = 0; i < 10; i++) {
        await r.sync.applyTrip(
            trip('t$i', km: 0.04, start: Duration(hours: 1 + 2 * i)));
      }
      expect(r.km, closeTo(1000.4, 1e-9));
      // قراءة محسوبة واحدة لكل مرجع: لا تملأ السجل المحدود.
      expect(r.maintenance.odometerHistory.where((o) => o.isTripAccumulated),
          hasLength(1));
    });

    test('بلا قراءة أولى: لا تبدأ من صفر وتُحفظ المسافة حتى إدخالها', () async {
      final r = await rig(initial: null);
      await r.sync.applyTrip(trip('a', km: 12));
      expect(r.maintenance.currentOdometer, isNull);
      expect(r.sync.pendingTripKm(car), 12);
      expect(r.sync.reliabilityOf(car), OdometerReliability.unknown);
      // القراءة المُدخلة بعد الرحلة تشملها.
      await r.record(reading(50000, at: const Duration(hours: 5)));
      expect(r.km, 50000);
      expect(r.sync.pendingTripKm(car), 0);
    });

    test('الرحلات غير الصالحة تُرفض بسبب صريح', () async {
      final r = await rig();
      Future<TripOdometerRejection?> apply(TripSummary t) =>
          r.sync.applyTrip(t);
      expect(await apply(trip('x', ended: false)),
          TripOdometerRejection.notFinished);
      expect(
          await apply(trip('x', completeness: TripCompleteness.insufficient)),
          TripOdometerRejection.insufficientData);
      expect(await apply(trip('x', vehicleId: 'vin:1')),
          TripOdometerRejection.noVehicle);
      for (final km in <double?>[null, 0, -5, double.nan]) {
        expect(
            await apply(trip('x', km: km)), TripOdometerRejection.noDistance);
      }
      // 400 كم في ساعة، ورحلة في المستقبل.
      expect(
          await apply(trip('x', km: 400)), TripOdometerRejection.implausible);
      expect(await apply(trip('x', start: const Duration(days: 30))),
          TripOdometerRejection.implausible);
      expect(r.km, 129204);
    });

    test('الرحلة تُضاف لمركبتها فقط ولو كانت مركبة أخرى مختارة', () async {
      final r = await rig(initial: 1000);
      await r.maintenance.load(other);
      await r.record(reading(5000));
      await r.sync.applyTrip(trip('a', km: 20));
      expect(r.maintenance.vehicleId, other);
      expect(r.km, 5000);
      await r.load();
      expect(r.km, closeTo(1020, 1e-6));
      await r.sync.applyTrip(trip('b', km: 7, vehicleId: other));
      expect(r.km, closeTo(1020, 1e-6));
      await r.load(other);
      expect(r.km, closeTo(5007, 1e-6));
    });
  });

  group('منع التكرار', () {
    test('حدث الانتهاء نفسه مرات متعددة يُحسب مرة', () async {
      final r = await rig();
      await Future.wait([
        for (var i = 0; i < 5; i++) r.sync.applyTrip(trip('a')),
      ]);
      await r.sync.catchUp(car, [trip('a'), trip('a')]);
      expect(r.km, closeTo(129239.7, 1e-6));
      expect(
          r.sync.historyFor(car).where((x) => x.tripId == 'a'), hasLength(1));
      // إرسال واحد للقراءة المحسوبة.
      expect(r.submitted.where((x) => x.$3.isTripAccumulated), hasLength(1));
    });

    test('إعادة تشغيل التطبيق لا تعيد الإضافة', () async {
      final first = await rig();
      await first.sync.applyTrip(trip('a'));
      final again = Rig();
      addTearDown(again.dispose);
      await again.load();
      await again.sync.catchUp(car, [trip('a')]);
      expect(again.km, closeTo(129239.7, 1e-6));
      expect(again.submitted, isEmpty);
    });

    test('إغلاق بعد حفظ السجل وقبل كتابة العداد: تُستكمل مرة واحدة', () async {
      final first = await rig();
      await first.sync.applyTrip(trip('a'));
      // محاكاة: العداد المحفوظ بقي على القراءة المرجعية.
      await MaintenancePlanStore().saveOdometerHistory(car, [reading(129204)]);
      final again = Rig();
      addTearDown(again.dispose);
      await again.load();
      expect(again.km, closeTo(129239.7, 1e-6));
      expect(again.sync.historyFor(car).where((x) => x.tripId == 'a'),
          hasLength(1));
    });

    test('إغلاق قبل حفظ السجل: الرحلة المحفوظة تُستكمل عند التشغيل', () async {
      await rig();
      // الرحلة في سجل الرحلات لكنها لم تصل إلى العداد.
      final again = Rig();
      addTearDown(again.dispose);
      await again.load();
      expect(again.km, 129204);
      await again.sync.catchUp(car, [trip('a')]);
      expect(again.km, closeTo(129239.7, 1e-6));
    });

    test('فشل الحفظ لا يترك أثراً جزئياً وتنجح الإعادة', () async {
      final store = _FlakyStore();
      final r = Rig(store: store);
      addTearDown(r.dispose);
      await r.load();
      await r.record(reading(1000));
      store.fail = true;
      await r.sync.applyTrip(trip('a', km: 10));
      expect(r.km, 1000);
      store.fail = false;
      await r.sync.applyTrip(trip('a', km: 10));
      expect(r.km, closeTo(1010, 1e-6));
    });

    test('رحلة تنتهي أثناء تحميل المركبة لا تُفقد ولا تُضاعف', () async {
      await rig();
      final r = Rig();
      addTearDown(r.dispose);
      final loading = r.maintenance.load(car);
      final applying = r.sync.applyTrip(trip('a'));
      await Future.wait([loading, applying]);
      await r.settle();
      expect(r.km, closeTo(129239.7, 1e-6));
    });

    test('سجل تالف: نسخة احتياطية وإعادة بناء بلا تكرار', () async {
      final first = await rig();
      await first.sync.applyTrip(trip('a'));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(OdometerLedgerStore.keyFor(car), '{broken');
      final again = Rig();
      addTearDown(again.dispose);
      await again.load();
      await again.sync.catchUp(car, [trip('a')]);
      expect(again.km, closeTo(129239.7, 1e-6));
      expect(prefs.getString(OdometerLedgerStore.backupKeyFor(car)), '{broken');
    });
  });

  group('التصحيح اليدوي', () {
    test('القراءة الجديدة مرجع: ما قبلها لا يُعاد وما بعدها يُضاف', () async {
      final r = await rig();
      await r.sync.applyTrip(trip('a', km: 100));
      await r.record(reading(129650, at: const Duration(hours: 5)));
      expect(r.km, 129650);
      await r.sync.catchUp(car, [trip('a', km: 100)]);
      expect(r.km, 129650);
      await r.sync
          .applyTrip(trip('b', km: 10, start: const Duration(hours: 6)));
      expect(r.km, closeTo(129660, 1e-6));
    });

    test('رحلة متأخرة سبقت التصحيح لا تُضاف', () async {
      final r = await rig();
      await r.record(reading(129650, at: const Duration(hours: 5)));
      await r.sync.applyTrip(trip('late', km: 100));
      expect(r.km, 129650);
      expect(r.sync.countedKmOf(car, 'late'), 0);
    });

    test('رحلات خارج الترتيب تعطي النتيجة نفسها', () async {
      final trips = [
        trip('a', km: 1.1),
        trip('b', km: 2.2, start: const Duration(hours: 3)),
        trip('c', km: 3.3, start: const Duration(hours: 5)),
      ];
      for (final order in [
        [0, 1, 2],
        [2, 0, 1],
        [1, 2, 0],
      ]) {
        SharedPreferences.setMockInitialValues({});
        final r = await rig(initial: 1000);
        for (final i in order) {
          await r.sync.applyTrip(trips[i]);
        }
        expect(r.km, closeTo(1006.6, 1e-6));
        expect(r.maintenance.currentOdometer!.recordedAt, trips[2].endedAt);
      }
    });

    test('تصحيح نزولي مشروع يُعتمد مع سببه، والسابق محفوظ', () async {
      final r = await rig();
      await r.sync.applyTrip(trip('a'));
      await r.record(reading(90000,
          at: const Duration(hours: 5), note: 'استبدال لوحة العدادات'));
      expect(r.km, 90000);
      final record = r.sync.historyFor(car).first;
      expect(record.cause, OdometerUpdateCause.manual);
      expect(record.previousKm, closeTo(129239.7, 1e-6));
      expect(record.reason, 'استبدال لوحة العدادات');
      expect(r.maintenance.odometerHistory.first.km, 129204);
    });

    test('أي نقص يحتاج تأكيداً وسبباً', () {
      const resolver = OdometerConflictResolver();
      expect(resolver.needsDownwardConfirmation(129500, 129495), isTrue);
      expect(resolver.needsDownwardConfirmation(129500, 129500), isFalse);
      expect(resolver.needsDownwardConfirmation(129500, 129000), isTrue);
      expect(resolver.needsDownwardConfirmation(null, 5), isFalse);
      expect(resolver.needsDownwardConfirmation(1000, 2000), isFalse);
    });

    test('السالب وما يتجاوز الحد المعقول مرفوضان', () async {
      final r = await rig();
      expect(await r.maintenance.recordOdometer(reading(-1)), isFalse);
      expect(await r.maintenance.recordOdometer(reading(2000001)), isFalse);
      expect(r.km, 129204);
    });

    test('رحلة بدأت قبل القراءة المرجعية تضيف 0 (كالخادم)', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.load();
      r.now = t0.add(const Duration(hours: 1, minutes: 30));
      await r.record(reading(5000, at: const Duration(hours: 1, minutes: 30)));
      r.now = t0.add(const Duration(hours: 3));
      await r.sync.applyTrip(trip('a', km: 45));
      expect(r.km, 5000);
      expect(r.sync.countedKmOf(car, 'a'), 0);
    });

    test('حذف رحلة مضافة لا يخصم مسافتها، ولا تُضاف مرتين', () async {
      final r = await rig(initial: 1000);
      await r.sync.applyTrip(trip('a', km: 10));
      await r.sync.applyTrip(trip('b', km: 5, start: const Duration(hours: 3)));
      final updates = r.sync.historyFor(car).length;
      await r.sync.removeTrip(trip('a', km: 10));
      expect(r.km, closeTo(1015, 1e-6));
      // حتى لو عادت بمسافة مختلفة.
      await r.sync.catchUp(car, [trip('a', km: 10), trip('a', km: 11)]);
      expect(r.km, closeTo(1015, 1e-6));
      await r.sync.removeTrip(trip('a', km: 10));
      await r.sync
          .removeTrip(trip('b', km: 5, start: const Duration(hours: 3)));
      expect(r.km, closeTo(1015, 1e-6));
      expect(r.sync.historyFor(car), hasLength(updates),
          reason: 'الحذف ليس تغييراً في العداد');
      // وتبقى بعد إعادة التشغيل وإعادة الحساب.
      await r.sync.reconcile(car);
      expect(r.km, closeTo(1015, 1e-6));
    });

    test('حذف رحلة شملتها قراءة مؤكدة لا يغيّر العداد', () async {
      final r = await rig(initial: 1000);
      await r.sync.applyTrip(trip('a', km: 10));
      await r.record(reading(1011, at: const Duration(hours: 5)));
      await r.sync.removeTrip(trip('a', km: 10));
      expect(r.km, 1011);
    });

    test('تعديل رحلة معالجة يضيف الفرق فقط', () async {
      final r = await rig(initial: 1000);
      await r.sync.applyTrip(trip('a', km: 10));
      await r.sync.applyTrip(trip('a', km: 12.5));
      expect(r.km, closeTo(1012.5, 1e-6));
      final edit = r.sync.historyFor(car).first;
      expect(edit.cause, OdometerUpdateCause.tripEdited);
      expect(edit.differenceKm, closeTo(2.5, 1e-6));
    });
  });

  group('قراءة ECU', () {
    test('قراءة نهاية الرحلة تشملها فلا تُضاف مرتين', () async {
      final r = await rig(initial: 1000);
      await r.record(reading(1030,
          source: OdometerSource.ecu,
          at: const Duration(hours: 1, minutes: 59, seconds: 30)));
      await r.sync.applyTrip(trip('a', km: 30));
      expect(r.km, 1030);
      expect(r.maintenance.currentOdometerSource, OdometerSource.ecu);
    });

    test('قراءة أقل من المؤكد لا تُسجَّل وتظهر كتعارض واحد', () async {
      final r = await rig();
      for (var i = 0; i < 3; i++) {
        expect(
            r.sync.acceptAutomaticReading(reading(120000.0 + i * 2,
                source: OdometerSource.ecu, at: const Duration(hours: 4))),
            isFalse);
      }
      await r.settle();
      expect(r.km, 129204);
      expect(r.sync.conflictFor(car)?.reading.km, 120000);
      expect(
          r.sync
              .historyFor(car)
              .where((x) => x.cause == OdometerUpdateCause.conflict),
          hasLength(1));
      // قرار المستخدم يحله ولا يعود.
      await r.record(reading(129300, at: const Duration(hours: 6)));
      expect(r.sync.conflictFor(car), isNull);
      r.sync.acceptAutomaticReading(reading(120010,
          source: OdometerSource.ecu, at: const Duration(hours: 7)));
      await r.settle();
      expect(r.sync.conflictFor(car), isNull);
    });

    test('«الإبقاء على الحالية» يحل التعارض بلا تغيير العداد', () async {
      final r = await rig();
      r.sync.acceptAutomaticReading(reading(100, source: OdometerSource.ecu));
      await r.settle();
      expect(r.sync.conflictFor(car), isNotNull);
      await r.sync.keepCurrent(car);
      expect(r.sync.conflictFor(car), isNull);
      expect(r.km, 129204);
    });

    test('قراءات حية متتالية لا تملأ سجل التحديثات', () async {
      final r = await rig(initial: null);
      for (var i = 0; i < 30; i++) {
        final value = reading(1000 + i * 0.1,
            source: OdometerSource.ecu, at: Duration(seconds: 5 * i));
        expect(r.sync.acceptAutomaticReading(value), isTrue);
        await r.record(value);
      }
      expect(r.km, closeTo(1002.9, 1e-6));
      expect(r.sync.historyFor(car).length, lessThanOrEqualTo(2));
    });

    test('أثناء تحميل السجل لا تُكتب قراءة تلقائية فوقه', () async {
      await rig();
      final r = Rig();
      addTearDown(r.dispose);
      final loading = r.maintenance.load(car);
      expect(
          r.sync.acceptAutomaticReading(
              reading(200000, source: OdometerSource.ecu)),
          isFalse);
      await loading;
      expect(r.km, 129204);
    });
  });

  group('أجهزة متعددة والخادم', () {
    Map<String, dynamic> remote(TripSummary t) =>
        jsonDecode(jsonEncode(t.toBackendPayload())) as Map<String, dynamic>;

    test('رحلة جهاز آخر تُضاف مرة، وعودة رحلتنا لا تُضاعفها', () async {
      final r = await rig(initial: 1000);
      await r.sync.applyTrip(trip('mine', km: 10));
      final theirs = trip('theirs', km: 5, start: const Duration(hours: 4));
      for (var i = 0; i < 2; i++) {
        await r.sync.mergeRemote(car,
            trips: [remote(trip('mine', km: 10)), remote(theirs)]);
      }
      expect(r.km, closeTo(1015, 1e-6));
    });

    test('الرحلة نفسها مسجّلة من هاتفين تُحسب مرة بأطول مسافة', () async {
      final r = await rig(initial: 1000);
      await r.sync.applyTrip(trip('phoneA', km: 30));
      await r.sync.mergeRemote(car, trips: [remote(trip('phoneB', km: 30.2))]);
      expect(r.km, closeTo(1030.2, 1e-6));
    });

    test('رحلة مركبة أخرى أو حمولة تالفة تُتجاهل', () async {
      final r = await rig(initial: 1000);
      await r.sync.mergeRemote(car, trips: [
        remote(trip('x', vehicleId: other)),
        {'trip_id': 'bad'},
        {'trip_id': 'bad2', 'vehicle_id': car, 'distance': 'nope'},
      ]);
      expect(r.km, 1000);
    });

    test('رحلة حذفها المستخدم لا يعيدها الخادم', () async {
      final r = await rig(initial: 1000);
      await r.sync.applyTrip(trip('a', km: 10));
      await r.sync.removeTrip(trip('a', km: 10));
      await r.sync.mergeRemote(car, trips: [remote(trip('a', km: 10))]);
      expect(r.km, closeTo(1010, 1e-6), reason: 'مسافتها محسوبة مرة واحدة');
    });

    test('قراءة متوافقة تُعتمد بمصدرها الأصلي وتُسجَّل كمزامنة', () async {
      final r = await rig(initial: 1000);
      await r.sync.mergeRemote(car,
          readings: [reading(1200, at: const Duration(hours: 8))]);
      await r.settle();
      expect(r.km, 1200);
      expect(r.maintenance.currentOdometerSource, OdometerSource.manual);
      expect(
          r.sync.historyFor(car).first.cause, OdometerUpdateCause.backendSync);
      // لا تُعاد إلى الخادم الذي أرسلها.
      expect(r.submitted.where((x) => x.$3.km == 1200), isEmpty);
    });

    test('قراءة أحدث لكنها أقل: تعارض لا استبدال', () async {
      final r = await rig(initial: 1000);
      final lower = reading(900, at: const Duration(hours: 8));
      await r.sync.mergeRemote(car, readings: [lower]);
      expect(r.km, 1000);
      expect(r.sync.conflictFor(car)?.fromBackend, isTrue);
      await r.sync.keepCurrent(car);
      await r.sync.mergeRemote(car, readings: [lower]);
      expect(r.sync.conflictFor(car), isNull);
    });

    test('قراءة أقدم من المحلية لا تطمسها، والتقديرية لا تُستورد', () async {
      final r = await rig(initial: null);
      await r.record(reading(1000, at: const Duration(hours: 9)));
      await r.sync.mergeRemote(car, readings: [
        reading(950, at: const Duration(hours: 2)),
        reading(1100,
            source: OdometerSource.estimated, at: const Duration(hours: 10)),
        reading(5000, at: const Duration(days: 60)),
      ]);
      await r.settle();
      expect(r.km, 1000);
    });
  });

  group('السجل والإرسال', () {
    test('كل سطر يحمل السابق والجديد والفرق والرحلة', () async {
      final r = await rig();
      await r.sync.applyTrip(trip('a'));
      final history = r.sync.historyFor(car);
      expect(history.map((x) => x.cause),
          [OdometerUpdateCause.trip, OdometerUpdateCause.initial]);
      expect(history.first.vehicleId, car);
      expect(history.first.previousKm, 129204);
      expect(history.first.differenceKm, closeTo(35.7, 1e-6));
      expect(history.first.tripId, 'a');
      expect(r.sync.accumulatedKm(car), closeTo(35.7, 1e-6));
      expect(r.sync.reliabilityOf(car), OdometerReliability.estimated);
    });

    test('يُرسل اليدوي بمفتاحه والمحسوب بمعرّف ثابت للمركبة', () async {
      final r = await rig();
      await r.sync.applyTrip(trip('a', km: 1));
      await r.sync.applyTrip(trip('b', km: 2, start: const Duration(hours: 3)));
      final ids = r.submitted.map((x) => x.$2).toList();
      expect(ids.first, startsWith('odo-'));
      expect(ids.skip(1).toSet(),
          {OdometerSynchronizationService.estimateSubmissionId(car)});
      expect(r.submitted.last.$3.km, closeTo(129207, 1e-6));
    });

    test('السجل يبقى بعد إعادة التشغيل', () async {
      final first = await rig();
      await first.sync.applyTrip(trip('a'));
      final ledger = await OdometerLedgerStore().load(car);
      expect(ledger.trips['a']!.countedKm, closeTo(35.7, 1e-6));
      expect(ledger.history, hasLength(2));
      expect(ledger.currentKm, closeTo(129239.7, 1e-6));
      expect(ledger.needsSubmit, isFalse);
    });

    test('قصّ الرحلات القديمة لا يغيّر العداد', () async {
      final r = await rig(initial: 1000);
      await r.sync.catchUp(car, [
        for (var i = 0; i < 450; i++)
          trip('old$i',
              km: 1,
              start: Duration(minutes: -10 * (i + 1)),
              length: const Duration(minutes: 5)),
        trip('new', km: 3),
      ]);
      expect(r.km, closeTo(1003, 1e-6));
      expect(
          r.sync.ledgerFor(car)!.trips.length, OdometerLedger.maxCoveredTrips);
      expect(r.sync.ledgerFor(car)!.trips, contains('new'));
    });
  });

  group('الصيانة', () {
    test('الرحلة تعيد حساب الاستحقاق، والتنبيه لا يتكرر', () async {
      final r = await rig(initial: 104400);
      await r.maintenance.addItem(const MaintenancePlanItem(
        id: 'oil',
        vehicleId: '',
        category: MaintenanceCategory.engineOil,
        intervalKm: 5000,
        lastServiceKm: 100000,
      ));
      expect(r.maintenance.statusFor('oil')!.state, MaintenanceDueState.ok);

      final center = NotificationCenter(clock: () => r.now);
      addTearDown(center.dispose);
      final rules = LocalAlertRules(clock: () => r.now);
      var posted = 0;
      Future<void> evaluate() async =>
          posted += await center.postAll(rules.evaluateMaintenance(
              vehicleId: car,
              items: r.maintenance.dueSoon,
              estimatedMileage: r.maintenance.currentOdometer!.isEstimated));
      await evaluate();
      expect(posted, 0);

      await r.sync.applyTrip(trip('a', km: 200));
      final status = r.maintenance.statusFor('oil')!;
      expect(status.state, MaintenanceDueState.upcoming);
      expect(status.remainingKm, closeTo(400, 1e-6));
      await evaluate();
      await r.sync.applyTrip(trip('a', km: 200));
      await r.sync.reconcile(car);
      await evaluate();
      expect(posted, 1);
      expect(center.notifications.single.body, contains('عداد تقديري'));
    });

    test('القراءة المؤكدة لا تُوصف بالتقديرية', () {
      final items = <MaintenanceAlertItem>[
        (
          itemId: 'oil',
          title: 'زيت',
          overdue: true,
          remainingKm: -10,
          remainingDays: null
        ),
      ];
      final rules = LocalAlertRules(clock: () => t0);
      expect(
          rules.evaluateMaintenance(vehicleId: car, items: items).single.body,
          isNot(contains('تقديري')));
    });
  });
}
