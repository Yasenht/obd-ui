// فيديو «حالات الأعطال»: كل حالة في شاشة «أعطال السيارة» وتفاصيل العطل.
//   CAPTURE_OUT=out_faults flutter test video_production/capture/faults_states_test.dart --plain-name ch71

import 'package:drive_scope/services/dtc_analysis_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'feature_helpers.dart';
import 'harness.dart';
import 'journey_test.dart' as j;

Future<void> openFaults(WidgetTester tester, String p) async {
  await openToolById(tester, 'faults', p);
  await shot(tester, '${p}screen');
}

/// قراءة الأكواد بالزر وتسجيل إطارات القراءة حتى ينتهي الانشغال.
Future<void> readCodes(WidgetTester tester, j.Demo d, String p, {int delayMs = 300}) async {
  d.ble.scanDelay = Duration(milliseconds: delayMs);
  final btn = find.text('فحص أكواد الأعطال الآن');
  if (btn.evaluate().isNotEmpty) {
    await tapOn(tester, btn.first, note: 'read codes');
  } else {
    await tapOn(tester, find.byTooltip('فحص جديد').first, note: 'read codes', scroll: false);
  }
  await frames(tester, '${p}reading', total: const Duration(milliseconds: 700), fps: 10);
  await shot(tester, '${p}busy');
  for (var i = 0; i < 300 && d.c.busy; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
  await j.settle(tester, 600);
}

Future<void> waitAnalysis(WidgetTester tester, j.Demo d) async {
  for (var i = 0; i < 200 && d.c.dtcAnalysisLoading; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await j.settle(tester, 900);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await loadAppFonts();
  });

  // لم تُقرأ الأكواد بعد (متصل).
  testWidgets('ch71 never read', (tester) async {
    final d = await j.boot(tester, 'ch71', dtcs: false);
    await j.step('open', () => openFaults(tester, 'c71_'));
    mark(tester, 'لم يُجرَ فحص بعد', 'c71_empty');
    mark(tester, 'فحص أكواد الأعطال الآن', 'c71_btn');
    await j.finish(tester, d);
  });

  // غير متصل بالجهاز: الزر معطّل.
  testWidgets('ch72 disconnected', (tester) async {
    final d = await j.boot(tester, 'ch72', connected: false, dtcs: false);
    await j.step('open', () => openFaults(tester, 'c72_'));
    mark(tester, 'فحص أكواد الأعطال الآن', 'c72_btn');
    await j.finish(tester, d);
  });

  // قراءة جارية ثم لا أعطال.
  testWidgets('ch73 reading then healthy', (tester) async {
    final d = await j.boot(tester, 'ch73', dtcs: false);
    d.c.dtcAnalysisDelay = const Duration(seconds: 3);
    await j.step('open', () => openFaults(tester, 'c73_'));
    await j.step('read', () async {
      await readCodes(tester, d, 'c73_', delayMs: 700);
      await shot(tester, 'c73_healthy_pending');
      await waitAnalysis(tester, d);
      await j.dismissSnack(tester);
      await shot(tester, 'c73_healthy');
      mark(tester, 'لا يمكن اعتبار ذلك ضماناً دائماً', 'c73_note', contains: true);
    });
    await j.finish(tester, d);
  });

  // أعطال موجودة: إرشاد مبدئي ثم التحليل، اللافتة الحرجة، الأعطال المرتبطة، البطاقات.
  testWidgets('ch74 faults found', (tester) async {
    final d = await j.boot(tester, 'ch74', dtcs: true);
    d.c.dtcAnalysisDelay = const Duration(seconds: 6);
    await j.step('open', () => openFaults(tester, 'c74_'));
    await j.step('read', () async {
      await readCodes(tester, d, 'c74_');
      await j.dismissSnack(tester);
      await shot(tester, 'c74_pending');
      mark(tester, 'جارٍ تحليل', 'c74_pending_bar', contains: true);
      await waitAnalysis(tester, d);
      await shot(tester, 'c74_banner');
      final ack = find.text('تم الاطلاع');
      if (ack.evaluate().isNotEmpty) {
        await tapOn(tester, ack.first, note: 'acknowledge', scroll: false);
        await frames(tester, 'c74_ack', total: const Duration(milliseconds: 450));
        await j.settle(tester, 900);
      }
      await j.ackCritical(tester, d);
      await j.dismissSnack(tester);
      await toTop(tester, 'c74_top');
      await shot(tester, 'c74_done');
      mark(tester, 'تم اكتشاف أعطال', 'c74_header');
    });
    await j.step('related', () async {
      if (await scrollToText(tester, 'قد تكون أعطالاً مرتبطة', 'c74_to_related', top: 120)) {
        await shot(tester, 'c74_related');
        mark(tester, 'قد تكون أعطالاً مرتبطة', 'c74_related_rect');
      }
    });
    await j.step('cards', () async {
      for (var k = 0; k < 4; k++) {
        await scrollFrames(tester, 'c74_cards_scroll_$k', 560, duration: const Duration(milliseconds: 1000));
        await j.settle(tester, 200);
        await shot(tester, 'c74_cards_$k');
      }
      if (await scrollToText(tester, 'اسأل AI', 'c74_to_ai', top: 420)) {
        await shot(tester, 'c74_ai');
      }
    });
    await j.finish(tester, d);
  });

  // تفاصيل عطل واحد.
  testWidgets('ch75 fault details', (tester) async {
    final d = await j.boot(tester, 'ch75', scanned: true);
    await j.step('open', () => openFaults(tester, 'c75_'));
    await j.step('details', () async {
      final title = find.text('خلل في احتراق الأسطوانة الأولى');
      await j.scrollTo(tester, title, 'c75_to_card', topMargin: 250);
      await shot(tester, 'c75_card');
      markRect(tester, title.first, 'c75_card_rect');
      await tapOn(tester, title.first, note: 'P0301');
      await frames(tester, 'c75_to_details', total: const Duration(milliseconds: 500));
      await j.settle(tester, 800);
      await shot(tester, 'c75_details');
      for (final (k, t) in [
        (0, 'ماذا يعني هذا العطل؟'),
        (1, 'الأسباب المحتملة'),
        (2, 'خطوات التشخيص المقترحة'),
      ]) {
        if (await scrollToText(tester, t, 'c75_to_sec_$k', contains: true)) await shot(tester, 'c75_sec_$k');
      }
      if (await scrollToText(tester, 'التفاصيل التقنية', 'c75_to_tech', top: 200)) {
        await tapText(tester, 'التفاصيل التقنية', 'c75_tech_open', ms: 500, scroll: false);
        await shot(tester, 'c75_tech');
        await scrollFrames(tester, 'c75_tech_scroll', 420, duration: const Duration(milliseconds: 900));
        await shot(tester, 'c75_tech2');
      }
    });
    await j.finish(tester, d);
  });

  // التحليل الذكي غير متاح، ثم إعادة المحاولة.
  testWidgets('ch76 analysis unavailable', (tester) async {
    final d = await j.boot(tester, 'ch76', dtcs: true);
    d.c.dtcService.failure = const DtcAnalysisException(
      'تعذر الاتصال بخدمة تحليل الأكواد. تحقق من الإنترنت وأعد المحاولة.',
      kind: DtcAnalysisErrorKind.network,
    );
    await j.step('open', () => openFaults(tester, 'c76_'));
    await j.step('read', () async {
      await readCodes(tester, d, 'c76_');
      await waitAnalysis(tester, d);
      await j.dismissSnack(tester);
      await toTop(tester, 'c76_top');
      await shot(tester, 'c76_failed');
      mark(tester, 'التحليل الذكي غير متاح مؤقتاً', 'c76_banner', contains: true);
    });
    await j.step('retry', () async {
      d.c.dtcService.failure = null;
      final retry = find.text('إعادة المحاولة');
      if (retry.evaluate().isNotEmpty) {
        await tapOn(tester, retry.first, note: 'retry', scroll: false);
        await frames(tester, 'c76_retry', total: const Duration(milliseconds: 500));
        await waitAnalysis(tester, d);
        await j.ackCritical(tester, d);
        await j.dismissSnack(tester);
        await shot(tester, 'c76_recovered');
      }
    });
    await j.finish(tester, d);
  });

  // فشل القراءة: الجهاز متصل والمركبة لا ترد.
  testWidgets('ch77 read failed', (tester) async {
    final d = await j.boot(tester, 'ch77', dtcs: true);
    d.ble.overrides['OBDH 03'] = 'ERR:NO_OBD';
    await j.step('open', () => openFaults(tester, 'c77_'));
    await j.step('read', () async {
      await readCodes(tester, d, 'c77_');
      await j.dismissSnack(tester);
      await toTop(tester, 'c77_top');
      await shot(tester, 'c77_error');
      mark(tester, 'قراءة أكواد الأعطال', 'c77_banner', contains: true);
    });
    await j.finish(tester, d);
  });

  // نتيجة محفوظة بعد انقطاع الجهاز.
  testWidgets('ch78 stale after disconnect', (tester) async {
    final d = await j.boot(tester, 'ch78', scanned: true);
    await j.step('open', () => openFaults(tester, 'c78_'));
    await j.step('disconnect', () async {
      await d.ble.disconnect();
      await j.settle(tester, 1500);
      await j.dismissSnack(tester);
      await toTop(tester, 'c78_top');
      if (find.text('نتيجة آخر قراءة محفوظة').evaluate().isEmpty) {
        await scrollToText(tester, 'نتيجة آخر قراءة محفوظة', 'c78_to_notice', top: 200);
      }
      await shot(tester, 'c78_stale');
      mark(tester, 'نتيجة آخر قراءة محفوظة', 'c78_notice');
    });
    await j.finish(tester, d);
  });

  // كود خاص بالصانع بلا معلومات.
  testWidgets('ch79 manufacturer code', (tester) async {
    final d = await j.boot(tester, 'ch79', dtcs: false);
    d.ble.overrides['OBDH 07'] = '7E8 04 47 01 12 34\n7E9 02 47 00\n7EA 02 47 00';
    await j.step('open', () => openFaults(tester, 'c79_'));
    await j.step('read', () async {
      await readCodes(tester, d, 'c79_');
      await waitAnalysis(tester, d);
      await j.dismissSnack(tester);
      await toTop(tester, 'c79_top');
      if (await scrollToText(tester, 'P1234', 'c79_to_card', top: 200)) {
        await shot(tester, 'c79_card');
        mark(tester, 'خاص بالصانع', 'c79_tag');
      }
    });
    await j.finish(tester, d);
  });

  // مسح الأكواد من «الفحص الشامل» بنجاح، ثم الأعطال فارغة.
  testWidgets('ch80 clear codes', (tester) async {
    final d = await j.boot(tester, 'ch80', scanned: true);
    d.ble.overrides['DTCCLR'] = 'OK';
    await j.step('open scanner', () async {
      await openToolById(tester, 'comprehensive_scan', 'c80_');
      await shot(tester, 'c80_scanner');
    });
    await j.step('clear', () async {
      if (!await scrollToText(tester, 'مسح الأكواد', 'c80_scroll_clear', top: 520)) return;
      await shot(tester, 'c80_clear_btn');
      await tapText(tester, 'مسح الأكواد', 'c80_dlg1_open', scroll: false);
      await shot(tester, 'c80_dlg1');
      await tapText(tester, 'متابعة', 'c80_dlg2_open', scroll: false);
      await tapOn(tester, find.byType(CheckboxListTile).last, note: 'acknowledge', scroll: false);
      await frames(tester, 'c80_check', total: const Duration(milliseconds: 300));
      await shot(tester, 'c80_dlg2');
      d.ble.dtcsPresent = false;
      await tapText(tester, 'امسح الأكواد الآن', 'c80_clearing', ms: 600, scroll: false);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await j.settle(tester, 900);
      await shot(tester, 'c80_result');
      mark(tester, 'نُفّذ أمر المسح', 'c80_result_rect', contains: true);
    });
    await j.step('faults after', () async {
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await j.settle(tester, 600);
      await j.goBack(tester, 'c80_back');
      await j.dismissSnack(tester);
      await openFaults(tester, 'c80f_');
    });
    await j.finish(tester, d);
  });
}
