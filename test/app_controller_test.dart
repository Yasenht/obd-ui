import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/obd_protocol.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('remote save preserves the scan id and is confirmed only by server data',
      () async {
    SharedPreferences.setMockInitialValues({});
    final local = LocalHealthRecordRepository();
    final now = DateTime.utc(2026, 1, 1);
    await local.saveScan(DiagnosticScanSession(
        id: 'scan-1',
        vehicleId: 'vehicle:veh_a',
        mode: ScanMode.dtcScan,
        startedAt: now,
        status: ScanStatus.completed,
        readOnly: true));
    var writes = 0;
    final remote =
        RemoteHealthRecordRepository(client: MockClient((request) async {
      if (request.method == 'GET') return http.Response('', 404);
      writes++;
      final data = jsonDecode(request.body) as Map<String, dynamic>;
      expect(data['id'], 'scan-1');
      expect(data['vehicleId'], 'vehicle:veh_a');
      expect(data['vin'], '1HGCM82633A004352');
      return http.Response(jsonEncode({'status': true, 'data': data}), 201);
    }));
    final controller =
        AppController(healthRepository: local, remoteHealthRepository: remote);
    controller.selectVehicle(Vehicle(
        id: 'veh_a',
        vin: '1HGCM82633A004352',
        vehicleName: 'A',
        createdAt: now,
        updatedAt: now));
    await controller.loadHealthData();
    expect(await controller.saveLatestHealthScanToServer(), isTrue);
    expect(await controller.saveLatestHealthScanToServer(), isTrue);
    expect(writes, 1);
    controller.dispose();
  });

  test(
      'explicit local save verifies the selected vehicle and reuses the scan id',
      () async {
    SharedPreferences.setMockInitialValues({});
    final repository = LocalHealthRecordRepository();
    final now = DateTime.utc(2026, 1, 1);
    await repository.saveScan(DiagnosticScanSession(
      id: 'scan-1',
      vehicleId: 'vehicle:a',
      mode: ScanMode.dtcScan,
      startedAt: now,
      status: ScanStatus.completed,
      readOnly: true,
    ));
    final controller = AppController(healthRepository: repository);
    controller.selectVehicle(Vehicle(
        id: 'a',
        vin: '1HGCM82633A004352',
        vehicleName: 'A',
        createdAt: now,
        updatedAt: now));
    await controller.loadHealthData();
    expect(await controller.saveLatestHealthScanOnDevice(), isTrue);
    final saved = await repository.getScans('vehicle:a');
    expect(saved, hasLength(1));
    expect(saved.single.id, 'scan-1');
    expect(saved.single.vin, '1HGCM82633A004352');
    controller.dispose();
  });

  test('explicit local save rejects a mismatched session VIN', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = LocalHealthRecordRepository();
    final now = DateTime.utc(2026, 1, 1);
    await repository.saveScan(DiagnosticScanSession(
      id: 'scan-1',
      vehicleId: 'vehicle:a',
      vin: '1HGCM82633A004353',
      mode: ScanMode.dtcScan,
      startedAt: now,
      status: ScanStatus.completed,
      readOnly: true,
    ));
    final controller = AppController(healthRepository: repository);
    controller.selectVehicle(Vehicle(
        id: 'a',
        vin: '1HGCM82633A004352',
        vehicleName: 'A',
        createdAt: now,
        updatedAt: now));
    await controller.loadHealthData();
    expect(await controller.saveLatestHealthScanOnDevice(), isFalse);
    expect((await repository.getScans('vehicle:a')).single.vin,
        '1HGCM82633A004353');
    controller.dispose();
  });

  test('switching registered vehicles changes the health identity', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppController();
    final now = DateTime.utc(2026);
    Vehicle vehicle(String id, String vin) => Vehicle(
          id: id,
          vin: vin,
          vehicleName: id,
          createdAt: now,
          updatedAt: now,
        );
    controller.selectVehicle(vehicle('a', '1HGCM82633A004352'));
    await controller.loadHealthData();
    expect(controller.healthVehicleId, 'vehicle:a');
    controller.selectVehicle(vehicle('b', '1HGCM82633A004353'));
    expect(controller.healthVehicleId, 'vehicle:b');
    expect(controller.healthScans, isEmpty);
  });

  test('يُحفظ وضع المظهر محلياً ويُستعاد عند الإقلاع', () async {
    SharedPreferences.setMockInitialValues({
      'app_theme_mode_v1': 'system',
    });

    final controller = AppController();
    await controller.loadPreferences();
    expect(controller.themeMode, ThemeMode.system);

    await controller.setThemeMode(ThemeMode.light);
    expect(controller.themeMode, ThemeMode.light);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_theme_mode_v1'), 'light');

    // استعادة القيمة من التخزين بكنترولر جديد.
    final second = AppController();
    await second.loadPreferences();
    expect(second.themeMode, ThemeMode.light);
  });

  group('فكّ رد قراءة الأعطال عبر parseDtc قبل الإرسال للباك إند', () {
    test('الصيغة النصية الحرفية تُفك إلى أكواد صحيحة', () {
      // بعض الجسور ترسل الأكواد نصاً — parseDtc يلتقطها نصياً.
      expect(
        ObdParser.parseDtc('P0128, P0420, P0430'),
        ['P0128', 'P0420', 'P0430'],
      );
      expect(
        ObdParser.parseDtc('p0128 p0420\r\np0430'),
        ['P0128', 'P0420', 'P0430'],
      );
      expect(
        ObdParser.parseDtc('P0128;P0420;P0430'),
        ['P0128', 'P0420', 'P0430'],
      );
    });

    test('الصيغة البايتية القياسية "43 <عدد> <أزواج>" تُفك إلى أكواد', () {
      // الرد الفعلي لفيرموير Freematics المُرقّع — يجب أن يظهر في
      // التطبيق أكواد P/C/B/U (لا رموز خام مثل "43"/"02" تُرسل
      // إلى خدمة التحليل فتفشل في مخططها).
      expect(
        ObdParser.parseDtc('43 03 30 00 40 40 07 03\r'),
        ['P3000', 'C0040', 'P0703'],
      );
      expect(
        ObdParser.parseDtc('43 02 01 08 01 09\r'),
        ['P0108', 'P0109'],
      );
    });
  });
}
