// فيديو «حالات وضع القيادة»: المجسّم ثلاثي الأبعاد والطريق والمشهد.
// الواجهة تُلتقط هنا، والمجسّم يُرسم لاحقاً بمحرّك التطبيق الحقيقي داخل Chrome
// (compositor/garage_replay.mjs) من سجل الأوامر engine_<ch>.json، ثم يُدمج مكان
// لون المفتاح (compositor/garage_composite.mjs).
//   CAPTURE_OUT=out_drive flutter test video_production/capture/drive_states_test.dart --plain-name ch82

import 'dart:convert';
import 'dart:io';

import 'package:drive_scope/models/body_signals.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'feature_helpers.dart';
import 'garage_recorder.dart';
import 'harness.dart';
import 'journey_test.dart' as j;

Future<j.Demo> bootDrive(WidgetTester tester, String ch, {bool vehicle = true, bool scanned = false}) async {
  WebViewPlatform.instance = RecordingWebViewPlatform();
  final rec = garageRecorder = GarageRecorder(ch);
  onShotHook = rec.onShot;
  return j.boot(tester, ch, vehicle: vehicle, dtcs: scanned, scanned: scanned);
}

Future<void> finishDrive(WidgetTester tester, j.Demo d) async {
  garageRecorder?.save();
  onShotHook = null;
  garageRecorder = null;
  await j.finish(tester, d);
}

Future<void> wait(WidgetTester tester, int ms) async {
  await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
  await j.settle(tester, 300);
}

/// فتح التبويب وقبول الشكل التقريبي (أول حالة في كل فصل).
Future<void> openDrive(WidgetTester tester, String p, {bool accept = true}) async {
  await j.openTab(tester, 'وضع القيادة', '${p}open');
  await wait(tester, 300);
  await j.settle(tester, 1200);
  await shot(tester, '${p}screen');
  if (!accept) return;
  final ok = find.text('عرض الشكل التقريبي');
  if (ok.evaluate().isEmpty) return;
  await tapOn(tester, ok.last, note: 'accept', scroll: false);
  await frames(tester, '${p}loading', total: const Duration(milliseconds: 900), fps: 10);
  await wait(tester, 400);
  await j.settle(tester, 1200);
  await shot(tester, '${p}ready');
}

Future<void> tapKey(WidgetTester tester, String key, String name, {int ms = 600, int fps = 15}) async {
  final f = find.byKey(ValueKey(key));
  if (f.evaluate().isEmpty) {
    // ignore: avoid_print
    print('!! no key $key');
    return;
  }
  await tapOn(tester, f.first, note: key);
  await frames(tester, name, total: Duration(milliseconds: ms), fps: fps);
}

Future<void> tapTip(WidgetTester tester, String tip, String name, {int ms = 600, int fps = 15}) async {
  final f = find.byTooltip(tip);
  if (f.evaluate().isEmpty) {
    // ignore: avoid_print
    print('!! no tooltip $tip');
    return;
  }
  await tapOn(tester, f.first, note: tip, scroll: false);
  await frames(tester, name, total: Duration(milliseconds: ms), fps: fps);
}

/// قيادة: تغيير السرعة والدوران ثم تسجيل [ms] من الحركة (القراءات الحية كل ثانيتين).
Future<void> drive(WidgetTester tester, j.Demo d, String name, {required double kmh, required double rpm, int ms = 3000, int fps = 15}) async {
  d.ble.speed = kmh;
  d.ble.rpm = rpm;
  d.ble.load = kmh > 0 ? 38 : 23;
  await frames(tester, name, total: Duration(milliseconds: ms), fps: fps);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await loadAppFonts();
    garageCapabilities = Map<String, Object?>.from(
        jsonDecode(File('$outDir/caps_modern_sedan.json').readAsStringSync()) as Map);
  });

  // بلا مركبة.
  testWidgets('ch82 no vehicle', (tester) async {
    final d = await bootDrive(tester, 'ch82', vehicle: false);
    await j.step('open', () => openDrive(tester, 'c82_', accept: false));
    await finishDrive(tester, d);
  });

  // الشكل التقريبي ← صورة سيارتي ← عرض المجسّم في المعرض.
  testWidgets('ch83 approval and garage', (tester) async {
    final d = await bootDrive(tester, 'ch83');
    await j.step('approval', () async {
      await openDrive(tester, 'c83_', accept: false);
      await tapText(tester, 'عرض صورة سيارتي', 'c83_photo_open', ms: 500, scroll: false);
      await shot(tester, 'c83_photo');
      await tapText(tester, 'عرض الشكل التقريبي', 'c83_show', ms: 300, scroll: false);
      await frames(tester, 'c83_loading', total: const Duration(milliseconds: 900), fps: 10);
      await wait(tester, 400);
      await j.settle(tester, 1200);
      await shot(tester, 'c83_ready');
      await frames(tester, 'c83_idle', total: const Duration(seconds: 3), fps: 15);
    });
    await finishDrive(tester, d);
  });

  // الزوايا، والدوران التلقائي، وملء الشاشة.
  testWidgets('ch84 views', (tester) async {
    final d = await bootDrive(tester, 'ch84');
    await j.step('open', () => openDrive(tester, 'c84_'));
    await j.step('views', () async {
      await tapKey(tester, 'dock-views', 'c84_dock', ms: 500);
      await shot(tester, 'c84_panel');
      for (final v in ['front', 'right', 'rear', 'top', 'interior', 'frontThreeQuarter']) {
        await tapKey(tester, 'view-$v', 'c84_view_$v', ms: 1600);
      }
      await tapKey(tester, 'dock-views', 'c84_close', ms: 500);
      await tapTip(tester, 'دوران تلقائي', 'c84_rotate', ms: 3500);
      await tapTip(tester, 'دوران تلقائي', 'c84_rotate_off', ms: 300);
      await tapTip(tester, 'ملء الشاشة', 'c84_full', ms: 2500);
      await shot(tester, 'c84_fullscreen');
      await tapTip(tester, 'الخروج من ملء الشاشة', 'c84_full_exit', ms: 600);
    });
    await finishDrive(tester, d);
  });

  // التخصيص: لون، لمسة، جنوط، تعتيم، حفظ.
  testWidgets('ch85 customize', (tester) async {
    final d = await bootDrive(tester, 'ch85');
    await j.step('open', () => openDrive(tester, 'c85_'));
    await j.step('customize', () async {
      await tapKey(tester, 'dock-customize', 'c85_dock', ms: 500);
      await shot(tester, 'c85_panel');
      final colors = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('color-#'));
      if (colors.evaluate().length > 2) {
        await tapOn(tester, colors.at(2), note: 'color');
        await frames(tester, 'c85_color1', total: const Duration(milliseconds: 1200), fps: 15);
        await tapOn(tester, colors.at(5 < colors.evaluate().length ? 5 : 1), note: 'color');
        await frames(tester, 'c85_color2', total: const Duration(milliseconds: 1200), fps: 15);
      }
      await tapText(tester, 'مطفأ', 'c85_matte', ms: 1200);
      await tapText(tester, 'العجلات', 'c85_wheels_tab', ms: 400);
      await shot(tester, 'c85_wheels');
      await tapText(tester, 'تصميم 2', 'c85_rim2', ms: 1200);
      await tapText(tester, 'كروم', 'c85_chrome', ms: 1200);
      await tapText(tester, 'الطلاء', 'c85_paint_tab', ms: 400);
      await tapKey(tester, 'garage-save', 'c85_save', ms: 500);
      await shot(tester, 'c85_saved');
      await tapKey(tester, 'garage-restore', 'c85_restore', ms: 1200);
    });
    await finishDrive(tester, d);
  });

  // المكان: تبديل المشاهد.
  testWidgets('ch86 places', (tester) async {
    final d = await bootDrive(tester, 'ch86');
    await j.step('open', () => openDrive(tester, 'c86_'));
    await j.step('places', () async {
      await tapKey(tester, 'dock-environment', 'c86_dock', ms: 500);
      await shot(tester, 'c86_panel');
      for (final id in ['night_city', 'coast_sunset', 'desert', 'white_studio', 'home_garage']) {
        await tapKey(tester, 'scene-$id', 'c86_scene_$id', ms: 2000, fps: 10);
      }
    });
    await finishDrive(tester, d);
  });

  // التفاعل: الأبواب، غطاء المحرك، الأضواء، العجلات، المقود.
  testWidgets('ch87 interact', (tester) async {
    final d = await bootDrive(tester, 'ch87');
    await j.step('open', () => openDrive(tester, 'c87_'));
    await j.step('interact', () async {
      await tapKey(tester, 'dock-interact', 'c87_dock', ms: 500);
      await shot(tester, 'c87_panel');
      await tapKey(tester, 'part-doorFrontLeft', 'c87_door', ms: 1500);
      await tapKey(tester, 'part-hood', 'c87_hood', ms: 1500);
      await tapKey(tester, 'lamp-head', 'c87_head', ms: 1000);
      await tapKey(tester, 'lamp-hazard', 'c87_hazard', ms: 2000);
      await tapKey(tester, 'garage-spin', 'c87_spin', ms: 2000);
      final steer = find.byKey(const ValueKey('garage-steer'));
      if (steer.evaluate().isNotEmpty) {
        final c = tester.getCenter(steer);
        final g = await tester.startGesture(c);
        final files = <String>[];
        for (var i = 0; i < 24; i++) {
          await g.moveBy(Offset(i < 12 ? -9 : 14, 0));
          await tester.pump(const Duration(milliseconds: 66));
          final f = 'c87_steer_${i.toString().padLeft(3, '0')}';
          await shot(tester, f, logEntry: false);
          files.add('shots/$f.png');
        }
        await g.up();
        currentLog?.add({'type': 'frames', 'name': 'c87_steer', 'fps': 15, 'files': files});
      }
      await shot(tester, 'c87_done');
    });
    await finishDrive(tester, d);
  });

  // الصحة: لوحة الأنظمة والعلامات فوق المجسّم، ثم تفاصيل نظام.
  testWidgets('ch88 health', (tester) async {
    final d = await bootDrive(tester, 'ch88', scanned: true);
    await j.step('open', () => openDrive(tester, 'c88_'));
    await j.step('health', () async {
      await tapKey(tester, 'dock-health', 'c88_dock', ms: 1500);
      await shot(tester, 'c88_panel');
      await frames(tester, 'c88_markers', total: const Duration(seconds: 2), fps: 10);
      await tapKey(tester, 'system-engine', 'c88_sheet_open', ms: 600);
      await j.settle(tester, 300);
      await shot(tester, 'c88_sheet');
    });
    await finishDrive(tester, d);
  });

  // القيادة: الطريق والمشهد، العدادان، القفل، وضع الراكب والكاميرات، التوقف.
  testWidgets('ch89 driving', (tester) async {
    final d = await bootDrive(tester, 'ch89');
    await j.step('open', () => openDrive(tester, 'c89_'));
    await j.step('drive', () async {
      await drive(tester, d, 'c89_pullaway', kmh: 12, rpm: 1500, ms: 3000);
      await drive(tester, d, 'c89_accel', kmh: 45, rpm: 2400, ms: 3000);
      await shot(tester, 'c89_road');
      await drive(tester, d, 'c89_cruise', kmh: 80, rpm: 2600, ms: 3000);
      // شريط العدادات: الحرارة تبلغ حد التنبيه ثم تعود.
      d.ble.coolant = 109;
      await drive(tester, d, 'c89_hot', kmh: 80, rpm: 2600, ms: 3000);
      await shot(tester, 'c89_coolant_warn');
      d.ble.coolant = 89;
      await drive(tester, d, 'c89_cool', kmh: 80, rpm: 2600, ms: 2500);
      // ملء الشاشة أثناء القيادة مع شارة السرعة.
      await tapKey(tester, 'drive-fullscreen', 'c89_full', ms: 3000);
      await shot(tester, 'c89_hud');
      await tapTip(tester, 'الخروج من ملء الشاشة', 'c89_full_exit', ms: 600);
      // وضع الراكب ثم ورقة الكاميرات.
      await tapKey(tester, 'garage-passenger', 'c89_passenger', ms: 500);
      await shot(tester, 'c89_passenger_on');
      for (final cam in ['low', 'wheel', 'top', 'chase']) {
        await tapKey(tester, 'drive-cameras', 'c89_sheet_$cam', ms: 600);
        if (cam == 'low') await shot(tester, 'c89_cameras');
        await tapKey(tester, 'drive-$cam', 'c89_cam_$cam', ms: 2500);
      }
      await drive(tester, d, 'c89_brake', kmh: 20, rpm: 1200, ms: 2500);
      await drive(tester, d, 'c89_stop', kmh: 0, rpm: 780, ms: 3000);
      await shot(tester, 'c89_stopped');
      d.ble.rpm = 0;
      await frames(tester, 'c89_engine_off', total: const Duration(seconds: 2), fps: 10);
      await wait(tester, 4500);
      await frames(tester, 'c89_back_garage', total: const Duration(seconds: 2), fps: 10);
      await shot(tester, 'c89_parked');
    });
    await finishDrive(tester, d);
  });

  // الأبواب والأضواء من سيارتك، وتنبيه الباب المفتوح أثناء الحركة.
  testWidgets('ch90 body signals', (tester) async {
    final d = await bootDrive(tester, 'ch90');
    await j.step('open', () => openDrive(tester, 'c90_'));
    await j.step('parked signals', () async {
      d.c.setBody({BodySignal.doorFrontLeft: true, BodySignal.headlights: true, BodySignal.leftIndicator: true});
      await frames(tester, 'c90_signals', total: const Duration(seconds: 3), fps: 15);
      await shot(tester, 'c90_parked');
    });
    await j.step('moving with door', () async {
      await drive(tester, d, 'c90_moving', kmh: 25, rpm: 1700, ms: 3000);
      await shot(tester, 'c90_door_warning');
      d.c.setBody({BodySignal.headlights: true, BodySignal.brakeLight: true});
      await drive(tester, d, 'c90_braking', kmh: 10, rpm: 1100, ms: 2500);
      await shot(tester, 'c90_brake');
    });
    await finishDrive(tester, d);
  });

  // الإعدادات: مشهد القيادة، ثابت مع الأرقام، والجودة الأساسية؛ وانقطاع البيانات.
  testWidgets('ch91 settings and data loss', (tester) async {
    final d = await bootDrive(tester, 'ch91');
    await j.step('open', () => openDrive(tester, 'c91_'));
    await j.step('settings', () async {
      await tapTip(tester, 'إعدادات وضع القيادة', 'c91_sheet_open', ms: 600);
      await shot(tester, 'c91_sheet');
      await tapKey(tester, 'road-drive_night_city', 'c91_road', ms: 400);
      for (var k = 0; k < 3; k++) {
        await scrollFrames(tester, 'c91_sheet_scroll_$k', 420, duration: const Duration(milliseconds: 800));
        await shot(tester, 'c91_sheet_$k');
      }
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await j.settle(tester, 600);
    });
    await j.step('night road', () async {
      await drive(tester, d, 'c91_night', kmh: 60, rpm: 2300, ms: 4000);
      await shot(tester, 'c91_night_road');
    });
    await j.step('minimal road', () async {
      d.ble.speed = 0;
      await wait(tester, 1500);
      await tapTip(tester, 'إعدادات وضع القيادة', 'c91_sheet_min_open', ms: 500);
      await tapKey(tester, 'road-drive_minimal', 'c91_minimal_pick', ms: 400);
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await j.settle(tester, 600);
      await drive(tester, d, 'c91_minimal', kmh: 55, rpm: 2200, ms: 4000);
      await shot(tester, 'c91_minimal_road');
    });
    await j.step('data loss', () async {
      d.ble.engineRunning = false;
      await wait(tester, 6500);
      await frames(tester, 'c91_lost', total: const Duration(seconds: 2), fps: 10);
      await shot(tester, 'c91_data_lost');
      d.ble.engineRunning = true;
      d.ble.speed = 0;
      d.ble.rpm = 780;
      await wait(tester, 2500);
    });
    await j.step('still mode', () async {
      await tapTip(tester, 'إعدادات وضع القيادة', 'c91_sheet2_open', ms: 500);
      await tapKey(tester, 'motion-still', 'c91_still_pick', ms: 300);
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await j.settle(tester, 600);
      await drive(tester, d, 'c91_still', kmh: 50, rpm: 2200, ms: 3000);
      await shot(tester, 'c91_still_locked');
      d.ble.speed = 0;
      await wait(tester, 1500);
    });
    await j.step('basic quality', () async {
      await tapTip(tester, 'إعدادات وضع القيادة', 'c91_sheet3_open', ms: 500);
      final basic = find.byKey(const ValueKey('quality-basic'));
      if (basic.evaluate().isEmpty) await scrollToText(tester, 'جودة العرض', 'c91_to_quality', top: 300);
      await tapKey(tester, 'quality-basic', 'c91_basic_pick', ms: 600);
      await j.settle(tester, 800);
      await shot(tester, 'c91_basic');
    });
    await finishDrive(tester, d);
  });
}
