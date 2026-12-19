import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/services/local_alert_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _vehicle = 'vehicle:1';

void main() {
  final t0 = DateTime.utc(2026, 12, 1, 10);
  late int tick;

  LiveSample sample(Map<String, num> values, {Duration? at}) {
    final time =
        at == null ? t0.add(Duration(seconds: 2 * tick++)) : t0.add(at);
    return LiveSample(at: time, values: values);
  }

  setUp(() => tick = 0);

  group('LiveAlertEvaluator — consecutive samples', () {
    test('one or two hot readings never alert; the third does', () {
      final evaluator = LiveAlertEvaluator();
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 118})), isEmpty);
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 119})), isEmpty);
      final third = evaluator.evaluate(_vehicle, sample({'coolant_c': 120}));
      expect(third, hasLength(1));
      expect(third.single.type, VehicleNotificationType.highCoolantTemp);
      expect(third.single.dedupeKey, 'sensor:coolant_high');
      expect(third.single.origin, NotificationOrigin.local);
      expect(third.single.vehicleId, _vehicle);
      expect(third.single.link?.kind, NotificationLinkKind.sensor);
      expect(third.single.link?.ref, 'coolant_c');
      // حد عام، لا "نطاق طبيعي" خاص بالمركبة.
      expect(third.single.body, contains(AlertThresholds.genericNotice));
    });

    test('a normal reading in between resets the streak', () {
      final evaluator = LiveAlertEvaluator();
      evaluator.evaluate(_vehicle, sample({'coolant_c': 118}));
      evaluator.evaluate(_vehicle, sample({'coolant_c': 118}));
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 95})), isEmpty);
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 118})), isEmpty);
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 118})), isEmpty);
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 118})),
          hasLength(1));
    });

    test('a sample without the value (failed read) resets the streak', () {
      final evaluator = LiveAlertEvaluator();
      evaluator.evaluate(_vehicle, sample({'coolant_c': 118}));
      evaluator.evaluate(_vehicle, sample({'coolant_c': 118}));
      expect(evaluator.evaluate(_vehicle, sample({'rpm': 800})), isEmpty);
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 118})), isEmpty);
    });

    test('a long gap between samples resets the streak', () {
      final evaluator = LiveAlertEvaluator();
      evaluator.evaluate(
          _vehicle, sample({'coolant_c': 118}, at: Duration.zero));
      evaluator.evaluate(
          _vehicle, sample({'coolant_c': 118}, at: const Duration(seconds: 2)));
      expect(
        evaluator.evaluate(_vehicle,
            sample({'coolant_c': 118}, at: const Duration(minutes: 5))),
        isEmpty,
      );
    });

    test('streaks are tracked per vehicle', () {
      final evaluator = LiveAlertEvaluator();
      evaluator.evaluate('a', sample({'coolant_c': 118}));
      evaluator.evaluate('a', sample({'coolant_c': 118}));
      expect(evaluator.evaluate('b', sample({'coolant_c': 118})), isEmpty);
      expect(evaluator.evaluate('a', sample({'coolant_c': 118})), hasLength(1));
    });

    test('consecutiveSamplesRequired is configurable', () {
      final evaluator = LiveAlertEvaluator(
        thresholds: const AlertThresholds(consecutiveSamplesRequired: 1),
      );
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 113})),
          hasLength(1));
    });

    test('keeps emitting while the condition persists (center dedupes)', () {
      final evaluator = LiveAlertEvaluator();
      for (var i = 0; i < 2; i++) {
        evaluator.evaluate(_vehicle, sample({'coolant_c': 118}));
      }
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 118})),
          hasLength(1));
      expect(evaluator.evaluate(_vehicle, sample({'coolant_c': 118})),
          hasLength(1));
    });
  });

  group('LiveAlertEvaluator — rpm gating of voltage rules', () {
    List<VehicleNotification> run(Map<String, num> values) {
      final evaluator = LiveAlertEvaluator();
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 3; i++) {
        last = evaluator.evaluate(_vehicle, sample(values));
      }
      return last;
    }

    test('low resting voltage alerts only when rpm is 0 or absent', () {
      final off = run({'battery_v': 11.5, 'rpm': 0});
      expect(
          off.map((n) => n.type), [VehicleNotificationType.lowBatteryVoltage]);
      expect(off.single.body, contains('المحرك متوقف'));

      final noRpm = run({'battery_v': 11.5});
      expect(noRpm.map((n) => n.type),
          [VehicleNotificationType.lowBatteryVoltage]);
      expect(noRpm.single.body, contains('غير متاحة'));

      // أثناء الدوران لا تُعدّ قاعدة السكون — بل قاعدة الشحن.
      final running = run({'battery_v': 11.5, 'rpm': 800});
      expect(running.map((n) => n.type),
          [VehicleNotificationType.chargingSystemSuspected]);
    });

    test('charging-low needs rpm >= 600', () {
      expect(run({'battery_v': 12.6, 'rpm': 750}).map((n) => n.type),
          [VehicleNotificationType.chargingSystemSuspected]);
      expect(run({'battery_v': 12.6, 'rpm': 599}), isEmpty);
      expect(run({'battery_v': 12.6}), isEmpty);
      expect(run({'battery_v': 13.8, 'rpm': 750}), isEmpty);
    });

    test('high voltage needs rpm >= 600', () {
      final running = run({'battery_v': 15.6, 'rpm': 900});
      expect(running.map((n) => n.type),
          [VehicleNotificationType.highBatteryVoltage]);
      expect(running.single.dedupeKey, 'sensor:voltage_high');
      expect(run({'battery_v': 15.6, 'rpm': 0}), isEmpty);
      expect(run({'battery_v': 15.6}), isEmpty);
      expect(run({'battery_v': 15.2, 'rpm': 900}), isEmpty);
    });

    test('an rpm change mid-streak resets the gated rule', () {
      final evaluator = LiveAlertEvaluator();
      evaluator.evaluate(_vehicle, sample({'battery_v': 12.5, 'rpm': 800}));
      evaluator.evaluate(_vehicle, sample({'battery_v': 12.5, 'rpm': 800}));
      expect(
        evaluator.evaluate(_vehicle, sample({'battery_v': 12.5, 'rpm': 0})),
        isEmpty,
      );
      expect(
        evaluator.evaluate(_vehicle, sample({'battery_v': 12.5, 'rpm': 800})),
        isEmpty,
      );
    });
  });

  group('LiveAlertEvaluator — voltage source wording', () {
    List<VehicleNotification> run(LiveAlertEvaluator e, Map<String, num> v) {
      List<VehicleNotification> last = const [];
      for (var i = 0; i < 3; i++) {
        last = e.evaluate(_vehicle, sample(v));
      }
      return last;
    }

    test('battery_v is described as measured by the adapter', () {
      final out = run(LiveAlertEvaluator(), {'battery_v': 11.4, 'rpm': 0});
      final body = out.single.body;
      expect(body, contains('المحوّل'));
      expect(body, contains('battery_v'));
      expect(body, isNot(contains('control_voltage_v')));
      expect(out.single.link?.ref, 'battery_v');
    });

    test('control_voltage_v is described as ECU-reported, not identical', () {
      final out =
          run(LiveAlertEvaluator(), {'control_voltage_v': 11.4, 'rpm': 0});
      final body = out.single.body;
      expect(body, contains('ECU'));
      expect(body, contains('control_voltage_v'));
      expect(body, contains('ليس قياساً مباشراً'));
      expect(body, isNot(contains('battery_v)')));
      expect(out.single.link?.ref, 'control_voltage_v');
    });

    test('battery_v wins when both are present', () {
      final out = run(LiveAlertEvaluator(),
          {'battery_v': 11.4, 'control_voltage_v': 12.6, 'rpm': 0});
      expect(out.single.body, contains('battery_v'));
      expect(out.single.body, contains('11.4'));
    });

    test('switching voltage source resets the streak', () {
      final evaluator = LiveAlertEvaluator();
      evaluator.evaluate(_vehicle, sample({'battery_v': 11.4, 'rpm': 0}));
      evaluator.evaluate(_vehicle, sample({'battery_v': 11.4, 'rpm': 0}));
      expect(
        evaluator.evaluate(
            _vehicle, sample({'control_voltage_v': 11.4, 'rpm': 0})),
        isEmpty,
      );
    });
  });

  group('LocalAlertRules — events', () {
    final rules = LocalAlertRules(clock: () => t0);

    test('DTC scan: new, recurring and critical with stable keys', () {
      final out = rules.evaluateDtcScan(
        vehicleId: _vehicle,
        sessionId: 's1',
        newCodes: ['p0301', 'P0420'],
        recurringCodes: ['P0171'],
        criticalCodes: ['P0420'],
        descriptions: {'P0301': 'اشتعال خاطئ في الأسطوانة 1'},
      );
      final byKey = {for (final n in out) n.dedupeKey: n};
      expect(byKey.keys.toSet(), {
        'fault:new:P0301',
        'fault:recurring:P0171',
        'fault:critical:P0420',
      });
      expect(byKey['fault:critical:P0420']!.severity,
          NotificationSeverity.critical);
      expect(byKey['fault:critical:P0420']!.type,
          VehicleNotificationType.criticalFault);
      expect(byKey['fault:new:P0301']!.body, contains('اشتعال خاطئ'));
      expect(byKey['fault:recurring:P0171']!.type,
          VehicleNotificationType.recurringFault);
      expect(
          byKey['fault:new:P0301']!.link,
          const NotificationLink(
              kind: NotificationLinkKind.fault, ref: 'P0301'));
      expect(out.every((n) => n.origin == NotificationOrigin.local), isTrue);
    });

    test('DTC scan with no codes produces nothing', () {
      expect(
        rules.evaluateDtcScan(vehicleId: _vehicle, sessionId: 's2'),
        isEmpty,
      );
    });

    test('maintenance follows the planner flags (dueSoonSummary shape)', () {
      final out = rules.evaluateMaintenance(vehicleId: _vehicle, items: [
        (
          itemId: 'oil',
          title: 'تغيير الزيت',
          overdue: true,
          remainingKm: -300,
          remainingDays: null,
        ),
        (
          itemId: 'tires',
          title: 'تدوير الإطارات',
          overdue: false,
          remainingKm: 1500,
          remainingDays: null,
        ),
        // مستحق الآن وفق المخطط (ليس متأخراً) رغم أن المتبقي سالب.
        (
          itemId: 'filter',
          title: 'فلتر الهواء',
          overdue: false,
          remainingKm: null,
          remainingDays: -2,
        ),
      ]);
      expect(out.map((n) => n.dedupeKey).toList(), [
        'maint:oil:overdue',
        'maint:tires:upcoming',
        'maint:filter:due_now',
      ]);
      expect(out[0].type, VehicleNotificationType.maintenanceOverdue);
      expect(out[0].body, contains('300'));
      expect(out[1].type, VehicleNotificationType.maintenanceUpcoming);
      expect(out[1].severity, NotificationSeverity.low);
      expect(out[2].type, VehicleNotificationType.maintenanceUpcoming);
      expect(out[2].severity, NotificationSeverity.medium);
      expect(out.every((n) => n.link?.kind == NotificationLinkKind.maintenance),
          isTrue);
    });

    test('optional windows filter unfiltered items', () {
      final out = rules.evaluateMaintenance(
        vehicleId: _vehicle,
        upcomingKm: 1000,
        upcomingDays: 14,
        items: [
          (
            itemId: 'brakes',
            title: 'فحص الفرامل',
            overdue: false,
            remainingKm: 8000,
            remainingDays: 120,
          ),
          (
            itemId: 'tires',
            title: 'تدوير الإطارات',
            overdue: false,
            remainingKm: 500,
            remainingDays: null,
          ),
        ],
      );
      expect(out.map((n) => n.dedupeKey), ['maint:tires:upcoming']);
    });

    test('only unexpected device disconnects alert', () {
      expect(rules.deviceDisconnected(_vehicle, 'OBDII', unexpected: false),
          isNull);
      final n = rules.deviceDisconnected(null, 'OBDII', unexpected: true)!;
      expect(n.type, VehicleNotificationType.deviceDisconnected);
      expect(n.vehicleId, isNull);
      expect(n.dedupeKey, 'device:disconnected');
      expect(n.body, contains('OBDII'));
    });

    test('vehicle communication lost carries the real detail', () {
      final n = rules.vehicleCommunicationLost(_vehicle, 'NO DATA ×3');
      expect(n.type, VehicleNotificationType.vehicleCommunicationLost);
      expect(n.body, contains('NO DATA ×3'));
      expect(n.dedupeKey, 'comm:lost');
    });

    test('health score drop is backend-origin and respects minDrop', () {
      expect(rules.healthScoreDropped(_vehicle, 80, 75), isNull);
      final n = rules.healthScoreDropped(_vehicle, 80, 62)!;
      expect(n.origin, NotificationOrigin.backend);
      expect(n.type.detection, NotificationOrigin.backend);
      expect(n.severity, NotificationSeverity.medium);
      expect(rules.healthScoreDropped(_vehicle, 90, 60)!.severity,
          NotificationSeverity.high);
    });

    test('baseline deviation is backend-origin', () {
      final n = rules.baselineDeviation(_vehicle, 'coolant_c',
          'حرارة سائل التبريد', 14.26, NotificationSeverity.medium);
      expect(n.origin, NotificationOrigin.backend);
      expect(n.dedupeKey, 'baseline:coolant_c');
      expect(n.body, contains('14.3'));
      expect(n.link?.kind, NotificationLinkKind.baseline);
    });
  });

  group('VehicleNotificationType', () {
    test('detection: only score, baseline and fleet trips need the backend', () {
      final backend = VehicleNotificationType.values
          .where((t) => t.detection == NotificationOrigin.backend)
          .toSet();
      expect(backend, {
        VehicleNotificationType.healthScoreDropped,
        VehicleNotificationType.baselineDeviation,
        VehicleNotificationType.tripCompleted,
      });
      for (final type in VehicleNotificationType.values) {
        expect(type.label, isNotEmpty);
      }
    });
  });
}
