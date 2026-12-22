// أدوات مشتركة لالتقاط فيديوهات حالات الميزات (الصحة، خط الأساس، المزامنة، الأعطال).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'journey_test.dart' as j;

/// فتح أداة من تبويب «الأدوات» بمفتاحها (`tool-grid-item:<id>`).
Future<void> openToolById(WidgetTester tester, String id, String p) async {
  await j.openTab(tester, 'الأدوات', '${p}to_tools');
  await j.settle(tester, 300);
  final tile = find.byKey(ValueKey('tool-grid-item:$id'));
  await j.scrollTo(tester, tile, '${p}scroll_tile', topMargin: 330);
  await shot(tester, '${p}tools');
  markRect(tester, tile, '${p}tile');
  await tapOn(tester, tile, note: id);
  await frames(tester, '${p}open', total: const Duration(milliseconds: 500));
  await j.settle(tester, 700);
}

/// تمرير القائمة الكسولة حتى يُبنى النص ثم وضعه على بعد [top] من أعلى المحتوى.
Future<bool> scrollToText(WidgetTester tester, String text, String name, {double top = 140, bool contains = false}) async {
  final f = contains ? find.textContaining(text) : find.text(text);
  for (var k = 0; f.evaluate().isEmpty && k < 30; k++) {
    await scrollFrames(tester, '${name}_seek$k', 520, duration: const Duration(milliseconds: 500));
  }
  if (f.evaluate().isEmpty) {
    // ignore: avoid_print
    print('!! not found: $text');
    return false;
  }
  await j.scrollTo(tester, f, name, topMargin: top);
  await j.settle(tester, 300);
  return true;
}

/// العودة لأعلى الشاشة الحالية بالمسافة المتبقية بالضبط، دون سحب زائد عند
/// القمة (السحب الزائد يشغّل «اسحب للتحديث» فيبدأ قراءة أو جلباً جديداً).
Future<void> toTop(WidgetTester tester, String name) async {
  final scrollables = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);
  if (scrollables.evaluate().isEmpty) return;
  final state = tester.state<ScrollableState>(scrollables.last);
  final px = state.position.pixels - state.position.minScrollExtent;
  if (px < 4) return;
  await scrollFrames(tester, name, -(px - 2), duration: Duration(milliseconds: (400 + px * 0.2).clamp(400, 900).round()));
  await j.settle(tester, 300);
}

/// نقرة على نص (أو نص يحتويه) مع تسجيل إطارات الانتقال.
Future<void> tapText(WidgetTester tester, String text, String name, {bool contains = false, int ms = 450, bool scroll = true}) async {
  final f = contains ? find.textContaining(text) : find.text(text);
  await tapOn(tester, f.last, note: text, scroll: scroll);
  await frames(tester, name, total: Duration(milliseconds: ms));
  await j.settle(tester, 300);
}

void mark(WidgetTester tester, String text, String label, {bool contains = false}) {
  final f = contains ? find.textContaining(text) : find.text(text);
  if (f.evaluate().isNotEmpty) markRect(tester, f.first, label);
}
