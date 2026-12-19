import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  testWidgets('تبويب الصحة يفتح لوحة صحة المركبة بحالة بيانات غير كافية',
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

    await tester.tap(find.descendant(
        of: find.byType(NavigationBar), matching: find.text('الأدوات')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('tool-grid-item:health')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('صحة المركبة'), findsOneWidget);
    expect(find.text('لا يوجد تقييم صحي بعد'), findsOneWidget);
    expect(find.text('تحميل سجل الصحة'), findsOneWidget);

    controller.dispose();
  });
}
