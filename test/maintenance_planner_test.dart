import 'package:drive_scope/models/maintenance_plan.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/services/maintenance_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const planner = MaintenancePlanner();
  final now = DateTime.utc(2026, 12, 1, 10);

  MaintenancePlanItem oil({
    double? intervalKm = 5000,
    int? intervalMonths,
    double? lastKm = 100000,
    DateTime? lastAt,
    bool enabled = true,
    String id = 'oil',
    MaintenanceCategory category = MaintenanceCategory.engineOil,
  }) {
    return MaintenancePlanItem(
      id: id,
      vehicleId: 'vehicle:42',
      category: category,
      intervalKm: intervalKm,
      intervalMonths: intervalMonths,
      lastServiceKm: lastKm,
      lastServiceAt: lastAt,
      enabled: enabled,
    );
  }

  OdometerReading odo(
    double km, {
    DateTime? at,
    OdometerSource source = OdometerSource.ecu,
  }) =>
      OdometerReading(km: km, source: source, recordedAt: at ?? now);

  group('الاستحقاق بالمسافة', () {
    test('مثال المواصفة: 100,000 + 5,000 = 105,000؛ الحالي 103,500', () {
      final status = planner.evaluate(
        oil(),
        now: now,
        currentOdometer: odo(103500),
      );
      expect(status.nextDueKm, 105000);
      expect(status.remainingKm, 1500);
      expect(status.progress, closeTo(0.7, 1e-9));
      expect(status.state, MaintenanceDueState.ok);
      expect(status.basis, MaintenanceDueBasis.distance);
      expect(status.reasons, isEmpty);
    });

    test('يقترب موعده عند المتبقي ≤ max(500, 10%)', () {
      final status =
          planner.evaluate(oil(), now: now, currentOdometer: odo(104600));
      expect(status.remainingKm, 400);
      expect(status.state, MaintenanceDueState.upcoming);

      // فترة كبيرة: الهامش 10% = 6,000 كم.
      final big = planner.evaluate(
        oil(intervalKm: 60000, lastKm: 0),
        now: now,
        currentOdometer: odo(54500),
      );
      expect(big.remainingKm, 5500);
      expect(big.state, MaintenanceDueState.upcoming);
    });

    test('مستحق الآن ضمن هامش صغير، ومتأخر بعده', () {
      expect(
        planner.evaluate(oil(), now: now, currentOdometer: odo(105000)).state,
        MaintenanceDueState.dueNow,
      );
      expect(
        planner.evaluate(oil(), now: now, currentOdometer: odo(105050)).state,
        MaintenanceDueState.dueNow,
      );
      final overdue =
          planner.evaluate(oil(), now: now, currentOdometer: odo(105300));
      expect(overdue.state, MaintenanceDueState.overdue);
      expect(overdue.remainingKm, -300);
      expect(overdue.progress, 1.0);
    });

    test('بدون قراءة عداد: الاستحقاق معروف والمتبقي غير معروف', () {
      final status = planner.evaluate(oil(), now: now);
      expect(status.state, MaintenanceDueState.unknown);
      expect(status.nextDueKm, 105000);
      expect(status.remainingKm, isNull);
      expect(status.progress, isNull);
      expect(status.reasons, isNotEmpty);
    });

    test('قراءة حالية أقل من عداد آخر صيانة ⇒ غير معروف مع سبب', () {
      final status =
          planner.evaluate(oil(), now: now, currentOdometer: odo(90000));
      expect(status.state, MaintenanceDueState.unknown);
      expect(status.remainingKm, isNull);
      expect(status.reasons.single, contains('أقل من عداد آخر صيانة'));
    });

    test('قراءة تقديرية أو قديمة تُذكر في الأسباب', () {
      final status = planner.evaluate(
        oil(),
        now: now,
        currentOdometer: odo(
          103500,
          at: now.subtract(const Duration(days: 45)),
          source: OdometerSource.estimated,
        ),
      );
      expect(status.state, MaintenanceDueState.ok);
      expect(status.reasons, hasLength(2));
    });
  });

  group('الاستحقاق بالزمن', () {
    test('إضافة أشهر تقويمية مع قصّ نهاية الشهر', () {
      expect(addCalendarMonths(DateTime.utc(2026, 1, 31), 1),
          DateTime.utc(2026, 2, 28));
      expect(addCalendarMonths(DateTime.utc(2028, 1, 31), 1),
          DateTime.utc(2028, 2, 29));
      expect(addCalendarMonths(DateTime.utc(2026, 11, 15), 3),
          DateTime.utc(2027, 2, 15));
      expect(addCalendarMonths(DateTime.utc(2026, 6, 1, 18, 30), 6),
          DateTime.utc(2026, 12, 1));
    });

    MaintenanceDueStatus timeOnly(DateTime lastAt, {int months = 6}) =>
        planner.evaluate(
          oil(
              intervalKm: null,
              lastKm: null,
              intervalMonths: months,
              lastAt: lastAt),
          now: now,
        );

    test('الحالة حسب الأيام المتبقية', () {
      // الاستحقاق = lastAt + 6 أشهر؛ اليوم 2026-12-01.
      final ok = timeOnly(DateTime.utc(2026, 6, 21)); // 2026-12-21
      expect(ok.nextDueDate, DateTime.utc(2026, 12, 21));
      expect(ok.remainingDays, 20);
      expect(ok.state, MaintenanceDueState.ok);
      expect(ok.basis, MaintenanceDueBasis.time);

      final upcoming = timeOnly(DateTime.utc(2026, 6, 11));
      expect(upcoming.remainingDays, 10);
      expect(upcoming.state, MaintenanceDueState.upcoming);

      final today = timeOnly(DateTime.utc(2026, 6, 1));
      expect(today.remainingDays, 0);
      expect(today.state, MaintenanceDueState.dueNow);
      expect(today.progress, 1.0);

      final twoLate = timeOnly(DateTime.utc(2026, 5, 29));
      expect(twoLate.remainingDays, -2);
      expect(twoLate.state, MaintenanceDueState.dueNow);

      final late = timeOnly(DateTime.utc(2026, 5, 28));
      expect(late.remainingDays, -3);
      expect(late.state, MaintenanceDueState.overdue);
    });

    test('التقدم الزمني نسبة الأيام المنقضية', () {
      // 2026-09-01 + 6 أشهر = 2027-03-01 (181 يوماً)، انقضى 91 يوماً.
      final status = timeOnly(DateTime.utc(2026, 9, 1));
      expect(status.progress, closeTo(91 / 181, 1e-9));
    });

    test('تاريخ آخر صيانة في المستقبل ⇒ غير معروف', () {
      final status = timeOnly(DateTime.utc(2027, 1, 1));
      expect(status.state, MaintenanceDueState.unknown);
      expect(status.nextDueDate, isNull);
      expect(status.reasons, isNotEmpty);
    });
  });

  group('الدمج وعدم كفاية البيانات', () {
    test('يُعتمد الأساس الأقرب للاستحقاق', () {
      // المسافة ضمن الفترة، لكن الزمن متأخر.
      final status = planner.evaluate(
        oil(intervalMonths: 6, lastAt: DateTime.utc(2026, 4, 1)),
        now: now,
        currentOdometer: odo(101000),
      );
      expect(status.state, MaintenanceDueState.overdue);
      expect(status.basis, MaintenanceDueBasis.time);
      expect(status.remainingKm, 4000);
      expect(status.remainingDays, lessThan(0));

      // كلاهما ضمن الفترة: الأقل نسبة متبقية يحكم.
      final both = planner.evaluate(
        oil(intervalMonths: 12, lastAt: DateTime.utc(2026, 11, 1)),
        now: now,
        currentOdometer: odo(103500),
      );
      expect(both.state, MaintenanceDueState.ok);
      expect(both.basis, MaintenanceDueBasis.distance);
      expect(both.progress, closeTo(0.7, 1e-9));
    });

    test('لا مسافة ولا زمن قابلين للحساب ⇒ غير معروف مع أسباب', () {
      final status = planner.evaluate(
        oil(lastKm: null, intervalMonths: 6),
        now: now,
        currentOdometer: odo(103500),
      );
      expect(status.state, MaintenanceDueState.unknown);
      expect(status.nextDueKm, isNull);
      expect(status.nextDueDate, isNull);
      expect(status.progress, isNull);
      expect(status.reasons, hasLength(2));

      final noInterval = planner.evaluate(
        oil(intervalKm: null),
        now: now,
        currentOdometer: odo(103500),
      );
      expect(noInterval.state, MaintenanceDueState.unknown);
      expect(noInterval.reasons, isNotEmpty);
    });

    test('الترتيب: متأخر، مستحق، يقترب، ضمن الفترة، غير معروف', () {
      final statuses = planner.evaluateAll(
        [
          oil(id: 'unknown', lastKm: null),
          oil(id: 'ok', lastKm: 100000),
          oil(id: 'overdue', lastKm: 95000),
          oil(id: 'upcoming', lastKm: 99000),
          oil(id: 'due', lastKm: 98500),
        ],
        now: now,
        currentOdometer: odo(103500),
      );
      expect(statuses.map((s) => s.item.id).toList(),
          ['overdue', 'due', 'upcoming', 'ok', 'unknown']);
    });
  });

  group('متوسط المسافة اليومية', () {
    test('يحتاج قراءتين على الأقل تغطيان 7 أيام', () {
      expect(planner.averageDailyKm(const []), isNull);
      expect(planner.averageDailyKm([odo(1000)]), isNull);
      expect(
        planner.averageDailyKm([
          odo(1000, at: now.subtract(const Duration(days: 6))),
          odo(1300),
        ]),
        isNull,
      );
      expect(
        planner.averageDailyKm([
          odo(1000, at: now.subtract(const Duration(days: 10))),
          odo(1500),
        ]),
        closeTo(50, 1e-9),
      );
    });

    test('يتجاهل القراءات المتناقصة والتقديرية', () {
      final average = planner.averageDailyKm([
        odo(10000, at: now.subtract(const Duration(days: 20))),
        odo(9000, at: now.subtract(const Duration(days: 15))),
        odo(99999,
            at: now.subtract(const Duration(days: 12)),
            source: OdometerSource.estimated),
        odo(11000, at: now),
      ]);
      expect(average, closeTo(50, 1e-9));
    });

    test('التاريخ التقديري من المتوسط الفعلي فقط', () {
      final status = planner.evaluate(
        oil(),
        now: now,
        currentOdometer: odo(103500),
        averageDailyKm: 50,
      );
      // 1,500 كم ÷ 50 كم/يوم = 30 يوماً من تاريخ القراءة.
      expect(status.estimatedDueDate, DateTime.utc(2026, 12, 31));

      final noAverage =
          planner.evaluate(oil(), now: now, currentOdometer: odo(103500));
      expect(noAverage.estimatedDueDate, isNull);

      final overdue = planner.evaluate(
        oil(),
        now: now,
        currentOdometer: odo(106000),
        averageDailyKm: 50,
      );
      expect(overdue.estimatedDueDate, isNull);
    });
  });

  test('ملخص الإشعارات يغطي القريب والمستحق والمتأخر فقط', () {
    final statuses = planner.evaluateAll(
      [
        oil(id: 'ok'),
        oil(id: 'overdue', lastKm: 95000),
        oil(id: 'upcoming', lastKm: 99000),
        oil(id: 'due', lastKm: 98500),
        oil(id: 'unknown', lastKm: null),
        oil(id: 'disabled', lastKm: 90000, enabled: false),
      ],
      now: now,
      currentOdometer: odo(103500),
    );
    final summary = dueSoonSummary(statuses);
    expect(
        summary.map((s) => s.itemId).toList(), ['overdue', 'due', 'upcoming']);
    expect(summary.first.overdue, isTrue);
    expect(summary.first.remainingKm, -3500);
    expect(summary.first.title, MaintenanceCategory.engineOil.label);
    expect(summary[1].overdue, isFalse);
    expect(summary[2].remainingKm, 500);
    expect(summary[2].remainingDays, isNull);
  });
}
