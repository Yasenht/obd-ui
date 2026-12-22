import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await loadAppFonts();
  });
  // ignore: invalid_use_of_visible_for_testing_member
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('smoke', (tester) async {
    configurePhoneView(tester);
    final repo = RemoteHealthRecordRepository(client: MockClient((r) async {
      if (r.url.path.endsWith('/profile')) return http.Response('', 404);
      return http.Response(jsonEncode({'status': true, 'data': {'results': []}}), 200);
    }));
    final controller = AppController(remoteHealthRepository: repo);
    final now = DateTime.utc(2026);
    controller.selectVehicle(Vehicle(
        id: 'veh_1', vin: '4T1BF1FK5CU123456', vehicleName: 'سيارة العائلة',
        make: 'Toyota', model: 'Camry', year: 2019, createdAt: now, updatedAt: now));
    await tester.pumpWidget(buildAppShell(controller, const MainShell()));
    await tester.pump(const Duration(milliseconds: 900));
    await shot(tester, 'smoke_home');
    for (final t in ['إدارة الاتصال', '4T1BF1FK5CU123456', 'سجل الصحة', 'TOYOTA']) {
      final rt = tester.widgetList<RichText>(find.descendant(of: find.text(t), matching: find.byType(RichText))).toList();
      final rt2 = rt.isEmpty ? tester.widgetList<RichText>(find.text(t)).toList() : rt;
      for (final r in rt2) { debugPrint('STYLE $t => family=${r.text.style?.fontFamily} fallback=${r.text.style?.fontFamilyFallback}'); }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    controller.dispose();
    repo.dispose();
  });
}
