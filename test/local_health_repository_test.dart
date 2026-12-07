import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  VehicleHealthProfile profile(String id, {String? vin}) {
    final now = DateTime.utc(2026, 11, 20, 10);
    return VehicleHealthProfile(
      id: id,
      displayName: 'مركبة اختبار',
      vin: vin,
      createdAt: now,
      updatedAt: now,
    );
  }

  DiagnosticScanSession scan(String vehicleId, String id, {DateTime? at}) {
    final time = at ?? DateTime.utc(2026, 11, 20, 10);
    return DiagnosticScanSession(
      id: id,
      vehicleId: vehicleId,
      mode: ScanMode.dtcScan,
      startedAt: time.subtract(const Duration(seconds: 30)),
      completedAt: time,
      status: ScanStatus.completed,
      readOnly: true,
      dtcCodes: const ['P0300'],
      dataCoverage: 0.5,
    );
  }

  SensorReading reading(
    String vehicleId,
    DateTime at,
    double value, {
    String key = HealthSensorKeys.coolant,
  }) {
    return SensorReading(
      id: 'r-${at.microsecondsSinceEpoch}-$value',
      vehicleId: vehicleId,
      key: key,
      label: HealthSensorKeys.label(key),
      value: value,
      unit: HealthSensorKeys.unit(key),
      recordedAt: at,
      source: ObservationOrigin.ecu,
    );
  }

  test('يحفظ ملف المركبة ويعيده ويسرد الملفات', () async {
    final repo = LocalHealthRecordRepository();
    final saved = profile('vin:TESTVIN1234567890', vin: 'TESTVIN1234567890');
    await repo.saveProfile(saved);

    final loaded = await repo.getProfile('vin:TESTVIN1234567890');
    expect(loaded, isNotNull);
    expect(loaded!.displayName, saved.displayName);
    expect(loaded.vin, saved.vin);

    final profiles = await repo.listProfiles();
    expect(profiles.length, 1);
    expect(profiles.first.id, saved.id);

    // إعادة الحفظ لا تكرّر الفهرس.
    await repo.saveProfile(saved.copyWith(notes: 'محدّث'));
    final updated = await repo.listProfiles();
    expect(updated.length, 1);
    expect(updated.first.notes, 'محدّث');
  });

  test('يدمج ملاحظات الأكواد ويحوّل غير الظاهر إلى تاريخي', () async {
    final repo = LocalHealthRecordRepository();
    const vehicle = 'vin:TESTVIN1234567890';
    final t1 = DateTime.utc(2026, 11, 1, 10);
    final t2 = DateTime.utc(2026, 11, 10, 10);

    await repo.recordDtcObservation(
      vehicleId: vehicle,
      scanId: 'scan-1',
      codes: const ['P0300', 'P0420'],
      observedAt: t1,
      source: ObservationOrigin.ecu,
      raw: '43 02',
    );
    final afterFirst = await repo.getDtcRecords(vehicle);
    expect(afterFirst.length, 2);
    expect(afterFirst.every((item) => item.activeInLatestScan), isTrue);

    final afterSecond = await repo.recordDtcObservation(
      vehicleId: vehicle,
      scanId: 'scan-2',
      codes: const ['P0300'],
      observedAt: t2,
      source: ObservationOrigin.ecu,
      freezeFrameCodes: const ['P0300'],
    );

    final p0300 = afterSecond.firstWhere((item) => item.code == 'P0300');
    final p0420 = afterSecond.firstWhere((item) => item.code == 'P0420');
    expect(p0300.activeInLatestScan, isTrue);
    expect(p0300.occurrenceCount, 2);
    expect(p0300.scanCount, 2);
    expect(p0300.freezeFrame, isTrue);
    expect(p0420.activeInLatestScan, isFalse);
    expect(p0420.lastNotReportedAt, t2);
    expect(p0420.isHistorical, isTrue);
    expect(p0420.occurrenceCount, 1);
    // المرتب: النشط أولاً.
    expect(afterSecond.first.code, 'P0300');
  });

  test('يخزّن قراءات الحساسات ويرشّحها بالوقت والمفتاح', () async {
    final repo = LocalHealthRecordRepository(maxReadingsPerVehicle: 3);
    const vehicle = 'vin:TESTVIN1234567890';
    final base = DateTime.utc(2026, 11, 20, 10);
    await repo.addReadings(<SensorReading>[
      for (var i = 0; i < 5; i++)
        reading(vehicle, base.add(Duration(minutes: i)), 80 + i.toDouble()),
    ]);

    final all = await repo.getReadings(vehicle);
    expect(all.length, 3);
    expect(all.first.value, 82);
    expect(all.last.value, 84);

    final filtered = await repo.getReadings(
      vehicle,
      since: base.add(const Duration(minutes: 4)),
    );
    expect(filtered.length, 1);
    expect(filtered.single.value, 84);

    await repo.addReadings(<SensorReading>[
      reading(
        vehicle,
        base.add(const Duration(minutes: 10)),
        1.2,
        key: HealthSensorKeys.battery,
      ),
    ]);
    final battery = await repo.getReadings(
      vehicle,
      key: HealthSensorKeys.battery,
    );
    expect(battery.length, 1);
    expect(battery.single.key, HealthSensorKeys.battery);
  });

  test('يحفظ جلسات الفحص بحد أقصى ويرتّبها من الأحدث', () async {
    final repo = LocalHealthRecordRepository(maxScansPerVehicle: 2);
    const vehicle = 'vin:TESTVIN1234567890';
    final base = DateTime.utc(2026, 11, 20, 10);
    for (var i = 0; i < 3; i++) {
      await repo.saveScan(
        scan(vehicle, 'scan-$i', at: base.add(Duration(hours: i))),
      );
    }
    final scans = await repo.getScans(vehicle);
    expect(scans.length, 2);
    expect(scans.first.id, 'scan-2');
    expect(scans.last.id, 'scan-1');

    // إعادة حفظ نفس المعرّف تستبدل ولا تكرّر.
    await repo.saveScan(
        scan(vehicle, 'scan-2', at: base.add(const Duration(hours: 5))));
    final latest = await repo.getScans(vehicle);
    expect(latest.where((item) => item.id == 'scan-2').length, 1);
  });

  test('يرحّل سجلات الهوية القديمة إلى الهوية الأكثر تحديداً', () async {
    final repo = LocalHealthRecordRepository();
    const vinId = 'vin:TESTVIN1234567890';
    const vehicleId = 'vehicle:42';
    final base = DateTime.utc(2026, 11, 20, 10);

    await repo.saveProfile(profile(vinId, vin: 'TESTVIN1234567890'));
    await repo.saveScan(scan(vinId, 'scan-old', at: base));
    await repo.recordDtcObservation(
      vehicleId: vinId,
      scanId: 'scan-old',
      codes: const ['P0300'],
      observedAt: base,
      source: ObservationOrigin.ecu,
    );
    await repo.addReadings(<SensorReading>[
      reading(vinId, base, 90),
    ]);
    await repo.saveMaintenance(
      MaintenanceRecord(
        id: 'maint-1',
        vehicleId: vinId,
        type: MaintenanceType.repair,
        title: 'إصلاح',
        performedAt: base,
        createdAt: base,
      ),
    );

    final target = profile(vehicleId, vin: 'TESTVIN1234567890');
    await repo.migrate(vinId, vehicleId, targetProfile: target);

    expect(await repo.getProfile(vinId), isNull);
    expect(await repo.getScans(vinId), isEmpty);
    expect(await repo.getDtcRecords(vinId), isEmpty);
    expect(await repo.getReadings(vinId), isEmpty);
    expect(await repo.getMaintenance(vinId), isEmpty);

    expect(await repo.getProfile(vehicleId), isNotNull);
    final scans = await repo.getScans(vehicleId);
    expect(scans.single.vehicleId, vehicleId);
    expect((await repo.getDtcRecords(vehicleId)).single.code, 'P0300');
    final readings = await repo.getReadings(vehicleId);
    expect(readings.single.vehicleId, vehicleId);
    expect((await repo.getMaintenance(vehicleId)).single.vehicleId, vehicleId);

    final profiles = await repo.listProfiles();
    expect(profiles.length, 1);
    expect(profiles.single.id, vehicleId);
  });

  test('يحذف بيانات المركبة كاملة مع فهرس الملفات', () async {
    final repo = LocalHealthRecordRepository();
    const vehicle = 'vin:TESTVIN1234567890';
    final base = DateTime.utc(2026, 11, 20, 10);
    await repo.saveProfile(profile(vehicle, vin: 'TESTVIN1234567890'));
    await repo.saveScan(scan(vehicle, 'scan-1', at: base));
    await repo.addReadings(<SensorReading>[reading(vehicle, base, 90)]);

    await repo.deleteVehicleData(vehicle);

    expect(await repo.getProfile(vehicle), isNull);
    expect(await repo.getScans(vehicle), isEmpty);
    expect(await repo.getReadings(vehicle), isEmpty);
    expect(await repo.listProfiles(), isEmpty);
  });

  test('البيانات التالفة في التخزين لا تُسقط القراءة', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'vehicle_health_v1.profile_index': 'not-json',
    });
    final repo = LocalHealthRecordRepository();
    expect(await repo.listProfiles(), isEmpty);
  });
}
