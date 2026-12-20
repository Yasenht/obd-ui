// فيديو «حالات المزامنة مع الخادم»: كل حالة في شاشة «حالة المزامنة».
//   CAPTURE_OUT=out_sync flutter test video_production/capture/sync_states_test.dart --plain-name ch61

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'demo_world.dart';
import 'feature_helpers.dart';
import 'harness.dart';
import 'journey_test.dart' as j;

/// أفعال حقيقية تضع عناصر في قائمة الإرسال: فحص شامل + إقرار التنبيهات.
Future<void> makeItems(WidgetTester tester, j.Demo d) async {
  await j.quickScan(tester, d);
  await j.settle(tester, 800);
  // ignore: avoid_print
  print('outbox pending=${d.c.outbox.pendingCount} failed=${d.c.outbox.failed.length}');
}

Future<void> openSync(WidgetTester tester, String p) async {
  await openToolById(tester, 'sync', p);
  await shot(tester, '${p}screen');
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await loadAppFonts();
  });

  // كل شيء أُرسل + «مزامنة الآن» بلا عناصر.
  testWidgets('ch61 all synced', (tester) async {
    final d = await j.boot(tester, 'ch61', dtcs: false);
    await j.step('open', () => openSync(tester, 'c61_'));
    await j.step('sync now', () async {
      mark(tester, 'لا توجد بيانات بانتظار الإرسال', 'c61_empty');
      await tapText(tester, 'مزامنة الآن', 'c61_tap', scroll: false);
      await shot(tester, 'c61_snack');
    });
    await j.step('info', () async {
      await j.dismissSnack(tester);
      await tapOn(tester, find.byTooltip('معلومات الصفحة').first, note: 'info', scroll: false);
      await frames(tester, 'c61_info_open', total: const Duration(milliseconds: 450));
      await j.settle(tester, 400);
      await shot(tester, 'c61_info');
    });
    await j.finish(tester, d);
  });

  // لا إنترنت: عناصر بانتظار الإرسال، ثم عودة الاتصال والإرسال.
  testWidgets('ch62 offline then recover', (tester) async {
    final d = await j.boot(tester, 'ch62', dtcs: false);
    d.backend.offline = true;
    await j.step('items', () => makeItems(tester, d));
    await j.step('open', () => openSync(tester, 'c62_'));
    await j.step('details', () async {
      mark(tester, 'بانتظار الإرسال', 'c62_counter', contains: true);
      if (await scrollToText(tester, 'آخر خطأ', 'c62_to_err', top: 300)) {
        await shot(tester, 'c62_error');
        mark(tester, 'آخر خطأ', 'c62_err');
      }
      await toTop(tester, 'c62_top');
    });
    await j.step('sync while offline', () async {
      await tapText(tester, 'مزامنة الآن', 'c62_tap1', scroll: false);
      await shot(tester, 'c62_nothing_sent');
      await j.dismissSnack(tester);
    });
    await j.step('recover', () async {
      d.backend.offline = false;
      await j.fakeAwait(tester, d.c.outbox.release({demoHealthId}), maxMs: 5000, label: 'release');
      final gate = d.backend.gate = Completer<void>();
      await tapOn(tester, find.text('مزامنة الآن'), note: 'sync now', scroll: false);
      await frames(tester, 'c62_syncing_anim', total: const Duration(milliseconds: 600));
      await shot(tester, 'c62_syncing');
      gate.complete();
      d.backend.gate = null;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await j.settle(tester, 900);
      await shot(tester, 'c62_sent');
      await j.dismissSnack(tester);
      await shot(tester, 'c62_done');
    });
    await j.finish(tester, d);
  });

  // خطأ في الخادم (503): كل العناصر تنتظر وتُعاد لاحقاً.
  testWidgets('ch63 server error', (tester) async {
    final d = await j.boot(tester, 'ch63', dtcs: false);
    d.backend.failStatus = 503;
    await j.step('items', () => makeItems(tester, d));
    await j.step('open', () => openSync(tester, 'c63_'));
    await j.step('error', () async {
      if (await scrollToText(tester, 'آخر خطأ', 'c63_to_err', top: 300)) {
        await shot(tester, 'c63_error');
        mark(tester, 'حدث خطأ في الخادم', 'c63_err', contains: true);
      }
    });
    await j.finish(tester, d);
  });

  // غير مصرّح (401).
  testWidgets('ch64 unauthorized', (tester) async {
    final d = await j.boot(tester, 'ch64', dtcs: false);
    d.backend.failStatus = 401;
    await j.step('items', () => makeItems(tester, d));
    await j.step('open', () => openSync(tester, 'c64_'));
    await j.step('error', () async {
      if (await scrollToText(tester, 'آخر خطأ', 'c64_to_err', top: 300)) {
        await shot(tester, 'c64_error');
        mark(tester, 'غير مصرّح', 'c64_err', contains: true);
      }
    });
    await j.finish(tester, d);
  });

  // رفض الخادم (422): إعادة المحاولة بعد التصحيح، والحذف بتأكيد.
  testWidgets('ch65 rejected', (tester) async {
    final d = await j.boot(tester, 'ch65', dtcs: false);
    d.backend.failStatus = 422;
    d.backend.failBody = {
      'status': false,
      'messages': [
        {'code': 'VALIDATION', 'field': 'odometer_km', 'message': 'قراءة العداد أقل من آخر قراءة مسجّلة على الخادم.'}
      ],
    };
    await j.step('items', () => makeItems(tester, d));
    await j.step('open', () => openSync(tester, 'c65_'));
    await j.step('failed card', () async {
      mark(tester, 'رفضها الخادم', 'c65_counter', contains: true);
      if (await scrollToText(tester, 'إعادة المحاولة', 'c65_to_retry', top: 420)) {
        await shot(tester, 'c65_failed');
        mark(tester, 'قراءة العداد أقل', 'c65_msg', contains: true);
      }
    });
    await j.step('delete dialog', () async {
      await tapOn(tester, find.text('حذف').first, note: 'delete', scroll: false);
      await frames(tester, 'c65_del_open', total: const Duration(milliseconds: 450));
      await j.settle(tester, 300);
      await shot(tester, 'c65_del_dialog');
      await tapText(tester, 'حذف نهائي', 'c65_del_confirm', scroll: false);
      await shot(tester, 'c65_deleted');
      await j.dismissSnack(tester);
    });
    await j.step('retry', () async {
      d.backend.failStatus = null;
      d.backend.failBody = null;
      if (find.text('إعادة المحاولة').evaluate().isEmpty) {
        await scrollToText(tester, 'إعادة المحاولة', 'c65_to_retry2', top: 420);
      }
      if (find.text('إعادة المحاولة').evaluate().isNotEmpty) {
        await shot(tester, 'c65_before_retry');
        await tapOn(tester, find.text('إعادة المحاولة').first, note: 'retry', scroll: false);
        await frames(tester, 'c65_retry_anim', total: const Duration(milliseconds: 400));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
        await j.settle(tester, 900);
        await shot(tester, 'c65_retried');
        await j.dismissSnack(tester);
      }
      await toTop(tester, 'c65_top');
      await shot(tester, 'c65_after');
    });
    await j.finish(tester, d);
  });

  // الواجهة غير منشورة على الخادم بعد (404 بلا رمز).
  testWidgets('ch66 endpoint not published', (tester) async {
    final d = await j.boot(tester, 'ch66', dtcs: false);
    d.backend.failStatus = 404;
    d.backend.failBody = const {};
    await j.step('items', () => makeItems(tester, d));
    await j.step('open', () => openSync(tester, 'c66_'));
    await j.step('tag', () async {
      if (await scrollToText(tester, 'الواجهة غير منشورة بعد', 'c66_to_tag', top: 330)) {
        await shot(tester, 'c66_tag');
        mark(tester, 'الواجهة غير منشورة بعد', 'c66_tag_rect');
      }
    });
    await j.finish(tester, d);
  });
}
