// بطاقة المركبة البطل وانتقال الاتصال في الرئيسية
// (HOME_SCREEN_HERO_CARD_REDESIGN.md). جهاز بلوتوث وهمي يُصدر حالات الاتصال
// كما تُصدرها الخدمة الحقيقية — لا عتاد حقيقي هنا.
import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_specs.dart';
import 'package:drive_scope/obd_protocol.dart';
import 'package:drive_scope/screens/home_widgets/home_connection.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/screens/home_widgets/vehicle_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// جهاز وهمي: الحالات تُدفع يدوياً، وإعادة الاتصال بآخر جهاز تُكتب نتيجتها
/// مسبقاً ([nextReconnect]) وتبقى معلّقة حتى [finishReconnect].
class _ScriptedBle extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  ObdConnectionStatus current = ObdConnectionStatus.disconnected;
  bool nextReconnect = false;
  int reconnectCalls = 0;
  Completer<void>? _pending;

  void emit(ObdConnectionStatus status) {
    current = status;
    states.add(status);
  }

  void finishReconnect() => _pending?.complete();

  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  ObdConnectionStatus get currentStatus => current;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  String? get lastDeviceId => 'AA:BB:CC:DD:EE:FF';
  @override
  Future<void> requestPermissions() async {}
  int statusReads = 0;
  int searches = 0;

  /// جهاز لا يجيب عن طلب الحالة.
  bool silentStatus = false;

  @override
  Future<DeviceRuntimeStatus?> refreshDeviceStatus() async {
    statusReads++;
    if (silentStatus) await Completer<void>().future;
    return null;
  }

  @override
  Future<void> scan({
    Duration timeout = const Duration(seconds: 10),
    int minRssi = -85,
  }) async {
    searches++;
    emit(ObdConnectionStatus.scanning);
    emit(ObdConnectionStatus.disconnected);
  }

  @override
  Future<bool> reconnectToLastDevice() async {
    reconnectCalls++;
    // الاتصال التلقائي عند الإقلاع لا يُحاكى هنا (قبل arm).
    if (!_armed) return false;
    emit(ObdConnectionStatus.connecting);
    final pending = _pending = Completer<void>();
    await pending.future;
    _pending = null;
    if (nextReconnect) {
      emit(ObdConnectionStatus.connected);
      return true;
    }
    emit(ObdConnectionStatus.disconnected);
    return false;
  }

  bool _armed = false;
  void arm() => _armed = true;

  @override
  Future<String> sendCommand(String command,
          {Duration timeout = const Duration(seconds: 30),
          CommandPriority priority = CommandPriority.normal}) async =>
      command == ObdCommands.vin ? vinReply : 'NO DATA';

  /// رد الجهاز على قراءة رقم الهيكل.
  String vinReply = 'NO DATA';

  @override
  Future<void> dispose() => states.close();
}

RemoteHealthRecordRepository _emptyRemote() =>
    RemoteHealthRecordRepository(client: MockClient((request) async {
      if (request.url.path.endsWith('/profile')) {
        return http.Response('', 404);
      }
      return http.Response(
          jsonEncode({
            'status': true,
            'data': {'results': []}
          }),
          200);
    }));

Vehicle _sonata() {
  final now = DateTime.utc(2026);
  return Vehicle(
    id: 'veh_sonata',
    vin: 'KMHEC41BBBA229520',
    vehicleName: 'بوي',
    make: 'Hyundai',
    model: 'Sonata',
    year: 2011,
    createdAt: now,
    updatedAt: now,
    specs: const VehicleSpecs(
      cylinders: 4,
      displacementL: 2.0,
      fuelType: VehicleFuelType.petrol,
      transmission: VehicleTransmissionType.automatic,
      driveType: VehicleDriveType.fwd,
    ),
  );
}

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
  setUpAll(() async => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(AppController, _ScriptedBle, RemoteHealthRecordRepository)> setup(
    WidgetTester tester, {
    Locale locale = const Locale('ar'),
    bool reduceMotion = false,
    ThemeMode mode = ThemeMode.light,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ble = _ScriptedBle();
    final remote = _emptyRemote();
    final controller = AppController(
      bleService: ble,
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: remote,
    )..startServices();
    controller.selectVehicle(_sonata());
    final rtl = locale.languageCode == 'ar';
    await tester.pumpWidget(AppScope(
      controller: controller,
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        locale: locale,
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data:
              MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
          child: Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
        home: const MainShell(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 700));
    ble.arm();
    return (controller, ble, remote);
  }

  Future<void> teardown(WidgetTester tester, AppController controller,
      RemoteHealthRecordRepository remote) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    controller.dispose();
    remote.dispose();
  }

  Finder connectButton() => find.byKey(const ValueKey('home-connect-button'));

  testWidgets(
      'connect → connecting (no duplicates) → failed + Retry → connected '
      'collapses toward the badge; vehicle image keeps its size',
      (tester) async {
    final (controller, ble, remote) = await setup(tester);

    // منفصل: بطاقة الترحيب فوق بطاقة المركبة، وبيانات المركبة ظاهرة.
    expect(find.text('مرحباً بك في DriveScope'), findsOneWidget);
    expect(find.text('بوي'), findsOneWidget);
    expect(find.text('Hyundai Sonata'), findsOneWidget);
    expect(find.text('عداد المسافة'), findsOneWidget);
    expect(find.text('غير متصل'), findsOneWidget);

    // الضغط: حالة «جارٍ الاتصال…» حقيقية من الخدمة، والزر معطّل.
    final callsBefore = ble.reconnectCalls;
    await tester.tap(connectButton());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('جارٍ الاتصال…'), findsOneWidget);
    expect(find.text('جارٍ الاتصال'), findsOneWidget); // الشارة
    await tester.tap(connectButton(), warnIfMissed: false);
    await tester.pump();
    expect(ble.reconnectCalls, callsBefore + 1, reason: 'no duplicate request');

    // فشل: رسالة واضحة وزر «إعادة المحاولة»، دون أي حالة متصلة زائفة.
    ble.nextReconnect = false;
    ble.finishReconnect();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('تعذّر الاتصال بجهاز التشخيص'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.text('تعذّر الاتصال'), findsOneWidget); // الشارة
    expect(find.text('متصل'), findsNothing);

    // إعادة المحاولة تنجح: تبدأ الحركة الموحّدة.
    final imageBefore = tester.getSize(find.byType(VehicleHeroImage));
    final vehicleTopBefore =
        tester.getTopLeft(find.byType(VehicleHeroImage)).dy;
    await tester.tap(connectButton());
    await tester.pump();
    ble.nextReconnect = true;
    ble.finishReconnect();
    await tester.pump(); // حدث «متصل»
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(WelcomeFlightLayer), findsOneWidget,
        reason: 'the welcome card flies toward the badge in the overlay');

    // منتصف الحركة: الصورة بنفس الحجم تماماً، وبطاقة المركبة صاعدة.
    await tester.pump(const Duration(milliseconds: 160));
    expect(tester.getSize(find.byType(VehicleHeroImage)), imageBefore);
    final vehicleTopMid = tester.getTopLeft(find.byType(VehicleHeroImage)).dy;
    expect(vehicleTopMid, lessThan(vehicleTopBefore));

    // النهاية (~350ms): البطاقة أُزيلت، والطبقة اختفت، والشارة «متصل».
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byType(WelcomeFlightLayer), findsNothing);
    expect(find.text('مرحباً بك في DriveScope'), findsNothing);
    expect(find.text('متصل'), findsOneWidget);
    expect(tester.getSize(find.byType(VehicleHeroImage)), imageBefore);
    final vehicleTopAfter = tester.getTopLeft(find.byType(VehicleHeroImage)).dy;
    expect(vehicleTopAfter, lessThan(vehicleTopMid));
    expect(tester.takeException(), isNull);

    // أحداث «متصل» مكررة لا تعيد تشغيل الحركة.
    ble.emit(ObdConnectionStatus.connected);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(WelcomeFlightLayer), findsNothing);
    expect(find.text('مرحباً بك في DriveScope'), findsNothing);

    // الانقطاع: تعود البطاقة بحركة دخول، وبيانات المركبة باقية.
    ble.emit(ObdConnectionStatus.disconnected);
    await tester.pump(); // الحدث
    await tester.pump(); // أول إطار للحركة
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('مرحباً بك في DriveScope'), findsOneWidget);
    expect(find.text('بوي'), findsOneWidget);
    // بطاقة المركبة نزلت مجدداً تحت بطاقة الترحيب (أقصر الآن بلا رسالة
    // الفشل)، وصورتها بنفس الحجم.
    expect(tester.getTopLeft(find.byType(VehicleHeroImage)).dy,
        greaterThan(vehicleTopAfter + 100));
    expect(tester.getSize(find.byType(VehicleHeroImage)), imageBefore);
    expect(tester.takeException(), isNull);

    await teardown(tester, controller, remote);
  });

  // PA-49: السحب يحدّث بيانات المركبة ولا يبحث عن أجهزة.
  Future<void> pull(WidgetTester tester) async {
    await tester.fling(
        find.byType(RefreshIndicator).first, const Offset(0, 400), 1200);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final online in [true, false]) {
    testWidgets('pull to refresh, connected=$online: data only, no search',
        (tester) async {
      final (controller, ble, remote) = await setup(tester);
      if (online) ble.emit(ObdConnectionStatus.connected);
      await tester.pump(const Duration(seconds: 1));
      final reads = ble.statusReads;
      final seen = <ObdConnectionStatus>[];
      final sub = ble.states.stream.listen(seen.add);

      await pull(tester);
      expect(ble.searches, 0);
      expect(seen, isEmpty);
      expect(controller.connected, online);
      expect(find.text('متصل'), online ? findsOneWidget : findsNothing);
      expect(ble.statusReads - reads, online ? 1 : 0);
      expect(controller.healthLoaded, isTrue);
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
      unawaited(sub.cancel()); // انتظارها يعلق في ساعة الاختبار الوهمية
      await teardown(tester, controller, remote);
    });
  }

  testWidgets('pull to refresh: a silent device does not hold the spinner',
      (tester) async {
    final (controller, ble, remote) = await setup(tester);
    ble.emit(ObdConnectionStatus.connected);
    await tester.pump(const Duration(seconds: 1));
    ble.silentStatus = true;
    await pull(tester);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(controller.connected, isTrue);
    await teardown(tester, controller, remote);
  });

  testWidgets('interrupted transition (drop mid-flight) restores safely',
      (tester) async {
    final (controller, ble, remote) = await setup(tester);
    ble.emit(ObdConnectionStatus.connected);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(WelcomeFlightLayer), findsOneWidget);

    // انقطاع قبل اكتمال الطيّ.
    ble.emit(ObdConnectionStatus.reconnecting);
    await tester.pump();
    expect(find.byType(WelcomeFlightLayer), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('مرحباً بك في DriveScope'), findsOneWidget);
    expect(find.text('جارٍ إعادة الاتصال…'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // ثم يعود الاتصال: تنطوي من جديد.
    ble.emit(ObdConnectionStatus.connected);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('مرحباً بك في DriveScope'), findsNothing);
    expect(tester.takeException(), isNull);

    await teardown(tester, controller, remote);
  });

  testWidgets('connection while a sheet covers home: no flight over the sheet',
      (tester) async {
    final (controller, ble, remote) = await setup(tester);
    // ورقة اختيار المركبة فوق الرئيسية.
    await tester.tap(find.byKey(const ValueKey('hero-switch-vehicle')));
    await tester.pumpAndSettle();
    expect(find.text('اختيار مركبة'), findsOneWidget);

    ble.emit(ObdConnectionStatus.connected);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(WelcomeFlightLayer), findsNothing);

    Navigator.of(tester.element(find.text('اختيار مركبة'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('مرحباً بك في DriveScope'), findsNothing);
    expect(find.text('متصل'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  testWidgets('reduced motion: fade only, no flight layer', (tester) async {
    final (controller, ble, remote) = await setup(tester, reduceMotion: true);
    ble.emit(ObdConnectionStatus.connected);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(WelcomeFlightLayer), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('مرحباً بك في DriveScope'), findsNothing);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  for (final (mode, fill, text) in [
    (ThemeMode.light, const Color(0xFFEEEEEE), const Color(0xFF222831)),
    (ThemeMode.dark, const Color(0xFF222831), const Color(0xFFEEEEEE)),
  ]) {
    testWidgets(
        'welcome card (${mode.name}): fill $fill, #FFD369 border and button',
        (tester) async {
      final (controller, _, remote) = await setup(tester, mode: mode);
      final card = tester.widget<Container>(find
          .ancestor(
              of: find.text('مرحباً بك في DriveScope'),
              matching: find.byWidgetPredicate((w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).color == fill))
          .first);
      final decoration = card.decoration! as BoxDecoration;
      expect(decoration.color, fill);
      expect((decoration.border! as Border).top.color, const Color(0xFFFFD369));
      expect(
          tester
              .widget<Text>(find.text('مرحباً بك في DriveScope'))
              .style
              ?.color,
          text);

      final connect = tester.widget<FilledButton>(connectButton());
      expect(connect.style?.backgroundColor?.resolve({}),
          const Color(0xFFFFD369));
      expect(connect.style?.foregroundColor?.resolve({}),
          const Color(0xFF222831));
      final manage = tester.widget<TextButton>(find.ancestor(
          of: find.text('إدارة الأجهزة'), matching: find.byType(TextButton)));
      expect(manage.style?.foregroundColor?.resolve({}), text);
      expect(tester.takeException(), isNull);
      await teardown(tester, controller, remote);
    });
  }

  testWidgets('already connected at mount: no welcome card, no animation',
      (tester) async {
    final ble = _ScriptedBle();
    final remote = _emptyRemote();
    final controller = AppController(
      bleService: ble,
      healthRepository: LocalHealthRecordRepository(),
      remoteHealthRepository: remote,
    )..startServices();
    ble.emit(ObdConnectionStatus.connected);
    await tester.pumpWidget(AppScope(
      controller: controller,
      child: MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ar'), Locale('en')],
        locale: const Locale('ar'),
        home: const Directionality(
            textDirection: TextDirection.rtl, child: MainShell()),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(WelcomeFlightLayer), findsNothing);
    expect(find.text('مرحباً بك في DriveScope'), findsNothing);
    await teardown(tester, controller, remote);
  });

  testWidgets('English LTR mirrors placement; Arabic RTL keeps identity right',
      (tester) async {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final (controller, _, remote) = await setup(tester, locale: locale);
      final en = locale.languageCode == 'en';
      if (en) {
        expect(find.text('Welcome to DriveScope'), findsOneWidget);
        expect(find.text('Connect to Device'), findsOneWidget);
        expect(find.text('Disconnected'), findsOneWidget);
        expect(find.text('Odometer'), findsOneWidget);
        expect(find.text('Show more'), findsOneWidget);
      }
      final image = tester.getRect(find.byType(VehicleHeroImage));
      final identity = tester.getRect(find.text('بوي'));
      final switchButton =
          tester.getRect(find.byKey(const ValueKey('hero-switch-vehicle')));
      // الهوية أسفل الصورة، والأزرار أعلاها.
      expect(identity.center.dy, greaterThan(image.center.dy));
      expect(switchButton.center.dy, lessThan(image.center.dy));
      if (en) {
        expect(identity.center.dx, lessThan(image.center.dx));
        expect(switchButton.center.dx, greaterThan(image.center.dx));
      } else {
        expect(identity.center.dx, greaterThan(image.center.dx));
        expect(switchButton.center.dx, lessThan(image.center.dx));
      }
      await _openCardDetails(tester);
      if (en) expect(find.text('Year'), findsOneWidget);
      final year = tester.getRect(find.text('2011'));
      expect(year.center.dx,
          en ? lessThan(image.center.dx) : greaterThan(image.center.dx));
      final vin = tester.widget<Text>(find.text('KMHEC41BBBA229520'));
      expect(vin.textDirection, TextDirection.ltr);
      expect(tester.takeException(), isNull);
      await teardown(tester, controller, remote);
    }
  });

  testWidgets('VIN copy gives clipboard text, a message and a check icon',
      (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final (controller, _, remote) = await setup(tester, mode: ThemeMode.dark);
    await _openCardDetails(tester);
    await tester.ensureVisible(find.byTooltip('نسخ رقم الهيكل'));
    await tester.tap(find.byTooltip('نسخ رقم الهيكل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(copied, ['KMHEC41BBBA229520']);
    expect(find.text('تم نسخ رقم الهيكل'), findsWidgets);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 300));
    // الأيقونة تعود للنسخ (تأكيد مؤقت فقط).
    expect(
        find.descendant(
            of: find.byType(IconButton),
            matching: find.byIcon(Icons.copy_rounded)),
        findsOneWidget);
    await teardown(tester, controller, remote);
  });

  testWidgets('narrow 320pt phone: hero card and welcome card do not overflow',
      (tester) async {
    final (controller, _, remote) = await setup(tester);
    tester.view.physicalSize = const Size(320, 640);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('الاتصال بالجهاز'), findsOneWidget);
    await _openCardDetails(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('KMHEC41BBBA229520'), findsOneWidget);
    await teardown(tester, controller, remote);
  });

  for (final reduceMotion in [false, true]) {
    testWidgets(
        'card shows only the odometer; the rest is behind «عرض المزيد» '
        '(reduceMotion: $reduceMotion)', (tester) async {
      final (controller, _, remote) =
          await setup(tester, reduceMotion: reduceMotion);
      void expectDetails(Matcher matcher) {
        for (final text in [
          '2011',
          'KMHEC41BBBA229520',
          '4 cyl',
          '2.0L',
          'FWD',
          'سجل الصحة',
          'سجل التشخيص',
        ]) {
          expect(find.text(text), matcher, reason: text);
        }
      }

      expect(find.text('عداد المسافة'), findsOneWidget);
      expectDetails(findsNothing);

      await _openCardDetails(tester);
      expectDetails(findsOneWidget);
      expect(find.text('عداد المسافة'), findsOneWidget);
      expect(find.text('عرض أقل'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _openCardDetails(tester);
      expectDetails(findsNothing);
      expect(find.text('عرض أقل'), findsNothing);
      expect(tester.takeException(), isNull);
      await teardown(tester, controller, remote);
    });
  }

  testWidgets('VIN mismatch stays visible while the details are folded',
      (tester) async {
    final (controller, ble, remote) = await setup(tester);
    const warning = 'رقم الهيكل (VIN): لا يطابق السيارة المتصلة';
    expect(find.text(warning), findsNothing);
    ble.vinReply = '1HGCM82633A004352';
    ble.emit(ObdConnectionStatus.connected);
    await tester.pump();
    unawaited(controller.readVin());
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(controller.vinMismatch, isTrue);
    expect(find.text('KMHEC41BBBA229520'), findsNothing);
    expect(find.text(warning), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown(tester, controller, remote);
  });

  testWidgets('reduced motion: the connection failure message appears safely',
      (tester) async {
    final (controller, ble, remote) = await setup(tester, reduceMotion: true);
    await tester.tap(connectButton());
    await tester.pump();
    ble.nextReconnect = false;
    ble.finishReconnect();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('تعذّر الاتصال بجهاز التشخيص'), findsOneWidget);
    await teardown(tester, controller, remote);
  });
}
