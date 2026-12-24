// أدوات التقاط لقطات الشاشة الحقيقية لتطبيق DriveScope داخل بيئة
// flutter_test — لإنتاج فيديو العرض فقط. لا تُستخدم في التطبيق نفسه.
//
// الفكرة: تُبنى شجرة التطبيق الحقيقية (MaterialApp + AppTheme + MainShell)
// بالحجم المنطقي لهاتف 390×844 وكثافة 3، وتُحمَّل الخطوط الحقيقية
// (Inter / Tajawal / Material Icons)، ثم تُحفظ كل حالة صورة PNG بدقة الجهاز.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/main.dart' show AppPolicies;
import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/screens/home_widgets/vehicle_overview.dart' show buildNotificationsScreen, openNotificationLink;
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/screens/notifications_screen.dart' show notificationSeverityColor;
import 'package:drive_scope/screens/splash_screen.dart';
import 'package:drive_scope/theme/app_colors.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// جذر المشروع (يُشغَّل flutter test من جذر المستودع).
final String repoRoot = Directory.current.path;

/// مجلد الإخراج للقطات. الإصدار الثاني من الفيديو يكتب في out_v2 حتى تبقى
/// لقطات الإصدار الأول كما هي (CAPTURE_OUT=out للإصدار الأول).
final String outDir = '$repoRoot/video_production/${Platform.environment['CAPTURE_OUT'] ?? 'out_v2'}';
final String shotsDir = '$outDir/shots';

/// مقاس الهاتف المنطقي المستخدم في الفيديو.
const Size phoneLogicalSize = Size(390, 844);
const double phoneDpr = 3;

/// مفتاح حدود الالتقاط.
final GlobalKey captureKey = GlobalKey(debugLabel: 'capture');

String _flutterRoot() {
  final env = Platform.environment['FLUTTER_ROOT'];
  if (env != null && env.isNotEmpty) return env;
  final home = Platform.environment['HOME'] ?? '';
  return '$home/flutter';
}

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final path in files) {
    final bytes = File(path).readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

/// تحميل الخطوط الحقيقية للتطبيق (بدل خط Ahem الافتراضي في الاختبارات).
Future<void> loadAppFonts() async {
  final fonts = '$repoRoot/assets/fonts';
  await _loadFont('Inter', ['$fonts/Inter-Variable.ttf']);
  await _loadFont('Tajawal', ['$fonts/Tajawal-Regular.ttf', '$fonts/Tajawal-Bold.ttf']);
  await _loadFont('Amiri', ['$fonts/Amiri-Regular.ttf', '$fonts/Amiri-Bold.ttf']);
  final material = '${_flutterRoot()}/bin/cache/artifacts/material_fonts';
  await _loadFont('MaterialIcons', ['$material/MaterialIcons-Regular.otf']);
  // النص الذي لا يحدد خطاً يستخدم خط النظام على الجهاز الحقيقي (Roboto +
  // خط عربي للنظام). في بيئة الاختبار يُعوَّض بخط Tajawal الخاص بالتطبيق
  // (يغطي العربية واللاتينية) بدل مربعات خط الاختبار.
  for (final family in ['Roboto', 'FlutterTest', 'Ahem', 'Arial', 'Helvetica', '.AppleSystemUIFont', 'sans-serif']) {
    await _loadFont(family, ['$fonts/Tajawal-Regular.ttf', '$fonts/Tajawal-Bold.ttf']);
  }
  await _loadFont('monospace', ['/System/Library/Fonts/Supplemental/Andale Mono.ttf']);
  final home = Platform.environment['HOME'] ?? '';
  final cupertino =
      Directory('$home/.pub-cache/hosted/pub.dev').listSync().whereType<Directory>().where((d) => d.path.contains('cupertino_icons-')).toList();
  if (cupertino.isNotEmpty) {
    await _loadFont('CupertinoIcons', ['${cupertino.last.path}/assets/CupertinoIcons.ttf']);
  }
}

/// ضبط شاشة الاختبار على مقاس الهاتف مع مساحات النتوء/الشريط السفلي.
void configurePhoneView(WidgetTester tester) {
  tester.view.physicalSize = phoneLogicalSize * phoneDpr;
  tester.view.devicePixelRatio = phoneDpr;
  tester.view.padding = const FakeViewPadding(top: 54 * phoneDpr, bottom: 34 * phoneDpr);
  tester.view.viewPadding = const FakeViewPadding(top: 54 * phoneDpr, bottom: 34 * phoneDpr);
  tester.platformDispatcher.textScaleFactorTestValue = 1;
}

/// نفس إعداد MaterialApp في lib/main.dart (السمة، اللغة، اتجاه RTL،
/// سياسات الحركة) مع غلاف التقاط.
Widget buildAppShell(AppController controller, Widget home,
    {GlobalKey<NavigatorState>? navigatorKey}) {
  return RepaintBoundary(
    key: captureKey,
    child: AppScope(
      controller: controller,
      child: Builder(builder: (context) {
        final c = AppScope.of(context);
        return MaterialApp(
          navigatorKey: navigatorKey,
          debugShowCheckedModeBanner: false,
          title: 'DriveScope — فاحص OBD',
          themeMode: c.themeMode,
          theme: withDeviceFonts(AppTheme.light()),
          darkTheme: withDeviceFonts(AppTheme.dark()),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => AppPolicies(
            reduceMotion: c.reduceMotion || c.vehicleInMotion,
            hapticsEnabled: c.hapticsEnabled,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: home,
        );
      }),
    ),
  );
}

int _shotCounter = 0;

/// يُستدعى قبل كل لقطة (فيديو «وضع القيادة»: يسجّل وقت اللقطة ومكان المجسّم).
void Function(WidgetTester tester, String name)? onShotHook;

/// حفظ لقطة PNG بدقة الجهاز (1170×2532).
Future<String> shot(WidgetTester tester, String name, {bool logEntry = true}) async {
  onShotHook?.call(tester, name);
  if (patchUnstyledParagraphs(tester) > 0) {
    // تخطيط ورسم مباشر بلا إعادة بناء (إعادة البناء تمحو التصحيح في الحركات).
    for (final view in tester.binding.renderViews) {
      final owner = view.owner;
      owner?.flushLayout();
      owner?.flushCompositingBits();
      owner?.flushPaint();
    }
  }
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
  final file = '$shotsDir/$name.png';
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: capturePixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File(file)
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
  _shotCounter++;
  if (logEntry) currentLog?.add({'type': 'shot', 'name': name, 'file': 'shots/$name.png'});
  final bad = unstyledTexts(tester);
  if (bad.isNotEmpty) {
    // ignore: avoid_print
    print('  !! unstyled text in $name: ${bad.take(6).join(' | ')}');
  }
  // ignore: avoid_print
  print('[shot ${_shotCounter.toString().padLeft(3, '0')}] $name');
  return file;
}

/// التقاط سلسلة إطارات لحركة حقيقية بمعدل [fps] (زمن الاختبار).
Future<void> frames(WidgetTester tester, String name,
    {required Duration total, int fps = 30}) async {
  final step = Duration(microseconds: 1000000 ~/ fps);
  final files = <String>[];
  var elapsed = Duration.zero;
  var i = 0;
  while (elapsed <= total) {
    final f = '${name}_${i.toString().padLeft(3, '0')}';
    await shot(tester, f, logEntry: false);
    files.add('shots/$f.png');
    await tester.pump(step);
    elapsed += step;
    i++;
  }
  currentLog?.add({'type': 'frames', 'name': name, 'fps': fps, 'files': files});
}

/// نقرة كما يفعلها المستخدم: تُسجَّل نقطة اللمس (منطقياً) ثم تُنفَّذ.
Future<void> tapOn(WidgetTester tester, Finder finder, {String? note, bool scroll = true}) async {
  if (finder.evaluate().isEmpty) {
    throw StateError('tapOn: not found [$note] ${finder.describeMatch(Plurality.zero)}');
  }
  final target = finder.first;
  if (scroll) {
    try {
      await tester.ensureVisible(target);
      await tester.pump(const Duration(milliseconds: 300));
    } catch (_) {}
  }
  final c = tester.getCenter(target);
  currentLog?.add({'type': 'tap', 'x': c.dx, 'y': c.dy, 'note': note});
  await tester.tap(target, warnIfMissed: false);
}

/// مستطيل عنصر (منطقياً) للإبراز في الفيديو.
void markRect(WidgetTester tester, Finder finder, String label) {
  try {
    final r = tester.getRect(finder.first);
    currentLog?.add({'type': 'rect', 'label': label, 'rect': [r.left, r.top, r.width, r.height]});
  } catch (_) {}
}

/// تمرير تدريجي مُلتقط (سحب حقيقي بخطوات) لعرض الشاشة الطويلة.
Future<void> scrollFrames(WidgetTester tester, String name, double dy,
    {Finder? within, Duration duration = const Duration(milliseconds: 1200), int fps = 30}) async {
  final target = within ?? find.byType(Scrollable).first;
  final n = (duration.inMilliseconds * fps / 1000).round();
  final files = <String>[];
  final gesture = await tester.startGesture(tester.getCenter(target));
  var moved = 0.0;
  for (var i = 0; i <= n; i++) {
    final k = i / n;
    final eased = k < .5 ? 4 * k * k * k : 1 - ((-2 * k + 2) * (-2 * k + 2) * (-2 * k + 2)) / 2;
    final targetMoved = dy * eased;
    await gesture.moveBy(Offset(0, -(targetMoved - moved)));
    moved = targetMoved;
    await tester.pump(Duration(microseconds: 1000000 ~/ fps));
    final f = '${name}_${i.toString().padLeft(3, '0')}';
    await shot(tester, f, logEntry: false);
    files.add('shots/$f.png');
  }
  await gesture.up();
  await tester.pump(const Duration(milliseconds: 50));
  currentLog?.add({'type': 'frames', 'name': name, 'fps': fps, 'files': files});
}

/// تمرير قائمة بمقدار معيّن (بالسحب كما يفعل المستخدم).
Future<void> scrollBy(WidgetTester tester, double dy, {Finder? within}) async {
  final target = within ?? find.byType(Scrollable).first;
  await tester.drag(target, Offset(0, -dy), warnIfMissed: false);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// موقع مركز عنصر بالنسبة للشاشة (منطقي) — لرسم أثر النقرة في الفيديو.
Offset centerOf(WidgetTester tester, Finder finder) => tester.getCenter(finder);


// ---------------------------------------------------------------------------
// خط النظام: بعض أنماط المكوّنات في السمة (الأزرار، الشرائح، الحوارات...) لا
// تحدد fontFamily، فيرسمها الجهاز الحقيقي بخط النظام. محرك الاختبار يرسم
// هذه الحالة بخط الاختبار (مربعات) ولا يمكن تغييره، لذا نملأ العائلة هنا فقط
// (Inter + Tajawal كبقية التطبيق). لا يغيّر الألوان ولا الأحجام ولا التخطيط.
// ---------------------------------------------------------------------------

TextStyle? _f(TextStyle? s) {
  if (s == null) return null;
  if (s.fontFamily != null) return s;
  return s.copyWith(fontFamily: 'Inter', fontFamilyFallback: const ['Tajawal']);
}

WidgetStateProperty<TextStyle?>? _fp(WidgetStateProperty<TextStyle?>? p) {
  if (p == null) return null;
  return WidgetStateProperty.resolveWith((states) => _f(p.resolve(states)));
}

ButtonStyle? _bs(ButtonStyle? b) => b?.copyWith(textStyle: _fp(b.textStyle));

ThemeData withDeviceFonts(ThemeData t) {
  final input = t.inputDecorationTheme;
  return t.copyWith(
    elevatedButtonTheme: ElevatedButtonThemeData(style: _bs(t.elevatedButtonTheme.style)),
    filledButtonTheme: FilledButtonThemeData(style: _bs(t.filledButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: _bs(t.outlinedButtonTheme.style)),
    textButtonTheme: TextButtonThemeData(style: _bs(t.textButtonTheme.style)),
    segmentedButtonTheme: SegmentedButtonThemeData(
        style: _bs(t.segmentedButtonTheme.style),
        selectedIcon: t.segmentedButtonTheme.selectedIcon),
    navigationBarTheme: t.navigationBarTheme.copyWith(
        labelTextStyle: _fp(t.navigationBarTheme.labelTextStyle)),
    navigationRailTheme: t.navigationRailTheme.copyWith(
        selectedLabelTextStyle: _f(t.navigationRailTheme.selectedLabelTextStyle),
        unselectedLabelTextStyle: _f(t.navigationRailTheme.unselectedLabelTextStyle)),
    tabBarTheme: t.tabBarTheme.copyWith(
        labelStyle: _f(t.tabBarTheme.labelStyle),
        unselectedLabelStyle: _f(t.tabBarTheme.unselectedLabelStyle)),
    chipTheme: t.chipTheme.copyWith(
        labelStyle: _f(t.chipTheme.labelStyle),
        secondaryLabelStyle: _f(t.chipTheme.secondaryLabelStyle)),
    badgeTheme: t.badgeTheme.copyWith(textStyle: _f(t.badgeTheme.textStyle)),
    tooltipTheme: t.tooltipTheme.copyWith(textStyle: _f(t.tooltipTheme.textStyle)),
    snackBarTheme: t.snackBarTheme.copyWith(
        contentTextStyle: _f(t.snackBarTheme.contentTextStyle)),
    dialogTheme: t.dialogTheme.copyWith(
        titleTextStyle: _f(t.dialogTheme.titleTextStyle),
        contentTextStyle: _f(t.dialogTheme.contentTextStyle)),
    popupMenuTheme: t.popupMenuTheme.copyWith(textStyle: _f(t.popupMenuTheme.textStyle)),
    listTileTheme: t.listTileTheme.copyWith(
        titleTextStyle: _f(t.listTileTheme.titleTextStyle),
        subtitleTextStyle: _f(t.listTileTheme.subtitleTextStyle),
        leadingAndTrailingTextStyle: _f(t.listTileTheme.leadingAndTrailingTextStyle)),
    inputDecorationTheme: input.copyWith(
        hintStyle: _f(input.hintStyle),
        labelStyle: _f(input.labelStyle),
        floatingLabelStyle: _f(input.floatingLabelStyle),
        helperStyle: _f(input.helperStyle),
        errorStyle: _f(input.errorStyle),
        prefixStyle: _f(input.prefixStyle),
        suffixStyle: _f(input.suffixStyle),
        counterStyle: _f(input.counterStyle)),
  );
}

/// نصوص تحدد نمطها محلياً دون عائلة خط (مثل `TextButton.styleFrom(textStyle:
/// TextStyle(fontSize: …))`) يرسمها الجهاز بخط النظام، ومحرك الاختبار يرسمها
/// مربعات. قبل كل لقطة نملأ العائلة في كائن الرسم نفسه (لا في الويدجت) بخطَّي
/// التطبيق Inter + Tajawal، ويعيد التطبيق بناءها كما هي عند أول تحديث.
int patchUnstyledParagraphs(WidgetTester tester) {
  var n = 0;
  for (final e in find.byType(RichText).evaluate()) {
    final ro = e.renderObject;
    if (ro is! RenderParagraph) continue;
    final span = ro.text;
    final st = span.style;
    if (st?.fontFamily != null) continue;
    final txt = span.toPlainText();
    if (txt.trim().isEmpty || txt.codeUnits.every((c) => c > 0xE000)) continue;
    final styled = (st ?? const TextStyle()).copyWith(fontFamily: 'Inter', fontFamilyFallback: const ['Tajawal']);
    // نستبدل نمط الجذر نفسه (قد يكون inherit:false فلا يرث من غلاف خارجي).
    ro.text = span is TextSpan
        ? TextSpan(text: span.text, children: span.children, style: styled, recognizer: span.recognizer,
            semanticsLabel: span.semanticsLabel, locale: span.locale, spellOut: span.spellOut)
        : TextSpan(style: styled, children: [span]);
    n++;
  }
  return n;
}

/// فحص: نصوص ما زالت بلا عائلة خط (ستظهر مربعات) — للتنبيه أثناء الالتقاط.
List<String> unstyledTexts(WidgetTester tester) {
  final out = <String>[];
  for (final e in find.byType(RichText).evaluate()) {
    final ro = e.renderObject;
    final text = ro is RenderParagraph ? ro.text : (e.widget as RichText).text;
    final st = text.style;
    if (st?.fontFamily == null) {
      final txt = text.toPlainText();
      if (txt.trim().isNotEmpty && !txt.codeUnits.every((c) => c > 0xE000)) out.add(txt);
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// نسخة من سلوك ObdScannerApp/_BootShell في lib/main.dart (الشاشة الافتتاحية
// 1.5 ث للفيديو فقط؛ في التطبيق تظهر مدة التحميل الفعلي، ثم الهيكل الرئيسي مع تنبيهات داخل التطبيق ولافتة حرجة).
// _BootShell خاص بالملف، لذا يُعاد هنا بنفس المنطق دون تعديل التطبيق.
// ---------------------------------------------------------------------------

class DemoRoot extends StatefulWidget {
  const DemoRoot({super.key, this.splash = true});
  final bool splash;
  @override
  State<DemoRoot> createState() => _DemoRootState();
}

class _DemoRootState extends State<DemoRoot> {
  late bool _showSplash = widget.splash;
  @override
  void initState() {
    super.initState();
    if (_showSplash) {
      Future<void>.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _showSplash = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) => _showSplash ? const SplashScreen() : const DemoBootShell();
}

class DemoBootShell extends StatefulWidget {
  const DemoBootShell({super.key});
  @override
  State<DemoBootShell> createState() => _DemoBootShellState();
}

class _DemoBootShellState extends State<DemoBootShell> {
  AppController? _controller;
  StreamSubscription<VehicleNotification>? _alertsSub;
  String? _bannerSignature;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = _controller = AppScope.of(context);
      controller.startServices();
      _alertsSub = controller.inAppAlerts.listen(_showInAppAlert);
      controller.notificationCenter.addListener(_syncCriticalBanner);
      _syncCriticalBanner();
    });
  }

  @override
  void dispose() {
    _alertsSub?.cancel();
    _controller?.notificationCenter.removeListener(_syncCriticalBanner);
    super.dispose();
  }

  void _open(String id) {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final link = controller.notificationCenter.byId(id)?.link;
    if (link != null) {
      openNotificationLink(context, link);
    } else {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => buildNotificationsScreen(controller)));
    }
  }

  void _showInAppAlert(VehicleNotification n) {
    final controller = _controller;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (controller == null || messenger == null || !mounted) return;
    if (n.isActiveCritical) return;
    if (controller.vehicleInMotion && n.severity.rank < NotificationSeverity.high.rank) return;
    final color = notificationSeverityColor(n.severity, Palette.of(context));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        content: Row(children: [
          Icon(Icons.notifications_active_rounded, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(n.system == null ? n.title : '${n.title}\n${n.system}', maxLines: 3, overflow: TextOverflow.ellipsis)),
        ]),
        action: SnackBarAction(label: 'عرض', onPressed: () => _open(n.id)),
      ));
  }

  void _syncCriticalBanner() {
    final controller = _controller;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (controller == null || messenger == null || !mounted) return;
    final critical = controller.notificationCenter.activeCritical(vehicleId: controller.healthVehicleId);
    if (critical.isEmpty) {
      if (_bannerSignature != null) {
        _bannerSignature = null;
        messenger.hideCurrentMaterialBanner();
      }
      return;
    }
    final top = critical.first;
    final signature = '${top.id}|${critical.length}';
    if (signature == _bannerSignature) return;
    _bannerSignature = signature;
    messenger
      ..hideCurrentMaterialBanner()
      ..showMaterialBanner(MaterialBanner(
        backgroundColor: Color.alphaBlend(AppColors.error.withValues(alpha: 0.12), Theme.of(context).colorScheme.surface),
        leading: const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 28),
        content: Text(
          [critical.length > 1 ? '${top.title} (+${critical.length - 1} حرجة أخرى)' : top.title, if (top.recommendation != null) top.recommendation!].join('\n'),
          maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          TextButton(onPressed: () => _open(top.id), child: const Text('عرض التفاصيل')),
          TextButton(onPressed: () => controller.acknowledgeNotification(top.id), child: const Text('تم الاطلاع')),
        ],
      ));
  }

  @override
  Widget build(BuildContext context) => const MainShell();
}

// ---------------------------------------------------------------------------
// سجل الالتقاط (manifest): ترتيب اللقطات ونقاط اللمس ومستطيلات الإبراز.
// ---------------------------------------------------------------------------

class CaptureLog {
  CaptureLog(this.chapter);
  final String chapter;
  final entries = <Map<String, Object?>>[];

  void add(Map<String, Object?> e) => entries.add(e);

  void save() {
    final f = File('$shotsDir/../manifest_$chapter.json')..createSync(recursive: true);
    f.writeAsStringSync(const JsonEncoder.withIndent(' ').convert({'chapter': chapter, 'entries': entries}));
  }
}

CaptureLog? currentLog;
double capturePixelRatio = 2.4;
