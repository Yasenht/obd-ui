import '../models/trip.dart';
import '../models/vehicle_catalog_data.dart' show VehicleFuelType;

/// مصدر قيمة الوقود.
enum TripFuelProvenance {
  /// محسوبة من معدل الوقود الذي أبلغت به المركبة (PID 015E).
  calculated,

  /// تقدير من تدفق الهواء (MAF).
  estimated,
  unavailable,
}

enum TripFuelReliability { good, low, none }

enum TripFuelUnavailableReason {
  /// المركبة لا تُبلغ عن معدل الوقود ولا تدفق الهواء.
  noSensor,

  /// تقدير MAF يفترض بنزيناً، ولا يصلح لهذا الوقود.
  fuelTypeNotSuitable,
}

class TripFuelConsumption {
  const TripFuelConsumption({
    required this.provenance,
    this.liters,
    this.litersPer100Km,
    this.reliability = TripFuelReliability.none,
    this.reason,
  });

  final TripFuelProvenance provenance;
  final double? liters;
  final double? litersPer100Km;
  final TripFuelReliability reliability;
  final TripFuelUnavailableReason? reason;
}

/// استهلاك الوقود في رحلة، من قيم سجّلها `TripRecorder` فعلاً.
///
/// فرق نسبة الخزان لا يُحوَّل إلى لترات: سعة الخزان غير معروفة للتطبيق،
/// والقراءة تتأثر بالميلان والحركة والتزوّد بالوقود.
class TripFuelConsumptionCalculator {
  const TripFuelConsumptionCalculator({
    this.minDistanceKm = 1,
    this.goodCoverage = 0.9,
    this.maxCoverageMismatch = 0.15,
  });

  /// أقل مسافة لمعدل لكل 100 كم (الأقصر يعطي أرقاماً مضللة).
  final double minDistanceKm;
  final double goodCoverage;

  /// أقصى فرق بين تغطية الوقود وتغطية المسافة لقسمة أحدهما على الآخر.
  final double maxCoverageMismatch;

  TripFuelConsumption calculate(TripSummary trip) {
    final measured = trip.fuelUsedL;
    if (measured != null) {
      return TripFuelConsumption(
        provenance: TripFuelProvenance.calculated,
        liters: measured,
        litersPer100Km: _per100(trip, measured),
        reliability: (trip.fuelCoverageRatio ?? 0) >= goodCoverage
            ? TripFuelReliability.good
            : TripFuelReliability.low,
      );
    }
    final estimate = trip.fuelEstimateL;
    if (estimate == null) {
      return const TripFuelConsumption(
        provenance: TripFuelProvenance.unavailable,
        reason: TripFuelUnavailableReason.noSensor,
      );
    }
    if (!_suitsMaf(trip.fuelType)) {
      return const TripFuelConsumption(
        provenance: TripFuelProvenance.unavailable,
        reason: TripFuelUnavailableReason.fuelTypeNotSuitable,
      );
    }
    return TripFuelConsumption(
      provenance: TripFuelProvenance.estimated,
      liters: estimate,
      litersPer100Km: _per100(trip, estimate),
      reliability: TripFuelReliability.low,
    );
  }

  /// نسبة هواء/وقود ثابتة تصلح لمحركات البنزين فقط (الديزل خليطه متغيّر).
  static bool _suitsMaf(String? fuelType) =>
      switch (fuelType == null ? null : VehicleFuelType.fromCode(fuelType)) {
        null ||
        VehicleFuelType.petrol ||
        VehicleFuelType.hybrid ||
        VehicleFuelType.mildHybrid ||
        VehicleFuelType.plugInHybrid =>
          true,
        _ => false,
      };

  double? _per100(TripSummary trip, double liters) {
    // وقود الفترات المقطوعة غير معروف، فلا تُقسم عليه مسافتها المقدَّرة.
    final km = trip.measuredDistanceKm;
    final coverage = trip.fuelCoverageRatio;
    if (km == null || km < minDistanceKm || coverage == null) return null;
    if ((coverage - trip.distanceCoverageRatio).abs() > maxCoverageMismatch) {
      return null;
    }
    return liters / km * 100;
  }
}
