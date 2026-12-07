import 'dart:convert';

import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/models/vehicle_specs.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:drive_scope/services/vin_decoder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/vehicle_catalog_fixture.dart';

/// رد NHTSA مختصر بنفس الحقول الحقيقية لـ DecodeVinValues (قيم توضيحية).
String _nhtsaAccord({String errorCode = '0', String make = 'HONDA'}) =>
    jsonEncode({
      'Count': 1,
      'Results': [
        {
          'Make': make,
          'Model': 'Accord',
          'ModelYear': '2003',
          'Trim': 'EX-V6',
          'Series': '',
          'DisplacementL': '2.998832712',
          'EngineCylinders': '6',
          'EngineModel': 'J30A4',
          'EngineKW': '',
          'FuelTypePrimary': 'Gasoline',
          'ElectrificationLevel': '',
          'TransmissionStyle': 'Automatic',
          'DriveType': '',
          'BodyClass': 'Coupe',
          'PlantCountry': 'UNITED STATES (USA)',
          'ErrorCode': errorCode,
        }
      ]
    });

const _accordVin = '1HGCM82633A004352';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  VinDecoder decoder({http.Client? client, DateTime Function()? clock}) =>
      VinDecoder(
        catalog: VehicleCatalog.withData(fixtureCatalog()),
        client: client,
        clock: clock ?? () => DateTime(2026, 12, 7),
      );

  group('ISO 3779 rules', () {
    test('check digit', () {
      expect(VinDecoder.expectedCheckDigit(_accordVin), '3');
      expect(VinDecoder.isCheckDigitValid(_accordVin), isTrue);
      // Changing any weighted character breaks the check digit.
      expect(VinDecoder.isCheckDigitValid('1HGCM82633A004353'), isFalse);
      expect(VinDecoder.isCheckDigitValid('1HGCM82693A004352'), isFalse);
      expect(VinDecoder.expectedCheckDigit('TOO-SHORT'), isNull);
    });

    test('North-American model year uses position 7 for the cycle', () {
      expect(VinDecoder.northAmericanModelYear(_accordVin), 2003);
      // Tesla Model 3: position 7 "E" (letter) → 2010–2039 → K = 2019.
      expect(VinDecoder.northAmericanModelYear('5YJ3E1EA2KF317000'), 2019);
      expect(VinDecoder.northAmericanModelYear('WVWZZZ1JZ3W386752'), isNull);
    });

    test('year candidates stay within 1980..next year', () {
      expect(
          VinDecoder.modelYearCandidates('WVWZZZ1JZ3W386752',
              currentYear: 2026),
          [2003]);
      expect(
          VinDecoder.modelYearCandidates('WVWZZZ1JZBW386752',
              currentYear: 2026),
          [2011, 1981]);
      // Z is not a year code.
      expect(VinDecoder.modelYearCandidates('WVWZZZ1JZZW386752'), isEmpty);
    });

    test('plant country from the first two characters', () {
      expect(VinDecoder.plantCountryOf('JTD'), 'JP');
      expect(VinDecoder.plantCountryOf('KMH'), 'KR');
      expect(VinDecoder.plantCountryOf('WBA'), 'DE');
      expect(VinDecoder.plantCountryOf('VF1'), 'FR');
      expect(VinDecoder.plantCountryOf('LVV'), 'CN');
      expect(VinDecoder.plantCountryOf('SAL'), 'GB');
      expect(VinDecoder.plantCountryOf('NAA'), 'IR');
      expect(VinDecoder.plantCountryOf('MR0'), 'TH');
      expect(VinDecoder.plantCountryOf('3VW'), 'MX');
      expect(VinDecoder.regionOf('1HG'), 'na');
      expect(VinDecoder.regionOf('WVW'), 'eu');
    });
  });

  group('offline decoding', () {
    test('North-American VIN: make and reliable year', () {
      final result = decoder().decodeOffline(_accordVin)!;
      expect(result.manufacturerIds, ['honda']);
      expect(result.make, 'Honda');
      expect(result.modelYear, 2003);
      expect(result.modelYearReliable, isTrue);
      expect(result.checkDigitValid, isTrue);
      expect(result.sources, {VinDecodeSource.offline});
      expect(result.model, isNull); // a WMI never names the model
    });

    test('European VIN: year is only a suggestion', () {
      final result = decoder().decodeOffline('WVWZZZ1JZ3W386752')!;
      expect(result.manufacturerIds, ['volkswagen']);
      expect(result.modelYear, 2003);
      expect(result.modelYearReliable, isFalse);
      expect(result.checkDigitValid, isNull);
      expect(result.notes.join(), contains('تقديرية'));
      expect(result.plantCountry, 'DE');
    });

    test('shared group WMI lists every candidate brand', () {
      final result = decoder().decodeOffline('1C4RJFAG0FC625797')!;
      expect(result.manufacturerIds, ['chrysler', 'dodge', 'jeep']);
      expect(result.ambiguousManufacturer, isTrue);
      expect(result.make, isNull);
      expect(result.modelYear, 2015);
    });

    test('unknown WMI yields no manufacturer and a note', () {
      final result = decoder().decodeOffline('XYZ12345678901234')!;
      expect(result.manufacturerIds, isEmpty);
      expect(result.notes.join(), contains('WMI'));
      expect(decoder().decodeOffline('1HGCM82633A00435I'), isNull);
      expect(decoder().decodeOffline(''), isNull);
    });
  });

  group('NHTSA', () {
    test('parses the DecodeVinValues fields', () {
      final result = VinDecoder.parseNhtsa(_accordVin, _nhtsaAccord(),
          decodedAt: DateTime.utc(2026))!;
      expect(result.make, 'HONDA');
      expect(result.model, 'Accord');
      expect(result.trim, 'EX-V6');
      expect(result.modelYear, 2003);
      expect(result.displacementL, 3.0);
      expect(result.cylinders, 6);
      expect(result.engineCode, 'J30A4');
      expect(result.fuelType, VehicleFuelType.petrol);
      expect(result.transmission, VehicleTransmissionType.automatic);
      expect(result.bodyType, VehicleBodyType.coupe);
      expect(result.plantCountry, 'US');
    });

    test('rejected VINs and empty makes give nothing', () {
      expect(
          VinDecoder.parseNhtsa(_accordVin, _nhtsaAccord(errorCode: '1,400'),
              decodedAt: DateTime.utc(2026)),
          isNull);
      expect(
          VinDecoder.parseNhtsa(_accordVin, _nhtsaAccord(make: ''),
              decodedAt: DateTime.utc(2026)),
          isNull);
    });

    test('decode merges NHTSA into the offline result and caches it', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        expect(request.url.host, 'vpic.nhtsa.dot.gov');
        expect(request.url.path, '/api/vehicles/DecodeVinValues/$_accordVin');
        return http.Response(_nhtsaAccord(), 200);
      });
      final vin = decoder(client: client);
      final result = (await vin.decode(_accordVin))!;
      expect(result.manufacturerIds, ['honda']);
      expect(result.make, 'Honda'); // catalog spelling, not HONDA
      expect(result.model, 'Accord');
      expect(result.engineCode, 'J30A4');
      expect(result.modelYearReliable, isTrue);
      expect(result.sources, {VinDecodeSource.offline, VinDecodeSource.nhtsa});

      await vin.decode(_accordVin);
      expect(calls, 1, reason: 'second lookup comes from the cache');
    });

    test('network failure keeps the offline result and is not cached',
        () async {
      var calls = 0;
      final vin = decoder(client: MockClient((_) async {
        calls++;
        throw http.ClientException('offline');
      }));
      final result = (await vin.decode(_accordVin))!;
      expect(result.make, 'Honda');
      expect(result.sources, {VinDecodeSource.offline});
      expect(result.notes.join(), contains('تعذر الاتصال'));
      await vin.decode(_accordVin);
      expect(calls, 2);
    });

    test('allowOnline: false never touches the network', () async {
      final vin =
          decoder(client: MockClient((_) async => fail('no request expected')));
      final result = await vin.decode(_accordVin, allowOnline: false);
      expect(result?.make, 'Honda');
    });

    test('NHTSA resolves a shared group WMI to one brand', () async {
      final vin = decoder(
          client: MockClient((_) async => http.Response(
              _nhtsaAccord(make: 'JEEP').replaceAll('Accord', 'Grand Cherokee'),
              200)));
      final result = (await vin.decode('1C4RJFAG0FC625797'))!;
      expect(result.manufacturerIds, ['jeep']);
      expect(result.make, 'Jeep');
    });

    test('only North-American VINs are looked up automatically', () {
      expect(VinDecoder.prefersOnlineLookup(_accordVin), isTrue);
      expect(VinDecoder.prefersOnlineLookup('WVWZZZ1JZ3W386752'), isFalse);
      expect(VinDecoder.prefersOnlineLookup('LVVDB11B5FD123456'), isFalse);
    });
  });

  test('cached result survives a restart and expires after 180 days', () async {
    var now = DateTime(2026, 1, 1);
    var calls = 0;
    MockClient client() => MockClient((_) async {
          calls++;
          return http.Response(_nhtsaAccord(), 200);
        });
    await VinDecoder(
        catalog: VehicleCatalog.withData(fixtureCatalog()),
        client: client(),
        clock: () => now).decode(_accordVin);
    final restarted = VinDecoder(
        catalog: VehicleCatalog.withData(fixtureCatalog()),
        client: client(),
        clock: () => now);
    await restarted.decode(_accordVin);
    expect(calls, 1);
    now = now.add(const Duration(days: 181));
    await restarted.decode(_accordVin);
    expect(calls, 2);
  });

  test('VinDecodeResult JSON round trip', () {
    final result = VinDecodeResult(
      vin: _accordVin,
      decodedAt: DateTime.utc(2026),
      manufacturerIds: const ['honda'],
      make: 'Honda',
      model: 'Accord',
      modelYear: 2003,
      modelYearCandidates: const [2003],
      modelYearReliable: true,
      fuelType: VehicleFuelType.petrol,
      sources: const {VinDecodeSource.offline, VinDecodeSource.nhtsa},
      notes: const ['n'],
    );
    final back =
        VinDecodeResult.fromJson(jsonDecode(jsonEncode(result.toJson())))!;
    expect(back.toJson(), result.toJson());
  });

  test('catalog data helper resolves WMIs for the decoder', () {
    final data = fixtureCatalog();
    expect(data.wmiFor(_accordVin), isA<CatalogWmi>());
  });
}
