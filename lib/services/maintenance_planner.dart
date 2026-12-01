/// حساب استحقاق بنود الصيانة — منطق نقي وحتمي.
///
/// لا يقرأ هذا الملف الساعة ولا التخزين: يُمرَّر `now` وقراءة العداد
/// الحالية صراحةً. أي قيمة لا يمكن حسابها من بيانات فعلية تبقى null
/// مع سبب عربي، ولا تُخترع أرقام بديلة.
library;

import 'dart:math' as math;

import '../models/maintenance_plan.dart';
import '../models/odometer.dart';

/// ملخص خفيف لنظام الإشعارات (البنود القريبة/المستحقة/المتأخرة).
typedef MaintenanceDueSummary = ({
  String itemId,
  String title,
  bool overdue,
  double? remainingKm,
  int? remainingDays,
});

/// يضيف أشهراً تقويمية إلى تاريخ، مع قصّ اليوم إلى آخر الشهر عند الحاجة
/// (31 يناير + شهر = 28/29 فبراير). النتيجة تاريخ تقويمي UTC.
DateTime addCalendarMonths(DateTime date, int months) {
  final base = maintenanceCalendarDate(date);
  final total = base.year * 12 + (base.month - 1) + months;
  final year = total ~/ 12;
  final month = total % 12 + 1;
  final lastDay = DateTime.utc(year, month + 1, 0).day;
  return DateTime.utc(year, month, math.min(base.day, lastDay));
}

/// ملخص البنود التي تحتاج انتباهاً (قريبة/مستحقة/متأخرة) والمفعّلة فقط،
/// مرتبة من الأكثر إلحاحاً.
List<MaintenanceDueSummary> dueSoonSummary(
  Iterable<MaintenanceDueStatus> statuses,
) {
  final relevant = statuses
      .where((status) => status.item.enabled && status.state.needsAttention)
      .toList()
    ..sort(MaintenancePlanner.compareStatuses);
  return [
    for (final status in relevant)
      (
        itemId: status.item.id,
        title: status.item.title,
        overdue: status.state == MaintenanceDueState.overdue,
        remainingKm: status.remainingKm,
        remainingDays: status.remainingDays,
      ),
  ];
}

class MaintenancePlanner {
  const MaintenancePlanner({
    this.upcomingMinKm = 500,
    this.upcomingKmFraction = 0.10,
    this.upcomingDays = 14,
    this.dueNowKmFraction = 0.02,
    this.dueNowDays = 3,
    this.minAverageSpanDays = 7,
    this.staleOdometerDays = 30,
    this.maxEstimateDays = 3650,
  });

  /// "يقترب موعده" عندما المتبقي ≤ max([upcomingMinKm], [upcomingKmFraction] × الفترة).
  final double upcomingMinKm;
  final double upcomingKmFraction;

  /// "يقترب موعده" عندما المتبقي ≤ [upcomingDays] يوماً.
  final int upcomingDays;

  /// "مستحق الآن" عندما المتبقي ≤ 0 وأكبر من −[dueNowKmFraction] × الفترة.
  final double dueNowKmFraction;

  /// "مستحق الآن" عندما المتبقي ≤ 0 يوم وأكبر من −[dueNowDays].
  final int dueNowDays;

  /// أقل مدى زمني بين أول وآخر قراءة لحساب متوسط المسافة اليومية.
  final int minAverageSpanDays;

  /// عمر قراءة العداد الذي يُضاف بعده تنبيه بأن المتبقي قد يكون أقل.
  final int staleOdometerDays;

  /// لا يُعرض تاريخ تقديري أبعد من هذا (المتوسط شبه صفري).
  final int maxEstimateDays;

  // ------------------------------------------------------------------
  // متوسط المسافة اليومية
  // ------------------------------------------------------------------

  /// متوسط المسافة اليومية (كم/يوم) من سجل قراءات فعلي.
  ///
  /// يتطلب قراءتين على الأقل يفصل بينهما [minAverageSpanDays] يوماً
  /// أو أكثر. القراءات المتناقصة تُهمل (لا يرجع العداد للخلف)، والقراءات
  /// التقديرية تُستبعد افتراضياً حتى لا يُبنى تقدير على تقدير.
  /// يعيد null عند عدم كفاية البيانات — لا تخمين.
  double? averageDailyKm(
    Iterable<OdometerReading> history, {
    bool includeEstimated = false,
  }) {
    final sorted = history
        .where((reading) =>
            reading.km.isFinite &&
            reading.km >= 0 &&
            (includeEstimated || !reading.isEstimated))
        .toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    final kept = <OdometerReading>[];
    for (final reading in sorted) {
      if (kept.isEmpty || reading.km >= kept.last.km) kept.add(reading);
    }
    if (kept.length < 2) return null;
    final spanSeconds =
        kept.last.recordedAt.difference(kept.first.recordedAt).inSeconds;
    final spanDays = spanSeconds / Duration.secondsPerDay;
    if (spanDays < minAverageSpanDays) return null;
    return (kept.last.km - kept.first.km) / spanDays;
  }

  // ------------------------------------------------------------------
  // حالة البند
  // ------------------------------------------------------------------

  MaintenanceDueState _distanceState(double remaining, double interval) {
    final band = math.max(upcomingMinKm, interval * upcomingKmFraction);
    if (remaining > band) return MaintenanceDueState.ok;
    if (remaining > 0) return MaintenanceDueState.upcoming;
    if (remaining > -interval * dueNowKmFraction) {
      return MaintenanceDueState.dueNow;
    }
    return MaintenanceDueState.overdue;
  }

  MaintenanceDueState _timeState(int remainingDays) {
    if (remainingDays > upcomingDays) return MaintenanceDueState.ok;
    if (remainingDays > 0) return MaintenanceDueState.upcoming;
    if (remainingDays > -dueNowDays) return MaintenanceDueState.dueNow;
    return MaintenanceDueState.overdue;
  }

  static DateTime _sameZone(DateTime value, DateTime reference) =>
      reference.isUtc ? value.toUtc() : value.toLocal();

  static int _daysBetween(DateTime from, DateTime to) =>
      maintenanceCalendarDate(to)
          .difference(maintenanceCalendarDate(from))
          .inDays;

  /// يحسب حالة بند واحد.
  ///
  /// - المسافة: تحتاج عداد آخر صيانة + الفترة بالكيلومتر + قراءة حالية.
  /// - الزمن: تحتاج تاريخ آخر صيانة + الفترة بالأشهر (أشهر تقويمية).
  /// - عند توفر الاثنين تُعتمد الحالة الأقرب للاستحقاق.
  /// - [averageDailyKm] (إن وُجد) يُستخدم فقط لتاريخ تقديري.
  MaintenanceDueStatus evaluate(
    MaintenancePlanItem item, {
    required DateTime now,
    OdometerReading? currentOdometer,
    double? averageDailyKm,
  }) {
    final reasons = <String>[];
    final today = maintenanceCalendarDate(now);

    if (!item.hasInterval) {
      reasons.add('لم تُحدَّد فترة صيانة بالمسافة ولا بالأشهر.');
    }

    // ---- أساس المسافة ----
    double? nextDueKm;
    double? remainingKm;
    double? kmProgress;
    double? kmFraction;
    MaintenanceDueState? kmState;
    DateTime? estimatedDueDate;
    final intervalKm = item.intervalKm;
    final lastKm = item.lastServiceKm;
    if (intervalKm != null && intervalKm > 0) {
      if (lastKm == null) {
        reasons.add('عداد آخر صيانة غير مسجّل — لا يمكن حساب الاستحقاق '
            'بالمسافة.');
      } else {
        nextDueKm = lastKm + intervalKm;
        final current = currentOdometer;
        if (current == null) {
          reasons.add('لا توجد قراءة عداد حالية — الاستحقاق عند '
              '${formatMaintenanceKm(nextDueKm)} كم لكن المسافة المتبقية '
              'غير معروفة.');
        } else if (current.km < lastKm) {
          reasons.add('قراءة العداد الحالية '
              '(${formatMaintenanceKm(current.km)} كم) أقل من عداد آخر '
              'صيانة (${formatMaintenanceKm(lastKm)} كم) — راجع القيم.');
        } else {
          remainingKm = nextDueKm - current.km;
          kmProgress = ((current.km - lastKm) / intervalKm).clamp(0.0, 1.0);
          kmFraction = remainingKm / intervalKm;
          kmState = _distanceState(remainingKm, intervalKm);
          if (current.isEstimated) {
            reasons.add('المسافة المتبقية محسوبة من قراءة عداد تقديرية '
                'وليست من العداد مباشرة.');
          }
          final ageDays = now.difference(current.recordedAt).inDays;
          if (ageDays > staleOdometerDays) {
            reasons.add('آخر قراءة للعداد منذ $ageDays يوماً — المسافة '
                'المتبقية الفعلية قد تكون أقل.');
          }
          final average = averageDailyKm;
          if (remainingKm > 0 && average != null && average > 0) {
            final days = (remainingKm / average).ceil();
            if (days <= maxEstimateDays) {
              final base =
                  maintenanceCalendarDate(_sameZone(current.recordedAt, now));
              estimatedDueDate =
                  DateTime.utc(base.year, base.month, base.day + days);
            }
          }
        }
      }
    }

    // ---- أساس الزمن ----
    DateTime? nextDueDate;
    int? remainingDays;
    double? timeProgress;
    double? timeFraction;
    MaintenanceDueState? timeState;
    final intervalMonths = item.intervalMonths;
    final lastAt = item.lastServiceAt;
    if (intervalMonths != null && intervalMonths > 0) {
      if (lastAt == null) {
        reasons.add('تاريخ آخر صيانة غير مسجّل — لا يمكن حساب الاستحقاق '
            'بالزمن.');
      } else {
        final lastDate = maintenanceCalendarDate(lastAt);
        if (lastDate.isAfter(today)) {
          reasons.add('تاريخ آخر صيانة في المستقبل — راجع التاريخ.');
        } else {
          nextDueDate = addCalendarMonths(lastDate, intervalMonths);
          final totalDays = _daysBetween(lastDate, nextDueDate);
          final elapsed = _daysBetween(lastDate, today);
          remainingDays = _daysBetween(today, nextDueDate);
          if (totalDays > 0) {
            timeProgress = (elapsed / totalDays).clamp(0.0, 1.0);
            timeFraction = remainingDays / totalDays;
          }
          timeState = _timeState(remainingDays);
        }
      }
    }

    // ---- الأقرب للاستحقاق ----
    MaintenanceDueBasis? basis;
    if (kmState != null && timeState != null) {
      if (kmState.severity != timeState.severity) {
        basis = kmState.severity > timeState.severity
            ? MaintenanceDueBasis.distance
            : MaintenanceDueBasis.time;
      } else {
        basis =
            (kmFraction ?? double.infinity) <= (timeFraction ?? double.infinity)
                ? MaintenanceDueBasis.distance
                : MaintenanceDueBasis.time;
      }
    } else if (kmState != null) {
      basis = MaintenanceDueBasis.distance;
    } else if (timeState != null) {
      basis = MaintenanceDueBasis.time;
    }

    final state = switch (basis) {
      MaintenanceDueBasis.distance => kmState!,
      MaintenanceDueBasis.time => timeState!,
      null => MaintenanceDueState.unknown,
    };

    return MaintenanceDueStatus(
      item: item,
      state: state,
      basis: basis,
      nextDueKm: nextDueKm,
      remainingKm: remainingKm,
      nextDueDate: nextDueDate,
      remainingDays: remainingDays,
      progress: switch (basis) {
        MaintenanceDueBasis.distance => kmProgress,
        MaintenanceDueBasis.time => timeProgress,
        null => null,
      },
      remainingFraction: switch (basis) {
        MaintenanceDueBasis.distance => kmFraction,
        MaintenanceDueBasis.time => timeFraction,
        null => null,
      },
      estimatedDueDate: estimatedDueDate,
      reasons: List<String>.unmodifiable(reasons),
    );
  }

  /// يحسب كل البنود ويرتّبها: متأخر، مستحق الآن، يقترب، ضمن الفترة،
  /// ثم غير المعروف.
  List<MaintenanceDueStatus> evaluateAll(
    Iterable<MaintenancePlanItem> items, {
    required DateTime now,
    OdometerReading? currentOdometer,
    double? averageDailyKm,
  }) {
    final statuses = [
      for (final item in items)
        evaluate(
          item,
          now: now,
          currentOdometer: currentOdometer,
          averageDailyKm: averageDailyKm,
        ),
    ]..sort(compareStatuses);
    return statuses;
  }

  /// ترتيب حسب الحالة ثم الأقل نسبة متبقية ثم العنوان.
  static int compareStatuses(MaintenanceDueStatus a, MaintenanceDueStatus b) {
    final byState = a.state.sortOrder.compareTo(b.state.sortOrder);
    if (byState != 0) return byState;
    final fa = a.remainingFraction ?? double.infinity;
    final fb = b.remainingFraction ?? double.infinity;
    final byFraction = fa.compareTo(fb);
    if (byFraction != 0) return byFraction;
    return a.item.title.compareTo(b.item.title);
  }
}
