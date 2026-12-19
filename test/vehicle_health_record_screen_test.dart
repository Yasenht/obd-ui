import 'dart:convert';

import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/models.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/screens/vehicle_health_record_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// يفتح «عرض المزيد» في بطاقة المركبة (السنة والهيكل والمواصفات والسجلات).
Future<void> _openCardDetails(WidgetTester tester) async {
  final more = find.byKey(const ValueKey('vehicle-card-more'));
  // وسط الشاشة: بعيداً عن شريط التطبيق العلوي.
  await Scrollable.ensureVisible(tester.element(more), alignment: .5);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(
      find.descendant(of: more, matching: find.byType(InkWell)).first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('vehicle card opens the health record in a new page',
      (tester) async {
    final repository =
        RemoteHealthRecordRepository(client: MockClient((request) async {
      if (request.url.path.endsWith('/profile')) return http.Response('', 404);
      return http.Response(
          jsonEncode({
            'status': true,
            'data': {'results': []}
          }),
          200);
    }));
    final controller = AppController(remoteHealthRepository: repository);
    final now = DateTime.utc(2026);
    controller.selectVehicle(Vehicle(
        id: 'veh_1',
        vin: '1HGCM82633A004352',
        vehicleName: 'Car',
        createdAt: now,
        updatedAt: now));
    await tester.pumpWidget(AppScope(
        controller: controller, child: const MaterialApp(home: MainShell())));
    await tester.pump();
    await _openCardDetails(tester);
    // زر «سجل الصحة» في بطاقة المركبة (بأيقونته — مستقل عن لغة الواجهة).
    final button =
        find.widgetWithIcon(OutlinedButton, Icons.health_and_safety_outlined);
    await tester.ensureVisible(button);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(VehicleHealthRecordScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    repository.dispose();
  });

  testWidgets('loads the selected vehicle health sections from the server',
      (tester) async {
    final paths = <String>[];
    final repository =
        RemoteHealthRecordRepository(client: MockClient((request) async {
      paths.add(request.url.toString());
      Object? data;
      if (request.url.path.endsWith('/profile')) {
        data = {
          'id': 'vehicle:veh_1',
          'displayName': 'My car',
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z'
        };
      } else if (request.url.path.endsWith('/scans')) {
        data = {
          'results': [
            {
              'id': 'scan-1',
              'vehicleId': 'vehicle:veh_1',
              'mode': 'dtcScan',
              'status': 'completed',
              'startedAt': '2026-01-01T00:00:00Z'
            }
          ]
        };
      } else if (request.url.path.endsWith('/sensors')) {
        data = {
          'results': [
            {
              'id': 'reading-1',
              'vehicleId': 'vehicle:veh_1',
              'key': 'rpm',
              'label': 'RPM',
              'value': 800,
              'unit': 'rpm',
              'recordedAt': '2026-01-01T00:00:00Z',
              'source': 'ecu'
            }
          ]
        };
      } else {
        data = {'results': []};
      }
      return http.Response(jsonEncode({'status': true, 'data': data}), 200);
    }));
    final vehicle = VehicleDetailsRecord(
        id: 'veh_1',
        name: 'My car',
        vin: '1HGCM82633A004352',
        vinSource: 'search',
        createdAt: DateTime.utc(2026));
    await tester.pumpWidget(MaterialApp(
        home: VehicleHealthRecordScreen(
            vehicle: vehicle, repository: repository)));
    await tester.pumpAndSettle();
    expect(paths, hasLength(5));
    expect(paths.every((path) => path.contains('vehicle%3Aveh_1')), isTrue);
    expect(find.text('My car'), findsWidgets);
    await tester.scrollUntilVisible(find.text('RPM: 800.0 rpm'), 200);
    expect(find.text('RPM: 800.0 rpm'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('dtcScan • completed'), 200);
    expect(find.text('dtcScan • completed'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    repository.dispose();
  });

  testWidgets('shows endpoint errors without hiding other sections',
      (tester) async {
    final repository =
        RemoteHealthRecordRepository(client: MockClient((request) async {
      if (request.url.path.endsWith('/dtcs')) {
        return http.Response(
            jsonEncode({'status': false, 'message': 'DTC unavailable'}), 500);
      }
      if (request.url.path.endsWith('/maintenance')) {
        return http.Response(
            jsonEncode({'status': false, 'message': 'Maintenance unavailable'}),
            500);
      }
      if (request.url.path.endsWith('/profile')) return http.Response('', 404);
      return http.Response(
          jsonEncode({
            'status': true,
            'data': {'results': []}
          }),
          200);
    }));
    final vehicle = VehicleDetailsRecord(
        id: 'veh_1',
        name: 'My car',
        vin: '1HGCM82633A004352',
        vinSource: 'search',
        createdAt: DateTime.utc(2026));
    await tester.pumpWidget(MaterialApp(
        home: VehicleHealthRecordScreen(
            vehicle: vehicle, repository: repository)));
    await tester.pumpAndSettle();
    expect(find.textContaining('DTC unavailable'), findsOneWidget);
    expect(find.text('لا يوجد ملف صحة محفوظ على الخادم.'), findsOneWidget);
    await tester.scrollUntilVisible(
        find.textContaining('Maintenance unavailable'), 200);
    expect(find.textContaining('Maintenance unavailable'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    repository.dispose();
  });
}
