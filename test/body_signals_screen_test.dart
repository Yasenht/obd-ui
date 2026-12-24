// شاشة «أبواب سيارتي وأضواؤها»: الأسباب، وخطوات التعريف، والحالة.
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/models/body_signals.dart';
import 'package:drive_scope/screens/body_signals_screen.dart';
import 'package:drive_scope/services/body_signal_service.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Service extends BodySignalService {
  _Service() : super(send: (_) async => 'MON=0;BITS=11;ERR=NONE;SCAN=NONE');

  BodySignalIssue? problem;
  BodySignalIssue? scanProblem;
  final List<int> doorByte = [];
  Map<BodySignal, bool> now = {};
  int probes = 0;

  @override
  BodySignalIssue? get issue => problem;
  @override
  Map<BodySignal, bool> get states => now;
  @override
  Future<void> probe() async => probes++;
  @override
  Future<List<CanFrame>> scan() async {
    if (scanProblem case final issue?) throw BodySignalException(issue);
    final value = doorByte.removeAt(0);
    return [
      CanFrame(0x680, 5, [value], [value])
    ];
  }

  void touch() => notifyListeners();
}

class _App extends AppController {
  bool online = true;
  bool supported = true;
  bool moving = false;
  final _Service _signals = _Service();
  @override
  _Service get bodySignals => _signals;
  @override
  bool get connected => online;
  @override
  bool get supportsBodySignals => online && supported;
  @override
  bool get vehicleInMotion => moving;

  /// المتحكم يربط الخدمة بمركبته؛ هنا المركبة ثابتة.
  @override
  void notifyListeners() {
    super.notifyListeners();
    bodySignals.setVehicle('vehicle:a');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _App app;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    app = _App()..notifyListeners();
  });

  Future<void> pump(WidgetTester tester,
      {String language = 'ar',
      double textScale = 1,
      Size size = const Size(390, 844),
      ThemeMode mode = ThemeMode.light}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(language),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!),
      home: BodySignalsScreen(app: app),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  }

  testWidgets('ثلاث خطوات ثم تظهر الحالة', (tester) async {
    app.bodySignals.doorByte.addAll([0, 2, 0]);
    await pump(tester);
    expect(app.bodySignals.probes, 1);
    expect(app.bodySignals.watching, isTrue);
    await tap(tester, 'body-learn-doorFrontLeft');
    expect(find.text('أغلق: باب أمامي يسار'), findsOneWidget);
    await tap(tester, 'learn-listen');
    expect(find.text('افتح: باب أمامي يسار'), findsOneWidget);
    expect(find.text('الخطوة 2 من 3'), findsOneWidget);
    await tap(tester, 'learn-listen');
    expect(find.text('أغلق: باب أمامي يسار'), findsOneWidget);
    await tap(tester, 'learn-listen');
    expect(find.byKey(const ValueKey('learn-result-true')), findsOneWidget);
    await tap(tester, 'learn-done');
    expect(find.text('بانتظار السيارة'), findsOneWidget);
    app.bodySignals
      ..now = {BodySignal.doorFrontLeft: true}
      ..touch();
    await tester.pumpAndSettle();
    expect(find.text('مفتوح'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('body-menu-doorFrontLeft')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف التعريف'));
    await tester.pumpAndSettle();
    expect(app.bodySignals.learned, isEmpty);
    await done(tester);
    expect(app.bodySignals.watching, isFalse);
  });

  testWidgets('لم يتغير شيء: رسالة صادقة وبداية جديدة', (tester) async {
    app.bodySignals.doorByte.addAll([0, 0, 0]);
    await pump(tester);
    await tap(tester, 'body-learn-trunk');
    for (var i = 0; i < 3; i++) {
      await tap(tester, 'learn-listen');
    }
    expect(find.byKey(const ValueKey('learn-result-false')), findsOneWidget);
    await tap(tester, 'learn-restart');
    expect(find.text('الخطوة 1 من 3'), findsOneWidget);
    await done(tester);
  });

  testWidgets('فشل الاستماع يبقي الخطوة نفسها', (tester) async {
    await pump(tester);
    await tap(tester, 'body-learn-hood');
    app.bodySignals.scanProblem = BodySignalIssue.failed;
    await tap(tester, 'learn-listen');
    expect(find.textContaining('لم يكتمل الاستماع'), findsOneWidget);
    expect(find.text('الخطوة 1 من 3'), findsOneWidget);
    await done(tester);
  });

  testWidgets('السبب واضح، والتعريف معطّل حين لا يمكن', (tester) async {
    bool enabled() =>
        tester
            .widget<TextButton>(
                find.byKey(const ValueKey('body-learn-doorFrontLeft')))
            .onPressed !=
        null;
    app.online = false;
    await pump(tester);
    expect(
        find.byKey(const ValueKey('body-issue-disconnected')), findsOneWidget);
    expect(enabled(), isFalse);
    app
      ..online = true
      ..supported = false
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.textContaining('5.3.0'), findsOneWidget);
    expect(enabled(), isFalse);
    app
      ..supported = true
      ..bodySignals.problem = BodySignalIssue.notCan
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(find.textContaining('غير متاحة لها'), findsOneWidget);
    expect(enabled(), isFalse);
    app
      ..bodySignals.problem = null
      ..moving = true
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);
    app
      ..moving = false
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);
    await done(tester);
  });

  for (final (language, scale, mode) in [
    ('ar', 2.0, ThemeMode.light),
    ('en', 1.6, ThemeMode.dark),
  ]) {
    testWidgets('لا فيض: $language بخط $scale على شاشة صغيرة', (tester) async {
      app.bodySignals.problem = BodySignalIssue.silent;
      await pump(tester,
          language: language,
          textScale: scale,
          mode: mode,
          size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('body-learn-parkingBrake')), 200,
          scrollable: find.byType(Scrollable).first);
      await tap(tester, 'body-learn-parkingBrake');
      expect(tester.takeException(), isNull);
      await done(tester);
    });
  }
}
