// من القراءات الحية إلى حالة الحركة: بيانات معزولة، بلا جهاز ولا سيارة.
import 'package:drive_scope/models/body_signals.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/models/garage_model.dart';
import 'package:drive_scope/services/demo_drive.dart';
import 'package:drive_scope/services/vehicle_motion_tracker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final start = DateTime(2026, 12, 16, 12);
  DateTime at(num seconds) =>
      start.add(Duration(milliseconds: (seconds * 1000).round()));

  late VehicleMotionTracker tracker;
  setUp(() => tracker = VehicleMotionTracker());

  VehicleMotion read(num second, double? speed,
          {double? rpm = 1800, num age = 0, bool connected = true, num? now}) =>
      tracker.update(
          VehicleMotionSample(
            connected: connected,
            speedKmh: speed,
            speedAt: speed == null ? null : at(second - age),
            rpm: rpm,
            rpmAt: rpm == null ? null : at(second - age),
          ),
          at(now ?? second));

  test('تسارع ثم تباطؤ ثم توقف، والسرعة لا تتجاوز قراءة السيارة', () {
    expect(read(0, 0, rpm: 750).mode, MotionMode.idle);
    final a = read(2, 18);
    expect(a.mode, MotionMode.driving);
    expect(a.speedKmh, 18);
    expect(a.acceleration, closeTo(2.5, .01));
    expect(a.ramp, const Duration(seconds: 2));
    final b = read(4, 54);
    expect(b.acceleration, closeTo(5, .01));
    final c = read(6, 36);
    expect(c.acceleration, closeTo(-2.5, .01));
    final stopped = read(8, 0, rpm: 750);
    expect(stopped.speedKmh, 0);
    expect(stopped.ramp, VehicleMotionTracker.stopRamp);
    expect(stopped.mode, MotionMode.idle);
    expect(stopped.onRoad, isTrue, reason: 'إشارة مرور: المشهد يبقى');
  });

  test('الوقوف الطويل يعيد المرآب، وإطفاء المحرك يعيده أسرع', () {
    read(0, 40);
    expect(read(2, 0).onRoad, isTrue);
    expect(read(20, 0).onRoad, isTrue);
    expect(read(28, 0).onRoad, isFalse);

    tracker.reset();
    read(40, 40);
    expect(read(42, 0, rpm: 0).mode, MotionMode.parked);
    expect(read(47, 0, rpm: 0).onRoad, isFalse);
  });

  test('قراءة متذبذبة حول الصفر لا تبدّل المشهد', () {
    for (var i = 0; i < 20; i++) {
      expect(read(i * 2, i.isEven ? 0 : 1).onRoad, isFalse);
    }
    read(50, 30);
    for (var i = 0; i < 8; i++) {
      expect(read(52 + i * 2, i.isEven ? 1 : 0).onRoad, isTrue);
    }
  });

  test('دوران متذبذب حول حد التشغيل لا يبدّل «المحرك يعمل»', () {
    expect(read(0, 0, rpm: 700).mode, MotionMode.idle);
    expect(read(2, 0, rpm: 320).mode, MotionMode.idle);
    expect(read(4, 0, rpm: 100).mode, MotionMode.parked);
    expect(read(6, 0, rpm: 320).mode, MotionMode.parked);
  });

  test('انقطاع الاتصال يوقف الحركة ويعلنها، وعودته تستأنف وحدها', () {
    read(0, 60);
    final lost = read(2, 60, connected: false);
    expect(lost.mode, MotionMode.disconnected);
    expect(lost.speedKmh, 0);
    expect(lost.onRoad, isTrue);
    expect(read(25, 60, connected: false).onRoad, isFalse);
    final back = read(30, 45);
    expect(back.mode, MotionMode.driving);
    expect(back.speedKmh, 45);
    expect(back.acceleration, isNull,
        reason: 'لا تسارع مختلق عبر فترة الانقطاع');
  });

  test('قراءة متوقفة عن التحديث لا تبقي السيارة تجري', () {
    read(0, 80);
    expect(read(0, 80, now: 4).mode, MotionMode.driving);
    final stale = read(0, 80, now: 6);
    expect(stale.mode, MotionMode.disconnected);
    expect(stale.speedKmh, 0);
  });

  test('سيارة لا ترسل السرعة: لا يُدّعى أنها واقفة', () {
    expect(read(0, null).mode, MotionMode.speedUnavailable);
    expect(read(2, null, rpm: null).mode, MotionMode.disconnected);
  });

  test('حد القِدَم يتبع فترة الجمع ولا يتجاوز الحد العام', () {
    expect(VehicleMotionTracker.staleAfter(const Duration(seconds: 2)),
        const Duration(seconds: 5));
    expect(VehicleMotionTracker.staleAfter(const Duration(seconds: 4)),
        const Duration(seconds: 10));
    expect(VehicleMotionTracker.staleAfter(const Duration(seconds: 10)),
        AppController.liveStaleAfter);
  });

  test('ما يصل من السيارة يُعرض كما هو', () {
    Map<MotionSignal, MotionSignalState> of(VehicleMotionSample sample,
            [Set<int> pids = const {0x0C, 0x0D}]) =>
        VehicleMotionTracker.signals(sample, at(1), supportedPids: pids);
    final live = of(VehicleMotionSample(
        connected: true, speedKmh: 10, speedAt: at(0), rpm: 900, rpmAt: at(0)));
    expect(live[MotionSignal.speed], MotionSignalState.live);
    expect(live[MotionSignal.acceleration], MotionSignalState.calculated);
    for (final missing in [
      MotionSignal.steering, MotionSignal.gear, //
      MotionSignal.brake, MotionSignal.lights,
    ]) {
      expect(live[missing], MotionSignalState.unavailable);
    }
    expect(of(const VehicleMotionSample(connected: false), const {}).values,
        isNot(contains(MotionSignalState.live)));
    expect(
        of(const VehicleMotionSample(connected: true), const {0x0C})[
            MotionSignal.speed],
        MotionSignalState.unavailable);
    // فرامل من مصدر موثوق فقط، لا من هبوط السرعة.
    expect(
        of(const VehicleMotionSample(connected: true, body: {BodySignal.brakeLight: true}))[
            MotionSignal.brake],
        MotionSignalState.live);
  });

  test('المصدر الحقيقي: قراءات التطبيق الموجودة فقط', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppController();
    final sample = VehicleMotionSample.of(app);
    expect(sample.connected, isFalse);
    expect(sample.speedKmh, isNull);
    expect(sample.steering, isNull);
    expect(sample.lamps, isNull);
    app.dispose();
  });

  test('الرحلة التجريبية تمر بكل الحالات ولا تلمس التطبيق', () {
    final demo = DemoDrive(start);
    final modes = <MotionMode>{};
    var top = 0.0;
    for (var second = 0; second < 130; second++) {
      final motion = tracker.update(demo.at(at(second)), at(second));
      modes.add(motion.mode);
      if (motion.speedKmh > top) top = motion.speedKmh;
    }
    expect(
        modes,
        containsAll(
            [MotionMode.idle, MotionMode.driving, MotionMode.disconnected]));
    expect(top, closeTo(91, 2));
    expect(tracker.update(demo.at(at(129)), at(129)).onRoad, isFalse);
  });

  test('الإعدادات تُقرأ بتسامح وتُحفظ كاملة', () {
    const value = GarageMotionSettings(
        sync: false,
        animated: false,
        environmentId: 'drive_desert',
        camera: GarageDriveCamera.chase,
        cinematic: true,
        effects: false);
    expect(GarageMotionSettings.fromJson(value.toJson()), value);
    expect(GarageMotionSettings.fromJson('x'), const GarageMotionSettings());
    expect(GarageMotionSettings.fromJson({'camera': 'moon', 'sync': 3}),
        const GarageMotionSettings());
  });
}
