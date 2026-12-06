import 'dart:async';
import 'dart:typed_data';

import 'package:drive_scope/services/vehicle_logo_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// PNG صغير صالح (توقيع PNG + بايتات إضافية) — يكفي لاختبار التحقق.
final Uint8List _png = Uint8List.fromList(
    <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, 4]);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('slugFor', () {
    test('matches the dataset slugs for catalog and common names', () {
      expect(VehicleLogoService.slugFor('Toyota'), 'toyota');
      expect(VehicleLogoService.slugFor(' Mercedes-Benz '), 'mercedes-benz');
      expect(VehicleLogoService.slugFor('Land Rover'), 'land-rover');
      expect(VehicleLogoService.slugFor('GMC'), 'gmc');
      expect(VehicleLogoService.slugFor('Citroën'), 'citroen');
      expect(VehicleLogoService.slugFor('Škoda'), 'skoda');
      expect(VehicleLogoService.slugFor('Lynk & Co'), 'lynk-and-co');
      expect(VehicleLogoService.slugFor('VW'), 'volkswagen');
      expect(VehicleLogoService.slugFor('Mercedes'), 'mercedes-benz');
    });

    test('returns null when nothing usable remains', () {
      expect(VehicleLogoService.slugFor(null), isNull);
      expect(VehicleLogoService.slugFor('   '), isNull);
      expect(VehicleLogoService.slugFor('تويوتا'), isNull);
    });

    test('builds a version-pinned CDN url', () {
      expect(
        VehicleLogoService.logoUri('toyota').toString(),
        'https://cdn.jsdelivr.net/gh/filippofilip95/car-logos-dataset@'
        '${VehicleLogoService.datasetVersion}/logos/thumb/toyota.png',
      );
    });
  });

  test('downloads once, then serves memory and persistent cache', () async {
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return http.Response.bytes(_png, 200);
    });

    final service = VehicleLogoService(client: client);
    expect(await service.logoFor('Toyota'), _png);
    expect(await service.logoFor('toyota'), _png);
    expect(service.cached('TOYOTA'), _png);
    expect(requests, 1);

    // نسخة جديدة (تشغيل جديد للتطبيق) تقرأ من SharedPreferences بلا شبكة.
    final restarted = VehicleLogoService(client: client);
    expect(await restarted.logoFor('Toyota'), _png);
    expect(requests, 1);
  });

  test('concurrent requests for one make share a single download', () async {
    var requests = 0;
    final gate = Completer<void>();
    final service = VehicleLogoService(
      client: MockClient((request) async {
        requests++;
        await gate.future;
        return http.Response.bytes(_png, 200);
      }),
    );
    final first = service.logoFor('BMW');
    final second = service.logoFor('bmw');
    gate.complete();
    expect(await first, _png);
    expect(await second, _png);
    expect(requests, 1);
  });

  test('404 is remembered for the miss TTL, then retried', () async {
    var now = DateTime.utc(2026, 1, 1);
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return http.Response('not found', 404);
    });

    final service = VehicleLogoService(client: client, clock: () => now);
    expect(await service.logoFor('Unknown Brand'), isNull);
    expect(requests, 1);

    // تشغيل جديد قبل انتهاء المدة: لا طلب جديد.
    now = now.add(const Duration(days: 3));
    final restarted = VehicleLogoService(client: client, clock: () => now);
    expect(await restarted.logoFor('Unknown Brand'), isNull);
    expect(requests, 1);

    // بعد انتهاء المدة: يُعاد الطلب.
    now = now.add(VehicleLogoService.missTtl);
    final later = VehicleLogoService(client: client, clock: () => now);
    expect(await later.logoFor('Unknown Brand'), isNull);
    expect(requests, 2);
  });

  test('network errors and non-PNG bodies are not cached', () async {
    var requests = 0;
    var fail = true;
    final service = VehicleLogoService(
      client: MockClient((request) async {
        requests++;
        if (fail) throw http.ClientException('offline');
        return http.Response('<html>oops</html>', 200);
      }),
    );

    expect(await service.logoFor('Kia'), isNull);
    fail = false;
    expect(await service.logoFor('Kia'), isNull);
    expect(await service.logoFor('Kia'), isNull);
    expect(requests, 3);
    expect(service.cached('Kia'), isNull);
  });

  test('persistent cache keeps at most maxStoredLogos entries', () async {
    final service = VehicleLogoService(
      client: MockClient((request) async => http.Response.bytes(_png, 200)),
    );
    for (var i = 0; i <= VehicleLogoService.maxStoredLogos; i++) {
      await service.logoFor('brand$i');
    }
    final prefs = await SharedPreferences.getInstance();
    final stored =
        prefs.getKeys().where((key) => key.startsWith('vehicle_logo_v1:'));
    expect(stored.length, VehicleLogoService.maxStoredLogos);
    expect(prefs.getString('vehicle_logo_v1:brand0'), isNull);
    expect(prefs.getString('vehicle_logo_v1:brand1'), isNotNull);
  });

  test('works without persistent storage', () async {
    final service = VehicleLogoService(
      client: MockClient((request) async => http.Response.bytes(_png, 200)),
      preferences: () => Future<SharedPreferences>.error(StateError('none')),
    );
    expect(await service.logoFor('Audi'), _png);
  });
}
