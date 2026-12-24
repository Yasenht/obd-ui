// رحلة المستخدم الكاملة داخل تطبيق DriveScope الحقيقي (الويدجتات والمتحكم
// والسمة الحقيقية)، مع جهاز ومركبة وخادم افتراضيين، تُلتقط شاشةً شاشة
// لإنتاج فيديو العرض. كل فصل اختبار مستقل يمكن إعادة التقاطه وحده:
//
//   flutter test video_production/capture/journey_test.dart --plain-name ch03
//
// المخرجات: video_production/out/shots/*.png و video_production/out/manifest_<ch>.json

import 'dart:async';
import 'dart:io';

import 'package:drive_scope/models/maintenance_plan.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_image.dart';
import 'package:drive_scope/screens/all_tools_screen.dart';
import 'package:drive_scope/screens/home_screen.dart';
import 'package:drive_scope/screens/home_widgets/home_quick_tools.dart';
import 'package:drive_scope/services/vehicle_image_processing.dart';
import 'package:drive_scope/screens/vehicle_image_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
// ignore: implementation_imports
import 'package:printing/src/interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'demo_world.dart';
import 'harness.dart';

class Demo {
  Demo(this.ble, this.backend, this.c, this.printing);
  final VirtualFreematics ble;
  final DemoBackend backend;
  final DemoAppController c;
  final DemoPrinting printing;
}

Future<Demo> boot(
  WidgetTester tester,
  String chapter, {
  bool splash = false,
  bool vehicle = true,
  bool connected = true,
  bool seed = true,
  bool registered = true,
  bool vehicleState = true,
  bool scanned = false,
  bool dtcs = true,
  DateTime? lastActive,
  bool ecuOdometer = true,
}) async {
  configurePhoneView(tester);
  final prefix = 'c${int.parse(chapter.substring(2))}_';
  for (final f in Directory(shotsDir).listSync().whereType<File>()) {
    if (f.uri.pathSegments.last.startsWith(prefix)) f.deleteSync();
  }
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues(demoPrefs(withVehicle: vehicle, lastActive: lastActive));
  currentLog = CaptureLog(chapter);
  final ble = VirtualFreematics()
    ..dtcsPresent = dtcs
    ..reportsOdometer = ecuOdometer;
  final backend = DemoBackend()..vehicleRegistered = registered;
  final printing = DemoPrinting();
  PrintingPlatform.instance = printing;
  late DemoAppController c;
  await tester.runAsync(() async {
    if (seed) {
      await seedLocalHistory();
      await seedTrips();
    }
    c = buildDemoController(ble, backend);
    await c.loadPreferences();
    await c.loadHistory();
  });
  await tester.pumpWidget(buildAppShell(c, DemoRoot(splash: splash)));
  await tester.pump();
  if (connected) {
    ble.connectNow();
    await tester.pump();
  }
  if (connected) {
    await tester.runAsync(() async {
      await ble.loadProtocolCatalog();
      await ble.refreshDetectionStatus();
    });
  }
  if (vehicle && vehicleState) await seedVehicleState(tester, c);
  if (vehicle) await fakeAwait(tester, c.loadHealthData(), maxMs: 5000, label: 'health');
  await tester.pump(const Duration(milliseconds: 900));
  final d = Demo(ble, backend, c, printing);
  if (scanned) await quickScan(tester, d);
  await decodeImages(tester);
  if (vehicle) await settle(tester, 7000); // تختفي تنبيهات الإقلاع المؤقتة قبل التصوير
  await dismissSnack(tester);
  return d;
}

/// انتظار مستقبل يعمل على الساعة الوهمية للاختبار (يضخ الإطارات حتى يكتمل).
Future<T?> fakeAwait<T>(WidgetTester tester, Future<T> f, {int maxMs = 20000, String label = ''}) async {
  var done = false;
  T? value;
  Object? error;
  f.then((v) {
    value = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  var waited = 0;
  var i = 0;
  while (!done && waited < maxMs) {
    await tester.pump(const Duration(milliseconds: 50));
    waited += 50;
    if (++i % 8 == 0) {
      // بعض العمل يحتاج وقتاً حقيقياً (عزل/إدخال وإخراج): شريحة قصيرة منه.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
  }
  if (error != null) {
    // ignore: avoid_print
    print('fakeAwait error: $error');
  }
  if (!done) {
    // ignore: avoid_print
    print('fakeAwait timed out $label');
  }
  return value;
}

/// حالة المركبة المعتادة: صورة مخصصة، قراءة عداد من ECU، خطة صيانة وسجلها.
Future<void> seedVehicleState(WidgetTester tester, DemoAppController c, {bool image = true}) async {
  final key = 'vehicle:$demoVehicleServerId';
  if (image) {
    final processed = processVehicleImage(VehicleImageRequest(bytes: demoCarJpeg()));
    await fakeAwait(tester, c.vehicleImages.saveCustom(key, processed, syncState: VehicleImageSyncState.synced), label: 'image');
  }
  final mc = c.maintenanceCenter;
  if (mc.vehicleId != demoHealthId) await fakeAwait(tester, mc.load(demoHealthId), label: 'mc.load');
  // قراءة مؤكدة قبل الرحلات الثلاث الأحدث، فتُضاف مسافاتها إلى العداد (سجل العداد).
  await fakeAwait(tester, mc.recordOdometer(OdometerReading(km: demoOdometerKm - demoRecentTripsKm, source: OdometerSource.ecu, recordedAt: DateTime.now().subtract(const Duration(days: 4, hours: 12)))), label: 'odometer');
  if (c.tripLog.vehicleId != demoHealthId) await fakeAwait(tester, c.tripLog.load(demoHealthId), label: 'trips', maxMs: 5000);
  await fakeAwait(tester, c.odometerSync.catchUp(demoHealthId, c.tripLog.trips), label: 'odo catchUp', maxMs: 5000);
  if (mc.items.isEmpty) {
    MaintenancePlanItem item(String id, MaintenanceCategory cat, int interval, int last) =>
        MaintenancePlanItem(id: id, vehicleId: '', category: cat, intervalKm: interval.toDouble(), lastServiceKm: last.toDouble());
    for (final it in [
      item('oil', MaintenanceCategory.engineOil, 10000, 93000),
      item('oil-filter', MaintenanceCategory.oilFilter, 10000, 93000),
      item('plugs', MaintenanceCategory.sparkPlugs, 40000, 60000),
      item('air', MaintenanceCategory.airFilter, 20000, 85000),
      item('tires', MaintenanceCategory.tireRotation, 10000, 98000),
      item('brake-fluid', MaintenanceCategory.brakeFluid, 40000, 70000),
      item('atf', MaintenanceCategory.transmissionFluid, 60000, 50000),
      item('coolant', MaintenanceCategory.coolant, 60000, 60000),
    ]) {
      await fakeAwait(tester, mc.addItem(it), label: 'addItem');
    }
  }
  if (c.healthMaintenance.isEmpty) {
    final now = DateTime.now();
    await fakeAwait(tester, c.addMaintenanceRecord(type: MaintenanceType.maintenance, title: 'تغيير زيت المحرك والفلتر', performedAt: now.subtract(const Duration(days: 150)), odometerKm: 93000, workshop: 'ورشة توضيحية'));
    await fakeAwait(tester, c.addMaintenanceRecord(type: MaintenanceType.partReplacement, title: 'استبدال شمعات الإشعال', performedAt: now.subtract(const Duration(days: 900)), odometerKm: 60000));
    await fakeAwait(tester, c.addMaintenanceRecord(type: MaintenanceType.repair, title: 'استبدال حساس الأكسجين الأمامي', performedAt: now.subtract(const Duration(days: 45)), odometerKm: 101200));
    await fakeAwait(tester, c.addMaintenanceRecord(type: MaintenanceType.maintenance, title: 'تدوير الإطارات', performedAt: now.subtract(const Duration(days: 70)), odometerKm: 98000));
  }
  await tester.pump(const Duration(milliseconds: 300));
}

/// فحص شامل سريع (لفصول تبدأ بعد الفحص) ثم الإقرار بالتنبيهات الحرجة.
Future<void> quickScan(WidgetTester tester, Demo d, {bool acknowledge = true}) async {
  d.ble.scanDelay = Duration.zero;
  await fakeAwait(tester, d.c.runComprehensiveScan(), label: 'quickScan', maxMs: 40000);
  // ignore: avoid_print
  print('quickScan: codes=${d.c.dtcCodes} critical=${d.c.notificationCenter.activeCritical(vehicleId: d.c.healthVehicleId).length}');
  await settle(tester, 1500);
  if (acknowledge) await ackCritical(tester, d);
}

Future<void> ackCritical(WidgetTester tester, Demo d) async {
  for (final n in d.c.notificationCenter.activeCritical(vehicleId: d.c.healthVehicleId)) {
    await fakeAwait(tester, d.c.notificationCenter.acknowledge(n.id), label: 'ack ${n.id}', maxMs: 3000);
  }
  await settle(tester, 600);
}

/// فك ترميز الصور يحتاج وقتاً حقيقياً (خارج الزمن الوهمي للاختبار).
Future<void> decodeImages(WidgetTester tester, [int rounds = 4]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// العودة للشاشة السابقة بزر الرجوع (مع تسجيل نقطة اللمس).
Future<void> goBack(WidgetTester tester, String name) async {
  Finder? target;
  for (final f in [find.byType(BackButton), find.byType(CloseButton), find.byTooltip('رجوع'), find.byTooltip('Back'), find.byIcon(Icons.arrow_forward), find.byIcon(Icons.arrow_back)]) {
    if (f.evaluate().isNotEmpty) {
      target = f;
      break;
    }
  }
  if (target != null) {
    await tapOn(tester, target.last, note: 'back', scroll: false);
  } else {
    final c = tester.getTopLeft(find.byType(Scaffold).last);
    currentLog?.add({'type': 'tap', 'x': 360.0, 'y': c.dy + 85, 'note': 'back'});
    await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
  }
  await frames(tester, name, total: const Duration(milliseconds: 450));
  await settle(tester, 300);
}

/// سحب الإشعار المؤقت (SnackBar) للأسفل كما يفعل المستخدم لإغلاقه.
Future<void> dismissSnack(WidgetTester tester, {String? name}) async {
  final bar = find.byType(SnackBar);
  if (bar.evaluate().isEmpty) return;
  if (name == null) {
    ScaffoldMessenger.of(tester.element(bar.first)).clearSnackBars();
    await settle(tester, 400);
    return;
  }
  final c = tester.getCenter(bar.first);
  currentLog?.add({'type': 'tap', 'x': c.dx, 'y': c.dy, 'note': 'swipe snackbar'});
  final g = await tester.startGesture(c);
  for (var i = 0; i < 6; i++) {
    await g.moveBy(const Offset(0, 22));
    await tester.pump(const Duration(milliseconds: 33));
  }
  await g.up();
  await frames(tester, name, total: const Duration(milliseconds: 400));
  await settle(tester, 300);
}

Future<void> openTab(WidgetTester tester, String label, String name) async {
  await tapOn(tester, find.descendant(of: find.byType(NavigationBar), matching: find.text(label)), note: label, scroll: false);
  await frames(tester, name, total: const Duration(milliseconds: 450));
  await settle(tester, 300);
}

Future<void> scrollHomeTop(WidgetTester tester, String name) async {
  await scrollFrames(tester, name, -2500, duration: const Duration(milliseconds: 700));
  await settle(tester, 300);
}

/// انتظار انتهاء الفحص التلقائي الدوري (الحالة «متصل» لا «جارٍ الفحص»).
Future<void> waitConnected(WidgetTester tester, Demo d) async {
  for (var i = 0; i < 80 && !d.c.connected; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  await settle(tester, 300);
}

/// آخر قائمة عمودية (تتجاوز قوائم الشرائح الأفقية داخل النماذج).
Finder vScroll() => find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical);

/// فتح أداة من تبويب «الأدوات» (شبكة الأدوات الاثنتي عشرة).
Future<void> openMoreTool(WidgetTester tester, String label, String name) async {
  await openTab(tester, 'الأدوات', '${name}_tab');
  await settle(tester, 300);
  final target = find.descendant(of: find.byType(AllToolsScreen), matching: find.text(label));
  await tapOn(tester, target, note: label);
  await frames(tester, name, total: const Duration(milliseconds: 500));
  await settle(tester, 500);
}

/// زر في الشريط العلوي للرئيسية (السجل، الجرس) بتلميحه.
Future<void> tapHeader(WidgetTester tester, String tooltip, String name) async {
  await tapOn(tester, find.byTooltip(tooltip).first, note: tooltip, scroll: false);
  await frames(tester, name, total: const Duration(milliseconds: 500));
  await settle(tester, 500);
}

/// سحب أفقي مُلتقط (الدوّار) بخطوات.
Future<void> swipeFrames(WidgetTester tester, Finder target, double dx, String name, {int steps = 18}) async {
  final c = tester.getCenter(target.first);
  currentLog?.add({'type': 'tap', 'x': c.dx, 'y': c.dy, 'note': 'swipe'});
  final g = await tester.startGesture(c);
  final files = <String>[];
  for (var i = 0; i < steps; i++) {
    await g.moveBy(Offset(dx / steps, 0));
    await tester.pump(const Duration(milliseconds: 33));
    final f = '${name}_${i.toString().padLeft(3, '0')}';
    await shot(tester, f, logEntry: false);
    files.add('shots/$f.png');
  }
  await g.up();
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 33));
    final f = '${name}_${(steps + i).toString().padLeft(3, '0')}';
    await shot(tester, f, logEntry: false);
    files.add('shots/$f.png');
  }
  currentLog?.add({'type': 'frames', 'name': name, 'fps': 30, 'files': files});
  await settle(tester, 300);
}

Future<void> openTool(WidgetTester tester, String label, String name) async {
  await tapOn(tester, find.text(label), note: label);
  await frames(tester, name, total: const Duration(milliseconds: 500));
  await settle(tester, 500);
}

Future<void> finish(WidgetTester tester, Demo d) async {
  currentLog?.save();
  await tester.pumpWidget(const SizedBox.shrink());
  d.ble.detection = DemoDetection.connected;
  await d.ble.disconnect();
  await tester.pump(const Duration(seconds: 12));
  d.c.dispose();
}

Future<void> step(String label, Future<void> Function() body) async {
  try {
    await body();
  } catch (e, st) {
    // ignore: avoid_print
    print('!! STEP FAILED [$label]: $e\n${st.toString().split('\n').take(6).join('\n')}');
    currentLog?.add({'type': 'error', 'step': label, 'error': '$e'});
  }
}

Future<void> settle(WidgetTester tester, [int ms = 600]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> scrollTo(WidgetTester tester, Finder target, String name, {double topMargin = 140}) async {
  // القوائم الكسولة لا تبني العناصر خارج الشاشة: نمرّر حتى يظهر الهدف.
  var k = 0;
  while (target.evaluate().isEmpty && k < 12) {
    await scrollFrames(tester, '${name}_seek$k', 420, duration: const Duration(milliseconds: 700));
    k++;
  }
  if (target.evaluate().isEmpty) throw StateError('scrollTo: not found $name');
  final top = tester.getRect(target.first).top;
  final dy = top - (54 + topMargin);
  if (dy.abs() < 8) return;
  await scrollFrames(tester, name, dy, duration: Duration(milliseconds: (600 + dy.abs() * 0.9).clamp(600, 1600).round()));
  await settle(tester, 300);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await loadAppFonts();
  });

  // -------------------------------------------------------------------------
  // V02–V04: أول تشغيل، والبحث عن الجهاز والاتصال، وكشف البروتوكول.
  testWidgets('ch01 launch, discover and connect the Freematics device', (tester) async {
    final d = await boot(tester, 'ch01', splash: true, vehicle: false, connected: false, registered: false);
    await step('splash', () async {
      await frames(tester, 'c1_splash', total: const Duration(milliseconds: 900));
      await settle(tester, 700);
      await frames(tester, 'c1_home_enter', total: const Duration(milliseconds: 900));
      await settle(tester, 400);
      await shot(tester, 'c1_home_empty');
      markRect(tester, find.byKey(const ValueKey('home-connect-button')), 'connect_btn');
      markRect(tester, find.text('إدارة الأجهزة'), 'manage_btn');
    });
    await step('device management', () async {
      await tapOn(tester, find.text('إدارة الأجهزة'), note: 'manage devices');
      await frames(tester, 'c1_to_device', total: const Duration(milliseconds: 500));
      await settle(tester, 400);
      await shot(tester, 'c1_device');
    });
    await step('scan', () async {
      await tapOn(tester, find.text('البحث عن الأجهزة'), note: 'scan');
      await frames(tester, 'c1_scanning', total: const Duration(milliseconds: 2400), fps: 15);
      await settle(tester, 1600);
      await shot(tester, 'c1_found');
      markRect(tester, find.textContaining('Freematics ONE+ Model B'), 'freematics');
    });
    await step('connect', () async {
      d.ble.detection = DemoDetection.running2;
      await tapOn(tester, find.widgetWithText(FilledButton, 'اتصال').evaluate().isNotEmpty
          ? find.widgetWithText(FilledButton, 'اتصال')
          : find.text('اتصال'), note: 'connect');
      await frames(tester, 'c1_connecting', total: const Duration(milliseconds: 2100), fps: 15);
      await tester.runAsync(() async {
        await d.ble.loadProtocolCatalog();
        await d.ble.refreshDetectionStatus();
      });
      await settle(tester, 500);
      await shot(tester, 'c1_connected');
      await scrollFrames(tester, 'c1_scroll_top', -900, duration: const Duration(milliseconds: 700));
      await settle(tester, 300);
      await shot(tester, 'c1_connected_top');
      await scrollFrames(tester, 'c1_scroll_back', 520, duration: const Duration(milliseconds: 700));
    });
    await step('detection', () async {
      final card = find.text('الاتصال بالمركبة وكشف البروتوكول');
      await scrollTo(tester, card, 'c1_scroll_detect', topMargin: 20);
      await shot(tester, 'c1_detect_run2');
      for (final (phase, name) in [
        (DemoDetection.running4, 'c1_detect_run4'),
        (DemoDetection.running6, 'c1_detect_run6'),
        (DemoDetection.connected, 'c1_detect_ok'),
      ]) {
        d.ble.detection = phase;
        await tester.runAsync(() => d.ble.refreshDetectionStatus());
        await settle(tester, 2100);
        await shot(tester, name);
      }
      markRect(tester, find.textContaining('15765'), 'protocol');
    });
    await step('manual protocol', () async {
      final dd = find.text('كشف تلقائي (مستحسن)');
      await scrollTo(tester, dd, 'c1_scroll_dropdown', topMargin: 260);
      await shot(tester, 'c1_dropdown');
      await tapOn(tester, dd, note: 'protocol menu');
      await frames(tester, 'c1_menu_open', total: const Duration(milliseconds: 400));
      await shot(tester, 'c1_menu');
      await tester.tap(find.text('كشف تلقائي (مستحسن)').last, warnIfMissed: false);
      await settle(tester, 500);
    });
    await step('tools', () async {
      await scrollTo(tester, find.text('إعادة محاولة الاتصال'), 'c1_scroll_tools', topMargin: 160);
      await shot(tester, 'c1_tools');
      markRect(tester, find.text('إعادة محاولة الاتصال'), 'retry_btn');
      await scrollTo(tester, find.text('الفيرموير'), 'c1_scroll_fw', topMargin: 10);
      await shot(tester, 'c1_firmware');
      await scrollTo(tester, find.text('إحصاءات الرابط'), 'c1_scroll_stats', topMargin: 10);
      await shot(tester, 'c1_stats');
      await scrollTo(tester, find.text('سجل الاتصال الأخير'), 'c1_scroll_log', topMargin: 10);
      await shot(tester, 'c1_log');
    });
    await finish(tester, d);
  });

  // -------------------------------------------------------------------------
  // V05–V12: انطواء بطاقة الترحيب، وتسجيل المركبة، والصورة والمواصفات،
  // والدوّار، والأدوات.
  testWidgets('ch02 register the vehicle, image, specs and the new home', (tester) async {
    final d = await boot(tester, 'ch02', vehicle: false, connected: false, registered: false, dtcs: false);
    await step('welcome collapse', () async {
      await shot(tester, 'c2_home_disc');
      d.ble.connectNow();
      await tester.pump();
      await tester.runAsync(() async {
        await d.ble.loadProtocolCatalog();
        await d.ble.refreshDetectionStatus();
      });
      await frames(tester, 'c2_collapse', total: const Duration(milliseconds: 2200));
      await settle(tester, 800);
      await dismissSnack(tester);
      await shot(tester, 'c2_home_connected');
      markRect(tester, find.descendant(of: find.byType(AppBar), matching: find.text('متصل')), 'badge');
    });
    await step('vehicle sheet', () async {
      final pickBtn = find.text('اختيار أو إضافة مركبة');
      await tapOn(tester, pickBtn.evaluate().isNotEmpty ? pickBtn : find.byTooltip('اختيار مركبة'), note: 'pick vehicle');
      await frames(tester, 'c2_sheet_open', total: const Duration(milliseconds: 450));
      await settle(tester, 600);
      await shot(tester, 'c2_sheet');
      markRect(tester, find.text('إضافة مركبة جديدة'), 'add_vehicle');
      await tapOn(tester, find.text('إضافة مركبة جديدة'), note: 'add vehicle');
      await frames(tester, 'c2_form_open', total: const Duration(milliseconds: 450));
      await settle(tester, 300);
      await shot(tester, 'c2_form');
    });
    await step('vin shortcut and read', () async {
      await tapOn(tester, find.byKey(const ValueKey('registration-vin-shortcut')), note: 'vin shortcut', scroll: false);
      await frames(tester, 'c2_to_vin', total: const Duration(milliseconds: 800));
      await settle(tester, 400);
      await shot(tester, 'c2_vin_step');
      await tapOn(tester, find.text('قراءة VIN من الجهاز'), note: 'read VIN');
      await frames(tester, 'c2_vin_read', total: const Duration(milliseconds: 600), fps: 15);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester, 1200);
      await shot(tester, 'c2_vin');
      final decoded = find.text('ما استُنتج من رقم الهيكل');
      await scrollTo(tester, decoded, 'c2_scroll_decode', topMargin: 90);
      await shot(tester, 'c2_decode');
      markRect(tester, find.ancestor(of: decoded, matching: find.byType(Container)).first, 'decode_card');
      final apply = find.byKey(const ValueKey('vin-decode-apply'));
      await tapOn(tester, apply, note: 'apply');
      await frames(tester, 'c2_apply', total: const Duration(milliseconds: 600));
      await settle(tester, 600);
      await shot(tester, 'c2_applied');
      await dismissSnack(tester);
    });
    Future<void> pick(Key key, String query, String value, String tag) async {
      await tapOn(tester, find.byKey(key), note: tag);
      await frames(tester, '${tag}_open', total: const Duration(milliseconds: 450));
      await settle(tester, 300);
      await shot(tester, '${tag}_sheet');
      final search = find.widgetWithText(TextField, 'ابحث…');
      if (search.evaluate().isNotEmpty) {
        final field = search.last;
        final typed = <String>[];
        for (var i = 1; i <= query.length; i++) {
          await tester.enterText(field, query.substring(0, i));
          await tester.pump(const Duration(milliseconds: 120));
          final f = '${tag}_type_${(i - 1).toString().padLeft(3, '0')}';
          await shot(tester, f, logEntry: false);
          typed.add('shots/$f.png');
        }
        currentLog?.add({'type': 'frames', 'name': '${tag}_type', 'fps': 6, 'files': typed});
        await settle(tester, 500);
        await shot(tester, '${tag}_search');
      }
      await tapOn(tester, find.text(value).last, note: value, scroll: false);
      await frames(tester, '${tag}_close', total: const Duration(milliseconds: 450));
      await settle(tester, 400);
    }

    await step('form top', () async {
      await scrollFrames(tester, 'c2_form_up', -3000, within: vScroll().last, duration: const Duration(milliseconds: 900));
      await settle(tester, 300);
      await shot(tester, 'c2_form_filled');
    });
    await step('make if needed', () async {
      if (find.text(demoMake).evaluate().isEmpty) await pick(const ValueKey('spec-make'), 'Toyo', demoMake, 'c2_make');
    });
    await step('model', () => pick(const ValueKey('spec-model'), 'Cam', demoModel, 'c2_model'));
    await step('year if needed', () async {
      if (find.descendant(of: find.byKey(const ValueKey('spec-year')), matching: find.text('$demoYear')).evaluate().isEmpty) {
        await pick(const ValueKey('spec-year'), '2019', '$demoYear', 'c2_year');
      }
      await shot(tester, 'c2_identity');
    });
    await step('name', () async {
      final field = find.byWidgetPredicate((w) => w is TextField && '${w.decoration?.labelText ?? ''}${w.decoration?.hintText ?? ''}'.contains('اسم المركبة'));
      await scrollTo(tester, field, 'c2_scroll_name', topMargin: 330);
      await tester.ensureVisible(field.first);
      await settle(tester, 300);
      await tapOn(tester, field, note: 'name');
      final typed = <String>[];
      for (var i = 1; i <= demoVehicleName.length; i++) {
        await tester.enterText(field.first, demoVehicleName.substring(0, i));
        await tester.pump(const Duration(milliseconds: 60));
        final f = 'c2_type_name_${(i - 1).toString().padLeft(3, '0')}';
        await shot(tester, f, logEntry: false);
        typed.add('shots/$f.png');
      }
      currentLog?.add({'type': 'frames', 'name': 'c2_type_name', 'fps': 8, 'files': typed});
      await settle(tester, 300);
      await shot(tester, 'c2_name');
    });
    await step('odometer', () async {
      final btn = find.byKey(const ValueKey('registration-read-odometer'));
      await tester.ensureVisible(btn);
      await settle(tester, 300);
      await tapOn(tester, btn, note: 'read odometer');
      await frames(tester, 'c2_odo_read', total: const Duration(milliseconds: 600), fps: 15);
      await settle(tester, 500);
      await shot(tester, 'c2_odometer');
      markRect(tester, find.byKey(const ValueKey('registration-odometer')), 'odo_field');
    });
    await step('save', () async {
      final save = find.text('حفظ المركبة');
      await tester.ensureVisible(save);
      await settle(tester, 300);
      await shot(tester, 'c2_before_save');
      await tapOn(tester, save, note: 'save');
      await frames(tester, 'c2_saving', total: const Duration(milliseconds: 900), fps: 15);
      await settle(tester, 1200);
      await shot(tester, 'c2_saved');
      final result = find.textContaining(demoVin);
      markRect(tester, result.last, 'result_tile');
      final tile = find.ancestor(of: result.last, matching: find.byType(ListTile));
      await tapOn(tester, tile.evaluate().isNotEmpty ? tile : result.last, note: 'select vehicle');
      await frames(tester, 'c2_selected', total: const Duration(milliseconds: 700));
      await settle(tester, 900);
      await decodeImages(tester);
      await settle(tester, 6000);
      await dismissSnack(tester);
      await shot(tester, 'c2_home_vehicle');
    });
    await step('vehicle card details', () async {
      // التفاصيل مطوية خلف «عرض المزيد» في بطاقة المركبة.
      final more = find.byKey(const ValueKey('vehicle-card-more'));
      await scrollTo(tester, more, 'c2_scroll_more', topMargin: 380);
      await tapOn(tester, find.descendant(of: more, matching: find.text('عرض المزيد')), note: 'show more');
      await settle(tester, 500);
      await scrollTo(tester, find.text('رقم الهيكل (VIN)'), 'c2_scroll_card', topMargin: 380);
      await shot(tester, 'c2_card');
      markRect(tester, find.text('سنة الصنع'), 'card_year');
      markRect(tester, find.text('رقم الهيكل (VIN)'), 'card_vin');
      await scrollHomeTop(tester, 'c2_card_top');
    });
    await step('custom image', () async {
      final edit = find.byTooltip('تعديل صورة المركبة');
      await tester.ensureVisible(edit.first);
      await settle(tester, 300);
      final c = tester.getCenter(edit.first);
      currentLog?.add({'type': 'tap', 'x': c.dx, 'y': c.dy, 'note': 'edit image'});
      final ctx = tester.element(find.byType(HomeScreen));
      unawaited(showVehicleImageOptions(ctx,
          vehicleKey: 'vehicle:$demoVehicleServerId',
          vehicleName: demoVehicleName,
          pick: (_) async => demoCarJpeg()));
      await frames(tester, 'c2_img_sheet_open', total: const Duration(milliseconds: 450));
      await shot(tester, 'c2_img_sheet');
      await tapOn(tester, find.text('اختيار من المعرض'), note: 'gallery');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await frames(tester, 'c2_crop_open', total: const Duration(milliseconds: 500));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
      await settle(tester, 500);
      await shot(tester, 'c2_crop');
      await tapOn(tester, find.text('قص ومعاينة'), note: 'crop');
      for (var i = 0; i < 30 && find.text('استخدام هذه الصورة').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await settle(tester, 500);
      await decodeImages(tester, 6);
      await shot(tester, 'c2_crop_preview');
      await tapOn(tester, find.text('استخدام هذه الصورة'), note: 'use image');
      for (var i = 0; i < 20 && find.text('استخدام هذه الصورة').evaluate().isNotEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await frames(tester, 'c2_img_back', total: const Duration(milliseconds: 600));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await settle(tester, 800);
      await decodeImages(tester);
      await scrollHomeTop(tester, 'c2_scroll_top');
      await decodeImages(tester);
      await shot(tester, 'c2_home_image');
      await settle(tester, 6000);
      await dismissSnack(tester);
    });
    await step('vehicle specs', () async {
      final row = find.text('المواصفات');
      await scrollTo(tester, row, 'c2_scroll_specs', topMargin: 420);
      await shot(tester, 'c2_specs_row');
      await tapOn(tester, row, note: 'specs');
      await frames(tester, 'c2_specs_open', total: const Duration(milliseconds: 500));
      await settle(tester, 500);
      await shot(tester, 'c2_specs_sheet');
      final eng = find.textContaining('A25A-FKS');
      if (eng.evaluate().isNotEmpty) {
        await tester.ensureVisible(eng.first);
        await settle(tester, 300);
        await tapOn(tester, eng.first, note: 'engine', scroll: false);
        await settle(tester, 400);
      }
      for (final label in ['بنزين', 'أوتوماتيك']) {
        final f = find.text(label);
        if (f.evaluate().isEmpty) continue;
        await tester.ensureVisible(f.first);
        await settle(tester, 300);
        await tapOn(tester, f.first, note: label, scroll: false);
        await settle(tester, 400);
      }
      final engine = find.textContaining('L ');
      await shot(tester, 'c2_specs_filled');
      final save = find.byKey(const ValueKey('vehicle-specs-save'));
      await tester.ensureVisible(save);
      await settle(tester, 300);
      await shot(tester, 'c2_specs_ready');
      markRect(tester, save, 'specs_save');
      await tapOn(tester, save, note: 'save specs', scroll: false);
      await frames(tester, 'c2_specs_saving', total: const Duration(milliseconds: 700));
      await settle(tester, 600);
      await shot(tester, 'c2_specs_saved');
      engine.evaluate();
      await settle(tester, 6000);
      await dismissSnack(tester);
    });
    await step('quick tools and tools tab', () async {
      final header = find.text('الأكثر استخداماً — وكل الأدوات في «الأدوات»');
      await scrollTo(tester, header, 'c2_scroll_tools', topMargin: 330);
      await shot(tester, 'c2_tools');
      final more = find.descendant(of: find.byType(HomeQuickToolsSection), matching: find.text('عرض المزيد'));
      markRect(tester, more, 'view_more');
      await tapOn(tester, more, note: 'view more');
      await frames(tester, 'c2_to_tools_tab', total: const Duration(milliseconds: 600));
      await settle(tester, 500);
      await shot(tester, 'c2_tools_tab');
      markRect(tester, find.byType(GridView).evaluate().isNotEmpty ? find.byType(GridView) : find.byType(AllToolsScreen), 'tools_grid');
      markRect(tester, find.byType(NavigationBar), 'navbar');
    });
    await finish(tester, d);
  });

  // -------------------------------------------------------------------------
  // V13–V19: الفحص الشامل، واللافتة الحرجة، والنتيجة، ومسح الأكواد،
  // والأنظمة، وبطاقات الأعطال وتفاصيلها.
  testWidgets('ch03 comprehensive scan, systems and faults', (tester) async {
    final d = await boot(tester, 'ch03', dtcs: false);
    await step('home ready', () async {
      final tool = find.descendant(of: find.byType(HomeQuickToolsSection), matching: find.text('الفحص الشامل'));
      await scrollTo(tester, tool, 'c3_scroll_tool', topMargin: 330);
      await shot(tester, 'c3_home');
    });
    await step('open scanner', () async {
      await tapOn(tester, find.descendant(of: find.byType(HomeQuickToolsSection), matching: find.text('الفحص الشامل')), note: 'full scan');
      await frames(tester, 'c3_to_scanner', total: const Duration(milliseconds: 500));
      await settle(tester, 400);
      await shot(tester, 'c3_scanner');
      markRect(tester, find.text('بدء الفحص الشامل'), 'start_scan');
    });
    await step('scanner empty state', () async {
      final empty = find.text('لم يُجرَ فحص شامل بعد');
      await scrollTo(tester, empty, 'c3_scroll_empty', topMargin: 330);
      await shot(tester, 'c3_scanner_empty');
      await scrollFrames(tester, 'c3_scroll_empty_back', -2000, duration: const Duration(milliseconds: 600));
      await settle(tester, 300);
    });
    await step('run scan', () async {
      d.ble.scanDelay = const Duration(milliseconds: 260);
      d.ble.dtcsPresent = true;
      await tapOn(tester, find.text('بدء الفحص الشامل'), note: 'start scan');
      final files = <String>[];
      var i = 0;
      while (i < 160) {
        final f = 'c3_scan_${i.toString().padLeft(3, '0')}';
        await shot(tester, f, logEntry: false);
        files.add('shots/$f.png');
        await tester.pump(const Duration(milliseconds: 100));
        i++;
        if (find.textContaining('نتيجة الفحص').evaluate().isNotEmpty) break;
      }
      currentLog?.add({'type': 'frames', 'name': 'c3_scan', 'fps': 10, 'files': files});
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1500)));
      await settle(tester, 1500);
      await shot(tester, 'c3_result');
    });
    await step('acknowledge critical', () async {
      final ack = find.text('تم الاطلاع');
      if (ack.evaluate().isNotEmpty) {
        await settle(tester, 1500);
        await shot(tester, 'c3_banner');
        await tapOn(tester, ack, note: 'acknowledge', scroll: false);
        await frames(tester, 'c3_ack', total: const Duration(milliseconds: 450));
        await settle(tester, 1200);
        await dismissSnack(tester, name: 'c3_swipe_snack');
        await shot(tester, 'c3_result_clean');
      }
    });
    await step('result sections', () async {
      for (var k = 0; k < 9; k++) {
        await scrollFrames(tester, 'c3_res_scroll_$k', 600, duration: const Duration(milliseconds: 1200));
        await settle(tester, 200);
        await shot(tester, 'c3_sec_$k');
      }
    });
    await step('clear codes dialogs', () async {
      await scrollTo(tester, find.text('الإجراءات'), 'c3_scroll_actions', topMargin: 10);
      await shot(tester, 'c3_actions');
      final clr = find.text('مسح الأكواد');
      await scrollTo(tester, clr, 'c3_scroll_clear', topMargin: 520);
      await shot(tester, 'c3_clear_btn');
      await tapOn(tester, clr.last, note: 'clear codes');
      await frames(tester, 'c3_clear_dlg1_open', total: const Duration(milliseconds: 400));
      await settle(tester, 300);
      await shot(tester, 'c3_clear_dlg1');
      await tapOn(tester, find.text('متابعة').last, note: 'continue', scroll: false);
      await frames(tester, 'c3_clear_dlg2_open', total: const Duration(milliseconds: 400));
      await settle(tester, 300);
      await shot(tester, 'c3_clear_dlg2');
      await tapOn(tester, find.byType(CheckboxListTile).last, note: 'acknowledge', scroll: false);
      await frames(tester, 'c3_clear_check', total: const Duration(milliseconds: 300));
      await shot(tester, 'c3_clear_checked');
      markRect(tester, find.byType(CheckboxListTile).last, 'clear_check');
      await tapOn(tester, find.text('إلغاء').last, note: 'cancel', scroll: false);
      await frames(tester, 'c3_clear_cancel', total: const Duration(milliseconds: 450));
      await settle(tester, 400);
      await goBack(tester, 'c3_back_scanner');
      await settle(tester, 500);
      await dismissSnack(tester);
    });
    await step('systems screen', () async {
      await openMoreTool(tester, 'أنظمة المركبة', 'c3_to_systems');
      await settle(tester, 400);
      await shot(tester, 'c3_systems');
      markRect(tester, find.textContaining('الوسائد الهوائية'), 'srs_row');
      await scrollFrames(tester, 'c3_systems_scroll', 420, duration: const Duration(milliseconds: 900));
      await shot(tester, 'c3_systems2');
      await goBack(tester, 'c3_back_systems');
    });
    await step('faults tab', () async {
      // تحليل ذكي جديد يستغرق ثوانٍ: يظهر الإرشاد المبدئي أولاً ثم النتيجة.
      d.c.dtcAnalysisDelay = const Duration(seconds: 6);
      unawaited(d.c.analyzeDtcCodes(d.c.dtcCodes, force: true));
      await tester.pump();
      await openTab(tester, 'الأدوات', 'c3_to_tools');
      await tapOn(tester, find.byKey(const ValueKey('tool-grid-item:faults')), note: 'faults');
      await settle(tester, 600);
      await settle(tester, 600);
      await dismissSnack(tester);
      await shot(tester, 'c3_faults_pending');
      final bar = find.textContaining('جارٍ تحليل');
      if (bar.evaluate().isNotEmpty) markRect(tester, bar.first, 'pending_card');
      final cause = find.text('السبب المرجّح');
      for (var i = 0; i < 200 && d.c.dtcAnalysisLoading; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      cause.evaluate();
      await ackCritical(tester, d);
      await frames(tester, 'c3_faults_load', total: const Duration(milliseconds: 1000), fps: 15);
      await settle(tester, 800);
      await dismissSnack(tester);
      await shot(tester, 'c3_faults');
      markRect(tester, find.text('السبب المرجّح').evaluate().isNotEmpty ? find.text('السبب المرجّح') : find.text('P0301'), 'fault_cause');
      await scrollFrames(tester, 'c3_faults_scroll', 520, duration: const Duration(milliseconds: 1100));
      await shot(tester, 'c3_faults2');
      await scrollFrames(tester, 'c3_faults_up', -2000, duration: const Duration(milliseconds: 600));
    });
    await step('fault details', () async {
      final title = find.text('خلل في احتراق الأسطوانة الأولى');
      await scrollTo(tester, title, 'c3_scroll_p0301', topMargin: 250);
      await tapOn(tester, title.first, note: 'P0301');
      await frames(tester, 'c3_to_details', total: const Duration(milliseconds: 500));
      await settle(tester, 800);
      await shot(tester, 'c3_details');
      for (var k = 0; k < 4; k++) {
        await scrollFrames(tester, 'c3_details_scroll_$k', 560, duration: const Duration(milliseconds: 1100));
        await shot(tester, 'c3_details${k + 2}');
      }
      final related = find.textContaining('مرتبط');
      if (related.evaluate().isNotEmpty) {
        await scrollTo(tester, related.first, 'c3_scroll_related', topMargin: 200);
        await shot(tester, 'c3_related');
        markRect(tester, related.first, 'related');
      }
    });
    await finish(tester, d);
  });

  // -------------------------------------------------------------------------
  // V20–V25: البيانات الحية، والقراءة غير الطبيعية، وتسجيل الجلسة،
  // والتنبيهات، والمراقبة والحدود.
  testWidgets('ch04 live data, smart alerts and notifications', (tester) async {
    final d = await boot(tester, 'ch04', scanned: true);
    final b = d.ble;
    await step('open live', () async {
      await openMoreTool(tester, 'البيانات الحية', 'c4_to_live');
      await shot(tester, 'c4_live_wait');
      await frames(tester, 'c4_live_fill', total: const Duration(milliseconds: 3000), fps: 15);
      await shot(tester, 'c4_live');
    });
    await step('rev', () async {
      b..rpm = 2450..load = 41..throttle = 27..maf = 11.8..map = 52..timing = 22;
      await frames(tester, 'c4_rev_up', total: const Duration(milliseconds: 2400), fps: 15);
      b..rpm = 3100..load = 48..throttle = 33..maf = 15.2;
      await frames(tester, 'c4_rev_up2', total: const Duration(milliseconds: 1800), fps: 15);
      await shot(tester, 'c4_rev');
      b..rpm = 790..load = 23..throttle = 15.3..maf = 3.6..map = 33..timing = 9.5;
      await frames(tester, 'c4_rev_down', total: const Duration(milliseconds: 2400), fps: 15);
    });
    await step('category chip', () async {
      await scrollTo(tester, find.text('كل القراءات'), 'c4_scroll_chips', topMargin: 10);
      await shot(tester, 'c4_all');
      final chip = find.descendant(of: find.byType(ChoiceChip), matching: find.textContaining('درجات الحرارة'));
      await tapOn(tester, chip.first, note: 'temperature chip');
      await frames(tester, 'c4_chip', total: const Duration(milliseconds: 600));
      await settle(tester, 500);
      await shot(tester, 'c4_chip_temp');
      markRect(tester, find.textContaining('حرارة سائل التبريد'), 'coolant_tile');
    });
    await step('recording', () async {
      await scrollFrames(tester, 'c4_rec_top', -4000, duration: const Duration(milliseconds: 600));
      await settle(tester, 300);
      await shot(tester, 'c4_rec_ready');
      await tapOn(tester, find.widgetWithText(OutlinedButton, 'تسجيل'), note: 'record', scroll: false);
      await frames(tester, 'c4_rec_start', total: const Duration(milliseconds: 2400), fps: 10);
      await settle(tester, 4000);
      await shot(tester, 'c4_recording');
      final stop = find.text('إيقاف وحفظ');
      await scrollTo(tester, stop, 'c4_scroll_rec', topMargin: 330);
      await settle(tester, 1500);
      await shot(tester, 'c4_rec_bar');
      await tapOn(tester, stop, note: 'stop and save');
      await frames(tester, 'c4_rec_saved', total: const Duration(milliseconds: 900));
      await settle(tester, 700);
      await shot(tester, 'c4_rec_card');
      await settle(tester, 6500);
      await dismissSnack(tester);
    });
    await step('overheat alert', () async {
      await scrollFrames(tester, 'c4_live_top', -4000, duration: const Duration(milliseconds: 700));
      final files = <String>[];
      var i = 0;
      for (final temp in [96, 100, 104, 107, 109, 111, 112, 113, 114, 114, 114, 114]) {
        b.coolant = temp.toDouble();
        for (var k = 0; k < 8; k++) {
          await tester.pump(const Duration(milliseconds: 125));
          if (k.isEven) {
            final f = 'c4_heat_${i.toString().padLeft(3, '0')}';
            await shot(tester, f, logEntry: false);
            files.add('shots/$f.png');
            i++;
          }
        }
      }
      currentLog?.add({'type': 'frames', 'name': 'c4_heat', 'fps': 4, 'files': files});
      await shot(tester, 'c4_heat_alert');
      await dismissSnack(tester, name: 'c4_swipe1');
    });
    await step('critical alert', () async {
      final files = <String>[];
      var i = 0;
      for (final temp in [116, 118, 121, 122, 122, 122, 122, 122]) {
        b.coolant = temp.toDouble();
        for (var k = 0; k < 8; k++) {
          await tester.pump(const Duration(milliseconds: 125));
          if (k.isEven) {
            final f = 'c4_crit_${i.toString().padLeft(3, '0')}';
            await shot(tester, f, logEntry: false);
            files.add('shots/$f.png');
            i++;
          }
        }
      }
      currentLog?.add({'type': 'frames', 'name': 'c4_crit', 'fps': 4, 'files': files});
      await shot(tester, 'c4_critical');
    });
    await step('anomaly sheet', () async {
      await settle(tester, 3000);
      final ack = find.text('تم الاطلاع');
      if (ack.evaluate().isNotEmpty) {
        await tapOn(tester, ack.first, note: 'acknowledge', scroll: false);
        await frames(tester, 'c4_ack_heat', total: const Duration(milliseconds: 450));
        await settle(tester, 600);
      }
      await dismissSnack(tester);
      final tile = find.textContaining('حرارة سائل التبريد');
      await scrollTo(tester, tile, 'c4_scroll_coolant', topMargin: 300);
      await tapOn(tester, tile.first, note: 'coolant detail');
      await frames(tester, 'c4_anom_open', total: const Duration(milliseconds: 500));
      await settle(tester, 700);
      await shot(tester, 'c4_anom');
      for (var k = 0; k < 2; k++) {
        await scrollFrames(tester, 'c4_anom_scroll_$k', 480, within: find.byType(Scrollable).last, duration: const Duration(milliseconds: 1100));
        await settle(tester, 200);
        await shot(tester, 'c4_anom${k + 2}');
      }
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await settle(tester, 800);
    });
    await step('notifications', () async {
      await goBack(tester, 'c4_back_home');
      await openTab(tester, 'الرئيسية', 'c4_to_home');
      await scrollHomeTop(tester, 'c4_home_top');
      await dismissSnack(tester);
      await waitConnected(tester, d);
      await decodeImages(tester);
      await shot(tester, 'c4_home_alerts');
      final bell = find.byTooltip('التنبيهات');
      await tapOn(tester, bell.evaluate().isNotEmpty ? bell.first : find.byIcon(Icons.notifications_rounded).first, note: 'bell', scroll: false);
      await frames(tester, 'c4_to_notifs', total: const Duration(milliseconds: 500));
      await settle(tester, 600);
      await waitConnected(tester, d);
      await shot(tester, 'c4_notifs');
    });
    await step('notification filter and swipe', () async {
      await tapOn(tester, find.byTooltip('تصفية حسب الخطورة'), note: 'severity filter', scroll: false);
      await frames(tester, 'c4_sev_open', total: const Duration(milliseconds: 400));
      await settle(tester, 300);
      await shot(tester, 'c4_sev_menu');
      await tapOn(tester, find.text('حرج').last, note: 'critical', scroll: false);
      await frames(tester, 'c4_sev_pick', total: const Duration(milliseconds: 500));
      await settle(tester, 500);
      await shot(tester, 'c4_notifs_critical');
      markRect(tester, find.byTooltip('مسح التصفية'), 'filter_bar');
      await tapOn(tester, find.byTooltip('مسح التصفية'), note: 'clear filter', scroll: false);
      await frames(tester, 'c4_filter_clear', total: const Duration(milliseconds: 450));
      await settle(tester, 500);
      await scrollFrames(tester, 'c4_notifs_down', 420, duration: const Duration(milliseconds: 900));
      await settle(tester, 300);
      final cards = find.byType(Dismissible);
      final target = cards.at(cards.evaluate().length > 2 ? 2 : 0);
      final c = tester.getCenter(target);
      currentLog?.add({'type': 'tap', 'x': c.dx, 'y': c.dy, 'note': 'swipe delete'});
      final g = await tester.startGesture(c);
      final files = <String>[];
      for (var i = 0; i < 14; i++) {
        await g.moveBy(const Offset(-26, 0));
        await tester.pump(const Duration(milliseconds: 33));
        final f = 'c4_swipe_del_${i.toString().padLeft(3, '0')}';
        await shot(tester, f, logEntry: false);
        files.add('shots/$f.png');
      }
      await g.up();
      currentLog?.add({'type': 'frames', 'name': 'c4_swipe_del', 'fps': 30, 'files': files});
      await frames(tester, 'c4_swipe_del_end', total: const Duration(milliseconds: 700));
      await settle(tester, 400);
      await shot(tester, 'c4_notif_deleted');
      await dismissSnack(tester);
    });
    await step('monitoring settings', () async {
      final prefs = find.byTooltip('تفضيلات التنبيهات');
      if (prefs.evaluate().isNotEmpty) {
        await tapOn(tester, prefs, note: 'alert prefs', scroll: false);
        await frames(tester, 'c4_prefs_open', total: const Duration(milliseconds: 450));
        await shot(tester, 'c4_prefs');
        final mon = find.text('المراقبة التلقائية والصوت والحدود');
        if (mon.evaluate().isNotEmpty) {
          await tapOn(tester, mon, note: 'monitoring');
          await frames(tester, 'c4_to_monitoring', total: const Duration(milliseconds: 500));
          await settle(tester, 500);
          await waitConnected(tester, d);
          await shot(tester, 'c4_monitoring');
          await scrollFrames(tester, 'c4_mon_scroll', 650, duration: const Duration(milliseconds: 1300));
          await shot(tester, 'c4_monitoring2');
        }
      }
    });
    await step('thresholds', () async {
      await scrollTo(tester, find.text('الوقود منخفض'), 'c4_scroll_limits', topMargin: 150);
      await shot(tester, 'c4_limits');
      final plus = find.byTooltip('زيادة حرارة المحرك فوق المعتاد');
      for (var i = 0; i < 2; i++) {
        await tapOn(tester, plus, note: 'increase', scroll: i == 0);
        await frames(tester, 'c4_limit_plus_$i', total: const Duration(milliseconds: 400));
      }
      await settle(tester, 300);
      await shot(tester, 'c4_limits_changed');
      markRect(tester, find.text('حرارة المحرك فوق المعتاد'), 'limit_row');
      final save = find.text('حفظ الحدود');
      await tapOn(tester, save, note: 'save limits');
      await frames(tester, 'c4_limits_saving', total: const Duration(milliseconds: 700));
      await settle(tester, 600);
      await shot(tester, 'c4_limits_saved');
    });
    await finish(tester, d);
  });

  // -------------------------------------------------------------------------
  // V29–V30: السجل من الشريط العلوي، والتحليل الذكي للجلسات.
  testWidgets('ch05 history and multi-session AI analysis', (tester) async {
    final d = await boot(tester, 'ch05', scanned: true);
    await step('carousel', () async {
      // الأخيرة: صفحات الدوّار (بطاقة المركبة فوقه لها صفحتا المجسّم والصورة).
      final pv = find.byType(PageView).last;
      await scrollTo(tester, pv, 'c5_scroll_carousel', topMargin: 60);
      await settle(tester, 1500);
      await shot(tester, 'c5_car_fav');
      markRect(tester, find.byKey(const ValueKey('carousel-indicator-0')), 'car_dots');
      // RTL: الصفحة التالية بالسحب نحو اليمين.
      await swipeFrames(tester, pv, 260, 'c5_swipe1');
      await settle(tester, 600);
      await shot(tester, 'c5_car_health');
      await swipeFrames(tester, pv, 260, 'c5_swipe2');
      await settle(tester, 600);
      await shot(tester, 'c5_car_maint');
    });
    await step('home top', () async {
      await scrollHomeTop(tester, 'c5_car_top');
    });
    await step('history header', () async {
      await shot(tester, 'c5_home');
      markRect(tester, find.byKey(const ValueKey('header-history-button')), 'history_btn');
      await tapOn(tester, find.byKey(const ValueKey('header-history-button')), note: 'history', scroll: false);
      await frames(tester, 'c5_to_history', total: const Duration(milliseconds: 500));
      await settle(tester, 600);
      await shot(tester, 'c5_history');
    });
    await step('history search', () async {
      final field = find.widgetWithText(TextField, 'بحث في السجل');
      markRect(tester, field, 'search_field');
      await tapOn(tester, field, note: 'search', scroll: false);
      const q = 'P0301';
      final files = <String>[];
      for (var i = 1; i <= q.length; i++) {
        await tester.enterText(field, q.substring(0, i));
        await tester.pump(const Duration(milliseconds: 90));
        final f = 'c5_search_type_${(i - 1).toString().padLeft(3, '0')}';
        await shot(tester, f, logEntry: false);
        files.add('shots/$f.png');
      }
      currentLog?.add({'type': 'frames', 'name': 'c5_search_type', 'fps': 8, 'files': files});
      await settle(tester, 800);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester, 400);
      await shot(tester, 'c5_search');
      final card = find.textContaining('قراءة أكواد الأعطال');
      await tapOn(tester, card.first, note: 'record details', scroll: false);
      await frames(tester, 'c5_hist_sheet_open', total: const Duration(milliseconds: 500));
      await settle(tester, 500);
      await shot(tester, 'c5_hist_sheet');
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await settle(tester, 600);
      await goBack(tester, 'c5_back_history');
    });
    await step('health record', () async {
      final btn = find.text('سجل الصحة');
      await scrollTo(tester, btn, 'c5_scroll_hr', topMargin: 380);
      await tapOn(tester, btn, note: 'health record');
      await frames(tester, 'c5_to_hr', total: const Duration(milliseconds: 500));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester, 1200);
      await shot(tester, 'c5_health_record');
      await goBack(tester, 'c5_back_hr');
      await scrollHomeTop(tester, 'c5_home_top');
    });
    await step('open analysis', () async {
      await openMoreTool(tester, 'التحليل الذكي للجلسات', 'c5_to_ai');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester, 900);
      await shot(tester, 'c5_ai_sessions');
    });
    await step('select sessions', () async {
      final boxes = find.byType(Checkbox);
      final n = boxes.evaluate().length;
      for (var i = 0; i < n && i < 4; i++) {
        final cb = tester.widget<Checkbox>(boxes.at(i));
        if (cb.value == true) continue;
        await tapOn(tester, boxes.at(i), note: 'select', scroll: false);
        await frames(tester, 'c5_select_$i', total: const Duration(milliseconds: 260));
      }
      await settle(tester, 300);
      await shot(tester, 'c5_selected');
    });
    await step('send analysis', () async {
      final preview = find.text('معاينة ما سيُرسل');
      await scrollTo(tester, preview, 'c5_scroll_preview', topMargin: 420);
      await tapOn(tester, preview, note: 'preview payload');
      await frames(tester, 'c5_preview_open', total: const Duration(milliseconds: 450));
      await settle(tester, 500);
      await shot(tester, 'c5_preview');
      final send = find.text('إرسال للتحليل على الخادم');
      await tapOn(tester, send, note: 'send');
      await frames(tester, 'c5_sending', total: const Duration(milliseconds: 1500), fps: 15);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await settle(tester, 1500);
      await shot(tester, 'c5_result');
      for (var k = 0; k < 4; k++) {
        await scrollFrames(tester, 'c5_result_scroll_$k', 600, duration: const Duration(milliseconds: 1200));
        await shot(tester, 'c5_result${k + 2}');
        final p1 = find.textContaining('فحص دائرة الوسادة الهوائية لدى مختص');
        if (p1.evaluate().isNotEmpty && k == 2) markRect(tester, p1.first, 'priority1');
      }
    });
    await finish(tester, d);
  });

  // -------------------------------------------------------------------------
  // V31–V32: «اسأل عن سيارتك...» من الرئيسية، وتبويب المساعد، والإجابة.
  testWidgets('ch06 AI vehicle assistant conversation', (tester) async {
    final d = await boot(tester, 'ch06', scanned: true);
    await step('assistant tab glimpse', () async {
      await openTab(tester, 'اسأل AI', 'c6_to_ai_tab');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester, 1200);
      await shot(tester, 'c6_ai_tab');
      await scrollFrames(tester, 'c6_ai_tab_scroll', 450, duration: const Duration(milliseconds: 1100));
      await shot(tester, 'c6_ai_tab2');
      await openTab(tester, 'الرئيسية', 'c6_to_home');
      await settle(tester, 400);
      await shot(tester, 'c6_home');
      markRect(tester, find.text('اسأل عن سيارتك...'), 'ask_bar');
    });
    await step('quick bar', () async {
      await tapOn(tester, find.text('اسأل عن سيارتك...'), note: 'ask bar', scroll: false);
      await frames(tester, 'c6_to_chat', total: const Duration(milliseconds: 700));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester, 800);
      await shot(tester, 'c6_chat_empty');
    });
    await step('type question', () async {
      final field = find.byType(TextField).last;
      await tapOn(tester, field, note: 'input', scroll: false);
      await settle(tester, 300);
      const q = 'لماذا يتكرر عطل P0301 في سيارتي؟';
      final files = <String>[];
      for (var i = 2; i <= q.length; i += 2) {
        await tester.enterText(field, q.substring(0, i));
        await tester.pump(const Duration(milliseconds: 40));
        final f = 'c6_type_${files.length.toString().padLeft(3, '0')}';
        await shot(tester, f, logEntry: false);
        files.add('shots/$f.png');
      }
      await tester.enterText(field, q);
      await tester.pump();
      currentLog?.add({'type': 'frames', 'name': 'c6_type', 'fps': 15, 'files': files});
      await shot(tester, 'c6_typed');
    });
    await step('send and stream', () async {
      await tapOn(tester, find.byTooltip('إرسال'), note: 'send', scroll: false);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await settle(tester, 300);
      final be = d.backend;
      final id = be.lastAssistantRequestId ?? 'req-1';
      final sink = be.assistantStream!;
      sink.add(DemoBackend.sse('ack', {'requestId': id, 'conversationId': DemoBackend.conversationId, 'userMessageId': 'mu-1', 'assistantMessageId': 'ma-1'}));
      sink.add(DemoBackend.sse('status', {'requestId': id, 'stage': 'retrieving_context'}));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await frames(tester, 'c6_thinking', total: const Duration(milliseconds: 900), fps: 15);
      const text = DemoBackend.assistantMarkdown;
      final files = <String>[];
      var seq = 0;
      for (var i = 0; i < text.length; i += 14) {
        sink.add(DemoBackend.sse('delta', {'requestId': id, 'seq': ++seq, 'text': text.substring(i, (i + 14).clamp(0, text.length))}));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pump(const Duration(milliseconds: 66));
        final f = 'c6_stream_${files.length.toString().padLeft(3, '0')}';
        await shot(tester, f, logEntry: false);
        files.add('shots/$f.png');
      }
      currentLog?.add({'type': 'frames', 'name': 'c6_stream', 'fps': 15, 'files': files});
      sink.add(DemoBackend.sse('message', {'requestId': id, 'message': be.assistantAnswer('ma-1')}));
      sink.add(DemoBackend.sse('done', {'requestId': id}));
      await sink.close();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await settle(tester, 1000);
      await shot(tester, 'c6_answer');
    });
    await step('read answer', () async {
      for (var k = 0; k < 4; k++) {
        await scrollFrames(tester, 'c6_answer_scroll_$k', 520, within: find.byType(Scrollable).first, duration: const Duration(milliseconds: 1200));
        await shot(tester, 'c6_answer${k + 2}');
      }
    });
    await step('suggested action', () async {
      final act = find.text('افتح جدول الصيانة');
      if (act.evaluate().isNotEmpty) {
        markRect(tester, act, 'action_btn');
        await tapOn(tester, act, note: 'open maintenance');
        await frames(tester, 'c6_to_maintenance', total: const Duration(milliseconds: 600));
        await settle(tester, 800);
        await shot(tester, 'c6_maintenance');
      }
    });
    await finish(tester, d);
  });

  // -------------------------------------------------------------------------
  // V28, V33–V35: مركز الصيانة، وسجل العداد، وخط الأساس، وتبويب الصحة.
  testWidgets('ch07 maintenance, odometer, baseline and health score', (tester) async {
    final d = await boot(tester, 'ch07', scanned: true, ecuOdometer: false);
    await step('maintenance', () async {
      final tool = find.descendant(of: find.byType(HomeQuickToolsSection), matching: find.text('مركز الصيانة'));
      await scrollTo(tester, tool, 'c7_scroll_tools', topMargin: 330);
      await openTool(tester, 'مركز الصيانة', 'c7_to_maint');
      await shot(tester, 'c7_maint');
    });
    await step('log service', () async {
      final logBtn = find.widgetWithText(TextButton, 'تسجيل');
      await scrollTo(tester, logBtn, 'c7_scroll_log', topMargin: 330);
      await shot(tester, 'c7_due');
      markRect(tester, find.ancestor(of: logBtn.first, matching: find.byType(Row)).first, 'due_row');
      await tapOn(tester, logBtn.first, note: 'log service');
      await frames(tester, 'c7_log_open', total: const Duration(milliseconds: 450));
      await settle(tester, 500);
      await shot(tester, 'c7_log_dialog');
      await tapOn(tester, find.text('تسجيل').last, note: 'save service', scroll: false);
      await frames(tester, 'c7_log_saving', total: const Duration(milliseconds: 900), fps: 15);
      await settle(tester, 800);
      await shot(tester, 'c7_logged');
      await settle(tester, 6000);
      await dismissSnack(tester);
      await scrollFrames(tester, 'c7_log_up', -3000, duration: const Duration(milliseconds: 600));
      await settle(tester, 300);
    });
    await step('odometer history', () async {
      final hist = find.byKey(const ValueKey('odometer-history'));
      await shot(tester, 'c7_odo_card');
      await tapOn(tester, hist, note: 'odometer history');
      await frames(tester, 'c7_odo_open', total: const Duration(milliseconds: 500));
      await settle(tester, 700);
      await shot(tester, 'c7_odo_history');
      final synced = find.text('متزامن مع الخادم');
      if (synced.evaluate().isNotEmpty) markRect(tester, synced.first, 'odo_synced');
      final trip = find.text('رحلة مسجّلة');
      if (trip.evaluate().isNotEmpty) markRect(tester, trip.first, 'odo_trip');
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await settle(tester, 600);
      await goBack(tester, 'c7_back_maint');
    });
    await step('baseline', () async {
      await openMoreTool(tester, 'خط الأساس', 'c7_to_baseline');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester, 900);
      await shot(tester, 'c7_baseline_local');
      final refresh = find.byTooltip('تحديث من الخادم');
      if (refresh.evaluate().isNotEmpty) {
        await tapOn(tester, refresh, note: 'fetch baseline', scroll: false);
        await frames(tester, 'c7_baseline_fetch', total: const Duration(milliseconds: 700), fps: 15);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await settle(tester, 1200);
      }
      await shot(tester, 'c7_baseline');
      for (var k = 0; k < 4; k++) {
        await scrollFrames(tester, 'c7_base_scroll_$k', 580, duration: const Duration(milliseconds: 1200));
        await shot(tester, 'c7_baseline${k + 2}');
      }
      await goBack(tester, 'c7_back_baseline');
    });
    await step('health tab', () async {
      await openTab(tester, 'الأدوات', 'c7_to_tools');
      await tapOn(tester, find.byKey(const ValueKey('tool-grid-item:health')), note: 'health');
      await settle(tester, 600);
      await frames(tester, 'c7_health_anim', total: const Duration(milliseconds: 1200));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(tester, 800);
      await shot(tester, 'c7_health');
      for (var k = 0; k < 10; k++) {
        await scrollFrames(tester, 'c7_health_scroll_$k', 600, duration: const Duration(milliseconds: 1200));
        await shot(tester, 'c7_health${k + 2}');
      }
    });
    await finish(tester, d);
  });

  // -------------------------------------------------------------------------
  // V26–V27, V36–V38: الرحلات ومسارها، والتقارير، والمزامنة ومعلومات
  // الصفحة، والإعدادات.
  testWidgets('ch08 trips, route, reports, sync and settings', (tester) async {
    final d = await boot(tester, 'ch08', scanned: true, ecuOdometer: false);
    await step('trips', () async {
      final tool = find.descendant(of: find.byType(HomeQuickToolsSection), matching: find.text('الرحلات'));
      await scrollTo(tester, tool, 'c8_scroll_trips_tool', topMargin: 330);
      await openTool(tester, 'الرحلات', 'c8_to_trips');
      await settle(tester, 600);
      await shot(tester, 'c8_trips');
      final total = find.text('مجموع المسافة');
      if (total.evaluate().isNotEmpty) markRect(tester, total.first, 'trips_total');
      await scrollFrames(tester, 'c8_trips_scroll', 520, duration: const Duration(milliseconds: 1100));
      await shot(tester, 'c8_trips2');
    });
    await step('route consent', () async {
      final sw = find.byKey(const ValueKey('trip-route-switch'));
      if (sw.evaluate().isNotEmpty) {
        await scrollTo(tester, sw, 'c8_scroll_route_switch', topMargin: 330);
        await shot(tester, 'c8_route_card');
        await tapOn(tester, sw, note: 'route switch');
        await frames(tester, 'c8_consent_open', total: const Duration(milliseconds: 450));
        await settle(tester, 300);
        await shot(tester, 'c8_consent');
        markRect(tester, find.byKey(const ValueKey('trip-route-consent')), 'consent_btn');
        await tapOn(tester, find.byKey(const ValueKey('trip-route-consent')), note: 'agree', scroll: false);
        await frames(tester, 'c8_consent_ok', total: const Duration(milliseconds: 450));
        await settle(tester, 500);
        await shot(tester, 'c8_route_on');
      }
    });
    await step('trip details', () async {
      await scrollFrames(tester, 'c8_trips_up', -4000, duration: const Duration(milliseconds: 600));
      await settle(tester, 300);
      final list = find.text('الرحلات المسجّلة');
      await scrollTo(tester, list, 'c8_scroll_list', topMargin: 60);
      await shot(tester, 'c8_trip_list');
      // الرحلة التي لها مسار (trip-demo-1) هي الثانية في القائمة.
      final opts = find.byTooltip('خيارات الرحلة');
      await tapOn(tester, opts.at(1), note: 'trip options', scroll: false);
      await frames(tester, 'c8_trip_menu', total: const Duration(milliseconds: 350));
      await settle(tester, 300);
      await tapOn(tester, find.text('التفاصيل').last, note: 'trip details', scroll: false);
      await frames(tester, 'c8_trip_open', total: const Duration(milliseconds: 500));
      await settle(tester, 700);
      await shot(tester, 'c8_trip_details');
      final added0 = find.text('أُضيفت إلى العداد');
      if (added0.evaluate().isNotEmpty) markRect(tester, find.ancestor(of: added0.first, matching: find.byType(Row)).first, 'odo_added');
      final view = find.byKey(const ValueKey('view-trip-route'));
      if (view.evaluate().isNotEmpty) {
        await tester.ensureVisible(view);
        await settle(tester, 300);
        await shot(tester, 'c8_view_route');
        await tapOn(tester, view, note: 'view route', scroll: false);
        await frames(tester, 'c8_route_open', total: const Duration(milliseconds: 1200));
        await settle(tester, 900);
        await shot(tester, 'c8_route');
        final fit = find.byKey(const ValueKey('fit-trip-route'));
        if (fit.evaluate().isNotEmpty) {
          await tapOn(tester, fit, note: 'fit', scroll: false);
          await frames(tester, 'c8_route_fit', total: const Duration(milliseconds: 700));
          await settle(tester, 400);
          await shot(tester, 'c8_route2');
        }
        markRect(tester, find.byKey(const ValueKey('trip-route-map')), 'route_map');
        await goBack(tester, 'c8_back_route');
      }
      for (var k = 0; k < 4; k++) {
        await scrollFrames(tester, 'c8_trip_scroll_$k', 460, within: find.byType(Scrollable).last, duration: const Duration(milliseconds: 1000));
        await shot(tester, 'c8_trip_details${k + 2}');
        final cons = find.text('متوسط الاستهلاك');
        if (k == 0 && cons.evaluate().isNotEmpty) markRect(tester, find.ancestor(of: cons.first, matching: find.byType(Row)).first, 'consumption');
      }
    });
    await step('close trips', () async {
      await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
      await settle(tester, 600);
      await goBack(tester, 'c8_back_trips');
    });
    await step('reports center', () async {
      await openMoreTool(tester, 'مركز التقارير', 'c8_to_reports');
      await shot(tester, 'c8_reports');
    });
    await step('generate report', () async {
      final action = find.byKey(const ValueKey('report-action-comprehensive'));
      await tapOn(tester, action, note: 'create report');
      await frames(tester, 'c8_options_open', total: const Duration(milliseconds: 450));
      await settle(tester, 400);
      await shot(tester, 'c8_options');
      final mask = find.text('إخفاء رقم الهيكل (VIN) جزئياً');
      if (mask.evaluate().isNotEmpty) {
        await tapOn(tester, mask, note: 'mask VIN', scroll: false);
        await frames(tester, 'c8_mask_toggle', total: const Duration(milliseconds: 450));
        await settle(tester, 300);
        await shot(tester, 'c8_options_masked');
        markRect(tester, find.ancestor(of: mask, matching: find.byType(SwitchListTile)), 'mask_switch');
      }
      final create = find.text('إنشاء ومعاينة');
      await tapOn(tester, create.last, note: 'generate');
      await frames(tester, 'c8_generating', total: const Duration(milliseconds: 600), fps: 15);
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          await d.printing.servePending('$outDir/pdf');
        });
        await tester.pump(const Duration(milliseconds: 200));
      }
      await decodeImages(tester, 6);
      await settle(tester, 800);
      await shot(tester, 'c8_preview');
      for (var k = 0; k < 2; k++) {
        await scrollFrames(tester, 'c8_preview_scroll_$k', 640, duration: const Duration(milliseconds: 1300));
        await decodeImages(tester, 2);
        await shot(tester, 'c8_preview${k + 2}');
      }
      final share = find.byIcon(Icons.share);
      if (share.evaluate().isNotEmpty) {
        await tapOn(tester, share, note: 'share', scroll: false);
        await settle(tester, 600);
        await shot(tester, 'c8_shared');
      }
      await goBack(tester, 'c8_back_preview');
      await goBack(tester, 'c8_back_reports');
    });
    await step('sync and page info', () async {
      await openMoreTool(tester, 'المزامنة مع الخادم', 'c8_to_sync');
      await shot(tester, 'c8_sync');
      final now = find.text('مزامنة الآن');
      if (now.evaluate().isNotEmpty) {
        markRect(tester, now, 'sync_now');
        await tapOn(tester, now, note: 'sync now');
        await frames(tester, 'c8_syncing', total: const Duration(milliseconds: 900), fps: 15);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
        await settle(tester, 900);
        await shot(tester, 'c8_sync_done');
        await settle(tester, 6000);
        await dismissSnack(tester);
      }
      final info = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('page-info:'));
      if (info.evaluate().isNotEmpty) {
        await tapOn(tester, info.first, note: 'page info', scroll: false);
        await frames(tester, 'c8_info_open', total: const Duration(milliseconds: 500));
        await settle(tester, 500);
        await shot(tester, 'c8_info');
        await scrollFrames(tester, 'c8_info_scroll', 420, within: find.byType(Scrollable).last, duration: const Duration(milliseconds: 1000));
        await shot(tester, 'c8_info2');
        await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
        await settle(tester, 600);
      }
      await goBack(tester, 'c8_back_sync');
    });
    await step('settings and theme', () async {
      await openTab(tester, 'الإعدادات', 'c8_to_settings');
      await shot(tester, 'c8_settings');
      markRect(tester, find.text('الفاتح'), 'theme_light');
      await tapOn(tester, find.text('الفاتح'), note: 'light theme');
      await frames(tester, 'c8_theme_light', total: const Duration(milliseconds: 600));
      await shot(tester, 'c8_settings_light');
      await openTab(tester, 'الرئيسية', 'c8_home_light_enter');
      await scrollHomeTop(tester, 'c8_home_light_top');
      await decodeImages(tester);
      await shot(tester, 'c8_home_light');
      await openTab(tester, 'الإعدادات', 'c8_back_settings');
      await tapOn(tester, find.text('الداكن'), note: 'dark theme');
      await frames(tester, 'c8_theme_dark', total: const Duration(milliseconds: 600));
      await scrollTo(tester, find.text('تقليل الحركة'), 'c8_scroll_motion', topMargin: 200);
      await shot(tester, 'c8_settings_motion');
      markRect(tester, find.text('تقليل الحركة'), 'reduce_motion');
      final adv = find.text('عرض الأدوات المتقدمة');
      if (adv.evaluate().isNotEmpty) {
        await tapOn(tester, adv, note: 'advanced');
        await settle(tester, 600);
        await scrollTo(tester, adv, 'c8_scroll_adv', topMargin: 40);
        await shot(tester, 'c8_advanced');
        await scrollTo(tester, find.text('الإصدار'), 'c8_scroll_version', topMargin: 420);
        await shot(tester, 'c8_version');
      }
    });
    await step('final home', () async {
      await openTab(tester, 'الرئيسية', 'c8_home_final_enter');
      await scrollHomeTop(tester, 'c8_home_final_top');
      await decodeImages(tester);
      await shot(tester, 'c8_home_final');
    });
    await finish(tester, d);
  });

  // -------------------------------------------------------------------------
  // V34 (الترحيب بعد الغياب) وV39 (فارغة • خطأ): جهاز غير متصل بعد غياب.
  testWidgets('ch09 welcome back, error and empty states', (tester) async {
    final d = await boot(tester, 'ch09', connected: false, seed: false, lastActive: DateTime.now().subtract(const Duration(days: 3, hours: 4)));
    await step('welcome back', () async {
      // التطبيق يعود إلى الواجهة بعد غياب 3 أيام (كما يفعل التطبيق عند الفتح).
      await fakeAwait(tester, d.c.userActivity.onForeground(), label: 'foreground', maxMs: 3000);
      await settle(tester, 1500);
      await decodeImages(tester);
      await shot(tester, 'c9_welcome_back');
      final card = find.byKey(const ValueKey('smart-welcome-back-card'));
      if (card.evaluate().isNotEmpty) {
        await scrollTo(tester, card, 'c9_scroll_wb', topMargin: 120);
        await shot(tester, 'c9_welcome_card');
        markRect(tester, find.byKey(const ValueKey('welcome-back-odometer')), 'wb_odometer');
      }
    });
    await step('connect failure', () async {
      await scrollHomeTop(tester, 'c9_home_top');
      d.ble.lastIdOverride = d.ble.freematics.remoteId.str;
      await tapOn(tester, find.byKey(const ValueKey('home-connect-button')), note: 'connect', scroll: false);
      await frames(tester, 'c9_connecting', total: const Duration(milliseconds: 1500), fps: 15);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await settle(tester, 2500);
      await shot(tester, 'c9_connect_failed');
    });
    await step('empty trips', () async {
      final tool = find.descendant(of: find.byType(HomeQuickToolsSection), matching: find.text('الرحلات'));
      await scrollTo(tester, tool, 'c9_scroll_tools', topMargin: 330);
      await openTool(tester, 'الرحلات', 'c9_to_trips');
      await settle(tester, 600);
      await shot(tester, 'c9_trips_empty');
    });
    await finish(tester, d);
  });
}
