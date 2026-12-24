// شاشة المرآب الافتراضي بمحرّك بديل يسجل الأوامر (لا WebView في الاختبارات).
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/garage_model_library.dart';
import 'package:drive_scope/data/garage_store.dart';
import 'package:drive_scope/models.dart';
import 'package:drive_scope/models/body_signals.dart';
import 'package:drive_scope/models/garage_model.dart';
import 'package:drive_scope/models/live_value.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_specs.dart';
import 'package:drive_scope/screens/fault_details_screen.dart';
import 'package:drive_scope/screens/virtual_garage_screen.dart';
import 'package:drive_scope/services/body_signal_service.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:drive_scope/theme/app_colors.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/vehicle_3d/vehicle_3d_stage.dart';
import 'package:drive_scope/widgets/vehicle_image_card.dart';
import 'package:drive_scope/widgets/virtual_garage/garage_engine.dart';
import 'package:drive_scope/widgets/virtual_garage/garage_motion_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _all = GarageCapabilities(
  parts: {GaragePart.hood, GaragePart.doorFrontLeft},
  paint: true,
  glass: true,
  rimColor: true,
  rimDesigns: 3,
  wheelSize: true,
  seat: true,
  interiorColor: true,
  interiorView: true,
  headlights: true,
  taillights: true,
  turnSignals: true,
  wheelSpin: true,
  steering: true,
  hotspots: {'engine', 'cooling', 'brakes'},
);

class _Engine extends GarageEngine {
  _Engine({this.caps = _all, this.supported = true, this.readable = true});

  final GarageCapabilities caps;
  final bool supported;
  final bool readable;
  final List<(String, Map<String, Object?>)> log = [];
  final List<int> loads = [];
  final List<Map<String, Object?>?> fits = [];
  bool active = true;
  bool disposed = false;
  bool _ready = false;
  bool _failed = false;
  ValueChanged<String>? hotspot;

  Map<String, Object?> last(String command) =>
      log.lastWhere((item) => item.$1 == command).$2;
  Iterable<String> get commands => log.map((item) => item.$1);

  @override
  GarageEngineStatus get status =>
      supported ? GarageEngineStatus.ready : GarageEngineStatus.unsupported;
  @override
  GarageCapabilities get capabilities =>
      _ready ? caps : GarageCapabilities.none;
  @override
  bool get modelReady => _ready;
  @override
  bool get modelFailed => _failed;
  @override
  set onHotspot(ValueChanged<String>? value) => hotspot = value;
  @override
  Widget buildView(BuildContext context) =>
      const ColoredBox(key: ValueKey('engine'), color: Colors.black);
  @override
  Future<void> loadModel(Uint8List bytes,
      {Map<String, List<String>> materialMapping = const {},
      Map<String, Object?>? fit}) async {
    loads.add(bytes.length);
    fits.add(fit);
    if (!supported) return notifyListeners();
    _ready = readable;
    _failed = !readable;
    notifyListeners();
  }

  @override
  void send(String command, [Map<String, Object?> data = const {}]) =>
      log.add((command, data));
  @override
  void setActive(bool value) => active = value;
  @override
  Future<Map<String, Object?>?> stats() async => const {};
  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

VehicleDetailsRecord _vehicle(String id, VehicleBodyType? body,
        {String model = 'Sonata'}) =>
    VehicleDetailsRecord(
      id: id,
      name: 'سيارة $id',
      make: 'Hyundai',
      model: model,
      year: 2011,
      vin: 'KMHEC41BBBA229520',
      vinSource: 'manual',
      createdAt: DateTime.utc(2026),
      specs: body == null ? null : VehicleSpecs(bodyType: body),
    );

/// حالة الأبواب والأضواء كما يقررها الاختبار.
class _Body extends BodySignalService {
  _Body() : super(send: (_) async => 'ERROR');

  Map<BodySignal, bool> now = const {};

  @override
  Map<BodySignal, bool> get states => now;
}

class _App extends AppController {
  // كتالوج جديد لكل اختبار: الانتظار على تحميل بدأ في اختبار سابق لا ينتهي.
  _App({super.garageLibrary}) : super(vehicleCatalog: VehicleCatalog());

  VehicleDetailsRecord? current = _vehicle('a', VehicleBodyType.sedan);
  bool moving = false;
  final _Body _signals = _Body();
  @override
  _Body get bodySignals => _signals;

  void body(Map<BodySignal, bool> value) {
    bodySignals.now = value;
    notifyListeners();
  }

  final Map<String, LiveValue> live = {};
  List<DtcRecord> records = const [];
  DateTime? scannedAt;

  @override
  VehicleDetailsRecord? get vehicleDetails => current;
  @override
  bool get vehicleInMotion => moving;
  @override
  bool get connected => live.isNotEmpty;
  @override
  LiveValue? liveValue(String key) => live[key];

  /// قراءة معزولة: لا تمر بمسجّل الرحلات ولا بالتنبيهات.
  void drive(double? speed, {double rpm = 1800, Duration age = Duration.zero}) {
    final at = DateTime.now().subtract(age);
    live
      ..clear()
      ..[HealthSensorKeys.rpm] = LiveValue(
          key: 'rpm',
          label: 'دوران',
          unit: 'rpm',
          value: rpm,
          at: at,
          decimals: 0);
    if (speed != null) {
      live[HealthSensorKeys.speed] = LiveValue(
          key: 'speed',
          label: 'سرعة',
          unit: 'km/h',
          value: speed,
          at: at,
          decimals: 0);
    }
    moving = (speed ?? 0) >= 5;
    notifyListeners();
  }

  void lose() {
    live.clear();
    moving = false;
    notifyListeners();
  }

  @override
  List<DtcRecord> get healthDtcRecords => records;
  @override
  DateTime? get lastScanCompletedAt => scannedAt;

  void touch() => notifyListeners();
}

class _FailingLibrary extends GarageModelLibrary {
  _FailingLibrary(this.failure);
  GarageModelFailure? failure;
  @override
  GarageModelRequest load(GarageModelInfo model,
      {ValueChanged<double>? onProgress, bool fresh = false}) {
    if (failure case final failure?) {
      // نفس مسار الخطأ الحقيقي: نموذج بعيد من مضيف غير متاح.
      return super.load(
          GarageModelInfo.fromJson({
            'id': 'x',
            'version': '1',
            'format': 'glb',
            'url': 'https://${failure.name}.example.test/x.glb',
            'sizeBytes': 10,
            'sha256': 'a' * 64,
            'coverage': {'kind': 'bodyType', 'bodyType': 'sedan'},
            'source': 's',
            'license': {'name': 'l'},
            'verification': 'approved',
            'publication': 'published',
          })!,
          onProgress: onProgress);
    }
    return super.load(model, onProgress: onProgress);
  }
}

/// نموذج CarImagesAPI كما يصفه خادمنا: قطعة واحدة مولَّدة من صورة. الملف
/// المعروض في الاختبار هو السيدان المضمّن، فلا شيء يأتي من الإنترنت.
class _ProviderLibrary extends GarageModelLibrary {
  static final GarageModelInfo provided = GarageModelInfo.fromJson({
    'id': 'carimages-test',
    'version': '1',
    'format': 'glb',
    'url': 'https://cdn.example.test/car.glb',
    'sizeBytes': 10,
    'sha256': 'a' * 64,
    'coverage': {
      'kind': 'vehicle',
      'make': 'Toyota',
      'model': 'Camry',
      'bodyType': 'sedan',
    },
    'source': 'CarImagesAPI',
    'license': {'name': 'CarImagesAPI subscription'},
    'verification': 'approved',
    'publication': 'published',
    'provider': {
      'id': 'carimagesapi',
      'watermarked': true,
      'generatedFromImage': true,
    },
  })!;

  static final GarageModelInfo sedanFile = GarageModelInfo.fromJson({
    ...?provided.record,
    'id': 'sedan-file',
    'asset': 'assets/virtual_garage/models/modern_sedan.glb',
    'provider': null,
  }, trusted: true)!;

  @override
  Future<GarageMatch> match(GarageVehicleQuery query) async =>
      GarageMatch(GarageMatchKind.generation,
          model: provided,
          differences: const [GarageDifference.generatedFromPhoto]);

  @override
  GarageModelRequest load(GarageModelInfo model,
          {ValueChanged<double>? onProgress, bool fresh = false}) =>
      super.load(model.id == provided.id ? sedanFile : model);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _App app;
  late List<_Engine> engines;
  _Engine engine() => engines.last;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    _Engine Function()? make,
    bool accept = true,
    String language = 'ar',
    Size size = const Size(390, 844),
    double textScale = 1,
    ThemeMode mode = ThemeMode.light,
    AppThemeColors colors = AppThemeColors.original,
    bool reduceMotion = false,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    engines = [];
    await tester.pumpWidget(AppScope(
      controller: app,
      child: MaterialApp(
        locale: Locale(language),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light(colors),
        darkTheme: AppTheme.dark(colors),
        themeMode: mode,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => VirtualGarageScreen(
                            app: app,
                            engineFactory: () {
                              final created = make?.call() ?? _Engine();
                              engines.add(created);
                              return created;
                            },
                          ))),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await settle(tester);
    for (var i = 0;
        i < 20 &&
            find.byKey(const ValueKey('garage-accept')).evaluate().isEmpty &&
            app.current != null;
        i++) {
      await settle(tester);
    }
    if (accept) {
      final button = find.byKey(const ValueKey('garage-accept'));
      await tester.ensureVisible(button);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(button);
      await settle(tester);
    }
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(finder);
    await settle(tester);
  }

  setUp(() {
    rootBundle.clear();
    SharedPreferences.setMockInitialValues({});
    app = _App();
  });

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    app.dispose();
  }

  testWidgets('الشكل التقريبي لا يُعرض قبل موافقة المستخدم على فروقه',
      (tester) async {
    await pump(tester, accept: false);
    expect(engines, isEmpty);
    expect(find.text('يمثل نوع الهيكل فقط، لا الشركة ولا الموديل'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('dock-customize')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('garage-accept')));
    await settle(tester);
    expect(engine().loads, hasLength(1));
    expect(find.byKey(const ValueKey('dock-customize')), findsOneWidget);
    // حالة المطابقة تبقى ظاهرة.
    expect(find.text('شكل تقريبي'), findsOneWidget);
    expect(app.garageStore.settingsFor('a').accepted, {'modern-sedan'});
    await done(tester);
  });

  testWidgets('الرفض يعرض صورة السيارة ويُتذكَّر، ويمكن الرجوع عنه',
      (tester) async {
    await pump(tester, accept: false);
    await tap(tester, 'garage-decline');
    expect(find.byType(VehicleImageCard), findsOneWidget);
    expect(engines, isEmpty);
    expect(app.garageStore.settingsFor('a').declined, {'modern-sedan'});
    await tap(tester, 'garage-accept');
    expect(engine().loads, hasLength(1));
    expect(app.garageStore.settingsFor('a').declined, isEmpty);
    await done(tester);
  });

  testWidgets('اللون يتغير بلا إعادة تحميل، مع تراجع ومقارنة وحفظ',
      (tester) async {
    await pump(tester);
    Object? paint() =>
        ((engine().last('customize')['look']! as Map)['paint'] as Map)['color'];
    await tap(tester, 'dock-customize');
    await tap(tester, 'color-#1F4E9E');
    expect(paint(), '#1F4E9E');
    await tap(tester, 'color-#B3202A');
    expect(paint(), '#B3202A');
    await tap(tester, 'garage-undo');
    expect(paint(), '#1F4E9E');
    await tap(tester, 'garage-compare');
    expect(paint(), '#B8BDC3', reason: 'لون السيارة الأصلي');
    await tap(tester, 'garage-compare');
    expect(paint(), '#1F4E9E');
    expect(app.garageStore.settingsFor('a').look, GarageLook.original,
        reason: 'معاينة فقط قبل الحفظ');
    await tap(tester, 'garage-save');
    expect(
        app.garageStore.settingsFor('a').look.paint, const Color(0xFF1F4E9E));
    expect(engine().loads, hasLength(1));
    // مواصفات السيارة الحقيقية لم تتغير.
    expect(app.vehiclePaint('a'), isNull);
    await tap(tester, 'garage-restore');
    expect(paint(), '#B8BDC3');
    await done(tester);
  });

  testWidgets('لون آخر من منتقي الألوان، وهو خطوة تراجع واحدة', (tester) async {
    await pump(tester);
    Object? paint() =>
        ((engine().last('customize')['look']! as Map)['paint'] as Map)['color'];
    await tap(tester, 'dock-customize');
    await tap(tester, 'color-other');
    final hex = find.byType(TextField);
    await tester.enterText(hex, '#336699');
    await settle(tester);
    await tester.enterText(hex, '#3366AA');
    await settle(tester);
    expect(paint(), '#3366AA');
    await tester.ensureVisible(find.text('تم'));
    await tester.tap(find.text('تم'));
    await settle(tester);
    expect(hex, findsNothing);
    await tap(tester, 'garage-undo');
    expect(paint(), '#B8BDC3');
    await done(tester);
  });

  testWidgets('الخروج بتغييرات غير محفوظة يسأل أولاً', (tester) async {
    await pump(tester);
    await tap(tester, 'dock-customize');
    await tap(tester, 'color-#B3202A');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('الخروج دون حفظ المظهر؟'), findsOneWidget);
    await tester.tap(find.text('خروج دون حفظ'));
    await settle(tester);
    expect(find.byType(VirtualGarageScreen), findsNothing);
    expect(engine().disposed, isTrue);
    expect(app.garageStore.settingsFor('a').look, GarageLook.original);
    await done(tester);
  });

  testWidgets('لون السيارة الحقيقي منفصل عن المظهر الافتراضي', (tester) async {
    await pump(tester);
    await tap(tester, 'dock-customize');
    await tap(tester, 'garage-actual');
    await tester.tap(find.byKey(const ValueKey('color-#F2F2F0')).last);
    await settle(tester);
    expect(app.vehiclePaint('a'), const Color(0xFFF2F2F0));
    expect(app.garageStore.settingsFor('a').look, GarageLook.original);
    await done(tester);
  });

  testWidgets('الأزرار غير المدعومة في النموذج لا تظهر', (tester) async {
    await pump(tester,
        make: () => _Engine(caps: const GarageCapabilities(paint: true)));
    expect(find.byKey(const ValueKey('dock-interact')), findsNothing);
    await tap(tester, 'dock-views');
    expect(find.byKey(const ValueKey('view-interior')), findsNothing);
    expect(find.byKey(const ValueKey('view-rear')), findsOneWidget);
    await tap(tester, 'dock-customize');
    expect(find.byKey(const ValueKey('studio-wheels')), findsNothing);
    expect(find.byKey(const ValueKey('studio-interior')), findsNothing);
    await done(tester);
  });

  testWidgets('التفاعل والزوايا والبيئة ترسل الأوامر الصحيحة', (tester) async {
    await pump(tester);
    await tap(tester, 'dock-interact');
    expect(find.byKey(const ValueKey('part-trunk')), findsNothing);
    await tap(tester, 'part-hood');
    expect(engine().last('part'), {'name': 'hood', 'open': true});
    await tap(tester, 'part-hood');
    expect(engine().last('part'), {'name': 'hood', 'open': false});
    await tap(tester, 'lamp-left');
    await tap(tester, 'lamp-hazard');
    expect((engine().last('setLamps')['lamps']! as Map)['left'], isNull);
    expect((engine().last('setLamps')['lamps']! as Map)['hazard'], isTrue);

    await tap(tester, 'dock-views');
    await tap(tester, 'view-interior');
    expect(engine().last('view'), {'name': 'interior'});
    await tap(tester, 'dock-views');
    await tap(tester, 'garage-reset-camera');
    expect(engine().commands, contains('resetCamera'));

    await tap(tester, 'dock-environment');
    await tap(tester, 'scene-desert');
    expect((engine().last('setEnvironment')['definition']! as Map)['id'],
        'desert');
    expect(app.garageStore.settingsFor('a').environmentId, 'desert');
    await done(tester);
  });

  testWidgets('باب السيارة الحقيقي يُفتح في المجسّم ويظهر اسمه',
      (tester) async {
    await pump(tester);
    expect(app.bodySignals.watching, isTrue);
    app.drive(0);
    await settle(tester);
    final before = engine().log.length;
    // الباب الأيسر في قدرات المجسّم، والأيمن ليس فيها: الشارة تكفي.
    app.body({
      BodySignal.doorFrontLeft: true,
      BodySignal.doorFrontRight: true,
      BodySignal.trunk: false,
    });
    await settle(tester);
    final parts = engine().log.skip(before).where((e) => e.$1 == 'part');
    expect(parts.map((e) => e.$2), [
      {'name': 'door_front_left', 'open': true},
    ]);
    expect(find.text('باب أمامي يسار: مفتوح'), findsOneWidget);
    expect(find.text('باب أمامي يمين: مفتوح'), findsOneWidget);
    expect(find.byKey(const ValueKey('body-trunk')), findsNothing);

    app.body({BodySignal.doorFrontLeft: false});
    await settle(tester);
    expect(engine().last('part'), {'name': 'door_front_left', 'open': false});
    expect(find.textContaining('مفتوح'), findsNothing);
    await done(tester);
    expect(app.bodySignals.watching, isFalse);
  });

  testWidgets('السيارة تتحرك وبابها مفتوح: تحذير، والباب يبقى مفتوحاً',
      (tester) async {
    await pump(tester);
    app
      ..drive(0)
      ..body({BodySignal.doorFrontLeft: true});
    await settle(tester);
    app.drive(30);
    await settle(tester);
    expect(find.text('السيارة تتحرك وفيها باب مفتوح.'), findsOneWidget);
    expect(engine().last('part'), {'name': 'door_front_left', 'open': true});
    app.body({BodySignal.doorFrontLeft: false});
    await settle(tester);
    expect(find.text('السيارة تتحرك وفيها باب مفتوح.'), findsNothing);
    await done(tester);
  });

  testWidgets('أضواء السيارة الحقيقية تظهر في المجسّم', (tester) async {
    await pump(tester);
    app
      ..drive(0)
      ..body({
        BodySignal.headlights: true,
        BodySignal.leftIndicator: true,
        BodySignal.rightIndicator: true,
        BodySignal.brakeLight: true,
      });
    await settle(tester);
    final lamps = engine().last('setLamps')['lamps']! as Map;
    expect(lamps['head'], isTrue);
    expect(lamps['hazard'], isTrue);
    expect(lamps['tail'], isTrue);
    expect(find.byKey(const ValueKey('body-headlights')), findsOneWidget);
    // انقطع الاتصال: لا تبقى الأضواء كأنها تعمل.
    app
      ..bodySignals.now = const {}
      ..lose();
    await settle(tester);
    expect(engine().last('setLamps')['lamps'], isEmpty);
    expect(find.byKey(const ValueKey('body-headlights')), findsNothing);
    await done(tester);
  });

  testWidgets('تبديل المركبة لا يخلط النموذج ولا المظهر', (tester) async {
    await pump(tester);
    await tap(tester, 'dock-customize');
    await tap(tester, 'color-#B3202A');
    await tap(tester, 'garage-save');
    app
      ..current = _vehicle('b', VehicleBodyType.suv)
      ..touch();
    await settle(tester);
    // المركبة الثانية تسأل من جديد، ولا ترث القبول ولا اللون.
    await tester.tap(find.byKey(const ValueKey('garage-accept')));
    await settle(tester);
    final look = engine().last('customize')['look']! as Map;
    expect((look['paint'] as Map)['color'], '#B8BDC3');
    expect(engine().loads.last, isNot(engine().loads.first));
    expect(app.garageStore.settingsFor('b').look, GarageLook.original);
    app
      ..current = _vehicle('a', VehicleBodyType.sedan)
      ..touch();
    await settle(tester);
    final back = engine().last('customize')['look']! as Map;
    expect((back['paint'] as Map)['color'], '#B3202A');
    await done(tester);
  });

  testWidgets('أثناء الحركة: لا تخصيص ولا تفاعل', (tester) async {
    await pump(tester);
    await tap(tester, 'dock-interact');
    await tap(tester, 'garage-spin');
    app
      ..moving = true
      ..touch();
    await settle(tester);
    expect(find.textContaining('السيارة تتحرك'), findsOneWidget);
    expect(engine().last('enable'), {'on': false});
    expect(engine().last('spinWheels'), {'on': false});
    final before = engine().log.length;
    await tester.tap(find.byKey(const ValueKey('part-hood')),
        warnIfMissed: false);
    await settle(tester);
    expect(engine().log.skip(before).map((e) => e.$1), isNot(contains('part')));
    app
      ..moving = false
      ..touch();
    await settle(tester);
    expect(engine().last('enable'), {'on': true});
    await done(tester);
  });

  testWidgets('جهاز بلا WebGL: عرض مبسّط يعمل، بلا أزرار وهمية',
      (tester) async {
    await pump(tester, make: () => _Engine(supported: false));
    expect(find.textContaining('عرض مبسّط'), findsOneWidget);
    expect(find.byType(Vehicle3DStage), findsOneWidget);
    expect(find.byKey(const ValueKey('engine')), findsNothing);
    expect(find.byKey(const ValueKey('dock-environment')), findsNothing);
    expect(find.byKey(const ValueKey('dock-interact')), findsNothing);
    await tap(tester, 'dock-customize');
    expect(find.text('اللمسة'), findsNothing);
    await done(tester);
  });

  testWidgets('الجودة الأساسية تغلق المحرّك وتُحفظ', (tester) async {
    await pump(tester);
    final first = engine();
    await tap(tester, 'garage-quality');
    await tap(tester, 'quality-basic');
    expect(first.disposed, isTrue);
    expect(app.garageStore.quality, GarageQuality.basic);
    expect(find.byKey(const ValueKey('dock-customize')), findsOneWidget);
    await tap(tester, 'garage-quality');
    await tap(tester, 'quality-low');
    expect(engine(), isNot(first));
    expect(engine().last('config')['quality'], 'low');
    await done(tester);
  });

  testWidgets('ملف لا يقرؤه المحرّك: رسالة واضحة وإعادة محاولة وصورة',
      (tester) async {
    var readable = false;
    await pump(tester, make: () => _Engine(readable: readable));
    expect(find.text('ملف المجسّم غير سليم ولم يُعرض.'), findsOneWidget);
    readable = true;
    await tap(tester, 'garage-retry');
    expect(find.byKey(const ValueKey('dock-customize')), findsOneWidget);
    await done(tester);
  });

  testWidgets('فشل الخادم يختلف في عبارته عن عدم توفر المجسّم', (tester) async {
    app.dispose();
    final library = _FailingLibrary(GarageModelFailure.server);
    app = _App(garageLibrary: library);
    await pump(tester);
    expect(find.textContaining('الخادم لم يقدّم المجسّم'), findsOneWidget);
    library.failure = null;
    await tap(tester, 'garage-retry');
    expect(find.byKey(const ValueKey('dock-customize')), findsOneWidget);
    await done(tester);
  });

  testWidgets('خريطة الصحة: بيانات حقيقية، وتفاصيل، وانتقال للعطل',
      (tester) async {
    app
      ..scannedAt = DateTime.now()
      ..records = [
        DtcRecord(
          code: 'P0301',
          status: DtcState.stored,
          firstSeenAt: DateTime(2026, 12),
          lastSeenAt: DateTime(2026, 12, 10),
          occurrenceCount: 1,
          scanCount: 1,
          activeInLatestScan: true,
          source: ObservationOrigin.values.first,
          description: 'اختلال احتراق',
        ),
      ];
    await pump(tester);
    expect(engine().commands, isNot(contains('setHotspots')));
    await tap(tester, 'dock-health');
    final items = engine().last('setHotspots')['items']! as List;
    expect(items, hasLength(3), reason: 'ما يدعمه النموذج فقط');
    final spot = items.firstWhere((i) => i['id'] == 'engine') as Map;
    expect(spot['symbol'], '1');
    expect(spot['label'], 'المحرك: عطل حالي');
    expect(find.text('لم يُفحص'), findsWidgets);

    engine().hotspot!('engine');
    await settle(tester);
    expect(find.text('P0301'), findsOneWidget);
    expect(find.textContaining('لا يثبت تلف قطعة'), findsOneWidget);
    expect(find.text('اسأل AI'), findsOneWidget);
    await tester.tap(find.text('P0301'));
    await settle(tester);
    expect(find.byType(FaultDetailsScreen), findsOneWidget);
    expect(engine().active, isFalse, reason: 'لا رسم خلف شاشة أخرى');
    await done(tester);
  });

  group('الحركة الحية', () {
    Object? scene() =>
        (engine().last('setEnvironment')['definition']! as Map)['id'];

    testWidgets('التحرك يفتح مشهد الطريق بسرعة السيارة، والتوقف يوقفه',
        (tester) async {
      await pump(tester);
      app.drive(0, rpm: 800);
      await settle(tester);
      expect(find.text('المحرك يعمل'), findsOneWidget);
      expect(engine().last('motion')['speed'], 0);
      expect(engine().last('motion')['idle'], greaterThan(0));
      expect(scene(), 'showroom');

      app.drive(72);
      await settle(tester);
      expect(engine().last('motion')['speed'], closeTo(20, .01));
      expect(engine().last('motion')['idle'], 0);
      expect(scene(), 'drive_coast');
      expect(engine().last('view'), {'name': 'rear_three_quarter'});
      expect(find.byType(GarageDriveCluster), findsOneWidget);
      expect(find.byKey(const ValueKey('dock-customize')), findsNothing);
      expect(find.text('72'), findsOneWidget);
      expect(find.textContaining('ليسا مسارك الحقيقي'), findsOneWidget);

      app.drive(0, rpm: 800);
      await settle(tester);
      expect(engine().last('motion')['speed'], 0);
      expect(scene(), 'drive_coast', reason: 'توقف قصير');
      await done(tester);
    });

    testWidgets('انقطاع البيانات: توقف معلن، ثم استئناف تلقائي',
        (tester) async {
      await pump(tester);
      app.drive(60);
      await settle(tester);
      app.lose();
      await settle(tester);
      expect(engine().last('motion')['speed'], 0);
      expect(find.textContaining('انقطعت البيانات الحية'), findsOneWidget);
      app.drive(50);
      await settle(tester);
      expect(engine().last('motion')['speed'], closeTo(13.89, .01));
      expect(find.textContaining('انقطعت البيانات الحية'), findsNothing);
      await done(tester);
    });

    testWidgets('قراءة قديمة لا تحرّك السيارة', (tester) async {
      await pump(tester);
      app.drive(60, age: const Duration(seconds: 15));
      await settle(tester);
      expect(engine().last('motion')['speed'], 0);
      expect(scene(), 'showroom');
      await done(tester);
    });

    testWidgets('الكاميرات واللقطات السينمائية للراكب فقط، وتُحفظ',
        (tester) async {
      await pump(tester);
      await tap(tester, 'dock-interact');
      await tap(tester, 'part-hood');
      app.drive(60);
      await settle(tester);
      expect(engine().last('part'), {'name': 'hood', 'open': false},
          reason: 'لا قيادة بغطاء مفتوح');
      expect(engine().last('enable'), {'on': false});
      expect(find.byKey(const ValueKey('drive-chase')), findsNothing);
      await tap(tester, 'garage-passenger');
      expect(engine().last('enable'), {'on': true});
      // الكاميرات في ورقة، لا صف أزرار فوق السيارة.
      await tap(tester, 'drive-cameras');
      await tap(tester, 'drive-chase');
      expect(engine().last('view'), {'name': 'chase'});
      await tap(tester, 'drive-cameras');
      await tap(tester, 'drive-cinematic');
      expect(engine().last('cinematic'), {'on': true});
      expect(app.garageStore.motion.camera, GarageDriveCamera.chase);
      expect(app.garageStore.motion.cinematic, isTrue);
      await done(tester);
    });

    testWidgets('الإعدادات: مشهد آخر، وثابت، وإيقاف المزامنة', (tester) async {
      await pump(tester);
      app.drive(60);
      await settle(tester);
      await tap(tester, 'garage-quality');
      expect(find.text('محسوب من السرعة'), findsOneWidget);
      expect(find.text('غير متاح'), findsNWidgets(4));
      await tap(tester, 'road-drive_mountain');
      expect(scene(), 'drive_mountain');
      await tap(tester, 'motion-effects');
      expect(engine().last('motion')['effects'], isFalse);
      await tap(tester, 'motion-still');
      expect(engine().last('motion')['speed'], 0);
      expect(scene(), 'showroom');
      expect(find.byType(GarageDriveCluster), findsOneWidget,
          reason: 'الأرقام تبقى');
      await tap(tester, 'motion-sync');
      expect(find.byType(GarageDriveCluster), findsNothing);
      expect(app.garageStore.motion.sync, isFalse);
      expect(engine().last('enable'), {'on': false},
          reason: 'السيارة ما زالت تتحرك: قفل السلامة باقٍ');
      await done(tester);
    });

    testWidgets('تبديل المركبة أثناء القيادة يبدأ من حالة نظيفة',
        (tester) async {
      await pump(tester);
      app.drive(60);
      await settle(tester);
      await tap(tester, 'garage-passenger');
      app
        ..current = _vehicle('b', VehicleBodyType.suv)
        ..lose();
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('garage-accept')));
      await settle(tester);
      expect(engine().last('motion')['speed'], 0);
      expect(scene(), 'showroom');
      expect(find.byType(GarageDriveCluster), findsNothing);
      app.drive(36);
      await settle(tester);
      expect(engine().last('motion')['speed'], closeTo(10, .01));
      expect(find.byKey(const ValueKey('garage-passenger')), findsOneWidget,
          reason: 'تأكيد الراكب لا ينتقل بين الرحلات');
      await done(tester);
    });

    testWidgets('تقليل الحركة: أرقام بلا مشهد متحرك', (tester) async {
      await app.setReduceMotion(true);
      await pump(tester);
      app.drive(60);
      await settle(tester);
      expect(engine().last('motion')['speed'], 0);
      expect(scene(), 'showroom');
      expect(find.byType(GarageDriveCluster), findsOneWidget);
      await done(tester);
    });

    testWidgets('جهاز بلا WebGL: أرقام حقيقية بلا حركة مزيفة', (tester) async {
      await pump(tester, make: () => _Engine(supported: false));
      app.drive(60);
      await settle(tester);
      expect(find.byType(GarageDriveCluster), findsOneWidget);
      expect(find.byKey(const ValueKey('garage-passenger')), findsNothing);
      await done(tester);
    });

    for (final language in ['ar', 'en']) {
      for (final (size, scale) in const [
        (Size(320, 568), 1.4),
        (Size(844, 390), 1.0),
        (Size(1180, 820), 1.0),
      ]) {
        testWidgets('بلا تجاوز أثناء القيادة: $language $size', (tester) async {
          await pump(tester,
              language: language,
              size: size,
              textScale: scale,
              mode: ThemeMode.dark);
          app.drive(88);
          await settle(tester);
          expect(tester.takeException(), isNull);
          await tap(tester, 'garage-passenger');
          expect(tester.takeException(), isNull);
          await tap(tester, 'garage-quality');
          expect(tester.takeException(), isNull);
          await done(tester);
        });
      }
    }
  });

  testWidgets('ملء الشاشة والخروج منه بزر الرجوع', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('ملء الشاشة'));
    await settle(tester);
    expect(find.byKey(const ValueKey('dock-views')), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byKey(const ValueKey('dock-views')), findsOneWidget);
    await done(tester);
  });

  testWidgets('بلا مركبة: إرشاد لا انهيار', (tester) async {
    app.current = null;
    await pump(tester, accept: false);
    final hint = find.textContaining('اختر مركبتك من الرئيسية');
    for (var i = 0; i < 20 && hint.evaluate().isEmpty; i++) {
      await settle(tester);
    }
    expect(hint, findsOneWidget);
    await done(tester);
  });

  testWidgets('فتح وإغلاق متكرر يحرّر المحرّك كل مرة', (tester) async {
    await pump(tester);
    for (var i = 0; i < 4; i++) {
      final current = engine();
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(current.disposed, isTrue);
      await tester.tap(find.text('open'));
      await settle(tester);
      expect(engine(), isNot(current));
    }
    await done(tester);
  });

  for (final language in ['ar', 'en']) {
    for (final (size, scale) in const [
      (Size(320, 568), 1.0),
      (Size(320, 568), 1.4),
      (Size(844, 390), 1.0),
      (Size(1180, 820), 1.0),
    ]) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('بلا تجاوز: $language $size ×$scale ${mode.name}',
            (tester) async {
          await pump(tester,
              language: language,
              size: size,
              textScale: scale,
              mode: mode,
              colors: AppThemePreset.crimsonRed.colors,
              accept: false);
          expect(tester.takeException(), isNull);
          await tap(tester, 'garage-accept');
          for (final panel in [
            'views', 'customize', 'environment', 'interact', 'health', //
          ]) {
            await tap(tester, 'dock-$panel');
            expect(tester.takeException(), isNull, reason: panel);
            expect(find.byKey(ValueKey('panel-$panel')), findsOneWidget);
          }
          await tap(tester, 'dock-customize');
          for (final tab in ['wheels', 'glass', 'interior']) {
            await tap(tester, 'studio-$tab');
            expect(tester.takeException(), isNull, reason: tab);
          }
          await done(tester);
        });
      }
    }
  }

  group('تبويب «وضع القيادة»', () {
    final key = GlobalKey<VirtualGarageScreenState>();
    late List<String> events;
    late ValueNotifier<bool> shown;

    Future<void> tab(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      engines = [];
      events = [];
      shown = ValueNotifier(true);
      await tester.pumpWidget(AppScope(
        controller: app,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light(),
          home: ValueListenableBuilder(
            valueListenable: shown,
            builder: (context, on, child) =>
                TickerMode(enabled: on, child: child!),
            child: VirtualGarageScreen(
              key: key,
              app: app,
              embedded: true,
              onChooseVehicle: () => events.add('choose'),
              onFullscreen: (value) => events.add('full:$value'),
              engineFactory: () {
                final created = _Engine();
                engines.add(created);
                return created;
              },
            ),
          ),
        ),
      ));
      for (var i = 0;
          i < 20 &&
              find
                  .byKey(ValueKey(app.current == null
                      ? 'garage-choose-vehicle'
                      : 'garage-accept'))
                  .evaluate()
                  .isEmpty;
          i++) {
        await settle(tester);
      }
      await settle(tester);
      if (app.current != null) await tap(tester, 'garage-accept');
    }

    testWidgets('بلا زر رجوع؛ الرجوع يخرج من ملء الشاشة ثم يغلق اللوحة',
        (tester) async {
      await tab(tester);
      expect(find.byType(BackButton), findsNothing);
      expect(key.currentState!.handleBack(), isFalse);
      await tester.tap(find.byTooltip('ملء الشاشة'));
      await settle(tester);
      expect(key.currentState!.handleBack(), isTrue);
      await settle(tester);
      expect(events, ['full:true', 'full:false']);
      await tap(tester, 'dock-views');
      expect(key.currentState!.handleBack(), isTrue);
      expect(key.currentState!.handleBack(), isFalse);
      await done(tester);
    });

    testWidgets('بلا مركبة: زر يذهب إلى اختيارها', (tester) async {
      app.current = null;
      await tab(tester);
      await tap(tester, 'garage-choose-vehicle');
      expect(events, ['choose']);
      await done(tester);
    });

    testWidgets('مغادرة التبويب طويلاً تحرّر المحرّك، والعودة تعيده',
        (tester) async {
      await tab(tester);
      expect(engines, hasLength(1));
      shown.value = false;
      await tester.pump(const Duration(seconds: 30));
      shown.value = true;
      await settle(tester);
      expect(engines, hasLength(1), reason: 'غياب قصير لا يعيد التحميل');
      shown.value = false;
      await tester.pump();
      await tester.pump(const Duration(seconds: 91));
      app.touch();
      await settle(tester);
      expect(engines, hasLength(1));
      shown.value = true;
      await settle(tester);
      expect(engines, hasLength(2));
      expect(engine().loads, hasLength(1));
      expect(find.byKey(const ValueKey('dock-customize')), findsOneWidget);
      await done(tester);
    });

    testWidgets('تبديل المركبة والتبويب مخفي لا يشغّل المحرّك', (tester) async {
      await tab(tester);
      shown.value = false;
      await settle(tester);
      app
        ..current = _vehicle('b', VehicleBodyType.sedan)
        ..touch();
      await settle(tester);
      expect(engines, hasLength(1));
      shown.value = true;
      await settle(tester);
      // مركبة أخرى: موافقة جديدة على الشكل التقريبي.
      expect(find.byKey(const ValueKey('garage-accept')), findsOneWidget);
      await done(tester);
    });
  });

  group('شريط القيادة ونماذج المزوّد', () {
    testWidgets('الحرارة المرتفعة بلون التنبيه، والقراءة الغائبة «لا تصل»',
        (tester) async {
      await pump(tester);
      app.drive(70);
      app.live[HealthSensorKeys.coolant] = LiveValue(
          key: HealthSensorKeys.coolant,
          label: 'حرارة',
          unit: '°C',
          value: 112,
          at: DateTime.now(),
          decimals: 0);
      app.touch();
      await settle(tester);
      expect(find.byType(GarageDriveCluster), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('الحرارة: 112 °C — تحتاج انتباهاً')),
          findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('البطارية: لا تصل')), findsOneWidget);
      expect(find.bySemanticsLabel('بيانات حية'), findsOneWidget);
      await done(tester);
    });

    testWidgets('ملء الشاشة أثناء القيادة يبقي السرعة وحالة البيانات',
        (tester) async {
      await pump(tester);
      app.drive(88);
      await settle(tester);
      await tap(tester, 'drive-fullscreen');
      expect(find.byType(GarageDriveHud), findsOneWidget);
      expect(find.byType(GarageDriveCluster), findsNothing);
      await done(tester);
    });

    testWidgets('مجسّم المزوّد: طول حقيقي، وضبط مادته، وملاحظة العجلات',
        (tester) async {
      app.dispose();
      app = _App(garageLibrary: _ProviderLibrary());
      await pump(tester, accept: false);
      expect(engine().fits.last, {'length': 4.75, 'normalize': true});
      app.drive(60);
      await settle(tester);
      expect(find.textContaining('العجلات لا تدور'), findsOneWidget);
      await done(tester);
    });

    testWidgets('«نوع الهيكل بعجلات تدور» يبدّل المجسّم مرة عند بدء الحركة',
        (tester) async {
      app.dispose();
      app = _App(garageLibrary: _ProviderLibrary());
      await app.garageStore.load();
      await app.garageStore.setMotion(const GarageMotionSettings(
          drivingModel: GarageDrivingModel.animated));
      await pump(tester, accept: false);
      expect(engine().loads, hasLength(1));
      app.drive(60);
      await settle(tester);
      expect(engine().loads, hasLength(2));
      expect(engine().fits.last, isNull, reason: 'النموذج المضمّن بوحداته');
      expect(
          find.textContaining('نموذج نوع الهيكل بعجلات تدور'), findsOneWidget);
      app.drive(80);
      await settle(tester);
      expect(engine().loads, hasLength(2), reason: 'لا إعادة تحميل كل قراءة');
      await done(tester);
    });
  });
}
