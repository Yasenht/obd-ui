// شاشة الترحيب: السحب، والفتح، والظهور مرة واحدة، والألوان، والتخطيط.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/controllers/auth_controller.dart';
import 'package:drive_scope/data/account_storage.dart';
import 'package:drive_scope/main.dart';
import 'package:drive_scope/screens/auth/account_gate.dart';
import 'package:drive_scope/screens/auth/welcome_screen.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/theme/app_colors.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/welcome/welcome_motion.dart';
import 'package:drive_scope/widgets/welcome/welcome_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'support/fake_account_server.dart';

/// يقدّم الحركة بإطارات 60/ثانية.
void run(WelcomeMotion motion, double seconds) {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    motion.advance(1 / 60, filmPlaying: true);
  }
}

/// مشغّل بديل: يسجّل ما طُلب منه.
class _FakePlayer extends VideoPlayerPlatform {
  final calls = <String>[];

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    calls.add('open ${options.dataSource.asset}');
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 22),
        size: const Size(1080, 1920),
      ));
  @override
  Future<void> setMixWithOthers(bool mix) async => calls.add('mix $mix');
  @override
  Future<void> setLooping(int playerId, bool looping) async =>
      calls.add('loop $looping');
  @override
  Future<void> setVolume(int playerId, double volume) async =>
      calls.add('volume $volume');
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async =>
      calls.add('speed $speed');
  @override
  Future<void> play(int playerId) async => calls.add('play');
  @override
  Future<void> pause(int playerId) async => calls.add('pause');
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.white);
  @override
  Future<void> dispose(int playerId) async => calls.add('dispose');
}

class _Ble extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
}

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  group('الحركة', () {
    WelcomeMotion motion({bool still = false}) =>
        WelcomeMotion(still: still)..travel = 200;

    test('سحب قصير يعود ولا يفتح', () {
      var opened = false;
      final m = motion()..onOpened = () => opened = true;
      m
        ..grab()
        ..drag(100, 0);
      expect(m.progress, .5);
      expect(m.release(0), isFalse);
      run(m, 2);
      expect(m.offset, 0);
      expect(m.finishing, isFalse);
      expect(opened, isFalse);
      m.dispose();
    });

    test('ما بعد 72% يفتح مرة واحدة، والمصابيح كاملة', () {
      var opened = 0;
      final m = motion()..onOpened = () => opened++;
      m
        ..grab()
        ..drag(150, 0);
      expect(m.release(0), isTrue);
      run(m, 3);
      expect(opened, 1);
      expect(m.lamps, 1);
      expect(m.inside, 0);
      expect(m.bloom, 1);
      m.dispose();
    });

    test('دفعة سريعة من 30% تفتح، وبطيئة لا', () {
      for (final (speed, opens) in [(900.0, true), (300.0, false)]) {
        final m = motion();
        m
          ..grab()
          ..drag(60, 0);
        expect(m.release(speed), opens);
        m.dispose();
      }
    });

    test('خارج الطريق تقاوم السيارة، والعكس يضيء الفرامل', () {
      final m = motion();
      m
        ..grab()
        ..drag(-50, 0);
      expect(m.offset, -10);
      m.drag(300, 0);
      expect(m.offset, closeTo(212, .01));
      expect(m.braking, isFalse);
      m.drag(120, 0);
      expect(m.braking, isTrue);
      m.dispose();
    });

    test('أثناء السحب يبقى الخط عند مقدمة السيارة ويسبقها', () {
      final m = motion();
      m
        ..grab()
        ..drag(120, 0);
      run(m, 1);
      const nose = .35;
      expect(m.line(nose), lessThan(nose));
      expect(m.line(nose), greaterThan(nose - .1));
      m.dispose();
    });

    test('الفيلم يتبع المشغّل بلا قفزات في الخط', () {
      final m = motion();
      // المشغّل متأخر 200 مللي ثانية ويصل موضعه 10 مرات في الثانية.
      var player = m.filmSecond - .2;
      var last = m.filmSecond;
      for (var i = 0; i < 1200; i++) {
        player += 1 / 60;
        if (i % 6 == 0) m.syncFilm(player % WelcomeFilm.seconds);
        m.advance(1 / 60, filmPlaying: true);
        final step = (m.filmSecond - last) % WelcomeFilm.seconds;
        expect(step, closeTo(1 / 60, .1 / 60 + 1e-6), reason: 'إطار $i');
        last = m.filmSecond;
      }
      final gap = (player - m.filmSecond) % WelcomeFilm.seconds;
      expect(gap > WelcomeFilm.seconds / 2 ? WelcomeFilm.seconds - gap : gap,
          lessThan(.15),
          reason: 'فرق لا يُرى');
      m.syncFilm((m.filmSecond + 5) % WelcomeFilm.seconds);
      final jumped = (m.filmSecond - last) % WelcomeFilm.seconds;
      expect(jumped, closeTo(5, .01), reason: 'ابتعد كثيراً: يلحق فوراً');
      m.dispose();
    });

    test('تقليل الحركة: كل شيء فوري بلا مؤقّت', () {
      var opened = 0;
      final m = motion(still: true)..onOpened = () => opened++;
      m
        ..grab()
        ..drag(100, 30);
      expect(m.tilt, 0);
      expect(m.lamps, greaterThan(0));
      m.release(0);
      expect(m.offset, 0);
      m.open();
      expect(opened, 1);
      m.dispose();
    });
  });

  group('الشاشة', () {
    late FakeAccountServer server;
    late AuthController auth;
    late AppController app;

    Future<void> start(WidgetTester tester, {FakeUser? user}) async {
      FlutterSecureStorage.setMockInitialValues({});
      AccountStorage.reset();
      SharedPreferences.setMockInitialValues({});
      server = FakeAccountServer(users: [if (user != null) user]);
      auth = AuthController(
        store: MemorySessionStore(),
        publicApi: HealthBackendApi(
            baseUrl: testBase, client: server.client(), maxRetries: 0),
      );
      await tester.runAsync(() async {
        await auth.restore();
        if (user != null) {
          await auth.login(username: user.username, password: user.password);
        }
      });
      app = AppController(auth: auth);
      await tester.runAsync(app.loadPreferences);
      final (thisApp, thisAuth) = (app, auth);
      addTearDown(() {
        thisApp.dispose();
        thisAuth.dispose();
      });
    }

    Future<void> show(WidgetTester tester, Widget screen,
        {Size size = const Size(390, 844),
        double textScale = 1,
        bool still = false,
        String language = 'ar',
        EdgeInsets safe = EdgeInsets.zero}) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AppScope(
        controller: app,
        child: MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light(),
          // كما في main.dart: الاتجاه من اليمين دائماً.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: still,
                padding: safe),
            child:
                Directionality(textDirection: TextDirection.rtl, child: child!),
          ),
          home: screen,
        ),
      ));
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> pumpFor(WidgetTester tester, int ms) async {
      for (var t = 0; t < ms; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }

    final car = find.byKey(const ValueKey('welcome-car'));
    final login = find.byKey(const ValueKey('login-submit'));
    const gate = AccountGate(child: Text('التطبيق'));

    testWidgets('بلا حساب: ترحيب ثم الدخول، ولا يتكرر في التشغيل نفسه',
        (tester) async {
      await start(tester);
      await show(tester, gate);
      expect(car, findsOneWidget);
      expect(login, findsNothing);

      await tester.drag(car, const Offset(-60, 0));
      await pumpFor(tester, 1500);
      expect(login, findsNothing, reason: 'سحب قصير');

      await tester.drag(car, const Offset(-215, 0));
      await pumpFor(tester, 2500);
      expect(login, findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);

      // الدخول وتبديل الحساب يعيدان بناء الشاشات: لا ترحيب من جديد.
      await close(tester);
      await show(tester, gate);
      expect(login, findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
      await close(tester);

      // إغلاق التطبيق وفتحه: ترحيب من جديد، وإن كان الهاتف نفسه.
      await start(tester);
      await show(tester, gate);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      await close(tester);
    });

    testWidgets('مسجّل الدخول: ترحيب ثم التطبيق مباشرة، والخدمات تعمل قبله',
        (tester) async {
      await start(tester, user: FakeUser('u1', 'owner', 'Long-Enough-1'));
      expect(auth.signedIn, isTrue);
      final ble = _Ble();
      final mine = AppController(auth: auth, bleService: ble);
      await tester.runAsync(mine.loadPreferences);
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester
          .pumpWidget(AppScope(controller: mine, child: const ObdScannerApp()));
      await pumpFor(tester, 600);
      expect(car, findsOneWidget);
      expect(find.byType(MainShell), findsNothing);
      expect(ble.states.hasListener, isTrue,
          reason: 'الاتصال بالسيارة لا ينتظر السحب');
      await tester.drag(car, const Offset(-215, 0));
      await pumpFor(tester, 2500);
      expect(find.byType(MainShell), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
      expect(login, findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 20));
      mine.dispose();
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('تحديثات المتحكم لا تعيد بناء المشهد', (tester) async {
      await start(tester);
      await show(tester, gate);
      final film = find.byType(WelcomeFilmView);
      final before = tester.widget(film);
      app.clearError();
      await tester.pump();
      app.clearError();
      await tester.pump();
      expect(identical(tester.widget(film), before), isTrue);
      await close(tester);
    });

    testWidgets('اللمسة الأولى تشرح، والثانية تفتح', (tester) async {
      await start(tester);
      await show(tester, gate);
      await tester.tap(car);
      await pumpFor(tester, 400);
      expect(
          tester
              .widget<AnimatedOpacity>(find.ancestor(
                  of: find.text('اسحب السيارة إلى اليسار'),
                  matching: find.byType(AnimatedOpacity)))
              .opacity,
          1);
      expect(login, findsNothing);
      await tester.tap(car);
      await pumpFor(tester, 2500);
      expect(login, findsOneWidget);
      await close(tester);
    });

    testWidgets('لوحة المفاتيح وقارئ الشاشة يفتحان مباشرة', (tester) async {
      final semantics = tester.ensureSemantics();
      var opened = 0;
      await start(tester);
      await show(tester, WelcomeScreen(onOpened: () => opened++));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await pumpFor(tester, 2500);
      expect(opened, 1);
      await close(tester);

      await show(tester, WelcomeScreen(onOpened: () => opened++));
      tester.semantics.tap(find.semantics.byLabel('ابدأ'));
      await pumpFor(tester, 2500);
      expect(opened, 2);
      await close(tester);
      semantics.dispose();
    });

    testWidgets('تقليل الحركة: لا مؤقّت يعمل، والسحب يفتح', (tester) async {
      await start(tester);
      await show(tester, gate, still: true);
      // pumpAndSettle لا ينتهي لو بقيت حركة تعمل.
      await tester.pumpAndSettle();
      await tester.drag(car, const Offset(-215, 0));
      await tester.pumpAndSettle();
      expect(login, findsOneWidget);
      await close(tester);
    });

    testWidgets('الفيديو: صامت ويتكرر بسرعة ثابتة، ويُغلق مع الشاشة',
        (tester) async {
      final before = VideoPlayerPlatform.instance;
      final player = _FakePlayer();
      VideoPlayerPlatform.instance = player;
      addTearDown(() => VideoPlayerPlatform.instance = before);
      await start(tester);
      await show(tester, WelcomeScreen(onOpened: () {}));
      // مع Impeller يُرسم الفيديو مرة واحدة، وبدونه أربع خانات من مشغّل واحد.
      expect(find.byType(VideoPlayer, skipOffstage: false),
          findsNWidgets(ui.ImageFilter.isShaderFilterSupported ? 1 : 4));
      expect(player.calls.where((c) => c.startsWith('open')),
          ['open ${WelcomeFilm.video}']);
      expect(player.calls,
          containsAll(['mix true', 'loop true', 'volume 0.0', 'play']));

      final gesture = await tester.startGesture(tester.getCenter(car));
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-60, 0));
      await pumpFor(tester, 100);
      await gesture.moveBy(const Offset(90, 0));
      await gesture.up();
      await pumpFor(tester, 1500);
      expect(player.calls.where((c) => c.startsWith('speed')).toSet(),
          {'speed 1.0'},
          reason: 'تغيير السرعة أثناء العرض يقطّع الفيديو');
      await close(tester);
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(player.calls, contains('dispose'));

      player.calls.clear();
      await show(tester, WelcomeScreen(onOpened: () {}), still: true);
      expect(player.calls, isEmpty, reason: 'تقليل الحركة: لا فيديو');
      await close(tester);
    });

    testWidgets('الصورة: الأجزاء بلون التطبيق يمين الخط فقط، والمصابيح تضيء',
        (tester) async {
      await start(tester);
      await tester.runAsync(() => app.applyAppearance(
          mode: ThemeMode.light,
          settings:
              const AppThemeSettings.preset(AppThemePreset.electricBlue)));
      await show(tester, WelcomeScreen(onOpened: () {}), still: true);
      await tester.runAsync(() => precacheImage(
          const AssetImage(WelcomeFilm.still),
          tester.element(find.byType(WelcomeFilmView))));
      await tester.pumpAndSettle();

      Future<({int left, int right, double light})> look() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(find
            .ancestor(
                of: find.byType(WelcomeFilmView),
                matching: find.byType(RepaintBoundary))
            .first);
        final motion =
            tester.widget<WelcomeFilmView>(find.byType(WelcomeFilmView)).motion;
        final frame =
            tester.widget<WelcomeFilmView>(find.byType(WelcomeFilmView)).frame;
        final line = motion.line(frame.nose(motion.offset)) * 390;
        return (await tester.runAsync(() async {
          final image = await boundary.toImage();
          final bytes = (await image.toByteData())!;
          var left = 0, right = 0;
          var light = 0.0;
          for (var y = 0; y < 500; y++) {
            for (var x = 0; x < 390; x++) {
              final at = (y * 390 + x) * 4;
              final red = bytes.getUint8(at), blue = bytes.getUint8(at + 2);
              // أزرق التطبيق مشبع؛ خطوط الهيكل رمادية تميل إلى الزرقة.
              // عمود الخط نفسه نصفه من كل جهة.
              if (blue > 110 && blue - red > 70) {
                if (x < line - 1) {
                  left++;
                } else if (x > line + 1) {
                  right++;
                }
              }
              if (x < line) light += red / 255;
            }
          }
          image.dispose();
          return (left: left, right: right, light: light / line);
        }))!;
      }

      final gesture = await tester.startGesture(tester.getCenter(car));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pumpAndSettle();
      final some = await look();
      await gesture.moveBy(const Offset(-75, 0));
      await tester.pumpAndSettle();
      final half = await look();
      expect(half.right, greaterThan(200), reason: 'المحرك والمكابح');
      expect(half.left, 0);
      expect(half.light, greaterThan(some.light));
      await gesture.up();
      await tester.pumpAndSettle();
      await close(tester);
    });

    testWidgets('كل لون للتطبيق يصل إلى الشاشة', (tester) async {
      await start(tester);
      for (final preset in AppThemePreset.values) {
        final colors = preset.colors;
        await tester.runAsync(() => app.applyAppearance(
            mode: ThemeMode.light, settings: AppThemeSettings.preset(preset)));
        await show(tester, WelcomeScreen(onOpened: () {}));
        final accent = AppTheme.dark(colors).extension<AppAccentColor>()!;
        final film =
            tester.widget<WelcomeFilmView>(find.byType(WelcomeFilmView));
        expect(film.partColor, accent.accentForegroundColor,
            reason: preset.name);
        await close(tester);
      }
    });

    for (final (size, scale, language) in [
      (const Size(320, 568), 1.6, 'ar'),
      (const Size(360, 640), 1.3, 'en'),
      (const Size(390, 844), 1.6, 'ar'),
      (const Size(844, 390), 1.6, 'ar'),
      (const Size(1024, 768), 1.0, 'ar'),
    ]) {
      testWidgets(
          'لا فيض: ${size.width.toInt()}×${size.height.toInt()} خط $scale $language',
          (tester) async {
        await start(tester);
        await show(tester, WelcomeScreen(onOpened: () {}),
            size: size,
            textScale: scale,
            language: language,
            safe: const EdgeInsets.only(top: 24, bottom: 20));
        expect(tester.takeException(), isNull);
        final box = tester.getRect(car);
        expect(box.right, lessThanOrEqualTo(size.width));
        expect(box.bottom, lessThanOrEqualTo(size.height - 20));
        expect(box.height, greaterThanOrEqualTo(48));
        await tester.drag(car, Offset(-size.width / 4, 0));
        await pumpFor(tester, 300);
        expect(tester.takeException(), isNull);
        await close(tester);
      });
    }
  });

  test('حركة الفيلم هادئة: قفزة كبيرة بين صورتين تُرى تقطيعاً', () {
    final shots =
        jsonDecode(File(WelcomeFilm.parts).readAsStringSync()) as List;
    for (final (i, shot) in shots.cast<Map<String, dynamic>>().indexed) {
      for (final part in shot.entries) {
        final track = (part.value as List).cast<List<dynamic>>();
        // موضع كل 4 صور؛ الأخير أقرب من ذلك.
        for (var k = 1; k < track.length - 1; k++) {
          final step = Offset(
                ((track[k][0] as num) - (track[k - 1][0] as num)) * 1080.0,
                ((track[k][1] as num) - (track[k - 1][1] as num)) * 2340.0,
              ).distance /
              4;
          expect(step, lessThan(4), reason: 'لقطة $i، ${part.key}، موضع $k');
        }
      }
    }
  });

  test('الملفات موجودة ومذكورة، وحجمها معقول', () {
    for (final name in [
      'film.mp4',
      'still.webp',
      'parts.json',
      'car_white.webp',
      'car_black.webp'
    ]) {
      expect(File('assets/welcome/$name').existsSync(), isTrue, reason: name);
    }
    expect(File('assets/welcome/film.mp4').lengthSync(),
        lessThan(5 * 1024 * 1024));
    expect(File('assets/virtual_garage/ATTRIBUTION.md').readAsStringSync(),
        contains('welcome screen'));
  });
}
