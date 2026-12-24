// فيديو «حالات خط الأساس»: كل حالة في شاشة «خط الأساس الصحي».
//   CAPTURE_OUT=out_baseline flutter test video_production/capture/baseline_states_test.dart --plain-name ch51

import 'dart:async';
import 'dart:math' as math;

import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'demo_world.dart';
import 'feature_helpers.dart';
import 'harness.dart';
import 'journey_test.dart' as j;

/// عينة خمول في طقس معتدل بقيم مرجعية تختلف قليلاً عن القراءة الحية الحالية.
LiveSample idleSample(DateTime at, int i) {
  final w = math.sin(i / 7);
  return LiveSample(at: at, values: {
    HealthSensorKeys.rpm: 720 + 10 * w,
    HealthSensorKeys.speed: 0,
    HealthSensorKeys.coolant: 88 + w,
    HealthSensorKeys.engineLoad: 22 + w,
    HealthSensorKeys.throttle: 15,
    HealthSensorKeys.ambientAir: 26,
    HealthSensorKeys.battery: 14.2 + 0.05 * w,
    HealthSensorKeys.ltft: 2.1 + 0.3 * w,
    HealthSensorKeys.stft: 1 + 0.5 * w,
    HealthSensorKeys.maf: 3.4 + 0.1 * w,
    HealthSensorKeys.intakeAir: 30,
  });
}

/// حقن [n] عينة كل دقيقة بدءاً من [start].
Future<void> inject(WidgetTester tester, j.Demo d, DateTime start, int n) async {
  await tester.runAsync(() async {
    for (var i = 0; i < n; i++) {
      d.c.baseline.onLiveSample(idleSample(start.add(Duration(minutes: i)), i));
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await j.settle(tester, 500);
}

/// انتظار قراءات حية (الساعة الوهمية للاختبار).
Future<void> liveFor(WidgetTester tester, int seconds) async {
  for (var i = 0; i < seconds * 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (i % 8 == 0) await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
}

Future<void> openBaseline(WidgetTester tester, String p) async {
  await openToolById(tester, 'baseline', p);
  await shot(tester, '${p}screen');
}

Future<void> refreshServer(WidgetTester tester, j.Demo d, String p) async {
  await tapOn(tester, find.byTooltip('تحديث من الخادم').first, note: 'refresh', scroll: false);
  await frames(tester, '${p}fetching_anim', total: const Duration(milliseconds: 600));
  await shot(tester, '${p}fetching');
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await j.settle(tester, 2600);
  await j.dismissSnack(tester);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await loadAppFonts();
  });

  testWidgets('ch51 no vehicle', (tester) async {
    final d = await j.boot(tester, 'ch51', vehicle: false, dtcs: false);
    await j.step('open', () => openBaseline(tester, 'c51_'));
    mark(tester, 'لم تُحدَّد مركبة', 'c51_empty');
    await j.finish(tester, d);
  });

  // لا قراءات بعد، ولا نتيجة من الخادم.
  testWidgets('ch52 nothing yet', (tester) async {
    final d = await j.boot(tester, 'ch52', connected: false, dtcs: false);
    await j.step('open', () => openBaseline(tester, 'c52_'));
    await j.step('sections', () async {
      mark(tester, 'لم تُجلب نتيجة من الخادم بعد', 'c52_server');
      if (await scrollToText(tester, 'الجمع المحلي على هذا الجهاز', 'c52_to_local')) {
        await shot(tester, 'c52_local');
        mark(tester, 'الجمع المحلي: لم يبدأ', 'c52_chip');
      }
      if (await scrollToText(tester, 'مقارنة محلية أولية — ليست حكم خط الأساس', 'c52_to_cmp')) {
        await shot(tester, 'c52_cmp');
        mark(tester, 'لا توجد قراءة حية بعد', 'c52_nolive', contains: true);
      }
    });
    await j.finish(tester, d);
  });

  // الجلب من الخادم: خط أساس معتمد مع انحرافات وتوصيات ومقارنة إصلاح.
  testWidgets('ch53 server established', (tester) async {
    final d = await j.boot(tester, 'ch53', dtcs: false);
    d.backend.baselineDelay = const Duration(seconds: 2);
    await j.step('open', () => openBaseline(tester, 'c53_'));
    await j.step('fetch', () async {
      await refreshServer(tester, d, 'c53_');
      await shot(tester, 'c53_established');
      mark(tester, 'معتمد لدى الخادم', 'c53_chip');
      for (final (k, t) in [
        (0, 'الانحرافات المحلَّلة'),
        (1, 'الإجراءات المقترحة من الخادم'),
        (2, 'مقارنة قبل الإصلاح وبعده (من الخادم)'),
      ]) {
        if (await scrollToText(tester, t, 'c53_to_sec_$k', contains: true)) await shot(tester, 'c53_sec_$k');
      }
    });
    await j.finish(tester, d);
  });

  // الجمع الحي: يبدأ مع القراءة الحية، ولا مرجع للمقارنة بعد.
  testWidgets('ch54 collecting', (tester) async {
    final d = await j.boot(tester, 'ch54', dtcs: false);
    await j.step('open', () => openBaseline(tester, 'c54_'));
    await j.step('live', () async {
      await liveFor(tester, 45);
      if (await scrollToText(tester, 'الجمع المحلي على هذا الجهاز', 'c54_to_local')) {
        await shot(tester, 'c54_local');
        mark(tester, 'الجمع المحلي: جارٍ', 'c54_chip');
      }
      await liveFor(tester, 20);
      await shot(tester, 'c54_local2');
      if (await scrollToText(tester, 'مقارنة محلية أولية — ليست حكم خط الأساس', 'c54_to_cmp')) {
        await shot(tester, 'c54_cmp');
      }
    });
    await j.finish(tester, d);
  });

  // أولي ← كافٍ للإرسال ← مقارنة محلية ← إرسال إلى الخادم.
  testWidgets('ch55 sufficient and submit', (tester) async {
    final d = await j.boot(tester, 'ch55', dtcs: false);
    await j.step('open', () => openBaseline(tester, 'c55_'));
    final now = DateTime.now();
    await j.step('provisional', () async {
      await inject(tester, d, now.subtract(const Duration(hours: 2)), 80);
      if (await scrollToText(tester, 'الجمع المحلي على هذا الجهاز', 'c55_to_local')) {
        await shot(tester, 'c55_provisional');
        mark(tester, 'الجمع المحلي: أولي وغير كافٍ بعد', 'c55_chip1');
      }
    });
    await j.step('sufficient', () async {
      for (var day = 3; day >= 1; day--) {
        await inject(tester, d, now.subtract(Duration(days: day, hours: 6)), 110);
      }
      await inject(tester, d, now.subtract(const Duration(minutes: 70)), 60);
      await liveFor(tester, 12);
      await shot(tester, 'c55_sufficient');
      mark(tester, 'الجمع المحلي: كافٍ للإرسال', 'c55_chip2');
      if (await scrollToText(tester, 'المرجع المجموع لكل حساس وظرف', 'c55_to_refs', contains: true)) {
        await shot(tester, 'c55_refs');
      }
    });
    await j.step('comparison', () async {
      await liveFor(tester, 8);
      if (await scrollToText(tester, 'مقارنة محلية أولية — ليست حكم خط الأساس', 'c55_to_cmp')) {
        await shot(tester, 'c55_cmp');
        await scrollFrames(tester, 'c55_cmp_scroll', 420, duration: const Duration(milliseconds: 900));
        await shot(tester, 'c55_cmp2');
      }
    });
    await j.step('submit', () async {
      await toTop(tester, 'c55_top');
      // البطاقات تتغيّر مع القراءة الحية: ننزل حتى يظهر الزر فعلاً في الشاشة.
      final submit = find.text('إرسال بيانات الجمع إلى الخادم');
      var visible = false;
      for (var k = 0; k < 40 && !visible; k++) {
        if (submit.evaluate().isNotEmpty) {
          final r = tester.getRect(submit.first);
          visible = r.top > 380 && r.bottom < 760;
          if (visible) break;
          if (r.top >= 760) {
            await scrollFrames(tester, 'c55_to_submit_$k', r.top - 560, duration: const Duration(milliseconds: 600));
            continue;
          }
        }
        await scrollFrames(tester, 'c55_to_submit_$k', 420, duration: const Duration(milliseconds: 500));
      }
      if (!visible) return;
      await shot(tester, 'c55_actions');
      final gate = d.backend.gate = Completer<void>();
      await tapOn(tester, submit.first, note: 'submit', scroll: false);
      await frames(tester, 'c55_sending_anim', total: const Duration(milliseconds: 500));
      await shot(tester, 'c55_sending');
      gate.complete();
      d.backend.gate = null;
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await j.settle(tester, 800);
      await shot(tester, 'c55_sent');
      await j.dismissSnack(tester);
      if (await scrollToText(tester, 'الجمع المحلي على هذا الجهاز', 'c55_to_local2')) {
        await shot(tester, 'c55_after_submit');
      }
    });
    await j.finish(tester, d);
  });

  // أكواد أعطال نشطة: القراءات تُحفظ منفصلة. ثم نافذة إعادة الضبط.
  testWidgets('ch56 active faults and reset', (tester) async {
    final d = await j.boot(tester, 'ch56', dtcs: false);
    await tester.runAsync(() async {
      d.c.baseline.setActiveFaultContext(['P0301', 'P0171']);
    });
    await j.step('open', () => openBaseline(tester, 'c56_'));
    await j.step('faults', () async {
      await liveFor(tester, 50);
      if (await scrollToText(tester, 'توجد أكواد أعطال نشطة', 'c56_to_notice', top: 200, contains: true)) {
        await shot(tester, 'c56_faults');
        mark(tester, 'توجد أكواد أعطال نشطة', 'c56_notice', contains: true);
      }
    });
    await j.step('reset', () async {
      if (!await scrollToText(tester, 'إعادة ضبط نافذة الجمع الحالية', 'c56_to_reset', top: 460)) return;
      await shot(tester, 'c56_reset_btn');
      await tapText(tester, 'إعادة ضبط نافذة الجمع الحالية', 'c56_dlg_open', scroll: false);
      await shot(tester, 'c56_dialog');
      await tapText(tester, 'إعادة الضبط', 'c56_confirm', scroll: false);
      await j.dismissSnack(tester);
      if (await scrollToText(tester, 'الجمع المحلي على هذا الجهاز', 'c56_to_local')) {
        await shot(tester, 'c56_after_reset');
      }
    });
    await j.finish(tester, d);
  });

  // ردود الخادم الأخرى: غير متاح مع نسخة محفوظة، وبيانات غير كافية.
  testWidgets('ch57 server variants', (tester) async {
    final d = await j.boot(tester, 'ch57', dtcs: false);
    await j.step('open', () => openBaseline(tester, 'c57_'));
    await j.step('stale', () async {
      await refreshServer(tester, d, 'c57_ok_');
      d.backend.baselineErrorStatus = 500;
      await refreshServer(tester, d, 'c57_err_');
      await toTop(tester, 'c57_top1');
      await shot(tester, 'c57_stale');
      mark(tester, 'مقارنة الخادم غير متاحة', 'c57_banner', contains: true);
    });
    await j.step('insufficient', () async {
      d.backend.baselineErrorStatus = null;
      d.backend.baselineOverride = {
        'vehicleId': demoHealthId,
        'status': 'insufficient_data',
        'completeness': 0.34,
        'confidence': 0.2,
        'deviations': <Object>[],
        'recommendations': <Object>[],
      };
      await refreshServer(tester, d, 'c57_ins_');
      await toTop(tester, 'c57_top2');
      await shot(tester, 'c57_insufficient');
      mark(tester, 'بيانات غير كافية لدى الخادم', 'c57_chip');
    });
    await j.finish(tester, d);
  });
}
