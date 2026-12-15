import '../models/odometer.dart';
import '../models/odometer_ledger.dart';

/// حكم على قراءة وصلت تلقائياً (من المركبة أو الخادم).
enum OdometerReadingDecision { accept, duplicate, conflict, invalid }

/// قواعد العداد — منطق صِرف بلا تخزين ولا ساعة، مطابق لحساب الخادم
/// (`GET health/vehicles/{v}/odometer`) حتى تتفق القيمتان:
///
/// 1. المرجع: القراءات المؤكدة (`ecu`، `manual`) بترتيب زمني؛ تصبح القراءة
///    مرجعاً إن لم تكن أقل من المرجع الحالي. التقدير لا يكون مرجعاً، والتاريخ
///    الأحدث وحده لا يكفي.
/// 2. قراءة أقل تصبح مرجعاً فقط إن كانت `manual` ولها سبب (`note`).
/// 3. رحلة بدأت قبل وقت المرجع تضيف 0 حتى لو انتهت بعده.
/// 4. رحلات متداخلة زمنياً (الرحلة نفسها من هاتفين) تُحسب مرة بأطول مسافة.
/// 5. الرحلة المحذوفة لا تضيف شيئاً.
///
/// لأن العداد يُحسب من المدخلات كل مرة (ولا يُزاد تراكمياً)، فمعالجة الرحلة
/// نفسها مرتين، أو وصولها متأخرة أو خارج الترتيب، تعطي النتيجة نفسها.
class OdometerConflictResolver {
  const OdometerConflictResolver({
    this.toleranceKm = 1,
  });

  /// فرق يُعد تقريباً لا تعارضاً.
  final double toleranceKm;

  /// هل تصبح [reading] مرجعاً رغم أنها أقل من المرجع الحالي (قاعدة 2)؟
  static bool isJustifiedDecrease(OdometerReading reading) =>
      reading.source == OdometerSource.manual && reading.note.trim().isNotEmpty;

  /// القراءة التي يُبنى عليها العداد (قاعدتا 1 و2). [history] بأي ترتيب.
  /// بلا قراءة مؤكدة: أحدث تقدير ليس ناتجاً عن الرحلات (القيمة المحلية).
  OdometerReading? referenceOf(List<OdometerReading> history) {
    final confirmed = history.where((r) => !r.isEstimated).toList();
    // ترتيب مستقر: القراءات المتساوية زمنياً تبقى بترتيب السجل.
    final ordered = <(int, OdometerReading)>[
      for (var i = 0; i < confirmed.length; i++) (i, confirmed[i]),
    ]..sort((a, b) {
        final byTime = a.$2.recordedAt.compareTo(b.$2.recordedAt);
        return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
      });
    OdometerReading? reference;
    for (final (_, reading) in ordered) {
      if (reference == null ||
          reading.km >= reference.km ||
          isJustifiedDecrease(reading)) {
        reference = reading;
      }
    }
    if (reference != null) return reference;
    for (final reading in history.reversed) {
      if (!reading.isTripAccumulated) return reading;
    }
    return null;
  }

  /// ما تضيفه كل رحلة إلى [reference] (كم). رحلة لا تضيف شيئاً لا تُذكر.
  ///
  /// الرحلة المحذوفة من السجل تبقى محسوبة: السيارة قطعت مسافتها فعلاً.
  Map<String, double> contributions(
    OdometerReading reference,
    Iterable<AppliedTrip> trips,
  ) {
    final eligible = trips
        .where((trip) => !trip.startedAt.isBefore(reference.recordedAt))
        .toList()
      ..sort(compareTrips);
    final result = <String, double>{};
    AppliedTrip? longest;
    DateTime? clusterEnd;
    void close() {
      final best = longest;
      if (best != null && best.km > 0) result[best.id] = best.km;
    }

    for (final trip in eligible) {
      final end = clusterEnd;
      if (end != null && trip.startedAt.isBefore(end)) {
        if (trip.km > longest!.km) longest = trip;
        if (trip.endedAt.isAfter(end)) clusterEnd = trip.endedAt;
        continue;
      }
      close();
      longest = trip;
      clusterEnd = trip.endedAt;
    }
    close();
    return result;
  }

  static int compareTrips(AppliedTrip a, AppliedTrip b) {
    final byStart = a.startedAt.compareTo(b.startedAt);
    return byStart != 0 ? byStart : a.id.compareTo(b.id);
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
    if (before != null &&
        reading.km < before.km - toleranceKm &&
        !isJustifiedDecrease(reading)) {
      return (decision: OdometerReadingDecision.conflict, against: before);
    }
    if (after != null && reading.km > after.km + toleranceKm) {
      return (decision: OdometerReadingDecision.conflict, against: after);
    }
    return (decision: OdometerReadingDecision.accept, against: null);
  }

  /// هل يُنقص الإدخال اليدوي العداد؟ أي نقص يحتاج تأكيداً وسبباً: الخادم لا
  /// يعتمد قراءة أقل إلا إن كانت يدوية ومعها سبب.
  bool needsDownwardConfirmation(double? currentKm, double newKm) =>
      currentKm != null && newKm < currentKm;
}
