import 'dart:convert';

import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/remote_health_repository.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/screens/main_shell.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:drive_scope/services/vin_decoder.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/vehicle_spec_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/vehicle_catalog_fixture.dart';

Widget _app(Widget home,
    {ThemeMode mode = ThemeMode.light,
    AppController? controller,
    bool reduceMotion = false}) {
  final app = MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: mode,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: home,
  );
  return controller == null
      ? app
      : AppScope(controller: controller, child: app);
}

Future<void> _open(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// يفتح «عرض المزيد» في بطاقة المركبة (السنة والهيكل والمواصفات والسجلات).
Future<void> _openCardDetails(WidgetTester tester) async {
  final more = find.byKey(const ValueKey('vehicle-card-more'));
  // وسط الشاشة: بعيداً عن شريط التطبيق العلوي.
  await Scrollable.ensureVisible(tester.element(more), alignment: .5);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(
      find.descendant(of: more, matching: find.byType(InkWell)).first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(() async => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<VehicleSpecDraft> pumpForm(WidgetTester tester,
      {ThemeMode mode = ThemeMode.light, bool reduceMotion = false}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final draft =
        VehicleSpecDraft(catalog: VehicleCatalog.withData(fixtureCatalog()));
    await tester.pumpWidget(_app(
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: VehicleSpecForm(draft: draft),
          ),
        ),
        mode: mode,
        reduceMotion: reduceMotion));
    await tester.pump();
    return draft;
  }

  testWidgets('steps 1–7: sections, Arabic/alias search, filtering, details',
      (tester) async {
    final draft = await pumpForm(tester);
    expect(find.text('الماركة'), findsOneWidget);
    expect(find.text('اختر الماركة أولاً'), findsOneWidget);
    expect(find.text('نوع الوقود'), findsNothing); // after the year only

    await tester.tap(find.text('اختر الشركة المصنّعة'));
    await _open(tester);
    expect(find.text('الشائعة في ليبيا والمنطقة'), findsOneWidget);
    expect(find.text('كل الشركات (A–Z)'), findsOneWidget);
    expect(find.text('Toyota'), findsWidgets); // popular (+ lazily A–Z)

    // Arabic name and abbreviation both find Volkswagen, once.
    final search = find.widgetWithText(TextField, 'ابحث…');
    await tester.enterText(search, 'فولكس');
    await tester.pump();
    expect(find.text('Volkswagen'), findsOneWidget);
    expect(find.text('Toyota'), findsNothing);
    await tester.enterText(search, 'vw');
    await tester.pump();
    expect(find.text('Volkswagen'), findsOneWidget);
    await tester.tap(find.text('Volkswagen'));
    await _open(tester);
    expect(draft.manufacturer?.id, 'volkswagen');

    // model list is filtered to the chosen manufacturer
    await tester.tap(find.text('اختر الموديل'));
    await _open(tester);
    expect(find.text('Golf'), findsOneWidget);
    expect(find.text('Corolla'), findsNothing);
    await tester.tap(find.text('Golf'));
    await _open(tester);
    expect(draft.model?.name, 'Golf');

    await tester.tap(find.text('اختر سنة الصنع'));
    await _open(tester);
    await tester.enterText(find.widgetWithText(TextField, 'ابحث…'), '201');
    await tester.pump();
    await tester.tap(find.text('2018'));
    await _open(tester);
    expect(draft.year, 2018);

    // steps 4–7 appear with manual options
    expect(find.text('نوع الوقود'), findsOneWidget);
    expect(find.text('ناقل الحركة'), findsOneWidget);
    expect(find.byKey(const ValueKey('engine-unknown')), findsOneWidget);
    await tester.tap(find.text('ديزل'));
    await tester.pump();
    expect(draft.fuel, VehicleFuelType.diesel);
    await tester.ensureVisible(find.text('يدوي'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('يدوي'));
    await tester.pump();
    expect(draft.transmission, VehicleTransmissionType.manual);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('manual manufacturer entry when the brand is not listed',
      (tester) async {
    final draft = await pumpForm(tester, mode: ThemeMode.dark);
    await tester.tap(find.text('اختر الشركة المصنّعة'));
    await _open(tester);
    await tester.enterText(find.widgetWithText(TextField, 'ابحث…'), 'Kenbo');
    await tester.pump();
    expect(find.textContaining('لا نتائج مطابقة'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('picker-manual-entry')));
    await _open(tester);
    // the dialog is pre-filled with the search text
    expect(find.widgetWithText(TextField, 'Kenbo'), findsOneWidget);
    await tester.tap(find.text('تأكيد'));
    await _open(tester);
    expect(draft.customMake, 'Kenbo');
    expect(find.text('إدخال يدوي'), findsOneWidget); // badge
    expect(find.text('Kenbo'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets(
      'registration: VIN decode fills the make offline, NHTSA fills the model '
      'for a North-American VIN, and nothing blocks manual correction',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final catalog = VehicleCatalog.withData(fixtureCatalog());
    var nhtsaCalls = 0;
    final controller = AppController(
      vehicleCatalog: catalog,
      vinDecoder: VinDecoder(
        catalog: catalog,
        client: MockClient((request) async {
          nhtsaCalls++;
          return http.Response(
              jsonEncode({
                'Results': [
                  {
                    'Make': 'HONDA',
                    'Model': 'Accord',
                    'ModelYear': '2003',
                    'DisplacementL': '3.0',
                    'EngineModel': 'J30A4',
                    'FuelTypePrimary': 'Gasoline',
                    'TransmissionStyle': 'Automatic',
                    'ErrorCode': '0',
                  }
                ]
              }),
              200);
        }),
      ),
    );
    await tester.pumpWidget(_app(const MainShell(), controller: controller));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('اختيار أو إضافة مركبة'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('إضافة مركبة جديدة'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(find.text('الماركة'), findsOneWidget);
    expect(find.byKey(const ValueKey('registration-vin-shortcut')),
        findsOneWidget);

    // European VIN: offline WMI → Volkswagen; the year is only suggested.
    final vinField =
        find.widgetWithText(TextField, 'قراءة من الجهاز أو إدخال يدوي');
    await tester.enterText(vinField, 'WVWZZZ1JZ3W386752');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('ما استُنتج من رقم الهيكل'), findsOneWidget);
    expect(find.text('Volkswagen'), findsWidgets);
    expect(find.text('2003 (تقديرية — تحقق منها)'), findsOneWidget);
    expect(find.byKey(const ValueKey('vin-decode-online')), findsOneWidget);
    expect(nhtsaCalls, 0,
        reason: 'non North-American VINs need an explicit tap');

    final apply = find.byKey(const ValueKey('vin-decode-apply'));
    await tester.ensureVisible(apply);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(apply);
    await tester.pump(const Duration(milliseconds: 300));
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    // year still needs the model; saving without a model explains why.
    final save = find.text('حفظ المركبة');
    await tester.ensureVisible(save);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(save);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('اختر الماركة والموديل وسنة الصنع'),
        findsOneWidget);

    // North-American VIN: NHTSA is queried automatically.
    await tester.ensureVisible(vinField);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(vinField, '1HGCM82633A004352');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(nhtsaCalls, 1);
    expect(find.text('محلي + NHTSA'), findsOneWidget);
    // the user's earlier choice (Volkswagen) is not silently replaced...
    expect(find.text('Accord'), findsWidgets);
    await tester.ensureVisible(apply);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(apply);
    await tester.pump(const Duration(milliseconds: 400));
    // ...until "apply" is pressed: now Honda Accord 2003, engine matched.
    expect(find.text('Honda'), findsWidgets);
    expect(find.text('Honda Accord 2003'), findsOneWidget);
    expect(find.textContaining('J30A4'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    controller.dispose();
  });

  testWidgets(
      'existing vehicle: the specs tile opens the editor; saving keeps the '
      'server identity and shows the summary', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final controller = AppController(
      vehicleCatalog: VehicleCatalog.withData(fixtureCatalog()),
      remoteHealthRepository:
          RemoteHealthRecordRepository(client: MockClient((request) async {
        if (request.url.path.endsWith('/profile')) {
          return http.Response('', 404);
        }
        return http.Response(
            jsonEncode({
              'status': true,
              'data': {'results': []}
            }),
            200);
      })),
    );
    // a vehicle registered before this release: no specs
    controller.selectVehicle(Vehicle(
      id: 'old1',
      vin: 'JTDBR32E720123456',
      vehicleName: 'Family Corolla',
      make: 'Toyota',
      model: 'Corolla',
      year: 2016,
      createdAt: DateTime.utc(2025),
      updatedAt: DateTime.utc(2025),
    ));
    await tester.pumpWidget(_app(const MainShell(), controller: controller));
    await tester.pump(const Duration(milliseconds: 700));

    await _openCardDetails(tester);
    final tile = find.byKey(const ValueKey('vehicle-specs-tile'));
    await tester.ensureVisible(tile);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('أضف المحرك والوقود وناقل الحركة'), findsOneWidget);
    await tester.tap(tile);
    await _open(tester);
    expect(find.text('مواصفات المركبة'), findsOneWidget);
    // identity is read-only; generation E170 auto-selected for 2016
    expect(find.text('Toyota Corolla 2016'), findsOneWidget);
    expect(find.byKey(const ValueKey('spec-make')), findsNothing);
    final engine = find.byKey(const ValueKey(
        'engine:toyota/corolla/e170/1_6-petrol-1zr-fe'));
    await tester.ensureVisible(engine);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(engine);
    await tester.pump();
    final save = find.byKey(const ValueKey('vehicle-specs-save'));
    await tester.ensureVisible(save);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(save);
    await _open(tester);

    final specs = controller.vehicleDetails!.specs!;
    expect(specs.generation, 'E170');
    expect(specs.engineCode, '1ZR-FE');
    expect(specs.fuelType, VehicleFuelType.petrol);
    expect(controller.vehicleDetails!.make, 'Toyota');
    expect(controller.vehicleDetails!.vin, 'JTDBR32E720123456');
    expect(find.textContaining('1ZR-FE'), findsWidgets); // card summary
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    controller.dispose();
  });

  testWidgets('reduced motion: choosing the year reveals the details safely',
      (tester) async {
    final draft = await pumpForm(tester, reduceMotion: true);
    await tester.tap(find.text('اختر الشركة المصنّعة'));
    await _open(tester);
    final search = find.widgetWithText(TextField, 'ابحث…');
    await tester.enterText(search, 'vw');
    await tester.pump();
    await tester.tap(find.text('Volkswagen'));
    await _open(tester);
    await tester.tap(find.text('اختر الموديل'));
    await _open(tester);
    await tester.tap(find.text('Golf'));
    await _open(tester);
    await tester.tap(find.text('اختر سنة الصنع'));
    await _open(tester);
    await tester.enterText(search, '2018');
    await tester.pump();
    await tester.tap(find.text('2018').last);
    await _open(tester);
    expect(draft.year, 2018);
    expect(tester.takeException(), isNull);
    expect(find.text('نوع الوقود'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('reduced motion: the VIN decode card appears safely',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final controller = AppController(
        vehicleCatalog: VehicleCatalog.withData(fixtureCatalog()));
    await tester.pumpWidget(
        _app(const MainShell(), controller: controller, reduceMotion: true));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('اختيار أو إضافة مركبة'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('إضافة مركبة جديدة'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.enterText(
        find.widgetWithText(TextField, 'قراءة من الجهاز أو إدخال يدوي'),
        'WVWZZZ1JZ3W386752');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('ما استُنتج من رقم الهيكل'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
    controller.dispose();
  });
}
