import 'dart:math' as math;

import '../models/odometer.dart';
import '../models/odometer_ledger.dart';

/// حكم على قراءة وصلت تلقائياً (من المركبة أو الخادم).
enum OdometerReadingDecision { accept, duplicate, conflict, invalid }

/// قواعد العداد — منطق صِرف بلا تخزين ولا ساعة.
///
/// العداد = آخر قراءة مؤكدة + مسافات الرحلات التي لم تشملها. لأنه يُحسب من
/// المدخلات كل مرة (ولا يُزاد تراكمياً)، فمعالجة الرحلة نفسها مرتين، أو
/// وصولها متأخرة أو خارج الترتيب، تعطي النتيجة نفسها.
class OdometerConflictResolver {
  const OdometerConflictResolver({
    this.toleranceKm = 1,
    this.downwardConfirmKm = 10,
    this.ecuCoverage = const Duration(minutes: 2),
  });

  /// فرق يُعد تقريباً لا تعارضاً.
  final double toleranceKm;

  /// تصحيح يدوي يُنقص العداد بأكثر من هذا يحتاج تأكيد المستخدم.
  final double downwardConfirmKm;

  /// قراءة ECU أثناء رحلة تنتهي خلال هذه المدة تشمل الرحلة كلها.
  final Duration ecuCoverage;

  /// القراءة التي يُبنى عليها العداد: الأحدث من ECU أو المستخدم. [history]
  /// مرتب زمنياً (الأحدث أخيراً). التقدير لا يكون مرجعاً ما دامت قراءة مؤكدة.
  OdometerReading? referenceOf(List<OdometerReading> history) {
    for (final reading in history.reversed) {
      if (!reading.isEstimated) return reading;
    }
    for (final reading in history.reversed) {
      if (!reading.isTripAccumulated) return reading;
    }
    return null;
  }

  /// ما تضيفه كل رحلة إلى [reference] (كم). رحلة شملتها القراءة لا تُذكر.
  ///
  /// الفترة المغطاة تبدأ من وقت القراءة وتمتد مع كل رحلة، فالرحلة نفسها
  /// مسجّلة من جهازين (معرّفان مختلفان ووقت متداخل) تُحسب مرة واحدة.
  Map<String, double> contributions(
    OdometerReading reference,
    Iterable<AppliedTrip> trips,
  ) {
    final sorted = trips.where((trip) => !trip.removed).toList()
      ..sort(compareTrips);
    final result = <String, double>{};
    var coveredUntil = reference.recordedAt;
    for (final trip in sorted) {
      final km = _uncoveredKm(trip, reference, coveredUntil);
      if (km > 0) result[trip.id] = km;
      if (trip.endedAt.isAfter(coveredUntil)) coveredUntil = trip.endedAt;
    }
    return result;
  }

  static int compareTrips(AppliedTrip a, AppliedTrip b) {
    final byStart = a.startedAt.compareTo(b.startedAt);
    return byStart != 0 ? byStart : a.id.compareTo(b.id);
  }

  double _uncoveredKm(
    AppliedTrip trip,
    OdometerReading reference,
    DateTime coveredUntil,
  ) {
    if (!trip.endedAt.isAfter(coveredUntil)) return 0;
    if (!trip.startedAt.isBefore(coveredUntil)) return trip.km;
    final at = reference.recordedAt;
    final duringTrip = trip.startedAt.isBefore(at);
    if (duringTrip &&
        reference.source == OdometerSource.ecu &&
        trip.endedAt.difference(at) <= ecuCoverage) {
      return 0;
    }
    // المسافة المسجّلة لحظة القراءة معروفة: تُطرح بدقة.
    final offset = trip.referenceOffsetKm;
    if (duringTrip &&
        offset != null &&
        trip.referenceOffsetAt?.isAtSameMomentAs(at) == true &&
        coveredUntil.isAtSameMomentAs(at)) {
      return math.max(0, trip.km - offset);
    }
    final total = trip.endedAt.difference(trip.startedAt).inMilliseconds;
    final rest = trip.endedAt.difference(coveredUntil).inMilliseconds;
    return total <= 0 ? 0 : trip.km * rest / total;
  }

  bool isPlausible(double km) => km.isFinite && km >= 0 && km <= kMaxOdometerKm;

  /// قراءة تلقائية من المركبة: لا تُنقص العداد المؤكد دون قرار المستخدم،
  /// حتى لو كانت أحدث (قد تكون قراءة خاطئة أو لوحة مستبدلة).
  OdometerReadingDecision automaticReading(
    OdometerReading reading, {
    OdometerReading? reference,
  }) {
    if (!isPlausible(reading.km)) return OdometerReadingDecision.invalid;
    if (reference != null && reading.km < reference.km - toleranceKm) {
      return OdometerReadingDecision.conflict;
    }
    return OdometerReadingDecision.accept;
  }

  /// قراءة من الخادم (جهاز آخر): تُقبل إن وافقت القراءات المؤكدة قبلها
  /// وبعدها؛ التاريخ الأحدث وحده لا يكفي.
  ({OdometerReadingDecision decision, OdometerReading? against}) remoteReading(
    OdometerReading reading,
    List<OdometerReading> history, {
    required DateTime now,
  }) {
    if (!isPlausible(reading.km) ||
        reading.isEstimated ||
        reading.recordedAt.isAfter(now.add(const Duration(minutes: 5)))) {
      return (decision: OdometerReadingDecision.invalid, against: null);
    }
    OdometerReading? before;
    OdometerReading? after;
    for (final local in history) {
      if (local.isEstimated) continue;
      if (local.sameAs(reading)) {
        return (decision: OdometerReadingDecision.duplicate, against: local);
      }
      if (!local.recordedAt.isAfter(reading.recordedAt)) {
        before = local;
      } else {
        after ??= local;
      }
    }
    if (before != null && reading.km < before.km - toleranceKm) {
      return (decision: OdometerReadingDecision.conflict, against: before);
    }
    if (after != null && reading.km > after.km + toleranceKm) {
      return (decision: OdometerReadingDecision.conflict, against: after);
    }
    return (decision: OdometerReadingDecision.accept, against: null);
  }

  /// هل يُنقص الإدخال اليدوي العداد بما يستوجب التأكيد وذكر السبب؟
  bool needsDownwardConfirmation(double? currentKm, double newKm) =>
      currentKm != null && newKm < currentKm - downwardConfirmKm;
}
