import 'dart:io';

import 'package:drive_scope/theme/app_colors.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// DS-33: التباين وأهداف اللمس. القواعد من DESIGN_SYSTEM.md.
void main() {
  final sources = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') && !f.path.contains('lib/theme/'))
      .toList();

  int lineOf(String text, int offset) =>
      '\n'.allMatches(text.substring(0, offset)).length + 1;

  /// اسم المُنشئ الذي يستقبل القيمة مباشرة.
  String receiver(String text, int offset) {
    var depth = 0;
    for (var i = offset - 1; i >= 0; i--) {
      final c = text[i];
      if (')]}'.contains(c)) depth++;
      if ('([{'.contains(c) && depth-- == 0) {
        return RegExp(r'[\w.]+$').stringMatch(text.substring(0, i)) ?? c;
      }
    }
    return '';
  }

  test('الألوان الدلالية تُؤخذ من لوحة الوضع الحالي', () {
    // هذه المكوّنات تحوّل اللون بنفسها عبر palette.readable.
    const selfCorrecting = {
      'DiagNotice',
      'DiagTag',
      'DiagInfoRow',
      'DiagCard',
      'MetricTile',
      '_ReadinessGroup',
      'countColor',
    };
    final raw = RegExp(
        r'AppColors\.(error|success|warning|info|maintenance|accent|secondary)\b');
    final found = <String>[];
    for (final file in sources) {
      final text = file.readAsStringSync();
      for (final match in raw.allMatches(text)) {
        if (!selfCorrecting.contains(receiver(text, match.start))) {
          found.add('${file.path}:${lineOf(text, match.start)}');
        }
      }
    }
    expect(found, isEmpty, reason: 'استخدم Palette.of(context) بدل AppColors');
  });

  test('لا أزرار بارتفاع ثابت أقل من 48', () {
    final fixed = RegExp(
        r'SizedBox\(\s*(?:width: *[\w.]+,\s*)?height: *(?:[123]\d|4[0-7]),\s*'
        r'(?:width: *[\w.]+,\s*)?child:\s*\w*Button\b');
    final compact = RegExp(r'visualDensity: VisualDensity\.compact');
    expect([
      for (final file in sources)
        for (final pattern in [fixed, compact])
          for (final match in pattern.allMatches(file.readAsStringSync()))
            '${file.path}:${lineOf(file.readAsStringSync(), match.start)}',
    ], isEmpty);
  });

  for (final dark in [false, true]) {
    final palette = dark ? Palette.dark : Palette.light;
    test('تباين النص فوق لون الحذف ${dark ? 'داكن' : 'فاتح'}', () {
      expect(ThemeColorMath.contrast(palette.onError, palette.error),
          greaterThanOrEqualTo(4.5));
    });

    testWidgets('نافذة الحذف: تباين ولمس ${dark ? 'داكن' : 'فاتح'}',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => confirmAction(context,
                title: 'Delete trip?',
                message: 'This cannot be undone.',
                confirmLabel: 'Delete',
                destructive: true),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      semantics.dispose();
    });
  }

  testWidgets('الزر يكبر مع خط الهاتف ولا يقص نصه', (tester) async {
    Future<double> height(double scale) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Center(
            child: SizedBox(
              width: 200,
              child: ElevatedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.search),
                label: const Text('فحص أكواد الأعطال الآن'),
              ),
            ),
          ),
        ),
      ));
      return tester.getSize(find.byType(ElevatedButton)).height;
    }

    expect(await height(1), greaterThanOrEqualTo(AppSizes.minTouchTarget));
    expect(await height(2), greaterThan(AppSizes.minTouchTarget));
    expect(tester.takeException(), isNull);
  });
}
