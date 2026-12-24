// فيديو «حالات الصحة»: كل حالة في شاشة «صحة المركبة».
//   CAPTURE_OUT=out_health flutter test video_production/capture/health_states_test.dart --plain-name ch41

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'feature_helpers.dart';
import 'harness.dart';
import 'journey_test.dart' as j;

Future<void> openHealth(WidgetTester tester, String p) async {
  await openToolById(tester, 'health', p);
  await shot(tester, '${p}screen');
}

Future<void> waitHealth(WidgetTester tester, j.Demo d) async {
  for (var i = 0; i < 100 && d.c.healthLoading; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (i % 5 == 0) await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  }
  await j.settle(tester, 800);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await loadAppFonts();
  });

  // لا تقييم بعد ← تحميل السجل ← لا بيانات كافية (لا درجة مخترعة).
  testWidgets('ch41 empty then no data', (tester) async {
    final d = await j.boot(tester, 'ch41', vehicle: false, connected: false, dtcs: false);
    await j.step('open', () => openHealth(tester, 'c41_'));
    mark(tester, 'لا يوجد تقييم صحي بعد', 'c41_empty');
    await j.step('load', () async {
      await tapOn(tester, find.text('تحميل سجل الصحة'), note: 'load');
      await frames(tester, 'c41_loading', total: const Duration(milliseconds: 300));
      await waitHealth(tester, d);
      await shot(tester, 'c41_nodata');
      mark(tester, 'لا توجد بيانات كافية لإصدار درجة', 'c41_nodata_rect', contains: true);
      if (await scrollToText(tester, 'سجل أكواد الأعطال', 'c41_to_dtc')) await shot(tester, 'c41_dtc_empty');
    });
    await j.finish(tester, d);
  });

  // خطأ تحميل كامل الصفحة.
  testWidgets('ch42 load error', (tester) async {
    final d = await j.boot(tester, 'ch42', vehicle: false, connected: false, dtcs: false);
    await fakeAwaitH(tester, d.c.runHealthScan());
    await j.step('open', () => openHealth(tester, 'c42_'));
    mark(tester, 'تعذر تحميل سجل الصحة', 'c42_err');
    await j.finish(tester, d);
  });

  // سجل مكتمل: الدرجة، درجة الخادم، الإجراءات، الملاحظات، الأنظمة، الاتجاهات، السجلات.
  testWidgets('ch43 populated', (tester) async {
    final d = await j.boot(tester, 'ch43', scanned: true);
    await waitHealth(tester, d);
    await j.step('open', () => openHealth(tester, 'c43_'));
    await j.step('sections', () async {
      mark(tester, 'درجة مرجّحة من الأنظمة ذات البيانات المتاحة فقط.', 'c43_score');
      final titles = [
        'درجة الخادم',
        'درجات الأنظمة',
        'العوامل المؤثرة',
        'توصيات الخادم',
        'سجل درجة الخادم',
        'فحص أعطال جديد',
        'التقرير والحفظ',
        'ملاحظات وتنبيهات',
        'تقييم الأنظمة',
        'اتجاهات الحساسات',
        'سجل أكواد الأعطال',
        'سجل الصيانة والإصلاح',
        'جلسات الفحص',
      ];
      for (var k = 0; k < titles.length; k++) {
        if (await scrollToText(tester, titles[k], 'c43_to_sec_$k')) await shot(tester, 'c43_sec_$k');
      }
    });
    await j.step('system sheet', () async {
      if (!await scrollToText(tester, 'تقييم الأنظمة', 'c43_to_systems', top: 60)) return;
      final engine = find.text('المحرك');
      if (engine.evaluate().isEmpty) return;
      await tapOn(tester, engine.last, note: 'engine', scroll: false);
      await frames(tester, 'c43_sheet_open', total: const Duration(milliseconds: 500));
      await j.settle(tester, 400);
      await shot(tester, 'c43_sheet');
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await j.settle(tester, 500);
    });
    await j.finish(tester, d);
  });

  // فحص أعطال جديد من الشاشة: جارٍ الفحص ← الكود يصبح تاريخياً.
  testWidgets('ch44 new scan', (tester) async {
    final d = await j.boot(tester, 'ch44', scanned: true);
    await waitHealth(tester, d);
    await j.step('open', () => openHealth(tester, 'c44_'));
    await j.step('scan', () async {
      d.ble.dtcsPresent = false;
      d.ble.scanDelay = const Duration(milliseconds: 500);
      if (!await scrollToText(tester, 'فحص أعطال جديد', 'c44_to_btn', top: 420)) return;
      await shot(tester, 'c44_btn');
      await tapOn(tester, find.text('فحص أعطال جديد'), note: 'scan', scroll: false);
      await frames(tester, 'c44_scanning_anim', total: const Duration(milliseconds: 600), fps: 10);
      await shot(tester, 'c44_scanning');
      for (var i = 0; i < 300 && (d.c.busy || d.c.healthScanning); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await waitHealth(tester, d);
      await j.dismissSnack(tester);
      await toTop(tester, 'c44_top');
      await shot(tester, 'c44_after');
      if (await scrollToText(tester, 'سجل أكواد الأعطال', 'c44_to_dtc')) {
        await shot(tester, 'c44_dtc');
        mark(tester, 'تاريخية — لم تُبلَّغ في آخر فحص', 'c44_hist', contains: true);
      }
    });
    await j.finish(tester, d);
  });

  // أخطاء فوق بيانات محمّلة: فحص بلا اتصال، وحفظ على الخادم لم يتأكد.
  testWidgets('ch45 errors and save', (tester) async {
    final d = await j.boot(tester, 'ch45', scanned: true);
    await waitHealth(tester, d);
    await j.step('open', () => openHealth(tester, 'c45_'));
    await j.step('save device', () async {
      if (!await scrollToText(tester, 'حفظ جلسة الفحص على الجهاز', 'c45_to_save', top: 420)) return;
      await shot(tester, 'c45_report_card');
      await tapText(tester, 'حفظ جلسة الفحص على الجهاز', 'c45_saving', ms: 600, scroll: false);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await j.settle(tester, 700);
      await shot(tester, 'c45_saved_device');
      await j.dismissSnack(tester);
    });
    await j.step('save server', () async {
      await tapText(tester, 'حفظ جلسة الفحص على الخادم', 'c45_saving2', ms: 600, scroll: false);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await j.settle(tester, 900);
      await shot(tester, 'c45_saved_server');
      await j.dismissSnack(tester);
    });
    await j.step('scan offline', () async {
      await d.ble.disconnect();
      await j.settle(tester, 1200);
      await j.dismissSnack(tester);
      if (await scrollToText(tester, 'فحص أعطال جديد', 'c45_to_btn', top: 420)) {
        await tapText(tester, 'فحص أعطال جديد', 'c45_tap', scroll: false);
      }
      await toTop(tester, 'c45_top');
      await shot(tester, 'c45_error');
      mark(tester, 'اتصل بجهاز OBD أولاً', 'c45_err', contains: true);
    });
    await j.finish(tester, d);
  });

  // درجة الخادم: غير منشورة بعد، وبيانات غير كافية.
  testWidgets('ch46 server score variants', (tester) async {
    final d = await j.boot(tester, 'ch46', scanned: true);
    await waitHealth(tester, d);
    await j.step('open', () => openHealth(tester, 'c46_'));
    await j.step('unavailable', () async {
      d.backend.healthScoreStatus = 404;
      await fakeAwaitH(tester, d.c.refreshRemoteHealthScore());
      if (await scrollToText(tester, 'درجة الخادم', 'c46_to_card1', top: 60)) await shot(tester, 'c46_unavailable');
      mark(tester, 'غير متاحة على الخادم بعد', 'c46_un');
    });
    await j.step('insufficient', () async {
      d.backend.healthScoreStatus = null;
      d.backend.healthScoreOverride = {'overallScore': null, 'status': 'insufficient_data'};
      await fakeAwaitH(tester, d.c.refreshRemoteHealthScore());
      await j.settle(tester, 500);
      await shot(tester, 'c46_insufficient');
      mark(tester, 'بيانات غير كافية', 'c46_ins');
    });
    await j.finish(tester, d);
  });

  // الصيانة: التحقق من إصلاح، ثم المنهجية، وتأكيد حذف السجل.
  testWidgets('ch47 verify, methodology, delete', (tester) async {
    final d = await j.boot(tester, 'ch47', scanned: true);
    await waitHealth(tester, d);
    await j.step('open', () => openHealth(tester, 'c47_'));
    await j.step('verify', () async {
      if (!await scrollToText(tester, 'تحقق', 'c47_to_verify', top: 420)) return;
      await shot(tester, 'c47_unverified');
      mark(tester, 'غير مُتحقَّق بعد', 'c47_unv', contains: true);
      await tapOn(tester, find.text('تحقق').first, note: 'verify', scroll: false);
      await frames(tester, 'c47_verifying', total: const Duration(milliseconds: 500));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await j.settle(tester, 900);
      await shot(tester, 'c47_verified');
      await j.dismissSnack(tester);
      mark(tester, 'نتيجة التحقق', 'c47_result', contains: true);
    });
    await j.step('methodology', () async {
      await toTop(tester, 'c47_top');
      await tapOn(tester, find.byTooltip('خيارات سجل الصحة').first, note: 'menu', scroll: false);
      await frames(tester, 'c47_menu_open', total: const Duration(milliseconds: 400));
      await shot(tester, 'c47_menu');
      await tapText(tester, 'المنهجية والقيود', 'c47_method_open', ms: 500, scroll: false);
      await shot(tester, 'c47_method');
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await j.settle(tester, 500);
    });
    await j.step('delete dialog', () async {
      await tapOn(tester, find.byTooltip('خيارات سجل الصحة').first, note: 'menu', scroll: false);
      await frames(tester, 'c47_menu2_open', total: const Duration(milliseconds: 400));
      await tapText(tester, 'حذف سجل هذه المركبة', 'c47_del_open', scroll: false);
      await shot(tester, 'c47_del_dialog');
      await tapText(tester, 'إلغاء', 'c47_del_cancel', scroll: false);
    });
    await j.finish(tester, d);
  });
}

Future<void> fakeAwaitH(WidgetTester tester, Future<void> f) => j.fakeAwait(tester, f, maxMs: 8000);
