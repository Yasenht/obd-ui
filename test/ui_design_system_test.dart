// اختبارات نظام التصميم والحركة وإعادة تصميم الواجهة
// (UI_UX_REDESIGN_AND_ANIMATION_REQUIREMENTS.md).
//
// تغطي: تباين الألوان الدلالية في الوضعين، تحويل الأخطاء التقنية لرسائل
// مفهومة، المكوّنات المشتركة (لافتة الخطأ، الحالات، التأكيد)، مكوّنات
// الحركة (الأرقام، الأشرطة، الحلقة، النبض، الطي) مع تقليل الحركة، سياسة
// الحركة على مستوى التطبيق، التنقل (الرجوع، الشريط الجانبي)، الإعدادات،
// وعرض المكوّنات في RTL وLTR مع تكبير الخط دون فيض.
import 'dart:math' as math;

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/main.dart';
import 'package:drive_scope/models/live_value.dart';
import 'package:drive_scope/screens/diagnostic_common.dart';
import 'package:drive_scope/screens/fault_details_screen.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/screens/settings_screen.dart';
import 'package:drive_scope/services/vehicle_assistant_controller.dart';
import 'package:drive_scope/theme/app_colors.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/app_motion.dart';
import 'package:drive_scope/widgets/assistant_components.dart';
import 'package:drive_scope/widgets/common.dart';
import 'package:drive_scope/widgets/live_gauge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

Widget _host(
  Widget child, {
  ThemeData? theme,
  TextDirection direction = TextDirection.rtl,
  bool reduceMotion = false,
  double textScale = 1,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduceMotion,
        textScaler: TextScaler.linear(textScale),
      ),
      child: Directionality(textDirection: direction, child: child!),
    ),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  group('رموز التصميم والألوان', () {
    test('الألوان الدلالية تحقق تباين 4.5:1 على البطاقة في الوضعين', () {
      for (final palette in [Palette.light, Palette.dark]) {
        for (final color in [
          palette.success,
          palette.warning,
          palette.error,
          palette.info,
          palette.maintenance,
          palette.text,
        ]) {
          expect(_contrast(color, palette.card), greaterThanOrEqualTo(4.5),
              reason: '${palette.isDark ? 'داكن' : 'فاتح'}: $color');
        }
      }
    });

    test('readable يحوّل الألوان الدلالية للوضع الداكن فقط', () {
      expect(
          AppColors.readable(AppColors.error, isDark: false), AppColors.error);
      expect(AppColors.readable(AppColors.error, isDark: true),
          AppColors.errorOnDark);
      const other = Color(0xFF123456);
      expect(AppColors.readable(other, isDark: true), other);
    });

    test('كل نبرة لها أيقونة ووصف نصي (لا لون وحده)', () {
      for (final tone in StatusTone.values) {
        expect(tone.label, isNotEmpty);
        expect(tone.icon, isNotNull);
      }
    });

    test('سلّم الخطوط: لا حجم نص أساسي أقل من 11', () {
      expect(AppFontSize.micro, greaterThanOrEqualTo(11));
      expect(AppFontSize.caption, 12);
      expect(AppFontSize.body, 14);
      final theme = AppTheme.light().textTheme;
      for (final style in [
        theme.bodySmall,
        theme.bodyMedium,
        theme.labelSmall,
        theme.labelMedium,
      ]) {
        expect(style!.fontSize, greaterThanOrEqualTo(11));
      }
    });

    test('severityToneOf لا يخترع خطورة بلا بيانات', () {
      expect(severityToneOf(null), StatusTone.neutral);
      expect(severityToneOf('High'), StatusTone.critical);
      expect(severityToneOf('متوسط'), StatusTone.warning);
      expect(severityToneOf('low'), StatusTone.info);
      expect(severityToneOf(null, 80), StatusTone.critical);
    });
  });

  group('رسائل الأخطاء المفهومة', () {
    test('الجملة العربية المفهومة تمر كما هي', () {
      final error = FriendlyError.from('لا يمكن مسح الأكواد أثناء الحركة.');
      expect(error.message, 'لا يمكن مسح الأكواد أثناء الحركة.');
      expect(error.details, isNull);
    });

    test('النص التقني يتحول لرسالة مفهومة ويُحفظ الأصل', () {
      final error = FriendlyError.from(
          'تعذر تحميل السجل: SocketException: Failed host lookup');
      expect(error.message, startsWith('تعذر تحميل السجل.'));
      expect(error.message, contains('اتصال الإنترنت'));
      expect(error.details, contains('SocketException'));

      final missing = FriendlyError.from('HealthApiException(HTTP 404)');
      expect(missing.message, contains('غير متاحة على الخادم'));
    });

    testWidgets('ErrorBanner: رسالة مفهومة، تفاصيل عند الطلب، وإعادة محاولة',
        (tester) async {
      var retried = 0;
      await tester.pumpWidget(_host(ErrorBanner(
        message: 'تعذر الحفظ: TimeoutException after 0:00:10',
        onRetry: () => retried++,
        onDismiss: () {},
      )));
      expect(find.textContaining('انتهت مهلة الاستجابة'), findsOneWidget);
      expect(find.textContaining('TimeoutException'), findsNothing);
      expect(find.byTooltip('إغلاق'), findsOneWidget);

      await tester.tap(find.text('التفاصيل التقنية'));
      await tester.pumpAndSettle();
      expect(find.textContaining('TimeoutException'), findsOneWidget);

      await tester.tap(find.text('إعادة المحاولة'));
      expect(retried, 1);
    });
  });

  group('المكوّنات المشتركة', () {
    testWidgets('EmptyState.kind يعرض أيقونة الحالة وزر إعادة المحاولة',
        (tester) async {
      var retried = false;
      await tester.pumpWidget(_host(EmptyState.kind(
        StateKind.offline,
        title: 'لا اتصال',
        message: 'تحقق من الشبكة',
        onRetry: () => retried = true,
      )));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
      await tester.tap(find.text('إعادة المحاولة'));
      expect(retried, isTrue);
    });

    testWidgets('confirmAction يُرجع true فقط بالضغط الصريح على التأكيد',
        (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(_host(Builder(builder: (context) {
        ctx = context;
        return const SizedBox();
      })));
      var result = confirmAction(ctx,
          title: 'حذف؟',
          message: 'لا تراجع',
          confirmLabel: 'حذف نهائي',
          destructive: true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(await result, isFalse);

      result = confirmAction(ctx,
          title: 'حذف؟', message: 'لا تراجع', confirmLabel: 'حذف نهائي');
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف نهائي'));
      await tester.pumpAndSettle();
      expect(await result, isTrue);
    });

    testWidgets('ActionTile المعطّل يعرض سبب التعطيل ولا يستجيب',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(_host(AdaptiveTileGrid(children: [
        ActionTile(
          icon: Icons.bolt_rounded,
          title: 'فحص',
          subtitle: 'وصف',
          enabled: false,
          disabledReason: 'اتصل بجهاز التشخيص أولاً.',
          onTap: () => taps++,
        ),
        ActionTile(icon: Icons.speed_rounded, title: 'حي', onTap: () => taps++),
      ])));
      expect(find.text('اتصل بجهاز التشخيص أولاً.'), findsOneWidget);
      await tester.tap(find.text('فحص'));
      expect(taps, 0);
      await tester.tap(find.text('حي'));
      expect(taps, 1);
    });

    for (final direction in TextDirection.values) {
      testWidgets(
          'المكوّنات المشتركة بلا فيض عند 320 مع خط 160٪ (${direction.name})',
          (tester) async {
        tester.view.physicalSize = const Size(320, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_host(
          direction: direction,
          textScale: AppTypeScale.maxTextScale,
          theme: AppTheme.dark(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              const DiagCard(
                title: 'عنوان طويل جداً لبطاقة تشخيصية',
                subtitle: 'وصف فرعي',
                icon: Icons.memory_rounded,
                child: Column(children: [
                  DiagInfoRow(
                      label: 'رقم الهيكل',
                      value: '1HGCM82633A004352',
                      ltr: true),
                  DiagInfoRow(label: 'الحالة', value: 'متصل بوحدة التحكم'),
                ]),
              ),
              const DiagTag(
                  label: 'حرج',
                  color: AppColors.error,
                  icon: Icons.error_rounded),
              const StatusPill(status: ObdConnectionStatus.connected),
              ErrorBanner(message: 'رسالة خطأ', onDismiss: () {}),
              const SeverityTag(severity: 'High'),
            ]),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('مكوّنات الحركة', () {
    testWidgets('AnimatedNumber يستقر على القيمة الحقيقية وقارئ الشاشة يسمعها',
        (tester) async {
      await tester.pumpWidget(_host(AnimatedNumber(
          value: 72, format: (v) => '${v.round()}', semanticsLabel: 'الدرجة')));
      expect(find.bySemanticsLabel('الدرجة: 72'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('72'), findsOneWidget);

      await tester.pumpWidget(_host(AnimatedNumber(
          value: null, format: (v) => '$v', semanticsLabel: 'الدرجة')));
      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('تقليل الحركة: الأرقام والأشرطة والحلقة تظهر فوراً بلا إطارات',
        (tester) async {
      await tester.pumpWidget(_host(
        reduceMotion: true,
        Column(children: [
          AnimatedNumber(value: 40, format: (v) => '${v.round()}'),
          const AnimatedProgressBar(value: 0.5, semanticsLabel: 'تقدّم'),
          const ScoreRing(score: 72, color: AppColors.success),
          const PulseDot(color: AppColors.success),
          const ScanPulse(
              icon: Icons.bluetooth_searching_rounded,
              color: AppColors.primary,
              active: false),
          const MotionSkeleton(),
        ]),
      ));
      await tester.pump();
      expect(find.text('40'), findsOneWidget);
      expect(find.text('72'), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('AnimatedProgressBar: قيمة مقروءة وnull مع انشغال = غير محدد',
        (tester) async {
      await tester.pumpWidget(_host(const Column(children: [
        AnimatedProgressBar(value: 0.5, semanticsLabel: 'اكتمال'),
        AnimatedProgressBar(value: null, busy: true),
      ])));
      await tester.pump(AppMotion.progress);
      expect(tester.getSemantics(find.byType(AnimatedProgressBar).first),
          matchesSemantics(label: 'اكتمال', value: '50%'));
      final indicators = tester
          .widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator))
          .toList();
      expect(indicators.last.value, isNull);
    });

    testWidgets('ScoreRing بلا درجة لا يختلق قيمة', (tester) async {
      await tester.pumpWidget(
          _host(const ScoreRing(score: null, color: AppColors.success)));
      await tester.pumpAndSettle();
      expect(find.text('—'), findsOneWidget);
      expect(find.bySemanticsLabel('مؤشر الصحة: غير متاح'), findsOneWidget);
    });

    testWidgets('ScanPulse ينبض أثناء العملية فقط ويتوقف عند إخفاء الشاشة',
        (tester) async {
      Widget app(Widget child) => MaterialApp(home: child);
      await tester.pumpWidget(app(const ScanPulse(
          icon: Icons.search_rounded, color: AppColors.primary)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      await tester.pumpWidget(app(const TickerMode(
          enabled: false,
          child: ScanPulse(
              icon: Icons.search_rounded, color: AppColors.primary))));
      await tester.pump();
      // لا مؤقت إطارات نشط: الحركة متوقفة والشاشة مخفية.
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(app(const ScanPulse(
          icon: Icons.search_rounded,
          color: AppColors.primary,
          active: false)));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('MotionExpandable يخفي التفاصيل حتى الطلب ويعلن الحالة',
        (tester) async {
      await tester.pumpWidget(_host(const MotionExpandable(
          title: 'تفاصيل تقنية', child: Text('رد خام 7E8'))));
      expect(find.text('رد خام 7E8'), findsNothing);
      await tester.tap(find.text('تفاصيل تقنية'));
      await tester.pumpAndSettle();
      expect(find.text('رد خام 7E8'), findsOneWidget);
    });

    testWidgets('تقليل الحركة: الأقسام التي يتغيّر حجمها تفتح وتُغلق بلا خطأ',
        (tester) async {
      await tester.pumpWidget(_host(
          const MotionExpandable(
              title: 'تفاصيل تقنية', child: Text('رد خام 7E8')),
          reduceMotion: true));
      for (final shown in [true, false]) {
        await tester.tap(find.text('تفاصيل تقنية'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('رد خام 7E8'), shown ? findsOneWidget : findsNothing);
      }

      await tester.pumpWidget(_host(
          const ErrorBanner(message: 'تعذّر الاتصال', details: 'raw 7E8'),
          reduceMotion: true));
      await tester.tap(find.text('التفاصيل التقنية'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('raw 7E8'), findsOneWidget);

      Widget send(AssistantRequestPhase? phase) => _host(
          Row(children: [
            AssistantSendButton(
                sending: phase != null,
                phase: phase,
                onSend: () {},
                onStop: () {}),
          ]),
          reduceMotion: true);
      await tester.pumpWidget(send(null));
      final idle = tester.getSize(find.byType(AssistantSendButton)).width;
      await tester.pumpWidget(send(AssistantRequestPhase.connecting));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(AssistantSendButton)).width,
          greaterThan(idle));
    });

    testWidgets('مخطط القراءات: اللمس يحدد أقرب قراءة فعلية', (tester) async {
      final t0 = DateTime(2026, 12, 5, 10);
      final points = [
        for (var i = 0; i < 5; i++)
          LivePoint(t0.add(Duration(seconds: i * 2)), 800 + i * 10),
      ];
      await tester.pumpWidget(_host(SizedBox(
          width: 300, child: LiveLineChart(points: points, unit: 'RPM'))));
      LiveLineChartPainter painter() => tester
          .widgetList<CustomPaint>(find.descendant(
              of: find.byType(LiveLineChart),
              matching: find.byType(CustomPaint)))
          .map((w) => w.painter)
          .whereType<LiveLineChartPainter>()
          .single;
      expect(painter().touchX, isNull);
      await tester.tap(find.byType(LiveLineChart));
      await tester.pump();
      expect(painter().touchX, isNotNull);
    });

    test('سجل القراءة الحية ثابت الهوية حتى قراءة جديدة (لا إعادة رسم زائدة)',
        () {
      final value = LiveValue(
          key: 'rpm',
          label: 'RPM',
          unit: 'RPM',
          value: 800,
          at: DateTime(2026));
      final first = value.history;
      expect(identical(first, value.history), isTrue);
      value.update(820, DateTime(2026, 1, 1, 0, 0, 2));
      expect(identical(first, value.history), isFalse);
      expect(value.history, hasLength(2));
    });
  });

  group('سياسة الحركة على مستوى التطبيق', () {
    testWidgets('AppPolicies: تقليل الحركة وسقف الخط وتفضيل الاهتزاز',
        (tester) async {
      late MediaQueryData media;
      bool? haptics;
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(3)),
        child: AppPolicies(
          reduceMotion: true,
          hapticsEnabled: false,
          child: Builder(builder: (context) {
            media = MediaQuery.of(context);
            haptics = MotionSettings.maybeOf(context)?.hapticsEnabled;
            return const SizedBox();
          }),
        ),
      ));
      expect(media.disableAnimations, isTrue);
      expect(media.textScaler.scale(10), closeTo(16, 0.001));
      expect(haptics, isFalse);
    });

    test('المركبة لا تُعدّ متحركة بلا سرعة حديثة مقروءة', () {
      final controller = AppController();
      expect(controller.liveSpeed, isNull);
      expect(controller.vehicleInMotion, isFalse);
      controller.dispose();
    });

    testWidgets('تفضيلا الحركة والاهتزاز يُحفظان ويُستعادان', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await tester.runAsync(() async {
        await controller.setReduceMotion(true);
        await controller.setHapticsEnabled(false);
      });
      final restored = AppController();
      await tester.runAsync(restored.loadPreferences);
      expect(restored.reduceMotion, isTrue);
      expect(restored.hapticsEnabled, isFalse);
      controller.dispose();
      restored.dispose();
    });
  });

  group('التنقل والشاشات', () {
    Widget shell(AppController controller, {ThemeData? theme}) => AppScope(
          controller: controller,
          child: MaterialApp(
            theme: theme ?? AppTheme.light(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) =>
                Directionality(textDirection: TextDirection.rtl, child: child!),
            home: const MainShell(),
          ),
        );

    testWidgets('الرجوع من تبويب غير الرئيسية يعيد للرئيسية', (tester) async {
      final controller = AppController();
      await tester.pumpWidget(shell(controller));
      await tester.tap(find.text('الإعدادات'));
      await tester.pumpAndSettle();
      final state = tester.state<MainShellState>(find.byType(MainShell));
      // الإعدادات آخر التبويبات الخمسة.
      expect(state.currentIndex, 4);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(state.currentIndex, 0);
      controller.dispose();
    });

    testWidgets('شاشة عريضة: شريط جانبي بدل الشريط السفلي', (tester) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = AppController();
      await tester.pumpWidget(shell(controller, theme: AppTheme.dark()));
      await tester.pump();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
      controller.dispose();
    });

    testWidgets('الرئيسية: بطاقة الحالة تعرض إجراء الاتصال عند عدم الاتصال',
        (tester) async {
      final controller = AppController();
      await tester.pumpWidget(shell(controller));
      await tester.pump();
      // بطاقة الترحيب المدمجة (HOME_SCREEN_HERO_CARD_REDESIGN.md §7).
      expect(find.text('مرحباً بك في DriveScope'), findsOneWidget);
      expect(find.text('الاتصال بالجهاز'), findsOneWidget);
      expect(find.text('إدارة الأجهزة'), findsOneWidget);
      // بلا مركبة: بطاقة المركبة توجّه لاختيار مركبة.
      expect(find.textContaining('حدّد مركبة مسجّلة'), findsOneWidget);
      controller.dispose();
    });

    testWidgets('تفاصيل العطل: حالة نهائية مفهومة بلا نص تقني كرسالة أساسية',
        (tester) async {
      final controller = AppController();
      await tester.pumpWidget(AppScope(
        controller: controller,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Directionality(
              textDirection: TextDirection.rtl,
              child: FaultDetailsScreen(code: 'P4300')),
        ),
      ));
      await tester.pump();
      // إخلاء المسؤولية ظاهر دائماً.
      expect(find.textContaining('تحتاج فحصاً فعلياً'), findsOneWidget);

      // بيئة الاختبار ترد على كل طلب HTTP بـ 400.
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SkeletonList), findsNothing);
      // حالة نهائية واضحة (خطأ مفهوم مع إعادة محاولة، أو «غير موجود»).
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.textContaining('HTTP'), findsNothing);
      expect(find.textContaining('Exception'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    testWidgets('الإعدادات: خيار تقليل الحركة يُفعَّل ويُحفظ', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await tester.pumpWidget(AppScope(
        controller: controller,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Directionality(
              textDirection: TextDirection.rtl, child: SettingsScreen()),
        ),
      ));
      await tester.pump();
      expect(find.text('تقليل الحركة'), findsOneWidget);
      expect(find.text('الاهتزاز اللمسي'), findsOneWidget);
      // خانة «أدوات فنية» حُذفت (المنفذ اليدوي وسجل BLE).
      expect(find.text('أدوات فنية'), findsNothing);
      expect(find.text('عرض الأدوات المتقدمة'), findsNothing);

      await tester.tap(find.text('تقليل الحركة'));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(controller.reduceMotion, isTrue);
      controller.dispose();
    });
  });
}
