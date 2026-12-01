import 'package:drive_scope/data/maintenance_plan_store.dart';
import 'package:drive_scope/models/maintenance_plan.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/services/maintenance_center_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const vehicle = 'vehicle:42';
  var now = DateTime.utc(2026, 12, 1, 10);

  MaintenanceCenterController build({
    List<({String itemId, double? km, DateTime at, String notes})>? log,
  }) {
    return MaintenanceCenterController(
      store: MaintenancePlanStore(),
      clock: () => now,
      onServiceLogged: log == null
          ? null
          : (item, km, at, notes) async {
              log.add((itemId: item.id, km: km, at: at, notes: notes));
            },
    );
  }

  setUp(() => now = DateTime.utc(2026, 12, 1, 10));

  test('بدون مركبة: لا حفظ ورسالة خطأ', () async {
    final controller = build();
    expect(controller.vehicleId, isNull);
    final ok = await controller.addItem(const MaintenancePlanItem(
      id: '',
      vehicleId: '',
      category: MaintenanceCategory.engineOil,
      intervalKm: 5000,
    ));
    expect(ok, isFalse);
    expect(controller.error, isNotNull);
  });

  test('البنود الافتراضية تُضاف مرة واحدة وتتخطى الموجود (حتى المعطّل)',
      () async {
    final controller = build();
    await controller.load(vehicle);
    await controller.addItem(const MaintenancePlanItem(
      id: '',
      vehicleId: '',
      category: MaintenanceCategory.engineOil,
      intervalKm: 10000,
      enabled: false,
    ));
    final added = await controller.addSuggestedDefaults();
    expect(added, MaintenanceCategory.defaultSet.length - 1);
    expect(await controller.addSuggestedDefaults(), 0);
    expect(
      controller.items
          .where((i) => i.category == MaintenanceCategory.engineOil)
          .single
          .intervalKm,
      10000,
    );
    // لا بيانات آخر صيانة ⇒ كل الحالات غير معروفة، والمعطّل غير محسوب.
    expect(controller.statuses, hasLength(added));
    expect(
      controller.statuses.every((s) => s.state == MaintenanceDueState.unknown),
      isTrue,
    );
    expect(controller.dueSoon, isEmpty);
  });

  test('تسجيل الصيانة يحدّث الخطة ويستدعي سجل الصيانة الموحّد', () async {
    final log = <({String itemId, double? km, DateTime at, String notes})>[];
    final controller = build(log: log);
    await controller.load(vehicle);
    await controller.recordOdometer(OdometerReading(
      km: 103500,
      source: OdometerSource.ecu,
      recordedAt: now,
    ));
    await controller.addItem(const MaintenancePlanItem(
      id: 'oil',
      vehicleId: '',
      category: MaintenanceCategory.engineOil,
      intervalKm: 5000,
      lastServiceKm: 100000,
    ));
    var status = controller.statusFor('oil')!;
    expect(status.remainingKm, 1500);
    expect(status.progress, closeTo(0.7, 1e-9));
    expect(controller.items.single.lastServiceOdometerSource,
        OdometerSource.manual);

    final ok = await controller.markServiced(
      'oil',
      km: 103500,
      notes: ' زيت جديد ',
      kmSource: OdometerSource.ecu,
    );
    expect(ok, isTrue);
    status = controller.statusFor('oil')!;
    expect(status.nextDueKm, 108500);
    expect(status.remainingKm, 5000);
    final item = controller.items.single;
    expect(item.lastServiceAt, DateTime.utc(2026, 12, 1));
    expect(item.lastServiceOdometerSource, OdometerSource.ecu);
    expect(log.single.itemId, 'oil');
    expect(log.single.km, 103500);
    expect(log.single.at, now);
    expect(log.single.notes, 'زيت جديد');

    // يُحفظ ويُستعاد من التخزين.
    final reloaded = build();
    await reloaded.load(vehicle);
    expect(reloaded.items.single.lastServiceKm, 103500);
    expect(reloaded.currentOdometer?.km, 103500);
    expect(reloaded.currentOdometerSource, OdometerSource.ecu);
  });

  test('تسجيل صيانة بلا عداد يجعل عداد آخر صيانة غير معروف', () async {
    final controller = build();
    await controller.load(vehicle);
    await controller.addItem(const MaintenancePlanItem(
      id: 'oil',
      vehicleId: '',
      category: MaintenanceCategory.engineOil,
      intervalKm: 5000,
      lastServiceKm: 100000,
    ));
    await controller.markServiced('oil');
    final item = controller.items.single;
    expect(item.lastServiceKm, isNull);
    expect(item.lastServiceOdometerSource, isNull);
    expect(controller.statuses.single.state, MaintenanceDueState.unknown);
  });

  test('فشل سجل الصيانة الموحّد لا يُلغي تحديث الخطة لكنه يُظهر خطأ', () async {
    final controller = MaintenanceCenterController(
      store: MaintenancePlanStore(),
      clock: () => now,
      onServiceLogged: (item, km, at, notes) async => throw StateError('x'),
    );
    await controller.load(vehicle);
    await controller.addItem(const MaintenancePlanItem(
      id: 'oil',
      vehicleId: '',
      category: MaintenanceCategory.engineOil,
      intervalMonths: 6,
    ));
    expect(await controller.markServiced('oil'), isTrue);
    expect(controller.items.single.lastServiceAt, DateTime.utc(2026, 12, 1));
    expect(controller.error, isNotNull);
  });

  test('التحقق: المستقبل والسالب والمكرر مرفوضة', () async {
    final controller = build();
    await controller.load(vehicle);
    expect(
      await controller.addItem(MaintenancePlanItem(
        id: '',
        vehicleId: '',
        category: MaintenanceCategory.coolant,
        intervalMonths: 24,
        lastServiceAt: DateTime.utc(2027, 1, 1),
      )),
      isFalse,
    );
    expect(
      await controller.addItem(const MaintenancePlanItem(
        id: '',
        vehicleId: '',
        category: MaintenanceCategory.coolant,
      )),
      isFalse,
    );
    expect(
      await controller.addItem(const MaintenancePlanItem(
        id: '',
        vehicleId: '',
        category: MaintenanceCategory.custom,
        intervalKm: 1000,
      )),
      isFalse,
    );
    expect(
      await controller.addItem(const MaintenancePlanItem(
        id: '',
        vehicleId: '',
        category: MaintenanceCategory.coolant,
        intervalMonths: 24,
      )),
      isTrue,
    );
    expect(
      await controller.addItem(const MaintenancePlanItem(
        id: '',
        vehicleId: '',
        category: MaintenanceCategory.coolant,
        intervalMonths: 12,
      )),
      isFalse,
    );
    expect(controller.items, hasLength(1));
    expect(await controller.markServiced(controller.items.single.id, km: -1),
        isFalse);
  });

  test('قراءات العداد: رفض السالب، تحذير عند النقص، ودمج نفس اليوم', () async {
    final controller = build();
    await controller.load(vehicle);

    expect(
      await controller.recordOdometer(OdometerReading(
          km: -1, source: OdometerSource.manual, recordedAt: now)),
      isFalse,
    );
    expect(controller.odometerHistory, isEmpty);

    await controller.recordOdometer(OdometerReading(
      km: 50000,
      source: OdometerSource.ecu,
      recordedAt: now.subtract(const Duration(days: 3)),
    ));
    // تقديرية أعلى لا تُعتمد مرجعاً للتحذير.
    await controller.recordOdometer(OdometerReading(
      km: 60000,
      source: OdometerSource.estimated,
      recordedAt: now.subtract(const Duration(days: 2)),
    ));
    await controller.recordOdometer(OdometerReading(
      km: 50100,
      source: OdometerSource.manual,
      recordedAt: now.subtract(const Duration(hours: 2)),
    ));
    expect(controller.odometerWarning, isNull);

    await controller.recordOdometer(OdometerReading(
      km: 49000,
      source: OdometerSource.ecu,
      recordedAt: now.subtract(const Duration(hours: 1)),
    ));
    expect(controller.odometerWarning, isNotNull);
    expect(controller.currentOdometer?.km, 49000);
    expect(controller.odometerHistory, hasLength(4));

    // نفس المصدر ونفس اليوم ⇒ تحلّ محل الأحدث.
    await controller.recordOdometer(OdometerReading(
      km: 50150,
      source: OdometerSource.ecu,
      recordedAt: now,
    ));
    expect(controller.odometerHistory, hasLength(4));
    expect(controller.currentOdometer?.km, 50150);
    expect(controller.odometerWarning, isNull);
  });

  test('متوسط المسافة والتاريخ التقديري من قراءات فعلية', () async {
    final controller = build();
    await controller.load(vehicle);
    await controller.recordOdometer(OdometerReading(
      km: 102000,
      source: OdometerSource.ecu,
      recordedAt: now.subtract(const Duration(days: 30)),
    ));
    expect(controller.averageDailyKm, isNull);
    await controller.recordOdometer(OdometerReading(
      km: 103500,
      source: OdometerSource.ecu,
      recordedAt: now,
    ));
    expect(controller.averageDailyKm, closeTo(50, 1e-9));
    await controller.addItem(const MaintenancePlanItem(
      id: 'oil',
      vehicleId: '',
      category: MaintenanceCategory.engineOil,
      intervalKm: 5000,
      lastServiceKm: 100000,
    ));
    expect(controller.statusFor('oil')!.estimatedDueDate,
        DateTime.utc(2026, 12, 31));
  });

  test('الحالات مرتبة وحمولة المزامنة كاملة', () async {
    final controller = build();
    await controller.load(vehicle);
    await controller.recordOdometer(OdometerReading(
      km: 103500,
      source: OdometerSource.ecu,
      recordedAt: now,
    ));
    for (final entry in <(MaintenanceCategory, double?)>[
      (MaintenanceCategory.engineOil, 100000), // ok
      (MaintenanceCategory.oilFilter, 95000), // overdue
      (MaintenanceCategory.airFilter, null), // unknown
      (MaintenanceCategory.tireRotation, 94000), // upcoming (10,000 فترة)
    ]) {
      await controller.addItem(MaintenancePlanItem(
        id: entry.$1.name,
        vehicleId: '',
        category: entry.$1,
        intervalKm: entry.$1.suggestedIntervalKm,
        lastServiceKm: entry.$2,
      ));
    }
    expect(controller.statuses.map((s) => s.state).toList(), [
      MaintenanceDueState.overdue,
      MaintenanceDueState.upcoming,
      MaintenanceDueState.ok,
      MaintenanceDueState.unknown,
    ]);
    expect(controller.dueSoon.map((s) => s.itemId).toList(),
        ['oilFilter', 'tireRotation']);

    await controller.removeItem('oilFilter');
    expect(controller.items, hasLength(3));

    final payload = controller.toBackendPayload();
    expect(payload['vehicleId'], vehicle);
    expect(payload['generatedAt'], now.toIso8601String());
    expect(payload['items'], hasLength(3));
    expect(payload['odometerHistory'], hasLength(1));
  });
}
