import 'dart:convert';
import 'dart:io';

import 'package:drive_scope/models.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/models/vehicle_specs.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/vehicle_catalog_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('search key normalisation', () {
    test('case, punctuation, diacritics and Arabic forms collapse', () {
      expect(
          catalogSearchKey('Mercedes-Benz'), catalogSearchKey('mercedes benz'));
      expect(catalogSearchKey('Škoda'), 'skoda');
      expect(catalogSearchKey('Citroën'), 'citroen');
      expect(catalogSearchKey('Lynk & Co'), 'lynkandco');
      expect(catalogSearchKey('مرسيدس'), catalogSearchKey('مَرسيدس'));
      expect(catalogSearchKey('إكسنت'), catalogSearchKey('اكسنت'));
      expect(catalogSearchKey('٣٠٠'), '300');
    });

    test('multi-word queries must all match', () {
      expect(VehicleCatalog.matchesQuery('land cru', ['Land Cruiser']), isTrue);
      expect(VehicleCatalog.matchesQuery('land x', ['Land Cruiser']), isFalse);
      expect(VehicleCatalog.matchesQuery('', ['Anything']), isTrue);
    });
  });

  group('VehicleCatalogData', () {
    test('tolerant parsing drops broken records only', () {
      final data = fixtureCatalog();
      expect(data.manufacturers.map((m) => m.id), isNot(contains('NoId')));
      expect(data.wmi.map((w) => w.code), isNot(contains('BAD')));
      expect(data.manufacturerById('toyota')!.models, hasLength(2));
    });

    test('aliases resolve to one manufacturer (no duplicates)', () {
      final data = fixtureCatalog();
      expect(data.resolveManufacturer('VW')?.id, 'volkswagen');
      expect(data.resolveManufacturer('vw')?.id, 'volkswagen');
      expect(data.resolveManufacturer('فولكس فاجن')?.id, 'volkswagen');
      expect(data.resolveManufacturer('TOYOTA')?.id, 'toyota');
      expect(data.resolveManufacturer('Unknown Motors'), isNull);
    });

    test('models resolve by alias, Arabic name or with the make prefix', () {
      final data = fixtureCatalog();
      final bmw = data.manufacturerById('bmw');
      final toyota = data.manufacturerById('toyota');
      expect(data.resolveModel(bmw, 'Series 3')?.name, '3 Series');
      expect(data.resolveModel(toyota, 'كورولا')?.name, 'Corolla');
      expect(data.resolveModel(toyota, 'Toyota Corolla')?.name, 'Corolla');
      expect(data.resolveModel(toyota, 'Supra'), isNull);
    });

    test('generations match the model year with one year of slack', () {
      final corolla = fixtureCatalog().modelById('toyota/corolla')!;
      expect(corolla.generationsFor(2016).single.name, 'E170');
      expect(corolla.generationsFor(2019).map((g) => g.name),
          containsAll(['E170', 'E210']));
      expect(corolla.generationsFor(2013).single.name, 'E170'); // slack
      expect(corolla.generationsFor(1990), isEmpty);
    });

    test('WMI lookup uses 3 characters, then the 2-character fallback', () {
      final data = fixtureCatalog();
      expect(data.wmiFor('WVWZZZ1JZ3W386752')?.makes, ['volkswagen']);
      expect(data.wmiFor('JTDBR32E720123456')?.makes, ['toyota']);
      expect(data.wmiFor('1C4RJFAG0FC123456')?.makes,
          ['chrysler', 'dodge', 'jeep']);
      expect(data.wmiFor('ZZZ'), isNull);
    });
  });

  group('VehicleCatalog service', () {
    test('legacy makes and models are merged, never lost', () {
      final catalog = VehicleCatalog.withData(fixtureCatalog());
      for (final make in VehicleCatalog.makes) {
        final resolved = catalog.resolveManufacturer(make);
        expect(resolved, isNotNull, reason: make);
        for (final model in VehicleCatalog.modelsFor(make)) {
          expect(catalog.resolveModel(resolved, model), isNotNull,
              reason: '$make $model');
        }
      }
      // fixture models are kept and not duplicated by the legacy names.
      final toyota = catalog.resolveManufacturer('Toyota')!;
      expect(toyota.models.where((m) => m.name == 'Corolla'), hasLength(1));
      expect(toyota.models.map((m) => m.name), contains('Hilux'));
    });

    test('the seed alone already covers the legacy list', () {
      final seed = VehicleCatalog.seed;
      expect(seed.manufacturers.length, VehicleCatalog.makes.length);
      expect(seed.resolveModel(seed.resolveManufacturer('Ram'), 'ProMaster'),
          isNotNull);
    });

    test('a missing asset falls back to the seed instead of failing', () async {
      final catalog = VehicleCatalog(
          assetLoader: () async => throw StateError('missing asset'));
      final data = await catalog.load();
      expect(catalog.isLoaded, isTrue);
      expect(catalog.loadError, isNotNull);
      expect(data.resolveManufacturer('Toyota'), isNotNull);
    });

    test('a corrupt asset falls back too', () async {
      final catalog = VehicleCatalog(assetLoader: () async => '[1,2,3]');
      await catalog.load();
      expect(catalog.loadError, isA<FormatException>());
      expect(catalog.dataOrSeed.manufacturers, isNotEmpty);
    });

    test('concurrent loads share one asset read', () async {
      var reads = 0;
      final json = jsonEncode({'version': 'x', 'manufacturers': []});
      final catalog = VehicleCatalog(assetLoader: () async {
        reads++;
        return json;
      });
      await Future.wait([catalog.load(), catalog.load(), catalog.load()]);
      expect(reads, 1);
    });

    test('years follow the model range and include next model year', () {
      final catalog = VehicleCatalog.withData(fixtureCatalog(),
          clock: () => DateTime(2026, 12, 7));
      final corolla = catalog.dataOrSeed.modelById('toyota/corolla');
      final years = catalog.yearsFor(corolla);
      expect(years.first, 2027);
      expect(years.last, 1966);
      expect(catalog.yearsFor(null).last, 1950);
    });

    test('popular is ordered by Libya rank', () {
      final catalog = VehicleCatalog.withData(fixtureCatalog());
      expect(catalog.popular().map((m) => m.id).take(3),
          ['toyota', 'volkswagen', 'bmw']);
    });

    test('logo slug comes from the catalog, sub-brands use the parent', () {
      final catalog = VehicleCatalog.withData(fixtureCatalog());
      expect(catalog.logoSlugFor('VW'), 'volkswagen');
      expect(catalog.logoSlugFor('Range Rover'), 'land-rover');
      expect(catalog.logoSlugFor('Unknown'), isNull);
    });

    test('frequently selected manufacturers: count then recency', () async {
      var now = DateTime.utc(2026, 1, 1);
      final catalog =
          VehicleCatalog.withData(fixtureCatalog(), clock: () => now);
      await catalog.recordManufacturerSelection('toyota');
      now = now.add(const Duration(minutes: 1));
      await catalog.recordManufacturerSelection('bmw');
      now = now.add(const Duration(minutes: 1));
      await catalog.recordManufacturerSelection('bmw');
      now = now.add(const Duration(minutes: 1));
      await catalog.recordManufacturerSelection('volkswagen');
      expect(await catalog.frequentManufacturerIds(),
          ['bmw', 'volkswagen', 'toyota']);
    });

    test('NHTSA models: car+truck+mpv merged, cached for 30 days', () async {
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        final type = request.url.pathSegments.last;
        return http.Response(
            jsonEncode({
              'Results': [
                {'Model_Name': type == 'car' ? 'Camry' : 'Tundra'},
                {'Model_Name': 'Camry'},
              ]
            }),
            200);
      });
      var now = DateTime.utc(2026, 1, 1);
      final catalog = VehicleCatalog.withData(fixtureCatalog(),
          client: client, clock: () => now);
      final models = await catalog.onlineModels('Toyota', year: 2015);
      expect(models, ['Camry', 'Tundra']);
      expect(requested, hasLength(3));
      expect(requested.first.host, 'vpic.nhtsa.dot.gov');
      expect(requested.first.path,
          '/api/vehicles/GetModelsForMakeYear/make/Toyota/modelyear/2015/vehicletype/car');

      expect(await catalog.onlineModels('toyota', year: 2015),
          ['Camry', 'Tundra']);
      expect(requested, hasLength(3)); // cache hit

      now = now.add(const Duration(days: 31));
      await catalog.onlineModels('Toyota', year: 2015);
      expect(requested, hasLength(6)); // expired
    });

    test('NHTSA: sub-brands query the parent name; failures throw', () async {
      final paths = <String>[];
      final catalog = VehicleCatalog.withData(fixtureCatalog(),
          client: MockClient((request) async {
        paths.add(request.url.path);
        return http.Response('{"Results":[]}', 200);
      }));
      await catalog.onlineModels('Range Rover');
      expect(paths.first, contains('/make/Land%20Rover/vehicletype/'));

      final failing = VehicleCatalog.withData(fixtureCatalog(),
          client: MockClient((_) async => http.Response('nope', 500)));
      expect(() => failing.onlineModels('Toyota', year: 2015),
          throwsA(isA<VehicleCatalogOnlineException>()));
    });
  });

  group('VehicleSpecs and records', () {
    const specs = VehicleSpecs(
      manufacturerId: 'toyota',
      modelId: 'toyota/corolla',
      generationId: 'toyota/corolla/e170',
      generation: 'E170',
      trim: 'XLi',
      engineId: 'toyota/corolla/e170/1_6-petrol-1zr-fe',
      engineCode: '1ZR-FE',
      displacementL: 1.6,
      cylinders: 4,
      fuelType: VehicleFuelType.petrol,
      transmission: VehicleTransmissionType.cvt,
      bodyType: VehicleBodyType.sedan,
      driveType: VehicleDriveType.fwd,
      productionMarket: 'gcc',
      source: VehicleSpecSource.vin,
      vinDecodeSources: ['offline'],
    );

    test('JSON round trip', () {
      final back =
          VehicleSpecs.fromJson(jsonDecode(jsonEncode(specs.toJson())))!;
      expect(back.toJson(), specs.toJson());
      expect(
          back.summary(),
          'E170 · XLi · 1.6L · 4 cyl · 1ZR-FE · بنزين · '
          'أوتوماتيك CVT · FWD');
      expect(back.rows().map((r) => r.$1), contains('سوق المواصفات'));
    });

    test('unknown codes and bad values are ignored, not fatal', () {
      final parsed = VehicleSpecs.fromJson({
        'fuelType': 'steam',
        'transmission': 'XYZ',
        'displacementL': 99,
        'generation': '  ',
        'source': 'alien',
      })!;
      expect(parsed.fuelType, isNull);
      expect(parsed.transmission, isNull);
      expect(parsed.displacementL, isNull);
      expect(parsed.generation, isNull);
      expect(parsed.source, VehicleSpecSource.mixed);
      expect(parsed.isEmpty, isTrue);
      expect(VehicleSpecs.fromJson('not a map'), isNull);
    });

    test('old vehicle records without specs still load unchanged', () {
      final old = VehicleDetailsRecord.fromJson({
        'id': 'v1',
        'name': 'Family car',
        'vin': '1HGCM82633A004352',
        'vinSource': 'manual',
        'make': 'Honda',
        'model': 'Accord',
        'year': 2003,
        'createdAt': '2025-01-01T00:00:00.000Z',
      });
      expect(old.specs, isNull);
      expect(old.toJson().containsKey('specs'), isFalse);
      final upgraded = old.withSpecs(specs);
      final back = VehicleDetailsRecord.fromJson(upgraded.toJson());
      expect(back.specs?.engineCode, '1ZR-FE');
      expect(back.make, 'Honda');
    });

    test('server vehicles may carry specs (optional field)', () {
      final vehicle = Vehicle.fromJson({
        '_id': 'abc',
        'vin': '1HGCM82633A004352',
        'vehicle_name': 'Accord',
        'specs': {'fuelType': 'hybrid'},
      });
      expect(vehicle.specs?.fuelType, VehicleFuelType.hybrid);
      expect(Vehicle.fromJson({'_id': 'x'}).specs, isNull);
    });
  });

  group('bundled catalog asset', () {
    late Map<String, dynamic> raw;
    late VehicleCatalogData data;

    setUpAll(() {
      raw = jsonDecode(
              File('assets/vehicle_catalog/catalog.json').readAsStringSync())
          as Map<String, dynamic>;
      data = VehicleCatalogData.fromJson(raw);
    });

    test('is registered in pubspec and loads through rootBundle', () async {
      final text = await rootBundle.loadString(VehicleCatalog.assetPath);
      expect(text.length, greaterThan(100000));
      final catalog = VehicleCatalog();
      final loaded = await catalog.load();
      expect(catalog.loadError, isNull);
      expect(loaded.manufacturers.length, data.manufacturers.length);
    });

    test('covers every manufacturer named in the requirements', () {
      const required = <String>[
        'Volkswagen', 'BMW', 'Mercedes-Benz', 'Audi', 'Porsche', 'Opel', //
        'MINI', 'Toyota', 'Nissan', 'Honda', 'Mazda', 'Mitsubishi', 'Suzuki',
        'Subaru', 'Lexus', 'Infiniti', 'Isuzu', 'Daihatsu', 'Hyundai', 'Kia',
        'Genesis', 'KGM', 'SsangYong', 'Daewoo', 'Ford', 'Chevrolet', 'GMC',
        'Dodge', 'Jeep', 'Chrysler', 'Cadillac', 'Lincoln', 'Buick', 'RAM',
        'Tesla', 'Peugeot', 'Renault', 'Citroën', 'DS Automobiles', 'Fiat',
        'Alfa Romeo', 'Ferrari', 'Maserati', 'Lamborghini', 'Lancia',
        'Land Rover', 'Range Rover', 'Jaguar', 'Bentley', 'Rolls-Royce', 'MG',
        'Aston Martin', 'Chery', 'Geely', 'BYD', 'Haval', 'Great Wall',
        'Changan', 'JAC', 'GAC', 'Jetour', 'Dongfeng', 'BAIC', 'Hongqi',
        'Tank', 'Exeed', 'Škoda', 'SEAT', 'CUPRA', 'Volvo', 'Dacia', 'Lada',
        'Tata', 'Mahindra', 'Proton',
      ];
      for (final name in required) {
        expect(data.resolveManufacturer(name), isNotNull, reason: name);
      }
      expect(data.manufacturers.length, greaterThanOrEqualTo(100));
      expect(data.modelCount, greaterThanOrEqualTo(1500));
    });

    test('keeps every legacy make and model (compatibility)', () {
      for (final make in VehicleCatalog.makes) {
        final resolved = data.resolveManufacturer(make);
        expect(resolved, isNotNull, reason: make);
        for (final model in VehicleCatalog.modelsFor(make)) {
          expect(data.resolveModel(resolved, model), isNotNull,
              reason: '$make $model');
        }
      }
    });

    test('ids are unique and names/aliases never point to two makes', () {
      final ids = <String>{};
      final keys = <String, String>{};
      for (final make in data.manufacturers) {
        expect(ids.add(make.id), isTrue, reason: 'duplicate ${make.id}');
        for (final term in [make.name, ...make.aliases]) {
          final key = catalogSearchKey(term);
          final other = keys[key];
          expect(other == null || other == make.id, isTrue,
              reason: '"$term" → ${make.id} and $other');
          keys[key] = make.id;
        }
        final modelIds = <String>{};
        for (final model in make.models) {
          expect(modelIds.add(model.id), isTrue, reason: model.id);
          expect(model.years.from, greaterThanOrEqualTo(1886));
          for (final gen in model.generations) {
            expect(
                gen.years.to == null || gen.years.to! >= gen.years.from, isTrue,
                reason: gen.id);
          }
        }
      }
    });

    test('logos come from the pinned dataset and WMI targets exist', () {
      final slugs = File('tool/vehicle_catalog/logo_slugs_v2.8.0.txt')
          .readAsLinesSync()
          .map((l) => l.trim())
          .toSet();
      for (final make in data.manufacturers) {
        if (make.logo != null) {
          expect(slugs, contains(make.logo), reason: make.name);
        }
        if (make.parent != null) {
          expect(data.manufacturerById(make.parent), isNotNull,
              reason: make.name);
        }
      }
      expect(data.wmi.length, greaterThan(200));
      for (final wmi in data.wmi) {
        for (final id in wmi.makes) {
          expect(data.manufacturerById(id), isNotNull, reason: wmi.code);
        }
      }
    });

    test('supports every powertrain family', () {
      final fuels = <VehicleFuelType>{};
      for (final make in data.manufacturers) {
        for (final model in make.models) {
          for (final e in model.engines) {
            fuels.add(e.fuel);
          }
          for (final gen in model.generations) {
            for (final e in gen.engines) {
              fuels.add(e.fuel);
            }
          }
        }
      }
      expect(
          fuels,
          containsAll(<VehicleFuelType>[
            VehicleFuelType.petrol,
            VehicleFuelType.diesel,
            VehicleFuelType.hybrid,
            VehicleFuelType.plugInHybrid,
            VehicleFuelType.electric,
          ]));
    });
  });
}
