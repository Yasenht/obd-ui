/// الخريطة الصحية ثلاثية الأبعاد: تجمع بيانات التشخيص والصيانة والقراءات
/// **الموجودة فعلاً** حسب نظام السيارة.
///
/// لا ترسل أي طلب OBD ولا طلب خادم، ولا تستنتج عطل قطعة: الكود يشير إلى
/// نظام، لا إلى قطعة تالفة. ما لم يُفحص يُعرض «غير متاح» لا «سليم».
library;

import '../controllers/app_controller.dart';
import '../models/diagnostic_scan.dart';
import '../models/fault_insight.dart';
import '../models/live_value.dart';
import '../models/maintenance_plan.dart';
import '../models/vehicle_health.dart';
import 'dtc_classifier.dart';

enum GarageSystem {
  engine('engine', 'المحرك', 'Engine'),
  cooling('cooling', 'التبريد', 'Cooling'),
  battery('battery', 'البطارية والشحن', 'Battery and charging'),
  brakes('brakes', 'الفرامل والثبات', 'Brakes and stability'),
  transmission('transmission', 'ناقل الحركة', 'Transmission'),
  fuel('fuel', 'الوقود', 'Fuel'),
  exhaust('exhaust', 'العادم والانبعاثات', 'Exhaust and emissions');

  const GarageSystem(this.hotspot, this.labelAr, this.labelEn);

  /// اسم العقدة في النموذج بعد `hotspot_`.
  final String hotspot;
  final String labelAr;
  final String labelEn;
}

/// زمن الكود بالنسبة لآخر فحص.
enum GarageFaultPhase { current, pending, resolved, historical }

class GarageFault {
  const GarageFault({
    required this.code,
    required this.phase,
    this.ecuId = '',
    this.description,
    this.summary,
    this.severity,
    this.seenAt,
  });

  final String code;
  final GarageFaultPhase phase;
  final String ecuId;
  final String? description;

  /// ملخص التحليل الموجود أصلاً (لا يُطلب تحليل جديد هنا).
  final String? summary;
  final String? severity;
  final DateTime? seenAt;
}

/// حالة نظام، من الأهم إلى الأقل.
enum GarageSystemState {
  fault,
  pending,

  /// لا عطل حالي، لكن فيه صيانة متأخرة أو مستحقة.
  maintenance,

  /// لا أكواد في آخر فحص. ليست شهادة سلامة.
  clear,

  /// آخر فحص قديم: لا يُبنى عليه حكم.
  outdated,
  unavailable,
}

class GarageSystemHealth {
  const GarageSystemHealth({
    required this.system,
    required this.state,
    this.faults = const [],
    this.maintenance = const [],
    this.live,
    this.scannedAt,
  });

  final GarageSystem system;
  final GarageSystemState state;
  final List<GarageFault> faults;
  final List<MaintenanceDueStatus> maintenance;
  final LiveValue? live;
  final DateTime? scannedAt;

  Iterable<GarageFault> get active => faults.where((fault) =>
      fault.phase == GarageFaultPhase.current ||
      fault.phase == GarageFaultPhase.pending);
}

final RegExp _fuelPattern =
    RegExp(r'^P(008[789]|009[0-4]|017|018|019|023|044|045|046|217|219)');
final RegExp _batteryPattern = RegExp(r'^P(056|062[0-2]|0A)');

/// نظام الكود على السيارة. القاعدة العامة من [dtcSystemFor]، مع فصل الوقود
/// والشحن لأن لهما مكاناً مستقلاً على المجسّم. null = لا مكان له (شبكة،
/// هيكل): يبقى في شاشة الأعطال.
GarageSystem? garageSystemForDtc(String code) {
  final value = code.trim().toUpperCase();
  if (_fuelPattern.hasMatch(value)) return GarageSystem.fuel;
  if (_batteryPattern.hasMatch(value)) return GarageSystem.battery;
  return switch (dtcSystemFor(value)) {
    HealthSystem.engine => GarageSystem.engine,
    HealthSystem.cooling => GarageSystem.cooling,
    HealthSystem.transmission => GarageSystem.transmission,
    HealthSystem.emissions => GarageSystem.exhaust,
    HealthSystem.brakes => GarageSystem.brakes,
    HealthSystem.battery => GarageSystem.battery,
    HealthSystem.electrical ||
    HealthSystem.sensors ||
    HealthSystem.body =>
      null,
  };
}

const Map<MaintenanceCategory, GarageSystem> _maintenanceSystems = {
  MaintenanceCategory.engineOil: GarageSystem.engine,
  MaintenanceCategory.oilFilter: GarageSystem.engine,
  MaintenanceCategory.airFilter: GarageSystem.engine,
  MaintenanceCategory.sparkPlugs: GarageSystem.engine,
  MaintenanceCategory.belts: GarageSystem.engine,
  MaintenanceCategory.coolant: GarageSystem.cooling,
  MaintenanceCategory.battery: GarageSystem.battery,
  MaintenanceCategory.brakeFluid: GarageSystem.brakes,
  MaintenanceCategory.brakeService: GarageSystem.brakes,
  MaintenanceCategory.transmissionFluid: GarageSystem.transmission,
  MaintenanceCategory.fuelFilter: GarageSystem.fuel,
};

/// أنظمة تغطيها أكواد P القياسية في أي فحص. الفرامل وناقل الحركة والشحن لا
/// يُحكم عليها إلا إذا ذكرها الفحص الشامل صراحة.
const Set<GarageSystem> _coveredByObd = {
  GarageSystem.engine,
  GarageSystem.cooling,
  GarageSystem.fuel,
  GarageSystem.exhaust,
};

const Map<VehicleSystemId, GarageSystem> _scanSystems = {
  VehicleSystemId.engine: GarageSystem.engine,
  VehicleSystemId.cooling: GarageSystem.cooling,
  VehicleSystemId.electrical: GarageSystem.battery,
  VehicleSystemId.abs: GarageSystem.brakes,
  VehicleSystemId.transmission: GarageSystem.transmission,
  VehicleSystemId.fuel: GarageSystem.fuel,
  VehicleSystemId.emissions: GarageSystem.exhaust,
};

abstract final class GarageHealthMap {
  /// بعدها يُعرض الفحص «قديماً».
  static const Duration freshFor = Duration(days: 14);

  /// كود اختفى خلال هذه المدة يُعرض «اختفى مؤخراً».
  static const Duration recentlyResolved = Duration(days: 30);

  static const Map<GarageSystem, String> _liveKeys = {
    GarageSystem.engine: HealthSensorKeys.rpm,
    GarageSystem.cooling: HealthSensorKeys.coolant,
    GarageSystem.battery: HealthSensorKeys.battery,
    GarageSystem.fuel: HealthSensorKeys.fuelLevel,
  };

  static List<GarageSystemHealth> of(AppController app, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final faults = _faults(app, clock);
    final scannedAt = [
      app.lastScanCompletedAt,
      app.lastDtcScanTime,
      for (final scan in app.healthScans) scan.completedAt ?? scan.startedAt,
    ]
        .nonNulls
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final outdated =
        scannedAt != null && clock.difference(scannedAt) > freshFor;
    final scanned = <GarageSystem, SystemScanState>{
      for (final item in app.lastScanResult?.systems ?? const [])
        if (_scanSystems[item.system] case final system?) system: item.state,
    };
    final center = app.maintenanceCenter;
    final vehicle = app.vehicleDetails?.id.trim();
    final statuses = vehicle != null && center.vehicleId == 'vehicle:$vehicle'
        ? center.statuses
        : const <MaintenanceDueStatus>[];

    return [
      for (final system in GarageSystem.values)
        () {
          final own = faults[system] ?? const <GarageFault>[];
          final due = [
            for (final status in statuses)
              if (_maintenanceSystems[status.item.category] == system) status,
          ];
          bool has(GarageFaultPhase phase) =>
              own.any((fault) => fault.phase == phase);
          final state = has(GarageFaultPhase.current)
              ? GarageSystemState.fault
              : has(GarageFaultPhase.pending)
                  ? GarageSystemState.pending
                  : due.any((s) =>
                          s.state == MaintenanceDueState.overdue ||
                          s.state == MaintenanceDueState.dueNow)
                      ? GarageSystemState.maintenance
                      : _quiet(system, scanned[system], scannedAt, outdated);
          return GarageSystemHealth(
            system: system,
            state: state,
            faults: own,
            maintenance: due,
            live: _liveKeys[system] == null
                ? null
                : app.liveValue(_liveKeys[system]!),
            scannedAt: scannedAt,
          );
        }(),
    ];
  }

  /// حالة نظام بلا أكواد: هل فُحص فعلاً؟
  static GarageSystemState _quiet(GarageSystem system, SystemScanState? scan,
      DateTime? scannedAt, bool outdated) {
    if (scannedAt == null) return GarageSystemState.unavailable;
    final checked = switch (scan) {
      SystemScanState.noFaults => true,
      null => _coveredByObd.contains(system),
      _ => false,
    };
    if (!checked) return GarageSystemState.unavailable;
    return outdated ? GarageSystemState.outdated : GarageSystemState.clear;
  }

  static Map<GarageSystem, List<GarageFault>> _faults(
      AppController app, DateTime now) {
    final result = <GarageSystem, List<GarageFault>>{};
    final seen = <String>{};
    final analysis = app.dtcAnalysis;

    void add(String code, GarageFaultPhase phase,
        {String ecuId = '', String? description, DateTime? at}) {
      final system = garageSystemForDtc(code);
      if (system == null || !seen.add(code.toUpperCase())) return;
      final known = analysis?.faultForCode(code);
      (result[system] ??= []).add(GarageFault(
        code: code.toUpperCase(),
        phase: phase,
        ecuId: ecuId,
        description: _text(known?.title) ?? _text(description),
        summary: _text(known?.summary) ?? _text(known?.description),
        severity: _text(known?.severity),
        seenAt: at,
      ));
    }

    // الجلسة الحالية أولاً، ثم سجل المركبة.
    for (final FaultObservation item in app.faultObservations) {
      final states = item.states;
      add(
        item.code,
        states.isNotEmpty && states.every((s) => s == DtcState.pending)
            ? GarageFaultPhase.pending
            : GarageFaultPhase.current,
        ecuId: item.ecuId,
        at: app.lastScanCompletedAt,
      );
    }
    for (final record in app.healthDtcRecords) {
      final gone = record.lastNotReportedAt ?? record.manuallyClearedAt;
      final phase = record.activeInLatestScan
          ? switch (record.status) {
              DtcState.pending => GarageFaultPhase.pending,
              DtcState.historical => GarageFaultPhase.historical,
              _ => GarageFaultPhase.current,
            }
          : gone != null && now.difference(gone) <= recentlyResolved
              ? GarageFaultPhase.resolved
              : GarageFaultPhase.historical;
      add(record.code, phase,
          description: record.description, at: record.lastSeenAt);
    }
    for (final list in result.values) {
      list.sort((a, b) => a.phase.index.compareTo(b.phase.index));
    }
    return result;
  }

  static String? _text(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
