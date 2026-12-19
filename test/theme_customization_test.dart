// تخصيص ألوان التطبيق: التباين، ثبات ألوان الخطر، الحفظ، وشاشة الاختيار.
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/main.dart';
import 'package:drive_scope/screens/appearance_screen.dart';
import 'package:drive_scope/screens/settings_screen.dart';
import 'package:drive_scope/theme/app_colors.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/app_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'app_theme_colors_v1';
const _custom = AppThemeColors(
  primary: Color(0xFF123456),
  secondary: Color(0xFF654321),
  accent: Color(0xFF00AA88),
);

void _expectReadable(AppThemeColors colors, Brightness brightness) {
  final p = Palette.resolve(colors, brightness);
  final a = AppAccentColor.resolve(colors, p);
  final name = '${colors.toJson()} $brightness';
  void atLeast(Color fg, Color bg, double min, String what) =>
      expect(ThemeColorMath.contrast(fg, bg), greaterThanOrEqualTo(min),
          reason: '$what — $name');
  for (final bg in [p.background, p.card, p.surface]) {
    atLeast(p.text, bg, 4.5, 'text');
    atLeast(p.onPrimary, bg, 4.5, 'primary');
    atLeast(a.accentForegroundColor, bg, 4.5, 'accent text');
  }
  atLeast(p.textMuted, p.card, 4.5, 'muted');
  atLeast(a.onAccentColor, a.accentColor, 4.5, 'button label');
  atLeast(p.text, a.accentContainerColor, 4.5, 'selected label');
  atLeast(a.accentForegroundColor, a.accentContainerColor, 3, 'selected icon');
  atLeast(a.accentControlColor, p.card, 3, 'control');
  atLeast(a.onAccentControlColor, a.accentControlColor, 4.5, 'control mark');
  for (final tone in [p.error, p.warning, p.success, p.info, p.maintenance]) {
    atLeast(tone, p.card, 4.5, 'status');
  }
  // لون الواجهة لا يُشبه «حرج» أبداً.
  for (final color in [p.onPrimary, a.accentColor, a.accentForegroundColor]) {
    expect(ThemeColorMath.distance(color, p.error),
        greaterThanOrEqualTo(ThemeColorMath.safetyDistance),
        reason: 'too close to critical — $name');
  }
}

Future<AppController> _load(Map<String, Object> stored) async {
  SharedPreferences.setMockInitialValues(stored);
  final controller = AppController();
  await controller.loadPreferences();
  return controller;
}

Future<void> _pump(
  WidgetTester tester,
  AppController controller, {
  String language = 'ar',
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AppScope(
    controller: controller,
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) => MaterialApp(
        locale: Locale(language),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light(controller.themeSettings.colors),
        darkTheme: AppTheme.dark(controller.themeSettings.colors),
        themeMode: controller.themeMode,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => AppearanceScreen.open(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Palette _pagePalette(WidgetTester tester) =>
    Palette.of(tester.element(find.byType(ThemePreviewCard)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('الألوان', () {
    test('الأصلي يعيد اللوحتين الثابتتين نفسيهما', () {
      expect(Palette.resolve(AppThemeColors.original, Brightness.light),
          same(Palette.light));
      expect(Palette.resolve(AppThemeColors.original, Brightness.dark),
          same(Palette.dark));
      expect(AppAccentColor.resolve(AppThemeColors.original, Palette.dark),
          same(AppAccentColor.dark));
      expect(AppAccentColor.resolve(AppThemeColors.original, Palette.light),
          same(AppAccentColor.light));
    });

    for (final preset in AppThemePreset.values) {
      test('${preset.name}: تباين كافٍ في الوضعين', () {
        for (final brightness in Brightness.values) {
          if (preset == AppThemePreset.original) continue;
          _expectReadable(preset.colors, brightness);
        }
      });
    }

    test('أي لون يختاره المستخدم يبقى مقروءاً وبعيداً عن لون الخطر', () {
      const steps = [0x00, 0x40, 0x80, 0xC0, 0xFF];
      final colors = [
        for (final r in steps)
          for (final g in steps)
            for (final b in steps) Color.fromARGB(255, r, g, b),
        AppColors.error,
        AppColors.errorOnDark,
        AppColors.warning,
      ];
      for (final color in colors) {
        for (final brightness in Brightness.values) {
          _expectReadable(
              AppThemeColors(primary: color, secondary: color, accent: color),
              brightness);
        }
      }
    });

    test('ألوان الحالات لا تتغير مع أي طقم', () {
      for (final preset in AppThemePreset.values) {
        for (final brightness in Brightness.values) {
          final base =
              brightness == Brightness.dark ? Palette.dark : Palette.light;
          final p = Palette.resolve(preset.colors, brightness);
          expect([
            p.error, p.warning, p.success, p.info, p.maintenance, p.healthy, //
          ], [
            base.error, base.warning, base.success, base.info, //
            base.maintenance, base.healthy,
          ]);
          expect(p.readable(AppColors.error), base.readable(AppColors.error));
        }
      }
    });

    test('الثيم يُبنى مرة واحدة لكل ألوان', () {
      final colors = AppThemePreset.oceanTeal.colors;
      expect(AppTheme.dark(colors), same(AppTheme.dark(colors)));
      expect(AppTheme.light(), same(AppTheme.light()));
    });
  });

  group('الحفظ', () {
    test('ذهاب وإياب للطقم وللألوان الخاصة', () {
      for (final settings in [
        for (final preset in AppThemePreset.values)
          AppThemeSettings.preset(preset),
        const AppThemeSettings.preset(AppThemePreset.crimsonRed,
            custom: _custom),
        const AppThemeSettings.custom(_custom),
      ]) {
        expect(AppThemeSettings.decode(settings.encode()), settings);
      }
    });

    test('القيم التالفة تعود إلى الأصلي بلا استثناء', () {
      for (final raw in <Object?>[
        null, '', 'x', '[]', '{}', 'null', 7, true, //
        '{"id":"unknown"}', '{"id":5}', '{"id":"custom"}',
        '{"id":"custom","custom":{"primary":"#GG0000"}}',
        '{"id":"custom","custom":[1]}',
        '{"id":"custom","custom":{"primary":1,"secondary":2,"accent":3}}',
      ]) {
        expect(AppThemeSettings.decode(raw), AppThemeSettings.original,
            reason: '$raw');
      }
    });

    test('يُستعاد بعد إعادة التشغيل، والأصلي يحذف المفتاح', () async {
      final first = await _load({});
      expect(first.themeSettings, AppThemeSettings.original);
      var notified = 0;
      first.addListener(() => notified++);
      await first.applyAppearance(
          mode: ThemeMode.light,
          settings: const AppThemeSettings.custom(_custom));
      await pumpEventQueue();
      expect(notified, greaterThan(0));

      final second = AppController();
      await second.loadPreferences();
      expect(second.themeSettings, const AppThemeSettings.custom(_custom));
      expect(second.themeMode, ThemeMode.light);

      await second.applyAppearance(
          mode: ThemeMode.light, settings: AppThemeSettings.original);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(_key), isFalse);
      first.dispose();
      second.dispose();
    });

    test('نوع مخزّن خاطئ لا يوقف الإقلاع', () async {
      final controller = await _load({_key: 12});
      expect(controller.themeSettings, AppThemeSettings.original);
      controller.dispose();
    });
  });

  group('الشاشة', () {
    testWidgets('المعاينة تتغير فوراً والتطبيق لا يتغير قبل «تطبيق»',
        (tester) async {
      final controller = await _load({});
      await _pump(tester, controller);
      FilledButton apply() =>
          tester.widget(find.widgetWithText(FilledButton, 'تطبيق المظهر'));
      expect(apply().onPressed, isNull);

      await _tap(tester, find.text('أزرق كهربائي'));
      expect(
          _pagePalette(tester).onPrimary,
          Palette.resolve(AppThemePreset.electricBlue.colors, Brightness.dark)
              .onPrimary);
      expect(controller.themeSettings, AppThemeSettings.original);
      expect(apply().onPressed, isNotNull);

      await tester.tap(find.text('تطبيق المظهر'));
      await tester.pumpAndSettle();
      expect(find.byType(AppearanceScreen), findsNothing);
      expect(controller.themeSettings.preset, AppThemePreset.electricBlue);
      expect(find.text('طُبّق المظهر'), findsOneWidget);
      expect(
          Palette.of(tester.element(find.text('open'))).onPrimary,
          Palette.resolve(AppThemePreset.electricBlue.colors, Brightness.dark)
              .onPrimary);
      controller.dispose();
    });

    testWidgets('كل الأطقم قابلة للاختيار ومؤشر التحديد واحد', (tester) async {
      final controller = await _load({});
      await _pump(tester, controller);
      for (final name in [
        for (final preset in AppThemePreset.values) preset.nameAr,
        'ألواني',
      ]) {
        await _tap(tester, find.text(name));
        expect(
            tester
                .widgetList<PaletteCard>(find.byType(PaletteCard))
                .where((card) => card.selected)
                .map((card) => card.name),
            [name]);
      }
      controller.dispose();
    });

    testWidgets('إلغاء لا يغيّر شيئاً، والرجوع يسأل أولاً', (tester) async {
      final controller = await _load({});
      await _pump(tester, controller);
      await _tap(tester, find.text('أحمر قرمزي'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('الخروج دون تطبيق؟'), findsOneWidget);
      await tester.tap(find.text('متابعة التعديل'));
      await tester.pumpAndSettle();
      expect(find.byType(AppearanceScreen), findsOneWidget);

      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(find.byType(AppearanceScreen), findsNothing);
      expect(controller.themeSettings, AppThemeSettings.original);
      controller.dispose();
    });

    testWidgets('الوضع الفاتح يُعاين ويُطبّق مع الألوان', (tester) async {
      final controller = await _load({});
      await _pump(tester, controller);
      expect(_pagePalette(tester).isDark, isTrue);
      await _tap(tester, find.text('فاتح'));
      expect(_pagePalette(tester).isDark, isFalse);
      expect(controller.themeMode, ThemeMode.dark);
      await tester.tap(find.text('تطبيق المظهر'));
      await tester.pumpAndSettle();
      expect(controller.themeMode, ThemeMode.light);
      controller.dispose();
    });

    testWidgets('لون مخصص بالرمز ثم استعادة الأصلي', (tester) async {
      final controller = await _load({});
      await _pump(tester, controller);
      final hex = find.byKey(AppColorPicker.hexKey);
      await tester.ensureVisible(hex);
      await tester.enterText(hex, '#12');
      await tester.pumpAndSettle();
      expect(find.textContaining('اكتب ستة رموز'), findsNothing);
      await tester.enterText(hex, '12#456');
      await tester.enterText(hex, '1##3456');
      await tester.enterText(hex, '00AA88');
      await tester.pumpAndSettle();
      expect(
          tester
              .widgetList<PaletteCard>(find.byType(PaletteCard))
              .singleWhere((card) => card.selected)
              .name,
          'ألواني');
      expect(
          AppAccentColor.of(tester.element(find.byType(ThemePreviewCard)))
              .accentColor,
          const Color(0xFF00AA88));

      await _tap(tester, find.text('استعادة الألوان الأصلية'));
      expect(_pagePalette(tester).onPrimary, Palette.dark.onPrimary);
      controller.dispose();
    });

    testWidgets('السحب على مربع اللون يختار ولا يمرّر الصفحة', (tester) async {
      final controller = await _load({});
      await _pump(tester, controller);
      final shade = find.byKey(AppColorPicker.shadeKey);
      await tester.ensureVisible(shade);
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(shade);
      final text = find.byKey(AppColorPicker.hexKey);
      String hex() => tester.widget<TextField>(text).controller!.text;
      final start = hex();
      await tester.dragFrom(tester.getCenter(shade), const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(shade), before);
      expect(hex(), isNot(start));

      final afterShade = hex();
      await tester.ensureVisible(find.byKey(AppColorPicker.hueKey));
      await tester.tap(find.byKey(AppColorPicker.hueKey));
      await tester.pumpAndSettle();
      expect(hex(), isNot(afterShade));
      controller.dispose();
    });

    testWidgets('العربية RTL والإنجليزية LTR', (tester) async {
      final controller = await _load({});
      await _pump(tester, controller);
      expect(Directionality.of(tester.element(find.byType(ThemePreviewCard))),
          TextDirection.rtl);
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, controller, language: 'en');
      expect(Directionality.of(tester.element(find.byType(ThemePreviewCard))),
          TextDirection.ltr);
      for (final text in [
        'Appearance & customization', 'Original DriveScope', 'Ocean Teal', //
        'Apply theme', 'Cancel', 'Reset to default', 'Critical',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      controller.dispose();
    });

    for (final language in ['ar', 'en']) {
      for (final (size, scale) in const [
        (Size(320, 568), 1.0),
        (Size(320, 568), 1.4),
        (Size(390, 844), 1.4),
        (Size(1024, 768), 1.0),
      ]) {
        testWidgets('بلا تجاوز: $language $size ×$scale', (tester) async {
          final controller = await _load({});
          await _pump(tester, controller,
              language: language, size: size, textScale: scale);
          expect(tester.takeException(), isNull);
          controller.dispose();
        });
      }
    }

    testWidgets('يُفتح من الإعدادات ويعرض اسم الطقم الحالي', (tester) async {
      final controller = await _load({
        _key: const AppThemeSettings.preset(AppThemePreset.oceanTeal).encode()
      });
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AppScope(
        controller: controller,
        child: const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: SettingsScreen(),
        ),
      ));
      expect(find.text('فيروزي بحري'), findsOneWidget);
      await _tap(tester, find.text('المظهر والتخصيص'));
      expect(find.byType(AppearanceScreen), findsOneWidget);
      controller.dispose();
    });

    testWidgets('التطبيق الكامل يتلوّن بلا إعادة تشغيل', (tester) async {
      final controller = await _load({});
      await tester.pumpWidget(
          AppScope(controller: controller, child: const ObdScannerApp()));
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(seconds: 1));
      final nav = find.byType(NavigationBar);
      expect(AppAccentColor.of(tester.element(nav)).accentColor,
          AppAccentColor.base);
      await controller.applyAppearance(
          mode: ThemeMode.dark,
          settings: const AppThemeSettings.preset(AppThemePreset.emeraldGreen));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(AppAccentColor.of(tester.element(nav)).accentColor,
          AppThemePreset.emeraldGreen.colors.accent);
      expect(Palette.of(tester.element(nav)).error, Palette.dark.error);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  });
}
