// أداء: ما لم يتغير لا يُنسخ ولا يُحلَّل ولا يُرسم من جديد.
import 'package:drive_scope/models/live_value.dart';
import 'package:drive_scope/widgets/assistant_markdown.dart';
import 'package:drive_scope/widgets/health_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('رد سابق لا يُعاد بناؤه مع كل جزء جديد، ويتبع نصه والمظهر',
      (tester) async {
    late StateSetter set;
    var streaming = 'أول';
    var old = '**ثابت**';
    var brightness = Brightness.light;
    await tester.pumpWidget(StatefulBuilder(builder: (context, setState) {
      set = setState;
      return MaterialApp(
        theme: ThemeData(brightness: brightness),
        themeAnimationDuration: Duration.zero,
        home: Column(children: [
          AssistantMarkdown(old, key: const Key('old')),
          AssistantMarkdown(streaming, key: const Key('new')),
        ]),
      );
    }));
    Widget content(String key) {
      late Widget child;
      tester
          .element(find.byKey(Key(key)))
          .visitChildren((element) => child = element.widget);
      return child;
    }

    final before = content('old');
    set(() => streaming = 'أول ثانٍ');
    await tester.pump();
    expect(content('old'), same(before));
    expect(find.textContaining('أول ثانٍ', findRichText: true), findsOneWidget);

    set(() => old = 'نص آخر');
    await tester.pump();
    expect(find.textContaining('نص آخر', findRichText: true), findsOneWidget);

    final light = content('old');
    set(() => brightness = Brightness.dark);
    await tester.pumpAndSettle();
    expect(content('old'), isNot(same(light)));
  });

  testWidgets('المخطط لا يُرسم من جديد بلا قراءة جديدة', (tester) async {
    final value = LiveValue(
        key: 'rpm', label: 'x', unit: '', value: 1, at: DateTime(2026));
    value.update(2, DateTime(2026, 1, 1, 0, 0, 2));
    Future<CustomPainter> pump() async {
      await tester.pumpWidget(MaterialApp(
          home: SensorSparkline(values: value.chartValues, height: 40)));
      return tester
          .widget<CustomPaint>(find.descendant(
              of: find.byType(SensorSparkline),
              matching: find.byType(CustomPaint)))
          .painter!;
    }

    final first = await pump();
    final same = await pump();
    expect(same.shouldRepaint(first), isFalse);
    value.update(3, DateTime(2026, 1, 1, 0, 0, 4));
    expect(value.chartValues, [1, 2, 3]);
    expect((await pump()).shouldRepaint(same), isTrue);
  });
}
