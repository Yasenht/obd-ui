import 'dart:convert';

import 'package:drive_scope/data/maintenance_plan_store.dart';
import 'package:drive_scope/models/maintenance_plan.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const vehicle = 'vehicle:42';
  final base = DateTime.utc(2026, 11, 1, 9);

  MaintenancePlanItem item(String id, {String vehicleId = vehicle}) =>
      MaintenancePlanItem(
        id: id,
        vehicleId: vehicleId,
        category: MaintenanceCategory.engineOil,
        intervalKm: 5000,
        intervalMonths: 6,
        lastServiceKm: 100000,
        lastServiceAt: DateTime.utc(2026, 6, 1),
        lastServiceOdometerSource: OdometerSource.ecu,
        notes: 'زيت 5W-30',
      );

  OdometerReading reading(double km, int dayOffset) => OdometerReading(
        km: km,
        source: OdometerSource.ecu,
        recordedAt: base.add(Duration(days: dayOffset)),
      );

  test('يحفظ البنود وسجل العداد ويعيدهما لكل مركبة على حدة', () async {
    final store = MaintenancePlanStore();
    await store.saveItems(vehicle, [item('a')]);
    await store.saveOdometerHistory(vehicle, [reading(100, 0)]);

    final snapshot = await store.load(vehicle);
    expect(snapshot.warnings, isEmpty);
    expect(snapshot.items, hasLength(1));
    final loaded = snapshot.items.single;
    expect(loaded.id, 'a');
    expect(loaded.intervalKm, 5000);
    expect(loaded.intervalMonths, 6);
    expect(loaded.lastServiceKm, 100000);
    expect(loaded.lastServiceAt, DateTime.utc(2026, 6, 1));
    expect(loaded.lastServiceOdometerSource, OdometerSource.ecu);
    expect(loaded.notes, 'زيت 5W-30');
    expect(snapshot.odometerHistory.single.km, 100);

    final other = await store.load('vehicle:7');
    expect(other.items, isEmpty);
    expect(other.odometerHistory, isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(
        prefs.getString('maintenance_center.v1.items.vehicle:42'), isNotNull);
    expect(prefs.getString('maintenance_center.v1.odometer.vehicle:42'),
        isNotNull);
  });

  test('سجل العداد مرتب (الأحدث أخيراً) ومقصوص إلى 200', () async {
    final store = MaintenancePlanStore();
    final readings = [
      for (var i = 249; i >= 0; i--) reading(1000.0 + i, i),
    ];
    final saved = await store.saveOdometerHistory(vehicle, readings);
    expect(saved, hasLength(200));
    expect(saved.first.km, 1050);
    expect(saved.last.km, 1249);

    final loaded = (await store.loadOdometerHistory(vehicle)).readings;
    expect(loaded, hasLength(200));
    expect(loaded.last.recordedAt, base.add(const Duration(days: 249)));
  });

  test('JSON تالف بالكامل: لا يُمسح، تُحفظ نسخة خام ويُعاد تحذير', () async {
    SharedPreferences.setMockInitialValues({
      'maintenance_center.v1.items.$vehicle': '{not json',
    });
    final store = MaintenancePlanStore();
    final result = await store.loadItems(vehicle);
    expect(result.items, isEmpty);
    expect(result.warning, isNotNull);

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('maintenance_center.v1.items.$vehicle.corrupt_backup'),
      '{not json',
    );
    // المفتاح الأصلي لم يُحذف.
    expect(
        prefs.getString('maintenance_center.v1.items.$vehicle'), '{not json');

    // تحميل ثانٍ لا يكرر النسخة الاحتياطية.
    await store.loadItems(vehicle);
    final backups =
        prefs.getKeys().where((key) => key.contains('corrupt_backup')).toList();
    expect(backups, hasLength(1));
  });

  test('عناصر تالفة تُتجاهل وحدها مع نسخة احتياطية', () async {
    final raw = jsonEncode([
      item('good').toJson(),
      'garbage',
      {'category': 'engineOil'}, // بلا معرّف
      {
        'id': 'tolerant',
        'category': 'unknownCategory',
        'intervalKm': -10,
        'intervalMonths': '12',
        'lastServiceKm': 'abc',
        'lastServiceAt': 'not-a-date',
      },
    ]);
    SharedPreferences.setMockInitialValues({
      'maintenance_center.v1.items.$vehicle': raw,
      'maintenance_center.v1.odometer.$vehicle': jsonEncode([
        reading(500, 1).toJson(),
        {'km': -5, 'source': 'ecu', 'recordedAt': base.toIso8601String()},
      ]),
    });
    final store = MaintenancePlanStore();
    final snapshot = await store.load(vehicle);

    expect(snapshot.items.map((i) => i.id).toList(), ['good', 'tolerant']);
    final tolerant = snapshot.items.last;
    expect(tolerant.category, MaintenanceCategory.custom);
    expect(tolerant.intervalKm, isNull);
    expect(tolerant.intervalMonths, 12);
    expect(tolerant.lastServiceKm, isNull);
    expect(tolerant.lastServiceAt, isNull);
    expect(tolerant.vehicleId, vehicle);
    expect(tolerant.enabled, isTrue);

    expect(snapshot.odometerHistory, hasLength(1));
    expect(snapshot.warnings, hasLength(2));

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('maintenance_center.v1.items.$vehicle.corrupt_backup'),
      raw,
    );
    expect(
      prefs.getString('maintenance_center.v1.odometer.$vehicle.corrupt_backup'),
      isNotNull,
    );
  });

  test('copyWith يميّز بين الإبقاء والمسح الصريح', () {
    final original = item('x');
    final kept = original.copyWith(notes: 'جديد');
    expect(kept.intervalKm, 5000);
    expect(kept.lastServiceAt, DateTime.utc(2026, 6, 1));

    final cleared = original.copyWith(intervalKm: null, lastServiceAt: null);
    expect(cleared.intervalKm, isNull);
    expect(cleared.lastServiceAt, isNull);
    expect(cleared.intervalMonths, 6);
  });

  test('clearVehicle يحذف بيانات المركبة فقط', () async {
    final store = MaintenancePlanStore();
    await store.saveItems(vehicle, [item('a')]);
    await store.saveItems('vehicle:7', [item('b', vehicleId: 'vehicle:7')]);
    await store.clearVehicle(vehicle);
    expect((await store.loadItems(vehicle)).items, isEmpty);
    expect((await store.loadItems('vehicle:7')).items, hasLength(1));
  });
}
