// عرض السيارة ثلاثي الأبعاد: المجسّمات، السحب بينها وبين الصورة، التدوير،
// ولون السيارة.
import 'dart:math' as math;

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/models.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/models/vehicle_specs.dart';
import 'package:drive_scope/screens/home_widgets/vehicle_card.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/vehicle_3d/vehicle_3d_painter.dart';
import 'package:drive_scope/widgets/vehicle_3d/vehicle_3d_stage.dart';
import 'package:drive_scope/widgets/vehicle_3d/vehicle_3d_view.dart';
import 'package:drive_scope/widgets/vehicle_3d/vehicle_mesh.dart';
import 'package:drive_scope/widgets/vehicle_image_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

VehicleDetailsRecord _vehicle(
        {VehicleBodyType? body, String make = 'Hyundai', String? model}) =>
    VehicleDetailsRecord(
      id: 'v1',
      name: 'بوي',
      make: make,
      model: model ?? 'Sonata',
      year: 2011,
      vin: 'KMHEC41BBBA229520',
      vinSource: 'manual',
      createdAt: DateTime.utc(2026),
      specs: body == null ? null : VehicleSpecs(bodyType: body),
    );

Future<AppController> _controller(
    [Map<String, Object> stored = const {}]) async {
  SharedPreferences.setMockInitialValues(stored);
  final controller = AppController();
  await controller.loadPreferences();
  return controller;
}

Future<void> _pump(
  WidgetTester tester,
  AppController controller,
  Widget Function() child, {
  String language = 'ar',
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AppScope(
    controller: controller,
    child: MaterialApp(
      locale: Locale(language),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion),
        child: child!,
      ),
      home: child(),
    ),
  ));
  await tester.pump(const Duration(seconds: 1));
}

Widget _hero(VehicleDetailsRecord vehicle) => Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: VehicleHeroImage(vehicle: vehicle, onSelectVehicle: () {}),
      ),
    );

Vehicle3DPainter _painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<Vehicle3DPainter>()
    .single;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('المجسّمات', () {
    for (final type in VehicleBodyType.values) {
      test('${type.code}: مجسّم سليم وبأبعاد واقعية', () {
        final mesh = VehicleMesh.of(type);
        expect(mesh, same(VehicleMesh.of(type)));
        expect(mesh.positions.every((v) => v.isFinite), isTrue);
        expect(mesh.triangles.length % 3, 0);
        expect(mesh.decals.length, mesh.triangleCount);
        expect(mesh.triangles.reduce(math.max), lessThan(mesh.vertexCount));
        expect(mesh.triangleCount, inInclusiveRange(3000, 12000));
        expect(mesh.length, inInclusiveRange(3.5, 9));
        expect(mesh.height, inInclusiveRange(1.1, 3.2));
        expect(mesh.wheels, hasLength(4));
        for (var i = 0; i < mesh.normals.length; i += 3) {
          final l = mesh.normals[i] * mesh.normals[i] +
              mesh.normals[i + 1] * mesh.normals[i + 1] +
              mesh.normals[i + 2] * mesh.normals[i + 2];
          expect(l, closeTo(1, .01));
        }
        // متماثل يميناً ويساراً، والعجلات على الأرض.
        var left = 0.0, right = 0.0, low = 1.0;
        for (var i = 0; i < mesh.positions.length; i += 3) {
          left = math.min(left, mesh.positions[i + 1]);
          right = math.max(right, mesh.positions[i + 1]);
          low = math.min(low, mesh.positions[i + 2]);
        }
        expect(left, closeTo(-right, .001));
        expect(low, closeTo(0, .01));
      });
    }

    test('أنواع الهياكل مختلفة فعلاً', () {
      double h(VehicleBodyType type) => VehicleMesh.of(type).height;
      expect(h(VehicleBodyType.suv), greaterThan(h(VehicleBodyType.sedan)));
      expect(h(VehicleBodyType.van), greaterThan(h(VehicleBodyType.suv)));
      expect(VehicleMesh.of(VehicleBodyType.pickup).length,
          greaterThan(VehicleMesh.of(VehicleBodyType.hatchback).length));
    });

    test('نوع الهيكل من الكتالوج حسب الشركة والموديل', () async {
      await VehicleCatalog.shared.load();
      VehicleBodyType? type(String make, String model, int year) =>
          VehicleCatalog.shared
              .bodyTypeFor(make: make, model: model, year: year);
      expect(type('Hyundai', 'Sonata', 2011), VehicleBodyType.sedan);
      expect(type('Toyota', 'Hilux', 2018), VehicleBodyType.pickup);
      expect(type('Toyota', 'Land Cruiser', 2015), VehicleBodyType.suv);
      expect(type('شركة غير معروفة', 'X', 2015), isNull);
    });
  });

  group('بطاقة المركبة', () {
    testWidgets('الرئيسية تعرض صورة السيارة فقط: المجسّم في «وضع القيادة»',
        (tester) async {
      final controller = await _controller();
      await _pump(tester, controller, () => _hero(_vehicle()));
      expect(find.byType(VehicleImageCard), findsOneWidget);
      expect(
          find.byType(CustomPaint).evaluate().where(
              (e) => (e.widget as CustomPaint).painter is Vehicle3DPainter),
          isEmpty);
      expect(find.byType(PageView), findsNothing);
      expect(find.text('3D'), findsNothing);
      expect(find.text('بوي'), findsOneWidget);
      expect(find.byKey(const ValueKey('hero-edit-image')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });

    for (final language in ['ar', 'en']) {
      for (final (size, scale) in const [
        (Size(320, 568), 1.0),
        (Size(320, 568), 1.6),
        (Size(800, 1100), 1.0),
      ]) {
        testWidgets('بلا تجاوز أو تداخل: $language $size ×$scale',
            (tester) async {
          final controller = await _controller();
          await _pump(tester, controller, () => _hero(_vehicle()),
              language: language, size: size, textScale: scale);
          expect(tester.takeException(), isNull);
          final edit =
              tester.getRect(find.byKey(const ValueKey('hero-edit-image')));
          final switcher =
              tester.getRect(find.byKey(const ValueKey('hero-switch-vehicle')));
          expect(edit.overlaps(switcher), isFalse);
          expect(edit.height, greaterThanOrEqualTo(48));
          await tester.pumpWidget(const SizedBox());
          controller.dispose();
        });
      }
    }
  });

  group('المجسّم المدمج', () {
    final stageKey = GlobalKey<Vehicle3DStageState>();

    Future<AppController> open(WidgetTester tester,
        {String language = 'ar',
        Size size = const Size(390, 844),
        double textScale = 1,
        bool reduceMotion = false}) async {
      final controller = await _controller();
      await _pump(
        tester,
        controller,
        () => Vehicle3DStage(
            key: stageKey,
            bodyType: VehicleBodyType.sedan,
            color: VehiclePaint.silver.color),
        language: language,
        size: size,
        textScale: textScale,
        reduceMotion: reduceMotion,
      );
      return controller;
    }

    testWidgets('السحب يدوّر، والتكبير يقرّب، والعودة إلى زاوية البداية',
        (tester) async {
      final controller = await open(tester);
      final stage = find.byKey(const ValueKey('vehicle-3d-stage'));
      final before = _painter(tester).pose;
      await tester.timedDrag(
          stage, const Offset(120, 60), const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      final after = _painter(tester).pose;
      expect(after.yaw, greaterThan(before.yaw + .5));
      expect(after.pitch, greaterThan(before.pitch));

      final center = tester.getCenter(stage);
      final a = await tester.startGesture(center - const Offset(40, 0));
      final b = await tester.startGesture(center + const Offset(40, 0));
      for (var i = 0; i < 6; i++) {
        await a.moveBy(const Offset(-12, 0));
        await b.moveBy(const Offset(12, 0));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      expect(_painter(tester).pose.zoom, greaterThan(1.3));
      expect(
          _painter(tester).pose.zoom, lessThanOrEqualTo(VehiclePose.maxZoom));

      stageKey.currentState!.moveTo(const VehiclePose());
      await tester.pumpAndSettle();
      final rest = _painter(tester).pose;
      expect(math.cos(rest.yaw - VehiclePose.restYaw), closeTo(1, 1e-6));
      expect(rest.zoom, 1);
      controller.dispose();
    });

    testWidgets('تقليل الحركة: لا دوران بعد رفع الإصبع', (tester) async {
      final controller = await open(tester, reduceMotion: true);
      await tester.fling(find.byKey(const ValueKey('vehicle-3d-stage')),
          const Offset(150, 0), 1200);
      await tester.pump();
      final yaw = _painter(tester).pose.yaw;
      await tester.pump(const Duration(milliseconds: 300));
      expect(_painter(tester).pose.yaw, yaw);
      controller.dispose();
    });

    test('لون السيارة يبقى بعد إعادة التشغيل، لكل مركبة على حدة', () async {
      final controller = await _controller();
      await controller.setVehiclePaint('v1', VehiclePaint.blue.color);
      final restarted = AppController();
      await restarted.loadPreferences();
      expect(restarted.vehiclePaint('v1'), VehiclePaint.blue.color);
      expect(restarted.vehiclePaint('v2'), isNull);
      restarted.dispose();
      controller.dispose();
    });

    for (final language in ['ar', 'en']) {
      testWidgets('بلا تجاوز على شاشة صغيرة وعرضية: $language', (tester) async {
        for (final (size, scale) in const [
          (Size(320, 568), 1.6),
          (Size(844, 390), 1.0),
        ]) {
          final controller = await open(tester,
              language: language, size: size, textScale: scale);
          expect(tester.takeException(), isNull, reason: '$size');
          await tester.pumpWidget(const SizedBox());
          controller.dispose();
        }
      });
    }
  });

  test('تفضيلات تالفة لا توقف الإقلاع', () async {
    for (final raw in <Object>['x', '[]', '{"v1":"#ZZ"}', 5]) {
      final controller = await _controller({'vehicle_paint_v1': raw});
      expect(controller.vehiclePaint('v1'), isNull);
      controller.dispose();
    }
  });
}
