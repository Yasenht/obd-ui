/// ربط المساعد الذكي ببيانات `AppController` الموجودة.
///
/// امتداد (extension) يقرأ الحالة العامة فقط — لا حالة جديدة ولا اتصال
/// بالجهاز. كل مرفق يُبنى عبر [AssistantContextBuilder] من السجلات الفعلية
/// للمركبة النشطة، وما ليس للمركبة النشطة يُستبعد.
library;

import '../ble_obd_service.dart';
import '../models/backend_analysis.dart';
import '../models/diagnostic_scan.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_specs.dart';
import '../services/assistant_context_builder.dart';
import 'app_controller.dart';

/// ملخص المركبة في رأس شاشة المساعد (§13.1).
class AssistantVehicleOverview {
  const AssistantVehicleOverview({
    required this.vehicleId,
    required this.label,
    this.make,
    this.model,
    this.year,
    this.specs,
    this.healthScore,
    this.healthScoreFromServer = false,
    this.activeFaults,
    this.deviceConnected = false,
    this.ecuResponding = false,
    this.liveAvailable = false,
    this.lastScanAt,
  });

  final String vehicleId;
  final String label;
  final String? make;
  final String? model;
  final int? year;

  /// المواصفات المسجّلة (المحرك، الوقود، ناقل الحركة...) إن وُجدت.
  final VehicleSpecs? specs;

  /// null = لم تُحسب درجة بعد (لا تُفترض قيمة).
  final double? healthScore;
  final bool healthScoreFromServer;

  /// null = لم تُقرأ الأكواد بعد (ليس "صفر أعطال").
  final int? activeFaults;
  final bool deviceConnected;
  final bool ecuResponding;
  final bool liveAvailable;
  final DateTime? lastScanAt;
}

extension AppControllerAssistant on AppController {
  /// هوية المركبة لدى الخادم (`vehicle:<serverId>`) أو null.
  String? get assistantVehicleId {
    final id = vehicleDetails?.id.trim() ?? '';
    return id.isEmpty ? null : 'vehicle:$id';
  }

  AssistantContextBuilder assistantContextBuilder(String language) =>
      AssistantContextBuilder(language: language);

  AssistantVehicleOverview? assistantOverview() {
    final vehicleId = assistantVehicleId;
    final details = vehicleDetails;
    if (vehicleId == null || details == null) return null;
    final remote = remoteHealthScore;
    final local = healthAssessment;
    final localScore = local != null && local.vehicleId == vehicleId
        ? local.overallScore
        : null;
    return AssistantVehicleOverview(
      vehicleId: vehicleId,
      label: details.name,
      make: details.make ?? vehicleMake,
      model: details.model ?? vehicleModel,
      year: details.year ?? vehicleYear,
      specs: details.specs,
      healthScore: remote?.overallScore ?? localScore,
      healthScoreFromServer: remote?.overallScore != null,
      activeFaults: hasReadDtc ? dtcCodes.length : null,
      deviceConnected: connected,
      ecuResponding: connected && vehicleLink == VehicleLinkState.active,
      liveAvailable: assistantLiveAvailable,
      lastScanAt: lastScanCompletedAt ?? lastDtcScanTime,
    );
  }

  /// قراءات حية حديثة متاحة الآن (اتصال + قراءة حية + قيمة غير قديمة).
  bool get assistantLiveAvailable {
    if (!connected || !liveEnabled) return false;
    final now = DateTime.now();
    return liveValues
        .any((value) => !value.isStaleAt(now, AppController.liveStaleAfter));
  }

  /// سبب عدم توفر البيانات الحية (يُعرض ويُرسل مع السؤال) أو null.
  String? assistantLiveUnavailableReason(String language) {
    final ar = language != 'en';
    if (!connected) {
      return ar
          ? 'جهاز OBD غير متصل — المساعد يعتمد على السجل فقط.'
          : 'The OBD device is not connected — answers use history only.';
    }
    if (!liveEnabled) {
      return ar
          ? 'القراءة الحية متوقفة — شغّلها من شاشة البيانات الحية لإرفاق قراءات حالية.'
          : 'Live reading is off — start it from Live Data to attach current readings.';
    }
    if (!assistantLiveAvailable) {
      return ar
          ? 'لا توجد قراءات حية حديثة (آخر القراءات أقدم من ${AppController.liveStaleAfter.inSeconds} ث).'
          : 'No recent live readings (older than ${AppController.liveStaleAfter.inSeconds} s).';
    }
    return null;
  }

  /// لقطة من القيم الحية الحالية (خدمة البيانات الحية الموجودة، بلا أوامر
  /// جديدة). null إن لم تتوفر قراءة حديثة.
  AssistantAttachment? assistantLiveSnapshot(
    String language, {
    Set<String>? keys,
    AssistantLiveSnapshotMode mode = AssistantLiveSnapshotMode.instant,
  }) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null || !connected) return null;
    final builder = assistantContextBuilder(language);
    final snapshot = builder.liveSnapshot(
      values: liveValues,
      now: DateTime.now(),
      staleAfter: AppController.liveStaleAfter,
      keys: keys,
      mode: mode,
      sessionStartedAt: liveSessionStartedAt,
    );
    if (snapshot == null) return null;
    return builder.liveSnapshotAttachment(vehicleId, snapshot);
  }

  /// كود عطل مع سجل تاريخه ونتيجة الفحص الحالية ووصف التحليل إن وُجد.
  AssistantAttachment? assistantDtcAttachment(String code, String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null || code.trim().isEmpty) return null;
    final normalized = code.trim().toUpperCase();
    final record = healthDtcRecords
        .where((item) => item.code.toUpperCase() == normalized)
        .firstOrNull;
    final scanned = dtcEntries(normalized).firstOrNull;
    final fault = dtcAnalysis?.faultForCode(normalized);
    return assistantContextBuilder(language).dtcAttachment(
      vehicleId: vehicleId,
      code: normalized,
      record: record,
      scanned: scanned,
      description: fault?.title ?? fault?.description,
      sessionId: scanned == null ? null : lastScanSessionId,
    );
  }

  List<AssistantAttachment> assistantActiveDtcAttachments(String language) {
    final codes = <String>{
      ...dtcCodes.map((code) => code.toUpperCase()),
      ...scannedDtcs.map((item) => item.code.toUpperCase()),
    };
    return <AssistantAttachment>[
      for (final code in codes)
        if (assistantDtcAttachment(code, language)
            case final AssistantAttachment a)
          a,
    ];
  }

  /// جلسات الفحص المحفوظة لهذه المركبة (الأحدث أولاً).
  List<AssistantAttachment> assistantSessionAttachments(String language,
      {int max = 20}) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return const <AssistantAttachment>[];
    final builder = assistantContextBuilder(language);
    final sessions = healthScans
        .where((scan) => scan.vehicleId == vehicleId)
        .toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return <AssistantAttachment>[
      for (final session in sessions.take(max))
        builder.sessionAttachment(session,
            confirmedOnServer: isScanConfirmedOnServer(vehicleId, session.id)),
    ];
  }

  AssistantAttachment? assistantSessionAttachment(
      String scanId, String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return null;
    final session = healthScans
        .where((scan) => scan.vehicleId == vehicleId && scan.id == scanId)
        .firstOrNull;
    if (session == null) {
      // جلسة على الخادم غير محمّلة محلياً: مرجع بالمعرّف فقط.
      return AssistantAttachment(
        type: AssistantAttachmentType.diagnosticSession,
        id: scanId,
        vehicleId: vehicleId,
        label: language == 'en' ? 'Scan session' : 'جلسة فحص',
        syncStatus: AssistantSyncStatus.synced,
      );
    }
    return assistantContextBuilder(language).sessionAttachment(session,
        confirmedOnServer: isScanConfirmedOnServer(vehicleId, scanId));
  }

  /// تقرير الفحص الحالي (النتيجة المعروضة في شاشة الفحص/الأعطال).
  AssistantAttachment? assistantCurrentReportAttachment(String language) {
    final vehicleId = assistantVehicleId;
    final result = lastScanResult;
    if (vehicleId == null || (result == null && !hasReadDtc)) return null;
    return assistantContextBuilder(language).diagnosticReportAttachment(
      vehicleId: vehicleId,
      reportId: lastScanSessionId ?? 'current',
      scannedAt: result?.completedAt ?? lastDtcScanTime ?? DateTime.now(),
      dtcCodes: dtcCodes,
      milOn: result?.milOn ?? lastMilStatus?.milOn,
    );
  }

  List<AssistantAttachment> assistantFreezeFrameAttachments(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return const <AssistantAttachment>[];
    final builder = assistantContextBuilder(language);
    return <AssistantAttachment>[
      for (final FreezeFrameRecord frame in freezeFrames)
        builder.freezeFrameAttachment(
          vehicleId: vehicleId,
          frame: frame,
          sessionId: lastScanSessionId,
          capturedAt: lastScanResult?.completedAt,
        ),
    ];
  }

  List<AssistantAttachment> assistantMaintenanceAttachments(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return const <AssistantAttachment>[];
    final builder = assistantContextBuilder(language);
    final records = healthMaintenance
        .where((record) => record.vehicleId == vehicleId)
        .toList()
      ..sort((a, b) => b.performedAt.compareTo(a.performedAt));
    return <AssistantAttachment>[
      for (final record in records.take(20))
        builder.maintenanceRecordAttachment(record),
    ];
  }

  List<AssistantAttachment> assistantMaintenanceItemAttachments(
      String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null || maintenanceCenter.vehicleId != vehicleId) {
      return const <AssistantAttachment>[];
    }
    final builder = assistantContextBuilder(language);
    return <AssistantAttachment>[
      for (final status in maintenanceCenter.statuses)
        builder.maintenanceItemAttachment(vehicleId, status),
    ];
  }

  AssistantAttachment? assistantMaintenanceItemAttachment(
      String itemId, String language) {
    return assistantMaintenanceItemAttachments(language)
        .where((item) => item.id == itemId)
        .firstOrNull;
  }

  /// حساسات لها قراءات تاريخية مسجّلة لهذه المركبة.
  List<AssistantAttachment> assistantSensorHistoryAttachments(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return const <AssistantAttachment>[];
    final builder = assistantContextBuilder(language);
    final keys = healthReadings
        .where((reading) => reading.vehicleId == vehicleId)
        .map((reading) => reading.key)
        .toSet();
    return <AssistantAttachment>[
      for (final key in keys)
        if (builder.sensorHistoryAttachment(vehicleId, key, healthReadings)
            case final AssistantAttachment a)
          a,
    ];
  }

  AssistantAttachment? assistantBaselineAttachment(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null || baseline.vehicleId != vehicleId) return null;
    final remote = baseline.remote;
    if (remote == null && baseline.completeness == null) return null;
    return assistantContextBuilder(language).baselineAttachment(
      vehicleId,
      remote: remote,
      completeness: baseline.completeness,
      preliminary: baseline.preliminary,
    );
  }

  List<AssistantAttachment> assistantAnalysisAttachments(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return const <AssistantAttachment>[];
    final builder = assistantContextBuilder(language);
    return <AssistantAttachment>[
      for (final result in multiAnalysisHistory)
        if (builder.analysisAttachment(vehicleId, result)
            case final AssistantAttachment a)
          a,
    ];
  }

  List<AssistantAttachment> assistantTripAttachments(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null || tripLog.vehicleId != vehicleId) {
      return const <AssistantAttachment>[];
    }
    final builder = assistantContextBuilder(language);
    final pending = outbox.items.map((item) => item.id).toSet();
    return <AssistantAttachment>[
      for (final trip
          in tripLog.trips.where((t) => t.vehicleId == vehicleId).take(20))
        builder.tripAttachment(trip, pendingUpload: pending.contains(trip.id)),
    ];
  }

  List<AssistantAttachment> assistantRecordingAttachments(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return const <AssistantAttachment>[];
    final builder = assistantContextBuilder(language);
    final pending = outbox.items.map((item) => item.id).toSet();
    return <AssistantAttachment>[
      for (final recording in liveRecordings)
        if (builder.recordingAttachment(vehicleId, recording,
                pendingUpload: pending.contains('${recording['id']}'))
            case final AssistantAttachment a)
          a,
    ];
  }

  AssistantAttachment? assistantHealthScoreAttachment(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return null;
    final local = healthAssessment;
    final remote = remoteHealthScore;
    final ownLocal =
        local != null && local.vehicleId == vehicleId ? local : null;
    if (remote == null && ownLocal == null) return null;
    return assistantContextBuilder(language)
        .healthScoreAttachment(vehicleId, remote: remote, local: ownLocal);
  }

  List<AssistantAttachment> assistantNotificationAttachments(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return const <AssistantAttachment>[];
    final builder = assistantContextBuilder(language);
    return <AssistantAttachment>[
      for (final item in notificationCenter.forVehicle(vehicleId).take(20))
        if (item.vehicleId == vehicleId) builder.notificationAttachment(item),
    ];
  }

  AssistantAttachment? assistantNotificationAttachment(
      String notificationId, String language) {
    return assistantNotificationAttachments(language)
        .where((item) => item.id == notificationId)
        .firstOrNull;
  }

  AssistantAttachment? assistantTripAttachment(
          String tripId, String language) =>
      assistantTripAttachments(language)
          .where((item) => item.id == tripId)
          .firstOrNull;

  /// اقتراحات مشتقة من حالة المركبة الفعلية (+ أسئلة عامة احتياطية).
  List<AssistantSuggestion> assistantLocalSuggestions(String language) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return const <AssistantSuggestion>[];
    final remote = baseline.vehicleId == vehicleId ? baseline.remote : null;
    final local = healthAssessment;
    return assistantContextBuilder(language).localSuggestions(
      vehicleId: vehicleId,
      activeCodes: dtcCodes,
      dtcRecords: healthDtcRecords,
      maintenance: maintenanceCenter.vehicleId == vehicleId
          ? maintenanceCenter.statuses
          : const [],
      baseline: remote,
      healthScore: remoteHealthScore?.overallScore ??
          (local != null && local.vehicleId == vehicleId
              ? local.overallScore
              : null),
      liveAvailable: assistantLiveAvailable,
    );
  }

  /// هل هذا الكود معروف لهذه المركبة (فحص حالي أو سجل تاريخي)؟
  bool assistantKnowsDtc(String code) {
    final normalized = code.trim().toUpperCase();
    return dtcCodes.any((item) => item.toUpperCase() == normalized) ||
        scannedDtcs.any((item) => item.code.toUpperCase() == normalized) ||
        healthDtcRecords.any((item) => item.code.toUpperCase() == normalized);
  }

  /// السجلات المحلية المعروفة لهذه المركبة (للتحقق من مراجع الخادم).
  bool assistantKnowsMaintenance(String id) {
    final vehicleId = assistantVehicleId;
    return healthMaintenance.any(
            (record) => record.id == id && record.vehicleId == vehicleId) ||
        (maintenanceCenter.vehicleId == vehicleId &&
            maintenanceCenter.itemById(id) != null);
  }

  bool assistantKnowsNotification(String id) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return false;
    return notificationCenter
        .forVehicle(vehicleId)
        .any((item) => item.id == id && item.vehicleId == vehicleId);
  }

  /// قراءات حساس مسجّلة لهذه المركبة (لرسم مخططها).
  List<SensorReading> assistantSensorReadings(String key) {
    final vehicleId = assistantVehicleId;
    if (vehicleId == null) return const <SensorReading>[];
    return healthReadings
        .where(
            (reading) => reading.vehicleId == vehicleId && reading.key == key)
        .toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
  }
}
