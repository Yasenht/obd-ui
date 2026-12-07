import 'package:drive_scope/models/baseline.dart';
import 'package:drive_scope/services/operating_condition.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BaselineComparison.fromJson', () {
    test('parses a complete payload', () {
      final result = BaselineComparison.fromJson(<String, dynamic>{
        'vehicleId': 'vehicle:veh_1',
        'baselineVersion': 'v3',
        'status': 'established',
        'completeness': 0.82,
        'confidence': 0.7,
        'updatedAt': '2026-11-30T10:00:00Z',
        'deviations': [
          {
            'sensorKey': 'coolant_c',
            'condition': 'cruise',
            'ambient': 'hot',
            'referenceMean': 89.5,
            'currentMean': 97.2,
            'deviationPct': 8.6,
            'severity': 'MEDIUM',
            'confidence': 0.65,
            'note': 'ارتفاع تدريجي',
          },
        ],
        'recommendations': [
          'فحص منظم الحرارة',
          {'text': 'فحص المروحة'}
        ],
        'repairComparison': {
          'maintenanceId': 'm1',
          'repairedAt': '2026-11-20T08:00:00Z',
          'description': 'تغيير حساس الأكسجين',
          'items': [
            {
              'sensorKey': 'ltft_pct',
              'condition': 'idle',
              'preRepairMean': 12.1,
              'postRepairMean': 2.3,
              'changePct': -81,
            },
          ],
        },
      })!;
      expect(result.vehicleId, 'vehicle:veh_1');
      expect(result.baselineVersion, 'v3');
      expect(result.isEstablished, isTrue);
      expect(result.completeness, 0.82);
      expect(result.confidence, 0.7);
      expect(result.updatedAt, DateTime.utc(2026, 11, 30, 10));
      final d = result.deviations.single;
      expect(d.condition, OperatingCondition.cruise);
      expect(d.ambient, AmbientBand.hot);
      expect(d.severity, 'medium');
      expect(d.deviationPct, 8.6);
      expect(d.confidence, 0.65);
      expect(result.recommendations, ['فحص منظم الحرارة', 'فحص المروحة']);
      expect(result.repairComparison!.items.single.changePct, -81);
      expect(result.repairComparison!.items.single.condition,
          OperatingCondition.idle);
    });

    test('keeps missing or invalid numbers null instead of inventing them', () {
      final result = BaselineComparison.fromJson(<String, dynamic>{
        'status': 'insufficient_data',
        'completeness': 72, // خارج 0..1 → null (لا تحويل تخميني من %)
        'confidence': null,
        'updatedAt': 'not a date',
        'deviations': [
          {'sensorKey': 'battery_v', 'severity': 'catastrophic'},
          {'condition': 'idle'}, // بلا sensorKey → يُتخطى
          'garbage',
          {
            'sensorKey': 'stft_pct',
            'condition': 'aircon_on',
            'referenceMean': 'NaN',
            'currentMean': '3.5',
            'confidence': 1.4,
          },
        ],
        'recommendations': 'not a list',
      })!;
      expect(result.isInsufficientData, isTrue);
      expect(result.completeness, isNull);
      expect(result.confidence, isNull);
      expect(result.updatedAt, isNull);
      expect(result.baselineVersion, isNull);
      expect(result.vehicleId, isNull);
      expect(result.recommendations, isEmpty);
      expect(result.repairComparison, isNull);
      expect(result.deviations, hasLength(2));

      final battery = result.deviations[0];
      expect(battery.severity, isNull);
      expect(battery.referenceMean, isNull);
      expect(battery.currentMean, isNull);
      expect(battery.deviationPct, isNull);
      expect(battery.confidence, isNull);
      expect(battery.condition, isNull);

      final stft = result.deviations[1];
      expect(stft.condition, isNull);
      expect(stft.conditionName, 'aircon_on');
      expect(stft.conditionLabel, 'aircon_on');
      expect(stft.referenceMean, isNull);
      expect(stft.currentMean, 3.5);
      expect(stft.confidence, isNull);
    });

    test('accepts an empty object and non-map input', () {
      final empty = BaselineComparison.fromJson(<String, dynamic>{})!;
      expect(empty.status, isNull);
      expect(empty.statusLabel, isNotEmpty);
      expect(empty.deviations, isEmpty);
      expect(BaselineComparison.fromJson(null), isNull);
      expect(BaselineComparison.fromJson(<dynamic>[]), isNull);
      expect(BaselineComparison.fromJson('x'), isNull);
    });

    test('unwraps the backend envelope and accepts snake_case keys', () {
      final result = BaselineComparison.fromJson(<String, dynamic>{
        'status': 'success',
        'data': {
          'vehicle_id': 'veh_1',
          'baseline_version': 4,
          'status': 'Establishing',
          'completeness': '0.5',
          'updated_at': '2026-11-01T00:00:00.000Z',
          'deviations': [
            {
              'sensor_key': 'rpm',
              'condition': 'idle',
              'reference_mean': 750,
              'current_mean': 820,
              'deviation_pct': 9.3,
            },
          ],
        },
      })!;
      expect(result.vehicleId, 'veh_1');
      expect(result.baselineVersion, '4');
      expect(result.status, 'establishing');
      expect(result.completeness, 0.5);
      expect(result.deviations.single.referenceMean, 750);
      expect(result.deviations.single.deviationPct, 9.3);
    });

    test('toJson → fromJson round-trip', () {
      const original = BaselineComparison(
        vehicleId: 'v',
        baselineVersion: '2',
        status: 'established',
        completeness: 1,
        confidence: 0.4,
        deviations: [
          BaselineDeviation(
            sensorKey: 'coolant_c',
            condition: OperatingCondition.idle,
            referenceMean: 90,
            currentMean: 95,
            deviationPct: 5.5,
            severity: 'low',
          ),
        ],
        recommendations: ['x'],
      );
      final restored = BaselineComparison.fromJson(original.toJson())!;
      expect(restored.toJson(), original.toJson());
    });
  });

  group('SensorConditionStats.fromJson', () {
    test('rejects inconsistent records instead of guessing', () {
      expect(SensorConditionStats.fromJson(null), isNull);
      expect(
          SensorConditionStats.fromJson(<String, dynamic>{
            'sensorKey': 'coolant_c',
            'condition': 'idle',
            'count': 5,
            'mean': null,
            'm2': 1,
          }),
          isNull);
      expect(
          SensorConditionStats.fromJson(<String, dynamic>{
            'sensorKey': 'coolant_c',
            'condition': 'not_a_condition',
            'count': 0,
          }),
          isNull);
      expect(
          SensorConditionStats.fromJson(<String, dynamic>{
            'sensorKey': 'coolant_c',
            'condition': 'idle',
            'count': -1,
          }),
          isNull);
      final empty = SensorConditionStats.fromJson(<String, dynamic>{
        'sensorKey': 'coolant_c',
        'condition': 'idle',
        'count': 0,
      })!;
      expect(empty.ambient, AmbientBand.unknown);
      expect(empty.min, isNull);
      expect(empty.toJson()['mean'], isNull);
    });
  });

  test('local status labels say they are local collection status', () {
    for (final status in BaselineLocalStatus.values) {
      expect(status.label, contains('الجمع المحلي'));
    }
  });
}
