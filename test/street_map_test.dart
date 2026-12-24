import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/models/trip.dart';
import 'package:drive_scope/models/trip_location.dart';
import 'package:drive_scope/screens/trip_route_screen.dart';
import 'package:drive_scope/screens/trip_street_layer.dart';
import 'package:drive_scope/services/street_tile_service.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
final t0 = DateTime.utc(2026, 12, 1);

/// خادم خرائط محاكى: لا طلب يخرج إلى الإنترنت في الاختبارات.
class _FakeMap {
  final requests = <http.Request>[];
  int status = 200;
  Map<String, String> headers = {'cache-control': 'max-age=1000', 'etag': 'e1'};
  bool offline = false;
  Completer<void>? gate;
  int active = 0, maxActive = 0;

  late final http.Client client = MockClient((request) async {
    requests.add(request);
    active++;
    maxActive = math.max(maxActive, active);
    try {
      await gate?.future;
      if (offline) throw http.ClientException('offline');
      return http.Response.bytes(status == 200 ? png : Uint8List(0), status,
          headers: headers);
    } finally {
      active--;
    }
  });
}

TripRoute route() => TripRoute([
      for (var i = 0; i < 20; i++)
        TripLocationPoint(
            at: t0.add(Duration(seconds: i * 5)),
            latitude: 20 + i * .001,
            longitude: 10 + i * .001),
    ]);

void main() {
  setUpAll(() => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('حساب المربعات', () {
    const size = Size(400, 640);
    final projection = TripRouteProjection(route(), size);
    final identity = Matrix4.identity();

    test('الإسقاط والعكس متطابقان', () {
      const point = Offset(123, 456);
      final world = projection.toWorld(point);
      final back = projection.fromWorld(world.dx, world.dy);
      expect((back - point).distance, lessThan(1e-6));
    });

    test('المربع يقع حيث تقع إحداثياته فعلاً', () {
      // نفس معادلة OpenStreetMap القياسية لخط الطول/العرض ← مربع.
      for (final point in route().points) {
        const z = 15;
        const n = 1 << z;
        final lat = point.latitude * math.pi / 180;
        final x = ((point.longitude + 180) / 360 * n).floor();
        final y = ((1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) /
                2 *
                n)
            .floor();
        final rect = streetTileRect((z: z, x: x, y: y), projection, identity);
        expect(rect.inflate(.01).contains(projection.project(point)), isTrue);
        expect(rect.width, closeTo(rect.height, .01));
      }
    });

    test('تغطي الشاشة كلها، وبعدد معقول عند أي تكبير', () {
      for (final zoom in [.5, 1.0, 3.0, 12.0, 40.0]) {
        final view = Matrix4.identity()..scaleByDouble(zoom, zoom, 1, 1);
        final tiles = visibleStreetTiles(projection, view);
        expect(tiles, isNotEmpty);
        expect(tiles.length, lessThanOrEqualTo(40), reason: 'x$zoom');
        expect(tiles.first.z, lessThanOrEqualTo(19));
        var cover = streetTileRect(tiles.first, projection, view);
        for (final id in tiles) {
          cover = cover.expandToInclude(streetTileRect(id, projection, view));
        }
        for (final corner in [Offset.zero, const Offset(399, 639)]) {
          expect(cover.contains(corner), isTrue, reason: 'x$zoom');
        }
      }
    });
  });

  group('StreetTileService', () {
    late _FakeMap map;
    late Directory dir;
    late DateTime now;
    const a = (z: 14, x: 8000, y: 7000);
    final services = <StreetTileService>[];

    setUp(() async {
      map = _FakeMap();
      now = t0;
      services.clear();
      dir = await Directory.systemTemp.createTemp('tiles');
    });
    tearDown(() => dir.delete(recursive: true));

    Future<StreetTileService> service({bool consent = true}) async {
      final s = StreetTileService(
        client: map.client,
        cacheDirectory: () async => dir,
        clock: () => now,
        urlTemplate: 'https://tiles.test/{z}/{x}/{y}.png',
        userAgent: 'TestMap/1.0',
      );
      services.add(s);
      if (consent) await s.setEnabled(true);
      return s;
    }

    // الخدمة تقرأ القرص وتكتبه فعلاً، وزمن ذلك يتبع انشغال الجهاز: يُنتظر
    // الحدث نفسه لا مدة ثابتة.
    Future<void> until(bool Function() done, String what) async {
      final limit = Stopwatch()..start();
      while (!done()) {
        if (limit.elapsed > const Duration(seconds: 20)) {
          fail('لم يتحقق: $what');
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    }

    Future<void> settle() =>
        until(() => services.every((s) => !s.loading), 'انتهاء التحميل');

    test('بلا موافقة لا يخرج أي طلب', () async {
      final s = await service(consent: false);
      await s.load();
      expect(s.consent, isNull);
      s.want([a]);
      await settle();
      await s.setEnabled(false);
      s.want([a]);
      await settle();
      expect(map.requests, isEmpty);
    });

    test('العنوان والهوية صحيحان، ولا يُرسل شيء عن الرحلة', () async {
      final s = await service();
      s.want([a]);
      await settle();
      final request = map.requests.single;
      expect('${request.url}', 'https://tiles.test/14/8000/7000.png');
      expect(request.headers['User-Agent'], 'TestMap/1.0');
      expect(request.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('cache-control')));
      expect(request.body, isEmpty);
      expect(s.tile(a), png);
    });

    test('الهوية الافتراضية تسمّي التطبيق وبلا بيانات شخصية', () {
      expect(StreetMapConfig.userAgent, matches(r'^\w+/[\d.]+$'));
      expect(StreetMapConfig.tileUrl, startsWith('https://'));
    });

    test('الموافقة محفوظة', () async {
      await service();
      final again = await service(consent: false);
      await again.load();
      expect(again.enabled, isTrue);
    });

    test('صورة محفوظة لا تُطلب ثانيةً، ثم يُعاد التحقق بـ ETag', () async {
      final s = await service();
      s.want([a]);
      await settle();
      final second = await service();
      second.want([a]);
      await settle();
      expect(map.requests, hasLength(1));
      expect(second.tile(a), png);
      now = now.add(const Duration(seconds: 1001));
      map.status = 304;
      final third = await service();
      third.want([a]);
      await settle();
      expect(map.requests, hasLength(2));
      expect(map.requests.last.headers['If-None-Match'], 'e1');
      expect(third.tile(a), png);
      expect(third.failing, isFalse);
    });

    test('بلا مدة من الخدمة: 7 أيام', () async {
      map.headers = {};
      (await service()).want([a]);
      await settle();
      now = now.add(const Duration(days: 6, hours: 23));
      (await service()).want([a]);
      await settle();
      expect(map.requests, hasLength(1));
      now = now.add(const Duration(hours: 2));
      (await service()).want([a]);
      await settle();
      expect(map.requests, hasLength(2));
    });

    test('بلا إنترنت: لا رمي ولا إلحاح، وتعود بعد المهلة', () async {
      map.offline = true;
      final s = await service();
      s.want([a]);
      await settle();
      s.want([a]);
      await settle();
      expect(map.requests, hasLength(1));
      expect(s.failing, isTrue);
      map.offline = false;
      now = now.add(const Duration(seconds: 31));
      s.want([a]);
      await settle();
      expect(s.tile(a), png);
      expect(s.failing, isFalse);
    });

    test('رفض الخدمة أو طلب التمهّل يوقف الطلبات', () async {
      map.status = 429;
      final s = await service();
      s.want([a]);
      await settle();
      s.want([
        for (var i = 0; i < 10; i++) (z: 14, x: i, y: i),
      ]);
      await settle();
      expect(map.requests, hasLength(1));
    });

    test('رد ليس صورة لا يُحفظ ولا يُعرض', () async {
      final s = StreetTileService(
        client: MockClient((_) async => http.Response('<html>', 200)),
        cacheDirectory: () async => dir,
      );
      services.add(s);
      await s.setEnabled(true);
      s.want([a]);
      await settle();
      expect(s.tile(a), isNull);
      expect(Directory('${dir.path}/street_tiles').listSync(), isEmpty);
    });

    test('أربعة طلبات معاً على الأكثر، وما خرج من الشاشة لا يُطلب', () async {
      map.gate = Completer<void>();
      final s = await service();
      s.want([
        for (var i = 0; i < 20; i++) (z: 14, x: i, y: 1),
      ]);
      await until(() => map.requests.length >= 4, 'أول أربعة طلبات');
      // العدد محدود عند الطلب نفسه، فلا خامس ينتظر دوره هنا.
      await pumpEventQueue();
      expect(map.requests, hasLength(4));
      s.want([a]);
      map.gate!.complete();
      await settle();
      expect(map.maxActive, 4);
      expect(map.requests, hasLength(5));
      expect(s.tile(a), png);
    });

    test('مسح المحفوظ يحذف الملفات', () async {
      final s = await service();
      s.want([a]);
      await settle();
      expect(Directory('${dir.path}/street_tiles').listSync(), isNotEmpty);
      await s.clearCache();
      expect(Directory('${dir.path}/street_tiles').existsSync(), isFalse);
      expect(s.tile(a), isNull);
    });
  });

  group('الشاشة', () {
    late _FakeMap map;
    late StreetTileService tiles;
    late AppController controller;

    final trip = TripSummary(
      id: 'trip-1',
      vehicleId: 'vehicle:7',
      startedAt: t0,
      endedAt: t0.add(const Duration(minutes: 5)),
      durationSeconds: 300,
      distanceKm: 3,
      completeness: TripCompleteness.complete,
    );

    Future<void> pumpMap(WidgetTester tester,
        {bool? consent,
        bool english = false,
        ThemeMode mode = ThemeMode.light,
        double textScale = 1}) async {
      map = _FakeMap();
      // ملفات حقيقية لا تكتمل داخل ساعة الاختبار: ذاكرة فقط.
      tiles = StreetTileService(
        client: map.client,
        cacheDirectory: () => throw const FileSystemException('none'),
      );
      if (consent != null) await tiles.setEnabled(consent);
      controller = AppController(streetTiles: tiles);
      await tester.pumpWidget(AppScope(
        controller: controller,
        child: MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          locale: Locale(english ? 'en' : 'ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: Directionality(
              textDirection: english ? TextDirection.ltr : TextDirection.rtl,
              child: child!,
            ),
          ),
          home: TripRouteScreen(trip: trip, route: route()),
        ),
      ));
      await settle(tester);
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 20));
      controller.dispose();
    }

    testWidgets('الشوارع مخفية حتى الموافقة، ثم تظهر مع مصدرها',
        (tester) async {
      await pumpMap(tester);
      expect(find.byType(TripStreetLayer), findsNothing);
      expect(map.requests, isEmpty);
      await tester.tap(find.byKey(const ValueKey('trip-street-toggle')));
      await settle(tester);
      expect(find.textContaining('المنطقة التي تشاهدها'), findsOneWidget);
      await tester.tap(find.text('ليس الآن'));
      await settle(tester);
      expect(map.requests, isEmpty);

      await tester.tap(find.byKey(const ValueKey('trip-street-toggle')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('trip-street-consent')));
      await settle(tester);
      expect(find.byType(TripStreetLayer), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(map.requests, isNotEmpty);
      expect(map.requests.map((r) => '${r.url}').toSet().length,
          map.requests.length,
          reason: 'كل مربع مرة واحدة');
      expect(find.byType(Image), findsWidgets);
      await finish(tester);
    });

    testWidgets('بعد الموافقة: إخفاء وإظهار مباشران', (tester) async {
      await pumpMap(tester, consent: true);
      expect(find.byType(TripStreetLayer), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('trip-street-toggle')));
      await settle(tester);
      expect(find.byType(TripStreetLayer), findsNothing);
      expect(find.text('© OpenStreetMap contributors'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('trip-street-toggle')));
      await settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(TripStreetLayer), findsOneWidget);
      await finish(tester);
    });

    testWidgets('السحب يطلب الجديد بعد أن يستقر فقط', (tester) async {
      await pumpMap(tester, consent: true);
      final before = map.requests.length;
      final gesture = await tester
          .startGesture(tester.getCenter(find.byType(InteractiveViewer)));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(40, 0));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(map.requests.length, before);
      await gesture.up();
      await settle(tester);
      expect(map.requests.length, greaterThan(before));
      await finish(tester);
    });

    testWidgets('بلا إنترنت: المسار ظاهر مع سبب غياب الشوارع', (tester) async {
      await pumpMap(tester);
      map.offline = true;
      await tiles.setEnabled(true);
      await settle(tester);
      expect(find.textContaining('تعذّر تحميل الشوارع'), findsOneWidget);
      expect(find.byType(TripStartMarker), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    for (final english in [false, true]) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
            'بلا تجاوز ولا تداخل: ${english ? 'LTR' : 'RTL'} ${mode.name}',
            (tester) async {
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          for (final (size, scale) in const [
            (Size(320, 640), 1.0),
            (Size(390, 844), 1.6),
            (Size(1024, 768), 1.0),
          ]) {
            tester.view.physicalSize = size;
            await pumpMap(tester,
                consent: true, english: english, mode: mode, textScale: scale);
            expect(tester.takeException(), isNull, reason: '$size');
            final toggle = tester
                .getRect(find.byKey(const ValueKey('trip-street-toggle')));
            final fit =
                tester.getRect(find.byKey(const ValueKey('fit-trip-route')));
            final credit =
                tester.getRect(find.text('© OpenStreetMap contributors'));
            expect(toggle.overlaps(fit), isFalse);
            expect(credit.overlaps(toggle), isFalse, reason: '$size x$scale');
            expect(credit.overlaps(fit), isFalse);
            expect(toggle.size.shortestSide, greaterThanOrEqualTo(48));
            await finish(tester);
            SharedPreferences.setMockInitialValues({});
          }
        });
      }
    }
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}
