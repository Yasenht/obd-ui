import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:drive_scope/controllers/account_host.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/controllers/auth_controller.dart';
import 'package:drive_scope/data/session_store.dart';
import 'package:drive_scope/main.dart';
import 'package:drive_scope/screens/auth/auth_flow_screen.dart';
import 'package:drive_scope/screens/faults_screen.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/screens/splash_screen.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/vehicle_picker.dart';

/// جلسة لا تُقرأ حتى يُطلب ذلك.
class _SlowStore implements SessionStore {
  final answer = Completer<StoredSession?>();
  @override
  Future<StoredSession?> read() => answer.future;
  @override
  Future<void> write(StoredSession session) async {}
  @override
  Future<void> clear() async {}
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  testWidgets('شاشة الترحيب مدة التحميل فقط، ثم التطبيق فوراً',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = _SlowStore();
    final auth = AuthController(store: store);
    unawaited(auth.restore());
    await tester.pumpWidget(AccountHost(
      auth: auth,
      create: (auth, _) => AppController(auth: auth),
      child: const ObdScannerApp(),
    ));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('DriveScope'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.byType(SplashScreen), findsOneWidget,
        reason: 'لم يجهز بعد: لا شاشة فارغة');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget,
        reason: 'طال التحميل');

    store.answer.complete(null);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byType(AuthFlowScreen), findsOneWidget,
        reason: 'بعد 100 مللي ثانية من الجاهزية، لا 1500');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 20));
    auth.dispose();
  });

  testWidgets('اختيار المركبة متاح دون اتصال BLE', (tester) async {
    final controller = AppController();
    await tester.pumpWidget(AppScope(
      controller: controller,
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const MainShell(),
      ),
    ));
    final button = find.byTooltip('اختيار مركبة');
    await tester.ensureVisible(button);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('اختيار مركبة'), findsWidgets);
    expect(find.text('ابحث برقم الهيكل أو اسم المركبة'), findsOneWidget);
    expect(find.text('إضافة مركبة جديدة'), findsOneWidget);
    expect(find.text('الماركة'), findsNothing);
    await tester.tap(find.text('إضافة مركبة جديدة'));
    await tester.pump();
    expect(find.text('ابحث برقم الهيكل أو اسم المركبة'), findsNothing);
    expect(find.text('الماركة'), findsOneWidget);
    // النموذج أطول الآن (حقل العداد)، فيُوسَّط الزر حتى لا يقع تحت رأس
    // الورقة الثابت عند التمرير إلى الحافة العليا.
    await Scrollable.ensureVisible(
        tester.element(find.text('قراءة VIN من الجهاز')),
        alignment: 0.5);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('قراءة VIN من الجهاز'));
    await tester.pump();
    // بلا اتصال BLE: سبب محدد بدل "تعذرت القراءة" العامة (2026-12-06).
    expect(find.textContaining('غير متصل بجهاز التشخيص عبر البلوتوث'),
        findsOneWidget);
    expect(find.byType(TextField), findsWidgets);
    await tester.ensureVisible(find.byTooltip('العودة'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('العودة'));
    await tester.pump();
    expect(find.text('ابحث برقم الهيكل أو اسم المركبة'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('شريط التنقل يحتوي تبويبات الرئيسية والأعطال والسجل والإعدادات',
      (WidgetTester tester) async {
    final controller = AppController();
    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const MainShell(),
        ),
      ),
    );
    await tester.pump();

    // تسميات شريط التنقل نفسه (بطاقة «حالة المركبة» تحمل سطر «الأعطال»
    // أيضاً وصارت ظاهرة بعد تقليص الرئيسية).
    Finder navLabel(String text) => find.descendant(
        of: find.byType(NavigationBar), matching: find.text(text));
    expect(navLabel('الرئيسية'), findsOneWidget);
    expect(navLabel('وضع القيادة'), findsOneWidget);
    // «الأعطال» و«الصحة» داخل «الأدوات».
    expect(navLabel('الأعطال'), findsNothing);
    expect(navLabel('الصحة'), findsNothing);
    // AINavigationTab حلّ محل «السجل» في الشريط السفلي، والسجل انتقل إلى
    // شريط الرئيسية (HeaderHistoryButton).
    expect(navLabel('اسأل AI'), findsOneWidget);
    expect(navLabel('السجل'), findsNothing);
    expect(find.byKey(const ValueKey('header-history-button')), findsOneWidget);
    expect(navLabel('الإعدادات'), findsOneWidget);
    expect(find.text('مرحباً بك في DriveScope'), findsOneWidget);

    controller.dispose();
  });

  testWidgets('شاشة الأعطال من «الأدوات» تعرض الأعطال فقط، بلا أقسام أخرى',
      (WidgetTester tester) async {
    final controller = AppController();
    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const MainShell(),
        ),
      ),
    );

    // الانتقال إلى «الأعطال» من «الأدوات».
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('الأدوات')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('tool-grid-item:faults')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // الأعطال فقط: إطار التجميد والمسح والتقرير في «الفحص الشامل».
    expect(find.byType(FaultsScreen), findsOneWidget);
    expect(find.text('لم يُجرَ فحص بعد'), findsOneWidget);
    expect(find.text('فحص أكواد الأعطال الآن'), findsOneWidget);
    for (final gone in const [
      'إطار التجميد (Mode 02)',
      'مسح أكواد الأعطال (أمر DTCCLR)',
      'تقرير تشخيص PDF',
    ]) {
      expect(find.text(gone, skipOffstage: false), findsNothing, reason: gone);
    }

    controller.dispose();
  });

  testWidgets('منتقي الماركة: البحث الحي والاختيار من الورقة السفلية',
      (WidgetTester tester) async {
    // المنتقي مستقلاً بنفس الآلية (ورقة سفلية + بحث حي) التي يستخدمها
    // نموذج إضافة مركبة.
    String? make;
    int? year;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ListView(
              children: [
                VehiclePickerField(
                  label: 'ماركة السيارة',
                  hint: 'اضغط للاختيار والبحث',
                  value: make,
                  values: VehicleCatalog.makes,
                  onChanged: (value) => setState(() => make = value),
                ),
                VehiclePickerField(
                  label: 'الموديل',
                  hint: 'اختر موديلاً',
                  values: make == null
                      ? const <String>[]
                      : VehicleCatalog.modelsFor(make!),
                  enabled: make != null,
                  disabledHint: make == null ? 'اختر الماركة أولاً' : null,
                  onChanged: (_) {},
                ),
                VehicleYearPickerField(
                  label: 'سنة الصنع',
                  hint: 'اختر سنة الصنع',
                  value: year,
                  values: VehicleCatalog.years(),
                  enabled: make != null,
                  onChanged: (value) => setState(() => year = value),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // فتح منتقي الماركة من حقل القيمة (داخل نطاق الضغط).
    await tester.tap(find.text('اضغط للاختيار والبحث'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // الورقة مفتوحة: حقل البحث (بتلميحه الفريد) والقائمة كاملة.
    expect(find.text('ماركة السيارة'), findsWidgets);
    expect(find.text('ابحث…'), findsOneWidget);
    expect(find.text('Toyota'), findsOneWidget);
    expect(find.text('Nissan'), findsOneWidget);

    // البحث الحي: "toy" يُبقي Toyota ويزيل البقية (غير حساس للحالة).
    await tester.enterText(find.widgetWithText(TextField, 'ابحث…'), 'toy');
    await tester.pump();
    expect(find.text('Toyota'), findsOneWidget);
    expect(find.text('Nissan'), findsNothing);

    // إزالة البحث ثم الاختيار.
    await tester.enterText(find.widgetWithText(TextField, 'ابحث…'), '');
    await tester.pump();
    await tester.tap(find.text('Toyota'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // القيمة اختيرت: الحقل يعرضها والموديل صار متاحاً.
    expect(make, 'Toyota');
    expect(find.text('Toyota'), findsOneWidget);
    expect(find.text('اختر موديلاً'), findsOneWidget);

    // منتقي سنة الصنع: نفس الآلية مع بحث رقمي.
    await tester.tap(find.text('اختر سنة الصنع'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // البحث الرقمي: "201" يُبقي 2015 ويزيل 2026.
    await tester.enterText(find.widgetWithText(TextField, 'ابحث…'), '201');
    await tester.pump();
    expect(find.text('2015'), findsOneWidget);
    expect(find.text('2026'), findsNothing);

    // إزالة البحث ثم الاختيار — 2015 أسفل نافذة القائمة الكسولة،
    // فيُمرَّر حتى يظهر قبل الضغط عليه.
    await tester.enterText(find.widgetWithText(TextField, 'ابحث…'), '');
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('2015'),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('2015'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // السنة اختيرت: الحقل يعرضها.
    expect(year, 2015);
    expect(find.text('2015'), findsOneWidget);
  });
}
