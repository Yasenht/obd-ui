// فيديو «حالات الفحص الشامل»: كل حالة يمكن أن تظهر في شاشة الفحص الشامل،
// مصوّرة من التطبيق الحقيقي مع الجهاز والمركبة الافتراضيين (demo_world.dart).
// كل حالة فصل مستقل (ch21…ch30):
//
//   CAPTURE_OUT=out_scan flutter test video_production/capture/scan_states_test.dart --plain-name ch22
//
// المخرجات: video_production/out_scan/shots/*.png و manifest_ch2x.json

import 'package:drive_scope/screens/diagnostic_scanner_screen.dart';
import 'package:drive_scope/screens/home_widgets/home_quick_tools.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'harness.dart';
import 'journey_test.dart' as j;

const _otherVin = '1HGCM82633A004352';

/// فتح الفحص الشامل من بطاقة الأدوات السريعة في الرئيسية، أو مباشرة إن لم
/// تظهر البطاقة (مثلاً بلا مركبة).
Future<void> openScanner(WidgetTester tester, String p) async {
  final tool = find.descendant(of: find.byType(HomeQuickToolsSection), matching: find.text('الفحص الشامل'));
  var found = true;
  try {
    await j.scrollTo(tester, tool, '${p}scroll_tool', topMargin: 330);
  } on StateError {
    found = false;
  }
  if (found) {
    await shot(tester, '${p}home');
    markRect(tester, tool.first, 'scan_tool');
    await tapOn(tester, tool.first, note: 'full scan');
  } else {
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const DiagnosticScannerScreen()));
  }
  await frames(tester, '${p}to_scanner', total: const Duration(milliseconds: 500));
  await j.settle(tester, 600);
  await shot(tester, '${p}scanner');
}

/// تشغيل الفحص وتسجيل إطاراته (10 إطارات/ث) حتى تظهر النتيجة.
Future<void> runScan(WidgetTester tester, j.Demo d, String p, {int delayMs = 220, int max = 170}) async {
  d.ble.scanDelay = Duration(milliseconds: delayMs);
  final start = find.text('بدء الفحص الشامل');
  await j.scrollTo(tester, start, '${p}scroll_start', topMargin: 420);
  markRect(tester, start, '${p}start');
  await tapOn(tester, start, note: 'start scan');
  final files = <String>[];
  for (var i = 0; i < max; i++) {
    final f = '${p}scan_${i.toString().padLeft(3, '0')}';
    await shot(tester, f, logEntry: false);
    files.add('shots/$f.png');
    await tester.pump(const Duration(milliseconds: 100));
    if (!d.c.comprehensiveScanning) break;
  }
  currentLog?.add({'type': 'frames', 'name': '${p}scan', 'fps': 10, 'files': files});
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
  await j.settle(tester, 900);
}

Future<void> scrollToTitle(WidgetTester tester, String text, String name, {double top = 140}) async {
  // القائمة كسولة: نمرّر حتى يُبنى العنوان (قد تكون النتيجة طويلة جداً).
  final f = find.text(text);
  for (var k = 0; f.evaluate().isEmpty && k < 30; k++) {
    await scrollFrames(tester, '${name}_seek$k', 520, duration: const Duration(milliseconds: 500));
  }
  if (f.evaluate().isEmpty) {
    // ignore: avoid_print
    print('!! not found: $text');
    return;
  }
  await j.scrollTo(tester, f, name, topMargin: top);
  await j.settle(tester, 300);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await loadAppFonts();
  });

  // 1) الوصول للشاشة، والحالة الجاهزة قبل أي فحص.
  testWidgets('ch21 entry and ready', (tester) async {
    final d = await j.boot(tester, 'ch21');
    await j.step('open', () => openScanner(tester, 'c21_'));
    await j.step('ready', () async {
      markRect(tester, find.text('بدء الفحص الشامل'), 'c21_start');
      markRect(tester, find.byType(SwitchListTile), 'c21_uds');
      await scrollToTitle(tester, 'لم يُجرَ فحص شامل بعد', 'c21_scroll_empty', top: 420);
      await shot(tester, 'c21_empty');
      markRect(tester, find.text('لم يُجرَ فحص شامل بعد'), 'c21_empty_card');
    });
    await j.finish(tester, d);
  });

  // 2) غير متصل بالجهاز.
  testWidgets('ch22 disconnected', (tester) async {
    final d = await j.boot(tester, 'ch22', connected: false);
    await j.step('open', () => openScanner(tester, 'c22_'));
    await j.step('reason', () async {
      markRect(tester, find.text('جهاز التشخيص غير متصل'), 'c22_card');
      await scrollToTitle(tester, 'اتصل بجهاز التشخيص أولاً.', 'c22_scroll_reason', top: 520);
      await shot(tester, 'c22_reason');
      markRect(tester, find.text('اتصل بجهاز التشخيص أولاً.'), 'c22_reason_rect');
    });
    await j.finish(tester, d);
  });

  // 3) متصل بلا مركبة مسجّلة.
  testWidgets('ch23 no vehicle', (tester) async {
    final d = await j.boot(tester, 'ch23', vehicle: false);
    await j.step('open', () => openScanner(tester, 'c23_'));
    await j.step('reason', () async {
      markRect(tester, find.text('لا توجد مركبة مسجّلة').last, 'c23_card');
      await scrollToTitle(tester, 'بدء الفحص الشامل', 'c23_scroll_reason', top: 520);
      await shot(tester, 'c23_reason');
    });
    await j.finish(tester, d);
  });

  // 4) فحص مكتمل مع أعطال: التقدّم، اللافتة الحرجة، أقسام النتيجة، الإجراءات.
  testWidgets('ch24 complete with faults', (tester) async {
    final d = await j.boot(tester, 'ch24', dtcs: true);
    await j.step('open', () => openScanner(tester, 'c24_'));
    await j.step('scan', () async {
      await runScan(tester, d, 'c24_', delayMs: 260);
      await shot(tester, 'c24_result');
    });
    await j.step('banner', () async {
      final ack = find.text('تم الاطلاع');
      if (ack.evaluate().isNotEmpty) {
        await j.settle(tester, 1200);
        await shot(tester, 'c24_banner');
        await tapOn(tester, ack.first, note: 'acknowledge', scroll: false);
        await frames(tester, 'c24_ack', total: const Duration(milliseconds: 450));
        await j.settle(tester, 1200);
      }
      await j.dismissSnack(tester);
      await shot(tester, 'c24_result_clean');
    });
    await j.step('sections', () async {
      for (final (k, t) in [
        (0, 'مصباح العطل (MIL) والجاهزية'),
        (1, 'حالة الأنظمة'),
        (2, 'الأعطال حسب النظام'),
        (3, 'إطارات التجميد (Mode 02)'),
        (4, 'نتائج اختبارات المراقبة (Mode 06)'),
        (5, 'وحدات التحكم المستجيبة (ECU)'),
        (6, 'سجل خطوات الفحص'),
        (7, 'الإجراءات'),
      ]) {
        await scrollToTitle(tester, t, 'c24_to_sec_$k');
        await shot(tester, 'c24_sec_$k');
      }
      await scrollToTitle(tester, 'تصدير تقرير PDF', 'c24_to_sec_8');
      await shot(tester, 'c24_sec_8');
    });
    await j.step('clear dialogs', () async {
      final clr = find.text('مسح الأكواد');
      await j.scrollTo(tester, clr, 'c24_scroll_clear', topMargin: 520);
      await shot(tester, 'c24_clear_btn');
      await tapOn(tester, clr.last, note: 'clear codes');
      await frames(tester, 'c24_dlg1_open', total: const Duration(milliseconds: 400));
      await j.settle(tester, 300);
      await shot(tester, 'c24_dlg1');
      await tapOn(tester, find.text('متابعة').last, note: 'continue', scroll: false);
      await frames(tester, 'c24_dlg2_open', total: const Duration(milliseconds: 400));
      await j.settle(tester, 300);
      await shot(tester, 'c24_dlg2');
      await tapOn(tester, find.byType(CheckboxListTile).last, note: 'acknowledge', scroll: false);
      await frames(tester, 'c24_dlg2_check', total: const Duration(milliseconds: 300));
      await shot(tester, 'c24_dlg2_checked');
      await tapOn(tester, find.text('إلغاء').last, note: 'cancel', scroll: false);
      await frames(tester, 'c24_dlg_cancel', total: const Duration(milliseconds: 450));
      await j.settle(tester, 300);
    });
    await j.finish(tester, d);
  });

  // 5) فحص مكتمل لمركبة سليمة، مع خيار UDS المحسّن.
  testWidgets('ch25 complete healthy with UDS', (tester) async {
    final d = await j.boot(tester, 'ch25', dtcs: false);
    await j.step('open', () => openScanner(tester, 'c25_'));
    await j.step('uds', () async {
      final sw = find.byType(SwitchListTile);
      await tapOn(tester, sw.first, note: 'uds');
      await frames(tester, 'c25_uds_on', total: const Duration(milliseconds: 400));
      await shot(tester, 'c25_uds');
      markRect(tester, sw.first, 'c25_uds_rect');
    });
    await j.step('scan', () async {
      await runScan(tester, d, 'c25_', delayMs: 140);
      await shot(tester, 'c25_result');
      await j.dismissSnack(tester);
      await shot(tester, 'c25_result_clean');
      markRect(tester, find.textContaining('نتيجة الفحص'), 'c25_header');
      await scrollToTitle(tester, 'حالة الأنظمة', 'c25_to_systems');
      await shot(tester, 'c25_systems');
      await scrollToTitle(tester, 'الأعطال حسب النظام', 'c25_to_faults');
      await shot(tester, 'c25_faults');
    });
    await j.finish(tester, d);
  });

  // 6) مغادرة الشاشة أثناء الفحص، ثم إلغاء الفحص.
  testWidgets('ch26 leave and cancel', (tester) async {
    final d = await j.boot(tester, 'ch26', dtcs: false);
    await j.step('open', () => openScanner(tester, 'c26_'));
    await j.step('start', () async {
      d.ble.scanDelay = const Duration(milliseconds: 700);
      final start = find.text('بدء الفحص الشامل');
      await j.scrollTo(tester, start, 'c26_scroll_start', topMargin: 420);
      await tapOn(tester, start, note: 'start scan');
      await frames(tester, 'c26_running', total: const Duration(milliseconds: 1800), fps: 10);
      await shot(tester, 'c26_scanning');
      markRect(tester, find.text('إلغاء الفحص'), 'c26_cancel_btn');
    });
    await j.step('leave dialog', () async {
      await j.goBack(tester, 'c26_dialog_open');
      await j.settle(tester, 300);
      await shot(tester, 'c26_dialog');
      await tapOn(tester, find.text('البقاء').last, note: 'stay', scroll: false);
      await frames(tester, 'c26_stay', total: const Duration(milliseconds: 400));
      await shot(tester, 'c26_after_stay');
    });
    await j.step('cancel', () async {
      await tapOn(tester, find.text('إلغاء الفحص'), note: 'cancel scan');
      await frames(tester, 'c26_cancelling_anim', total: const Duration(milliseconds: 300));
      await shot(tester, 'c26_cancelling');
      for (var i = 0; i < 300 && d.c.comprehensiveScanning; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await j.settle(tester, 900);
      // الإلغاء المبكر ينتهي بنتيجة «أُلغي الفحص» (أُصلح خلل midReply! في
      // diagnostic_scan_service.dart يوم 19 ديسمبر 2026).
      await shot(tester, 'c26_cancelled');
      await j.dismissSnack(tester);
      await scrollToTitle(tester, 'أُلغي الفحص', 'c26_to_notice', top: 330);
      await shot(tester, 'c26_cancel_notice');
      markRect(tester, find.text('أُلغي الفحص'), 'c26_notice');
    });
    await j.finish(tester, d);
  });

  // 7) فحص جزئي: خطوة الأكواد المعلّقة لم ترد.
  testWidgets('ch27 partial', (tester) async {
    final d = await j.boot(tester, 'ch27');
    d.ble.overrides['OBDH 07'] = 'ERR:TIMEOUT';
    await j.step('open', () => openScanner(tester, 'c27_'));
    await j.step('scan', () async {
      await runScan(tester, d, 'c27_', delayMs: 140);
      await shot(tester, 'c27_result');
      await j.dismissSnack(tester);
      await j.ackCritical(tester, d);
      await scrollToTitle(tester, 'فحص جزئي', 'c27_to_notice', top: 330);
      await shot(tester, 'c27_notice');
      await scrollToTitle(tester, 'سجل خطوات الفحص', 'c27_to_steps');
      await shot(tester, 'c27_steps');
    });
    await j.finish(tester, d);
  });

  // 8) فشل الفحص: الجهاز متصل بالهاتف لكن المركبة لا ترد (المفتاح مطفأ).
  testWidgets('ch28 failed', (tester) async {
    final d = await j.boot(tester, 'ch28');
    d.ble.obdLinkDown = true;
    await j.step('open', () => openScanner(tester, 'c28_'));
    await j.step('scan', () async {
      await runScan(tester, d, 'c28_', delayMs: 300);
      await shot(tester, 'c28_result');
      await j.dismissSnack(tester);
      await scrollToTitle(tester, 'فشل الفحص', 'c28_to_notice', top: 330);
      await shot(tester, 'c28_notice');
    });
    await j.finish(tester, d);
  });

  // 9) رقم الهيكل المقروء لا يطابق المركبة المختارة.
  testWidgets('ch29 vin mismatch', (tester) async {
    final d = await j.boot(tester, 'ch29', dtcs: false);
    d.ble.overrides['VIN'] = _otherVin;
    d.ble.overrides['OBD 0902'] = 'VIN=$_otherVin';
    await j.step('open', () => openScanner(tester, 'c29_'));
    await j.step('scan', () async {
      await runScan(tester, d, 'c29_', delayMs: 120);
      await j.dismissSnack(tester);
      await j.settle(tester, 400);
      await scrollToTitle(tester, 'الفحص الشامل', 'c29_top', top: 0);
      await scrollFrames(tester, 'c29_scroll_top', -3000, duration: const Duration(milliseconds: 500));
      await shot(tester, 'c29_mismatch');
      await scrollToTitle(tester, 'رقم الهيكل المقروء لا يطابق المركبة المختارة.', 'c29_to_reason', top: 520);
      await shot(tester, 'c29_reason');
    });
    await j.finish(tester, d);
  });

  // 10) نتيجة سابقة: إعادة الفحص فوقها، ثم انقطاع الجهاز بعدها.
  testWidgets('ch30 previous result', (tester) async {
    final d = await j.boot(tester, 'ch30', scanned: true);
    await j.step('open', () => openScanner(tester, 'c30_'));
    await j.step('rescan', () async {
      d.ble.scanDelay = const Duration(milliseconds: 500);
      final start = find.text('بدء الفحص الشامل');
      await tapOn(tester, start, note: 'start scan');
      await frames(tester, 'c30_running', total: const Duration(milliseconds: 1500), fps: 10);
      await shot(tester, 'c30_rescanning');
      markRect(tester, find.textContaining('النتائج أدناه من الفحص السابق'), 'c30_prev_notice');
      for (var i = 0; i < 400 && d.c.comprehensiveScanning; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await j.settle(tester, 900);
      await j.dismissSnack(tester);
      await j.ackCritical(tester, d);
    });
    await j.step('disconnect', () async {
      await d.ble.disconnect();
      await j.settle(tester, 1200);
      await scrollFrames(tester, 'c30_scroll_top', -3000, duration: const Duration(milliseconds: 500));
      await j.settle(tester, 300);
      await shot(tester, 'c30_disconnected');
      markRect(tester, find.text('جهاز التشخيص غير متصل'), 'c30_disc_card');
    });
    await j.finish(tester, d);
  });

  // 6ب) إلغاء متأخر (بعد خطوة Mode 06): نتيجة «أُلغي الفحص» كما صُمّمت.
  testWidgets('ch31 cancel late', (tester) async {
    final d = await j.boot(tester, 'ch31', dtcs: false);
    await j.step('open', () => openScanner(tester, 'c31_'));
    await j.step('cancel late', () async {
      d.ble.scanDelay = const Duration(milliseconds: 60);
      d.ble.mode01Delay = const Duration(milliseconds: 500);
      final start = find.text('بدء الفحص الشامل');
      await j.scrollTo(tester, start, 'c31_scroll_start', topMargin: 420);
      await tapOn(tester, start, note: 'start scan');
      for (var i = 0; i < 600 && (d.c.scanProgress?.step ?? 0) < 14; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await j.settle(tester, 300);
      await shot(tester, 'c31_late');
      await tapOn(tester, find.text('إلغاء الفحص'), note: 'cancel scan');
      await frames(tester, 'c31_cancelling_anim', total: const Duration(milliseconds: 300));
      await shot(tester, 'c31_cancelling');
      for (var i = 0; i < 300 && d.c.comprehensiveScanning; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      d.ble.mode01Delay = Duration.zero;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await j.settle(tester, 900);
      await shot(tester, 'c31_cancelled');
      await j.dismissSnack(tester);
      await scrollToTitle(tester, 'أُلغي الفحص', 'c31_to_notice', top: 330);
      await shot(tester, 'c31_cancel_notice');
      markRect(tester, find.text('أُلغي الفحص'), 'c31_notice');
    });
    await j.finish(tester, d);
  });
}
