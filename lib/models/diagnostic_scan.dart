/// نتائج الفحص الشامل للقراءة فقط (انظر DiagnosticScanService).
///
/// كل حقل يعكس ما ردّ به ECU/الجهاز فعلاً. الأنظمة غير المتاحة لا تُعرض
/// كسليمة أبداً — حالتها [SystemScanState.unsupported] أو
/// [SystemScanState.notScanned] أو [SystemScanState.communicationFailed].
library;

import 'odometer.dart';
import 'vehicle_health.dart';

enum ScanStepStatus { ok, empty, unsupported, failed, skipped }

extension ScanStepStatusX on ScanStepStatus {
  String get label {
    switch (this) {
      case ScanStepStatus.ok:
        return 'نجح';
      case ScanStepStatus.empty:
        return 'لا بيانات';
      case ScanStepStatus.unsupported:
        return 'غير مدعوم';
      case ScanStepStatus.failed:
        return 'فشل';
      case ScanStepStatus.skipped:
        return 'تم تخطيه';
    }
  }
}

class ScanStepResult {
  const ScanStepResult({
    required this.id,
    required this.label,
    required this.status,
    this.detail = '',
    this.command,
    this.raw,
    this.durationMs,
  });

  final String id;
  final String label;
  final ScanStepStatus status;
  final String detail;
  final String? command;
  final String? raw;
  final int? durationMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'label': label,
        'status': status.name,
        'detail': detail,
        if (command != null) 'command': command,
        if (raw != null) 'raw': raw,
        if (durationMs != null) 'durationMs': durationMs,
      };

  static ScanStepResult fromJson(Map<String, dynamic> json) => ScanStepResult(
        id: '${json['id'] ?? ''}',
        label: '${json['label'] ?? ''}',
        status: ScanStepStatus.values.firstWhere(
          (item) => item.name == json['status'],
          orElse: () => ScanStepStatus.failed,
        ),
        detail: '${json['detail'] ?? ''}',
        command: json['command']?.toString(),
        raw: json['raw']?.toString(),
        durationMs: json['durationMs'] is num
            ? (json['durationMs'] as num).toInt()
            : null,
      );
}

/// أنظمة المركبة كما تطلبها المواصفة (§4 و§16.7).
enum VehicleSystemId {
  engine,
  fuel,
  ignition,
  emissions,
  cooling,
  transmission,
  electrical,
  abs,
  srs,
  stability,
  steering,
  tpms,
  body,
  network,
  hybrid,
}

extension VehicleSystemIdX on VehicleSystemId {
  String get label {
    switch (this) {
      case VehicleSystemId.engine:
        return 'المحرك (ECM/PCM)';
      case VehicleSystemId.fuel:
        return 'نظام الوقود';
      case VehicleSystemId.ignition:
        return 'نظام الإشعال';
      case VehicleSystemId.emissions:
        return 'نظام الانبعاثات';
      case VehicleSystemId.cooling:
        return 'نظام التبريد';
      case VehicleSystemId.transmission:
        return 'ناقل الحركة (TCM)';
      case VehicleSystemId.electrical:
        return 'النظام الكهربائي والشحن';
      case VehicleSystemId.abs:
        return 'الفرامل المانعة للانغلاق (ABS)';
      case VehicleSystemId.srs:
        return 'الوسائد الهوائية (SRS)';
      case VehicleSystemId.stability:
        return 'الثبات والجر (ESP/ESC/TCS)';
      case VehicleSystemId.steering:
        return 'التوجيه الكهربائي (EPS)';
      case VehicleSystemId.tpms:
        return 'مراقبة ضغط الإطارات (TPMS)';
      case VehicleSystemId.body:
        return 'وحدة الهيكل (BCM)';
      case VehicleSystemId.network:
        return 'شبكة الاتصال (U-Codes)';
      case VehicleSystemId.hybrid:
        return 'الهجين/الكهربائي';
    }
  }

  HealthSystem get healthSystem {
    switch (this) {
      case VehicleSystemId.engine:
      case VehicleSystemId.fuel:
      case VehicleSystemId.ignition:
        return HealthSystem.engine;
      case VehicleSystemId.emissions:
        return HealthSystem.emissions;
      case VehicleSystemId.cooling:
        return HealthSystem.cooling;
      case VehicleSystemId.transmission:
        return HealthSystem.transmission;
      case VehicleSystemId.electrical:
      case VehicleSystemId.hybrid:
        return HealthSystem.electrical;
      case VehicleSystemId.abs:
      case VehicleSystemId.stability:
        return HealthSystem.brakes;
      case VehicleSystemId.srs:
      case VehicleSystemId.body:
      case VehicleSystemId.steering:
      case VehicleSystemId.tpms:
      case VehicleSystemId.network:
        return HealthSystem.body;
    }
  }
}

/// حالات العرض الست المطلوبة في §16.7.
enum SystemScanState {
  noFaults,
  faultDetected,
  inspectionRequired,
  unsupported,
  communicationFailed,
  notScanned,
}

extension SystemScanStateX on SystemScanState {
  String get label {
    switch (this) {
      case SystemScanState.noFaults:
        return 'لا أعطال مُبلَّغ عنها';
      case SystemScanState.faultDetected:
        return 'عطل مكتشف';
      case SystemScanState.inspectionRequired:
        return 'يتطلب فحصاً';
      case SystemScanState.unsupported:
        return 'غير مدعوم';
      case SystemScanState.communicationFailed:
        return 'فشل الاتصال';
      case SystemScanState.notScanned:
        return 'لم يُفحص';
    }
  }
}

class SystemScanStatus {
  const SystemScanStatus({
    required this.system,
    required this.state,
    this.codes = const <String>[],
    this.reason = '',
  });

  final VehicleSystemId system;
  final SystemScanState state;
  final List<String> codes;
  final String reason;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'system': system.name,
        'state': state.name,
        'codes': codes,
        'reason': reason,
      };

  static SystemScanStatus? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final system = VehicleSystemId.values
        .where((item) => item.name == raw['system'])
        .firstOrNull;
    final state = SystemScanState.values
        .where((item) => item.name == raw['state'])
        .firstOrNull;
    if (system == null || state == null) return null;
    return SystemScanStatus(
      system: system,
      state: state,
      codes: raw['codes'] is List
          ? (raw['codes'] as List).map((item) => '$item').toList()
          : const <String>[],
      reason: '${raw['reason'] ?? ''}',
    );
  }
}

class DiscoveredEcu {
  const DiscoveredEcu({
    required this.id,
    this.requestId,
    this.name,
    this.role = '',
    this.supportedPidCount = 0,
    this.respondedModes = const <String>{},
    this.udsResult,
    this.calibrationIds = const <String>[],
    this.cvns = const <String>[],
  });

  /// معرّف الرد (مثل 7E8).
  final String id;

  /// معرّف الطلب الفيزيائي (7E0) إن أمكن.
  final String? requestId;

  /// اسم ECU من Mode 09 PID 0A إن أبلغت به الوحدة.
  final String? name;
  final String role;
  final int supportedPidCount;
  final Set<String> respondedModes;

  /// ملخص محاولة UDS المحسّنة (إن جُرّبت).
  final String? udsResult;

  /// أرقام نسخة برنامج الوحدة (CAL-ID) وأرقام التحقق منها (CVN). لا تدخل في
  /// [toJson]: عقد الخادم لا يذكرها، وتبقى نصاً في خطوة `calibration`.
  final List<String> calibrationIds;
  final List<String> cvns;

  String get displayName => name ?? role;

  DiscoveredEcu copyWith({
    String? name,
    Set<String>? respondedModes,
    int? supportedPidCount,
    String? udsResult,
    List<String>? calibrationIds,
    List<String>? cvns,
  }) =>
      DiscoveredEcu(
        id: id,
        requestId: requestId,
        name: name ?? this.name,
        role: role,
        supportedPidCount: supportedPidCount ?? this.supportedPidCount,
        respondedModes: respondedModes ?? this.respondedModes,
        udsResult: udsResult ?? this.udsResult,
        calibrationIds: calibrationIds ?? this.calibrationIds,
        cvns: cvns ?? this.cvns,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        if (requestId != null) 'requestId': requestId,
        if (name != null) 'name': name,
        'role': role,
        'supportedPidCount': supportedPidCount,
        'respondedModes': respondedModes.toList()..sort(),
        if (udsResult != null) 'udsResult': udsResult,
      };
}

/// كود عطل كما أبلغ به ECU في هذا الفحص.
class ScannedDtc {
  const ScannedDtc({
    required this.code,
    required this.state,
    required this.sourceMode,
    this.ecuId = '',
    this.udsStatus,
    this.failureType,
    this.detail = '',
  });

  final String code;

  /// stored (Mode 03)، pending (07)، permanent (0A)، أو حالة UDS.
  final DtcState state;

  /// '03' | '07' | '0A' | 'UDS19'
  final String sourceMode;
  final String ecuId;
  final int? udsStatus;
  final int? failureType;
  final String detail;

  String get key => '$code|${state.name}|$ecuId';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'state': state.name,
        'sourceMode': sourceMode,
        'ecuId': ecuId,
        if (udsStatus != null) 'udsStatus': udsStatus,
        if (failureType != null) 'failureType': failureType,
        if (detail.isNotEmpty) 'detail': detail,
      };

  static ScannedDtc? fromJson(Object? raw) {
    if (raw is! Map || raw['code'] == null) return null;
    return ScannedDtc(
      code: '${raw['code']}'.toUpperCase(),
      state: DtcState.values.firstWhere(
        (item) => item.name == raw['state'],
        orElse: () => DtcState.unknown,
      ),
      sourceMode: '${raw['sourceMode'] ?? ''}',
      ecuId: '${raw['ecuId'] ?? ''}',
      udsStatus:
          raw['udsStatus'] is num ? (raw['udsStatus'] as num).toInt() : null,
      failureType: raw['failureType'] is num
          ? (raw['failureType'] as num).toInt()
          : null,
      detail: '${raw['detail'] ?? ''}',
    );
  }
}

class FreezeFrameValue {
  const FreezeFrameValue({
    required this.pid,
    required this.label,
    required this.value,
    required this.unit,
    this.key,
  });

  final int pid;
  final String label;
  final num value;
  final String unit;
  final String? key;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'pid': pid,
        'label': label,
        'value': value,
        'unit': unit,
        if (key != null) 'key': key,
      };

  static FreezeFrameValue? fromJson(Object? raw) {
    if (raw is! Map || raw['pid'] is! num || raw['value'] is! num) return null;
    return FreezeFrameValue(
      pid: (raw['pid'] as num).toInt(),
      label: '${raw['label'] ?? ''}',
      value: raw['value'] as num,
      unit: '${raw['unit'] ?? ''}',
      key: raw['key']?.toString(),
    );
  }
}

/// إطار تجميد حقيقي (Mode 02) مرتبط بالكود وECU اللذين سجّلاه.
class FreezeFrameRecord {
  const FreezeFrameRecord({
    required this.frame,
    this.ecuId = '',
    this.triggerDtc,
    this.values = const <FreezeFrameValue>[],
  });

  final int frame;
  final String ecuId;
  final String? triggerDtc;
  final List<FreezeFrameValue> values;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'frame': frame,
        'ecuId': ecuId,
        if (triggerDtc != null) 'triggerDtc': triggerDtc,
        'values': values.map((item) => item.toJson()).toList(),
      };

  static FreezeFrameRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return FreezeFrameRecord(
      frame: raw['frame'] is num ? (raw['frame'] as num).toInt() : 0,
      ecuId: '${raw['ecuId'] ?? ''}',
      triggerDtc: raw['triggerDtc']?.toString(),
      values: raw['values'] is List
          ? (raw['values'] as List)
              .map(FreezeFrameValue.fromJson)
              .whereType<FreezeFrameValue>()
              .toList()
          : const <FreezeFrameValue>[],
    );
  }
}

enum ScanCompleteness { complete, partial, failed }

extension ScanCompletenessX on ScanCompleteness {
  String get label {
    switch (this) {
      case ScanCompleteness.complete:
        return 'فحص مكتمل';
      case ScanCompleteness.partial:
        return 'فحص جزئي';
      case ScanCompleteness.failed:
        return 'فشل الفحص';
    }
  }
}

class ComprehensiveScanResult {
  const ComprehensiveScanResult({
    required this.startedAt,
    required this.completedAt,
    required this.completeness,
    required this.steps,
    required this.systems,
    required this.dtcs,
    required this.legacyFirmware,
    this.firmware = const <String, dynamic>{},
    this.protocol,
    this.vin,
    this.ecus = const <DiscoveredEcu>[],
    this.supportedPids = const <int>{},
    this.milOn,
    this.milDtcCount,
    this.readinessReported = false,
    this.readinessIncomplete = const <String>[],
    this.readinessComplete = const <String>[],
    this.freezeFrames = const <FreezeFrameRecord>[],
    this.monitorTests = const <Map<String, dynamic>>[],
    this.odometer,
    this.distanceSinceClearKm,
    this.minutesSinceClear,
    this.warmUpsSinceClear,
    this.distanceWithMilKm,
    this.liveSnapshot = const <String, num>{},
    this.adapterVoltage,
    this.enhancedAttempted = false,
    this.cancelled = false,
  });

  final DateTime startedAt;
  final DateTime completedAt;
  final ScanCompleteness completeness;
  final List<ScanStepResult> steps;
  final List<SystemScanStatus> systems;
  final List<ScannedDtc> dtcs;

  /// الفيرموير v1: لا أكواد معلّقة/دائمة ولا إطار تجميد حقيقي.
  final bool legacyFirmware;
  final Map<String, dynamic> firmware;
  final String? protocol;
  final String? vin;
  final List<DiscoveredEcu> ecus;
  final Set<int> supportedPids;
  final bool? milOn;
  final int? milDtcCount;
  final bool readinessReported;
  final List<String> readinessIncomplete;
  final List<String> readinessComplete;
  final List<FreezeFrameRecord> freezeFrames;
  final List<Map<String, dynamic>> monitorTests;
  final OdometerReading? odometer;
  final num? distanceSinceClearKm;
  final num? minutesSinceClear;
  final num? warmUpsSinceClear;
  final num? distanceWithMilKm;

  /// لقطة حساسات بمفاتيح [HealthSensorKeys]/pid_XX.
  final Map<String, num> liveSnapshot;

  /// جهد يقيسه جهاز Freematics نفسه (BATT) — ليس جهد ECU (0142).
  final double? adapterVoltage;
  final bool enhancedAttempted;
  final bool cancelled;

  /// حالات فشلت قراءة وضعها: خلوّ [dtcs] منها لا يعني زوالها.
  Set<DtcState> get unreadStates => <DtcState>{
        for (final step in steps)
          if (step.status == ScanStepStatus.failed)
            ...switch (step.id) {
              'dtc_stored' => const {DtcState.stored},
              'dtc_pending' => const {DtcState.pending},
              'dtc_permanent' => const {DtcState.permanent},
              _ => const <DtcState>{},
            },
      };

  /// قُرئت الأعطال فعلاً: ردت المركبة على طلب المخزّنة، ولم يتوقف الفحص قبل
  /// المعلّقة والدائمة. غير ذلك، خلوّ [dtcs] لا يعني خلوّ المركبة من الأعطال.
  bool get faultsRead {
    final stored = _statusOf('dtc_stored');
    return (stored == ScanStepStatus.ok || stored == ScanStepStatus.empty) &&
        _reachedLastFaultStep;
  }

  /// وحدة أرسلت أكوادها المخزّنة وأخرى لم تكمل: ما وصل عطل حقيقي يُعرض،
  /// لكن القراءة ليست كاملة ([faultsRead] = false).
  bool get faultsPartlyRead =>
      _statusOf('dtc_stored') == ScanStepStatus.failed &&
      storedCodes.isNotEmpty &&
      _reachedLastFaultStep;

  bool get _reachedLastFaultStep =>
      _statusOf('dtc_pending') != null && _statusOf('dtc_permanent') != null;

  ScanStepStatus? _statusOf(String id) =>
      steps.where((step) => step.id == id).firstOrNull?.status;

  List<String> codesWithState(DtcState state) => dtcs
      .where((item) => item.state == state)
      .map((item) => item.code)
      .toSet()
      .toList(growable: false);

  List<String> get storedCodes => codesWithState(DtcState.stored);
  List<String> get pendingCodes => codesWithState(DtcState.pending);
  List<String> get permanentCodes => codesWithState(DtcState.permanent);

  /// كل الأكواد الفريدة (لأي حالة) — للتحليل عبر الخادم.
  List<String> get allCodes =>
      dtcs.map((item) => item.code).toSet().toList(growable: false);

  List<String> get scannedSystems => systems
      .where((item) =>
          item.state == SystemScanState.noFaults ||
          item.state == SystemScanState.faultDetected ||
          item.state == SystemScanState.inspectionRequired)
      .map((item) => item.system.name)
      .toList(growable: false);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'startedAt': startedAt.toUtc().toIso8601String(),
        'completedAt': completedAt.toUtc().toIso8601String(),
        'completeness': completeness.name,
        'legacyFirmware': legacyFirmware,
        'firmware': firmware,
        'protocol': protocol,
        'vin': vin,
        'ecus': ecus.map((item) => item.toJson()).toList(),
        'supportedPids': supportedPids.toList()..sort(),
        'milOn': milOn,
        'milDtcCount': milDtcCount,
        'readinessReported': readinessReported,
        'readinessIncomplete': readinessIncomplete,
        'readinessComplete': readinessComplete,
        'dtcs': dtcs.map((item) => item.toJson()).toList(),
        'freezeFrames': freezeFrames.map((item) => item.toJson()).toList(),
        'monitorTests': monitorTests,
        'odometer': odometer?.toJson(),
        'distanceSinceClearKm': distanceSinceClearKm,
        'minutesSinceClear': minutesSinceClear,
        'warmUpsSinceClear': warmUpsSinceClear,
        'distanceWithMilKm': distanceWithMilKm,
        'liveSnapshot': liveSnapshot,
        'adapterVoltage': adapterVoltage,
        'systems': systems.map((item) => item.toJson()).toList(),
        'steps': steps.map((item) => item.toJson()).toList(),
        'enhancedAttempted': enhancedAttempted,
        'cancelled': cancelled,
      };
}

/// تقدّم الفحص لعرض "النظام الجاري فحصه".
class ScanProgress {
  const ScanProgress({
    required this.step,
    required this.total,
    required this.label,
  });

  final int step;
  final int total;
  final String label;

  double get fraction => total == 0 ? 0 : (step / total).clamp(0, 1);
}
