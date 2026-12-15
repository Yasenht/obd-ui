import '../models/odometer_ledger.dart';
import '../models/trip.dart';

/// سبب عدم احتساب رحلة في العداد.
enum TripOdometerRejection {
  notFinished,
  noVehicle,
  insufficientData,
  noDistance,
  implausible,
}

/// يحوّل رحلة منتهية إلى مسافة صالحة للعداد، أو يرفضها بسبب صريح.
///
/// المسافة من [TripSummary.distanceKm] كما حسبها `TripRecorder` (تكامل
/// السرعة على الفترات المرصودة) — لا حساب ثانٍ هنا ولا تقريب.
class TripOdometerUpdateHandler {
  const TripOdometerUpdateHandler({
    this.maxAverageKph = 250,
    this.maxTripKm = 3000,
    this.clockSkew = const Duration(minutes: 10),
  });

  final double maxAverageKph;
  final double maxTripKm;
  final Duration clockSkew;

  ({AppliedTrip? trip, TripOdometerRejection? rejection}) evaluate(
    TripSummary trip, {
    required DateTime now,
  }) {
    final endedAt = trip.endedAt;
    if (endedAt == null) return _reject(TripOdometerRejection.notFinished);
    if (!trip.vehicleId.startsWith('vehicle:')) {
      return _reject(TripOdometerRejection.noVehicle);
    }
    if (trip.completeness == TripCompleteness.insufficient) {
      return _reject(TripOdometerRejection.insufficientData);
    }
    return _build(
      id: trip.id,
      km: trip.distanceKm,
      startedAt: trip.startedAt,
      endedAt: endedAt,
      partial: trip.hasMissingData,
      now: now,
    );
  }

  /// رحلة من `GET health/vehicles/{v}/trips` (صيغة الإرسال نفسها).
  AppliedTrip? fromBackend(
    Map<String, dynamic> raw, {
    required String vehicleId,
    required DateTime now,
  }) {
    final id = raw['trip_id'];
    final start = DateTime.tryParse('${raw['started_at']}');
    final duration = raw['duration_s'];
    // بلا `ended_at` يستعمل الخادم `started_at + duration_s`.
    final end = DateTime.tryParse('${raw['ended_at']}') ??
        (start != null && duration is num && duration.isFinite && duration > 0
            ? start.add(Duration(milliseconds: (duration * 1000).round()))
            : null);
    final distance = raw['distance'];
    final km = distance is Map ? distance['km'] : null;
    final completeness = raw['completeness'];
    final reasons = raw['completeness_reasons'];
    if (id is! String || id.isEmpty || raw['vehicle_id'] != vehicleId) {
      return null;
    }
    if (start == null || end == null || km is! num) return null;
    if (completeness != TripCompleteness.complete.name &&
        completeness != TripCompleteness.partial.name) {
      return null;
    }
    return _build(
      id: id,
      km: km.toDouble(),
      startedAt: start.toUtc(),
      endedAt: end.toUtc(),
      partial: completeness == TripCompleteness.partial.name ||
          (reasons is List && reasons.isNotEmpty),
      fromBackend: true,
      now: now,
    ).trip;
  }

  ({AppliedTrip? trip, TripOdometerRejection? rejection}) _build({
    required String id,
    required double? km,
    required DateTime startedAt,
    required DateTime endedAt,
    required bool partial,
    required DateTime now,
    bool fromBackend = false,
  }) {
    if (km == null || !km.isFinite || km <= 0) {
      return _reject(TripOdometerRejection.noDistance);
    }
    final hours = endedAt.difference(startedAt).inMilliseconds /
        Duration.millisecondsPerHour;
    if (hours <= 0 ||
        km > maxTripKm ||
        km / hours > maxAverageKph ||
        endedAt.isAfter(now.add(clockSkew))) {
      return _reject(TripOdometerRejection.implausible);
    }
    return (
      trip: AppliedTrip(
        id: id,
        km: km,
        startedAt: startedAt,
        endedAt: endedAt,
        partial: partial,
        fromBackend: fromBackend,
      ),
      rejection: null,
    );
  }

  static ({AppliedTrip? trip, TripOdometerRejection? rejection}) _reject(
          TripOdometerRejection reason) =>
      (trip: null, rejection: reason);
}
