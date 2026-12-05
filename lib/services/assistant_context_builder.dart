/// يبني سياق المساعد الذكي من سجلات التطبيق الموجودة فعلاً.
///
/// دوال صافية بلا حالة ولا اتصال: لا ترسل أوامر OBD ولا تقرأ من الجهاز.
/// المدخلات هي النماذج الحالية (جلسات الفحص، سجل الأعطال، الصيانة، القيم
/// الحية من خدمة البيانات الحية…)، والمخرجات:
///
/// - [AssistantAttachment]: مرجع (معرّف السجل) + ملخص مختصر يُرسل فقط
///   إن لم يكن السجل مؤكداً على الخادم (§16 — لا يُرسل السجل الكامل).
/// - [AssistantLiveSnapshot]: لقطة من القيم الحية الحديثة فقط؛ القيم
///   القديمة تُستبعد وتُذكر بالاسم (لا تُعرض كقراءات حالية).
/// - اقتراحات أسئلة مشتقة من حالة المركبة الفعلية + أسئلة عامة احتياطية.
///
/// كل دالة تتحقق من أن السجل يخص المركبة المطلوبة وترفض غير ذلك.
library;

import '../models/backend_analysis.dart';
import '../models/baseline.dart';
import '../models/diagnostic_scan.dart';
import '../models/live_sample.dart';
import '../models/live_value.dart';
import '../models/maintenance_plan.dart';
import '../models/trip.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_notification.dart';
import 'health_backend_api.dart';
import 'operating_condition.dart';

class AssistantContextBuilder {
  const AssistantContextBuilder({
    this.language = 'ar',
    this.classifier = const OperatingConditionClassifier(),
  });

  /// لغة التسميات المعروضة على شرائح المرفقات والاقتراحات.
  final String language;
  final OperatingConditionClassifier classifier;

  bool get _ar => language != 'en';

  /// أقصى عدد قراءات في لقطة واحدة (لا يُرسل كل حساس متاح — §7.2).
  static const int maxSnapshotReadings = 20;

  /// الحساسات الأساسية التي تُختار افتراضياً للقطة الحية.
  static const List<String> coreLiveKeys = <String>[
    HealthSensorKeys.rpm,
    HealthSensorKeys.speed,
    HealthSensorKeys.coolant,
    HealthSensorKeys.battery,
    HealthSensorKeys.controlVoltage,
    HealthSensorKeys.engineLoad,
    HealthSensorKeys.stft,
    HealthSensorKeys.ltft,
    HealthSensorKeys.maf,
    HealthSensorKeys.map,
    HealthSensorKeys.throttle,
    HealthSensorKeys.intakeAir,
    HealthSensorKeys.oilTemperature,
    HealthSensorKeys.fuelLevel,
    HealthSensorKeys.fuelRate,
    HealthSensorKeys.fuelPressure,
    HealthSensorKeys.o2B1S1,
  ];

  // ============================================================
  // الوحدات
  // ============================================================

  /// رمز وحدة موحّد للعقد مشتق من اصطلاح مفاتيح الحساسات في التطبيق
  /// (`coolant_c`، `speed_kph`…)، وإلا الوحدة كما هي.
  static String unitCode(String key, String unitLabel) {
    if (key == HealthSensorKeys.rpm) return 'rpm';
    if (key == HealthSensorKeys.lambda) return 'ratio';
    const suffixes = <String, String>{
      '_c': 'celsius',
      '_kph': 'kph',
      '_v': 'volt',
      '_pct': 'percent',
      '_kpa': 'kpa',
      '_gps': 'g_per_s',
      '_lph': 'l_per_h',
      '_deg': 'degree',
      '_km': 'km',
      '_s': 'second',
    };
    for (final entry in suffixes.entries) {
      if (key.endsWith(entry.key)) return entry.value;
    }
    final label = unitLabel.trim();
    return label.isEmpty ? 'unknown' : label;
  }

  // ============================================================
  // البيانات الحية
  // ============================================================

  /// لقطة من القيم الحية الحالية لخدمة البيانات الحية الموجودة.
  ///
  /// [keys] الحساسات المختارة (null = الحساسات الأساسية المتاحة). تُستبعد
  /// القيم التي لم تُحدَّث خلال [staleAfter] وتُذكر في `excludedStale`.
  /// null إن لم تبقَ قراءة حديثة واحدة.
  AssistantLiveSnapshot? liveSnapshot({
    required List<LiveValue> values,
    required DateTime now,
    required Duration staleAfter,
    Set<String>? keys,
    AssistantLiveSnapshotMode mode = AssistantLiveSnapshotMode.instant,
    DateTime? sessionStartedAt,
  }) {
    if (mode == AssistantLiveSnapshotMode.recording) {
      throw ArgumentError('use recordingAttachment for recorded periods');
    }
    final wanted = keys ?? coreLiveKeys.toSet();
    final selected = values.where((value) => wanted.contains(value.key));
    final fresh = <LiveValue>[];
    final stale = <String>[];
    for (final value in selected) {
      if (value.isStaleAt(now, staleAfter)) {
        stale.add(value.key);
      } else {
        fresh.add(value);
      }
    }
    if (fresh.isEmpty) return null;
    final readings = <AssistantLiveReading>[
      for (final value in fresh.take(maxSnapshotReadings))
        AssistantLiveReading(
          parameter: value.key,
          label: value.label,
          value: value.value,
          unit: unitCode(value.key, value.unit),
          unitLabel: value.unit,
          source: value.source == 'adapter' ? 'adapter' : 'obd',
          sampledAt: value.updatedAt.toUtc(),
          pid: value.pid,
          min: mode == AssistantLiveSnapshotMode.session ? value.min : null,
          max: mode == AssistantLiveSnapshotMode.session ? value.max : null,
          average:
              mode == AssistantLiveSnapshotMode.session ? value.average : null,
          count: mode == AssistantLiveSnapshotMode.session ? value.count : null,
        ),
    ];
    final condition = classifier.classify(LiveSample(
      at: now.toUtc(),
      values: <String, num>{for (final value in fresh) value.key: value.value},
    ));
    final known = condition.condition != OperatingCondition.unknown;
    return AssistantLiveSnapshot(
      mode: mode,
      capturedAt: now.toUtc(),
      readings: List<AssistantLiveReading>.unmodifiable(readings),
      windowStart: mode == AssistantLiveSnapshotMode.session
          ? sessionStartedAt?.toUtc()
          : null,
      windowEnd: mode == AssistantLiveSnapshotMode.session ? now.toUtc() : null,
      operatingCondition: known ? condition.condition.name : null,
      operatingConditionLabel: known ? condition.condition.label : null,
      excludedStale: List<String>.unmodifiable(stale),
    );
  }

  AssistantAttachment liveSnapshotAttachment(
      String vehicleId, AssistantLiveSnapshot snapshot) {
    final count = snapshot.readings.length;
    final session = snapshot.mode == AssistantLiveSnapshotMode.session;
    return AssistantAttachment(
      type: AssistantAttachmentType.liveSnapshot,
      id: 'live-${snapshot.capturedAt.microsecondsSinceEpoch}',
      vehicleId: _vehicle(vehicleId),
      label: _ar
          ? (session
              ? 'ملخص القراءات الحية ($count حساس)'
              : 'لقطة بيانات حية ($count قراءة)')
          : (session
              ? 'Live session summary ($count sensors)'
              : 'Live snapshot ($count readings)'),
      subtitle: snapshot.operatingConditionLabel,
      collectedAt: snapshot.capturedAt,
      syncStatus: AssistantSyncStatus.localOnly,
      snapshot: snapshot,
    );
  }

  /// ملخص تسجيل بيانات حية محفوظ (فترة محددة بأدنى/أعلى/متوسط). يُرسل
  /// الملخص فقط، لا العينات.
  AssistantAttachment? recordingAttachment(
    String vehicleId,
    Map<String, dynamic> recording, {
    bool pendingUpload = false,
  }) {
    final id = '${recording['id'] ?? ''}'.trim();
    if (id.isEmpty || recording['vehicleId'] != _vehicle(vehicleId)) {
      return null;
    }
    final started = DateTime.tryParse('${recording['startedAt']}');
    final ended = DateTime.tryParse('${recording['endedAt']}');
    final summary = recording['summary'];
    return AssistantAttachment(
      type: AssistantAttachmentType.liveRecording,
      id: id,
      vehicleId: vehicleId,
      label: _ar ? 'تسجيل بيانات حية' : 'Recorded live data',
      subtitle: started == null ? null : _date(started),
      collectedAt: ended ?? started,
      syncStatus: pendingUpload
          ? AssistantSyncStatus.pending
          : AssistantSyncStatus.unknown,
      inline: <String, dynamic>{
        if (started != null) 'startedAt': started.toUtc().toIso8601String(),
        if (ended != null) 'endedAt': ended.toUtc().toIso8601String(),
        if (recording['sampleCount'] is num)
          'sampleCount': recording['sampleCount'],
        if (summary is Map) 'summary': summary,
      },
    );
  }

  // ============================================================
  // الفحص والأعطال
  // ============================================================

  AssistantAttachment sessionAttachment(
    DiagnosticScanSession session, {
    required bool confirmedOnServer,
  }) {
    final synced = confirmedOnServer;
    return AssistantAttachment(
      type: AssistantAttachmentType.diagnosticSession,
      id: session.id,
      vehicleId: _vehicle(session.vehicleId),
      label: _ar
          ? 'جلسة فحص ${_date(session.startedAt)}'
          : 'Scan session ${_date(session.startedAt)}',
      subtitle: session.dtcCodes.isEmpty
          ? (_ar ? 'بلا أكواد مخزّنة' : 'No stored codes')
          : session.dtcCodes.take(4).join('، '),
      collectedAt: session.completedAt ?? session.startedAt,
      syncStatus:
          synced ? AssistantSyncStatus.synced : AssistantSyncStatus.unknown,
      inline: synced
          ? null
          : <String, dynamic>{
              'startedAt': session.startedAt.toUtc().toIso8601String(),
              if (session.completedAt != null)
                'completedAt': session.completedAt!.toUtc().toIso8601String(),
              'mode': session.mode.name,
              'status': session.status.name,
              'protocol': session.protocol,
              'dtcCodes': session.dtcCodes,
              'pendingCodes': session.pendingCodes,
              'permanentCodes': session.permanentCodes,
              if (session.milOn != null) 'milOn': session.milOn,
              'readinessIncomplete': session.readinessIncomplete,
              if (session.odometerKm != null) 'odometerKm': session.odometerKm,
              'unavailable': [
                for (final item in session.unavailable.take(10)) item.feature,
              ],
            },
    );
  }

  /// كود عطل مع ما يُعرف عنه فعلاً (سجل التاريخ و/أو نتيجة الفحص الحالية).
  AssistantAttachment dtcAttachment({
    required String vehicleId,
    required String code,
    DtcRecord? record,
    ScannedDtc? scanned,
    String? description,
    String? sessionId,
  }) {
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty) throw ArgumentError('code is required');
    final state = scanned?.state ?? record?.status;
    return AssistantAttachment(
      type: AssistantAttachmentType.dtc,
      id: normalized,
      vehicleId: _vehicle(vehicleId),
      label: normalized,
      subtitle: (description ?? record?.description)?.trim().isEmpty ?? true
          ? null
          : (description ?? record!.description).trim(),
      collectedAt: record?.lastSeenAt,
      sessionId: sessionId,
      syncStatus: AssistantSyncStatus.unknown,
      inline: <String, dynamic>{
        'code': normalized,
        if (state != null) 'state': state.name,
        if (scanned != null && scanned.ecuId.isNotEmpty) 'ecu': scanned.ecuId,
        if (scanned != null) 'sourceMode': scanned.sourceMode,
        if (record != null) ...<String, dynamic>{
          'firstSeenAt': record.firstSeenAt.toUtc().toIso8601String(),
          'lastSeenAt': record.lastSeenAt.toUtc().toIso8601String(),
          'occurrenceCount': record.occurrenceCount,
          'scanCount': record.scanCount,
          'activeInLatestScan': record.activeInLatestScan,
          'reappearanceCount': record.reappearanceCount,
          'returnedAfterClear': record.returnedAfterClear,
          if (record.manuallyClearedAt != null)
            'manuallyClearedAt':
                record.manuallyClearedAt!.toUtc().toIso8601String(),
          if (record.statesSeen.isNotEmpty) 'statesSeen': record.statesSeen,
        },
        if (description != null && description.trim().isNotEmpty)
          'description': _clip(description, 300),
      },
    );
  }

  AssistantAttachment freezeFrameAttachment({
    required String vehicleId,
    required FreezeFrameRecord frame,
    String? sessionId,
    DateTime? capturedAt,
  }) {
    final trigger = frame.triggerDtc?.trim().toUpperCase();
    return AssistantAttachment(
      type: AssistantAttachmentType.freezeFrame,
      id: '${sessionId ?? 'latest'}:${frame.ecuId}:${frame.frame}'
          '${trigger == null || trigger.isEmpty ? '' : ':$trigger'}',
      vehicleId: _vehicle(vehicleId),
      label: _ar
          ? 'إطار تجميد${trigger == null || trigger.isEmpty ? '' : ' $trigger'}'
          : 'Freeze frame${trigger == null || trigger.isEmpty ? '' : ' $trigger'}',
      subtitle: '${frame.values.length} ${_ar ? 'قيمة' : 'values'}',
      collectedAt: capturedAt,
      sessionId: sessionId,
      syncStatus: AssistantSyncStatus.unknown,
      inline: <String, dynamic>{
        'frame': frame.frame,
        'ecu': frame.ecuId,
        if (trigger != null && trigger.isNotEmpty) 'triggerDtc': trigger,
        if (capturedAt != null)
          'capturedAt': capturedAt.toUtc().toIso8601String(),
        'values': <Map<String, dynamic>>[
          for (final value in frame.values)
            <String, dynamic>{
              'pid': value.pid,
              'label': value.label,
              'value': value.value,
              'unit': value.unit,
              if (value.key != null) 'parameter': value.key,
            },
        ],
      },
    );
  }

  /// تقرير تشخيص (نتيجة الفحص المعروض) كمرجع إلى جلسته.
  AssistantAttachment diagnosticReportAttachment({
    required String vehicleId,
    required String reportId,
    required DateTime scannedAt,
    required List<String> dtcCodes,
    bool? milOn,
  }) =>
      AssistantAttachment(
        type: AssistantAttachmentType.diagnosticReport,
        id: reportId,
        vehicleId: _vehicle(vehicleId),
        label: _ar
            ? 'تقرير التشخيص ${_date(scannedAt)}'
            : 'Diagnostic report ${_date(scannedAt)}',
        subtitle: dtcCodes.isEmpty ? null : dtcCodes.take(4).join('، '),
        collectedAt: scannedAt,
        syncStatus: AssistantSyncStatus.unknown,
        inline: <String, dynamic>{
          'scannedAt': scannedAt.toUtc().toIso8601String(),
          'dtcCodes': dtcCodes,
          if (milOn != null) 'milOn': milOn,
        },
      );

  // ============================================================
  // الصيانة
  // ============================================================

  AssistantAttachment maintenanceRecordAttachment(
    MaintenanceRecord record, {
    bool synced = false,
  }) =>
      AssistantAttachment(
        type: AssistantAttachmentType.maintenanceRecord,
        id: record.id,
        vehicleId: _vehicle(record.vehicleId),
        label: record.title.trim().isEmpty
            ? (_ar ? 'سجل صيانة' : 'Maintenance record')
            : _clip(record.title, 60),
        subtitle: _date(record.performedAt),
        collectedAt: record.performedAt,
        syncStatus:
            synced ? AssistantSyncStatus.synced : AssistantSyncStatus.localOnly,
        inline: synced
            ? null
            : <String, dynamic>{
                'type': record.type.name,
                'title': _clip(record.title, 120),
                'performedAt': record.performedAt.toUtc().toIso8601String(),
                if (record.odometerKm != null) 'odometerKm': record.odometerKm,
                if (record.partsReplaced.isNotEmpty)
                  'partsReplaced': record.partsReplaced.take(20).toList(),
                if (record.dtcCodesBefore.isNotEmpty)
                  'dtcCodesBefore': record.dtcCodesBefore,
                if (record.scanIdBefore != null)
                  'scanIdBefore': record.scanIdBefore,
                if (_clean(record.notes, 500) case final String notes)
                  'userNotes': notes,
                if (record.verification != null)
                  'verification': <String, dynamic>{
                    'outcome': record.verification!.outcome.name,
                    'scanId': record.verification!.scanId,
                    'resolvedCodes': record.verification!.resolvedCodes,
                    'persistingCodes': record.verification!.persistingCodes,
                    'newCodes': record.verification!.newCodes,
                  },
              },
      );

  AssistantAttachment maintenanceItemAttachment(
          String vehicleId, MaintenanceDueStatus status) =>
      AssistantAttachment(
        type: AssistantAttachmentType.maintenancePlanItem,
        id: status.item.id,
        vehicleId: _vehicle(vehicleId),
        label: _clip(status.item.title, 60),
        subtitle: status.state.label,
        syncStatus: AssistantSyncStatus.unknown,
        inline: <String, dynamic>{
          'title': _clip(status.item.title, 120),
          'state': status.state.name,
          if (status.nextDueKm != null) 'nextDueKm': status.nextDueKm,
          if (status.remainingKm != null) 'remainingKm': status.remainingKm,
          if (status.nextDueDate != null)
            'nextDueDate': status.nextDueDate!.toUtc().toIso8601String(),
          if (status.remainingDays != null)
            'remainingDays': status.remainingDays,
        },
      );

  // ============================================================
  // الحساسات التاريخية وخط الأساس والدرجة
  // ============================================================

  /// قراءات حساس تاريخية مسجّلة (إحصاءات مختصرة، ليست قيماً حية).
  AssistantAttachment? sensorHistoryAttachment(
    String vehicleId,
    String key,
    List<SensorReading> readings,
  ) {
    final own = readings
        .where(
            (reading) => reading.vehicleId == vehicleId && reading.key == key)
        .toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    if (own.isEmpty) return null;
    var min = own.first.value;
    var max = own.first.value;
    var sum = 0.0;
    for (final reading in own) {
      if (reading.value < min) min = reading.value;
      if (reading.value > max) max = reading.value;
      sum += reading.value;
    }
    final label = own.last.label.trim().isEmpty
        ? HealthSensorKeys.label(key)
        : own.last.label;
    return AssistantAttachment(
      type: AssistantAttachmentType.sensor,
      id: key,
      vehicleId: vehicleId,
      label: label,
      subtitle: _ar
          ? '${own.length} قراءة مسجّلة'
          : '${own.length} recorded readings',
      collectedAt: own.last.recordedAt,
      syncStatus: AssistantSyncStatus.unknown,
      inline: <String, dynamic>{
        'parameter': key,
        'unit': unitCode(key, own.last.unit),
        'unitLabel': own.last.unit,
        'count': own.length,
        'min': min,
        'max': max,
        'mean': sum / own.length,
        'first': <String, dynamic>{
          'value': own.first.value,
          'recordedAt': own.first.recordedAt.toUtc().toIso8601String(),
        },
        'latest': <String, dynamic>{
          'value': own.last.value,
          'recordedAt': own.last.recordedAt.toUtc().toIso8601String(),
        },
      },
    );
  }

  /// تقرير خط الأساس الحالي: الانحرافات المعروفة (من الخادم) والاكتمال.
  AssistantAttachment baselineAttachment(
    String vehicleId, {
    BaselineComparison? remote,
    BaselineCompleteness? completeness,
    List<PreliminaryComparisonItem> preliminary =
        const <PreliminaryComparisonItem>[],
  }) =>
      AssistantAttachment(
        type: AssistantAttachmentType.baselineReport,
        id: remote?.baselineVersion ?? 'current',
        vehicleId: _vehicle(vehicleId),
        label: _ar ? 'تقرير خط الأساس' : 'Health baseline report',
        subtitle: remote == null
            ? (_ar ? 'مقارنة أولية محلية' : 'Local preliminary comparison')
            : (_ar
                ? '${remote.deviations.length} انحراف'
                : '${remote.deviations.length} deviations'),
        collectedAt: remote?.updatedAt,
        syncStatus: remote == null
            ? AssistantSyncStatus.localOnly
            : AssistantSyncStatus.synced,
        inline: remote != null
            ? null
            : <String, dynamic>{
                if (completeness != null) 'completeness': completeness.overall,
                'preliminary': <Map<String, dynamic>>[
                  for (final item in preliminary.take(10))
                    <String, dynamic>{
                      'parameter': item.sensorKey,
                      'condition': item.condition.name,
                      'referenceMean': item.referenceMean,
                      'currentValue': item.currentValue,
                      if (item.deviationPct != null)
                        'deviationPct': item.deviationPct,
                      'sampleCount': item.sampleCount,
                      'source': item.source.name,
                    },
                ],
              },
      );

  AssistantAttachment? analysisAttachment(
      String vehicleId, MultiSessionAnalysisResult result) {
    final id = result.analysisId?.trim() ?? '';
    if (id.isEmpty) return null;
    return AssistantAttachment(
      type: AssistantAttachmentType.aiAnalysis,
      id: id,
      vehicleId: _vehicle(vehicleId),
      label: _ar ? 'تحليل ذكي سابق' : 'Previous AI analysis',
      subtitle: result.generatedAt == null ? null : _date(result.generatedAt!),
      collectedAt: result.generatedAt,
      // نتيجة جاءت من الخادم أصلاً.
      syncStatus: AssistantSyncStatus.synced,
    );
  }

  AssistantAttachment healthScoreAttachment(
    String vehicleId, {
    RemoteHealthScore? remote,
    VehicleHealthAssessment? local,
  }) {
    final score = remote?.overallScore ?? local?.overallScore;
    return AssistantAttachment(
      type: AssistantAttachmentType.healthScore,
      id: remote?.basedOnScanId ?? 'current',
      vehicleId: _vehicle(vehicleId),
      label: _ar ? 'درجة صحة المركبة' : 'Vehicle health score',
      subtitle: score == null ? null : '${score.round()}/100',
      collectedAt: remote?.generatedAt ?? local?.generatedAt,
      syncStatus: remote != null
          ? AssistantSyncStatus.synced
          : AssistantSyncStatus.localOnly,
      inline: remote != null || local == null
          ? null
          : <String, dynamic>{
              'source': 'local_rule_engine',
              if (local.overallScore != null) 'score': local.overallScore,
              'status': local.overallStatus.name,
              'confidence': local.overallConfidence,
              'dataCoverage': local.dataCoverage,
              'limitations': local.limitations.take(5).toList(),
            },
    );
  }

  // ============================================================
  // الرحلات والتنبيهات
  // ============================================================

  AssistantAttachment tripAttachment(TripSummary trip,
          {bool pendingUpload = false}) =>
      AssistantAttachment(
        type: AssistantAttachmentType.trip,
        id: trip.id,
        vehicleId: _vehicle(trip.vehicleId),
        label: _ar
            ? 'رحلة ${_date(trip.startedAt)}'
            : 'Trip ${_date(trip.startedAt)}',
        subtitle: trip.distanceKm == null
            ? null
            : '${trip.distanceKm!.toStringAsFixed(1)} km',
        collectedAt: trip.endedAt ?? trip.startedAt,
        syncStatus: pendingUpload
            ? AssistantSyncStatus.pending
            : AssistantSyncStatus.unknown,
        inline: <String, dynamic>{
          'startedAt': trip.startedAt.toUtc().toIso8601String(),
          if (trip.endedAt != null)
            'endedAt': trip.endedAt!.toUtc().toIso8601String(),
          'durationSeconds': trip.durationSeconds,
          if (trip.distanceKm != null) 'distanceKm': trip.distanceKm,
          if (trip.averageSpeedKph != null)
            'averageSpeedKph': trip.averageSpeedKph,
          if (trip.coolantMaxC != null) 'coolantMaxC': trip.coolantMaxC,
          if (trip.fuelUsedL != null) 'fuelUsedL': trip.fuelUsedL,
          if (trip.dtcCodes.isNotEmpty) 'dtcCodes': trip.dtcCodes,
          'completeness': trip.completeness.name,
        },
      );

  AssistantAttachment notificationAttachment(VehicleNotification item) {
    final vehicleId = item.vehicleId;
    if (vehicleId == null) {
      throw ArgumentError('notification has no vehicle');
    }
    final fromBackend = item.origin == NotificationOrigin.backend;
    return AssistantAttachment(
      type: AssistantAttachmentType.notification,
      id: item.id,
      vehicleId: _vehicle(vehicleId),
      label: _clip(item.title, 60),
      subtitle: item.severity.name,
      collectedAt: item.createdAt,
      syncStatus: fromBackend
          ? AssistantSyncStatus.synced
          : AssistantSyncStatus.localOnly,
      inline: fromBackend
          ? null
          : <String, dynamic>{
              'type': item.type.name,
              'severity': item.severity.name,
              'title': _clip(item.title, 120),
              'body': _clip(item.body, 400),
              'createdAt': item.createdAt.toUtc().toIso8601String(),
            },
    );
  }

  // ============================================================
  // الاقتراحات المحلية (احتياط عند غياب اقتراحات الخادم)
  // ============================================================

  /// اقتراحات من حالة المركبة الفعلية ثم أسئلة عامة احتياطية.
  List<AssistantSuggestion> localSuggestions({
    required String vehicleId,
    List<String> activeCodes = const <String>[],
    List<DtcRecord> dtcRecords = const <DtcRecord>[],
    List<MaintenanceDueStatus> maintenance = const <MaintenanceDueStatus>[],
    BaselineComparison? baseline,
    double? healthScore,
    bool liveAvailable = false,
    int max = 8,
  }) {
    final result = <AssistantSuggestion>[];
    final seen = <String>{};
    void add(String ar, String en,
        {required String category,
        String? reason,
        AssistantAttachment? attachment,
        AssistantSuggestionOrigin origin =
            AssistantSuggestionOrigin.localData}) {
      final text = _ar ? ar : en;
      if (!seen.add(text) || result.length >= max) return;
      result.add(AssistantSuggestion(
        text: text,
        origin: origin,
        category: category,
        reason: reason,
        attachments: attachment == null
            ? const <AssistantAttachment>[]
            : <AssistantAttachment>[attachment],
      ));
    }

    // عطل عاد بعد المسح/الإصلاح.
    for (final record in dtcRecords) {
      if (!record.returnedAfterClear && record.reappearanceCount <= 0) continue;
      final dtc = dtcAttachment(
          vehicleId: vehicleId, code: record.code, record: record);
      add('لماذا عاد العطل ${record.code}؟', 'Why has ${record.code} returned?',
          category: 'history',
          reason: _ar ? 'عاد بعد المسح' : 'Returned after clearing',
          attachment: dtc);
      add('هل قد يكون الإصلاح السابق مرتبطاً بالعطل ${record.code}؟',
          'Could the previous repair be related to ${record.code}?',
          category: 'history', attachment: dtc);
      break;
    }

    // عطل نشط.
    final active = <String>[
      ...activeCodes.map((code) => code.trim().toUpperCase()),
      for (final record in dtcRecords)
        if (record.activeInLatestScan) record.code.toUpperCase(),
    ].where((code) => code.isNotEmpty).toSet().toList();
    if (active.isNotEmpty) {
      final code = active.first;
      final record = dtcRecords
          .where((item) => item.code.toUpperCase() == code)
          .firstOrNull;
      final dtc =
          dtcAttachment(vehicleId: vehicleId, code: code, record: record);
      add('ما الذي قد يكون سبب العطل $code؟', 'What could have caused $code?',
          category: 'diagnostic',
          reason: _ar ? 'عطل نشط' : 'Active fault',
          attachment: dtc);
      add('هل العطل $code مرتبط بمشكلات سابقة؟',
          'Is $code related to previous problems?',
          category: 'history', attachment: dtc);
      add('ما الفحوصات التشخيصية التي يجب إجراؤها قبل استبدال أي قطعة؟',
          'Which diagnostic tests should be done before replacing parts?',
          category: 'diagnostic');
      add('هل يمكنني متابعة القيادة بهذا العطل؟',
          'Can I keep driving with this fault?',
          category: 'safety', attachment: dtc);
    }

    // صيانة متأخرة أو قريبة.
    final due = maintenance
        .where((status) =>
            status.state == MaintenanceDueState.overdue ||
            status.state == MaintenanceDueState.dueNow ||
            status.state == MaintenanceDueState.upcoming)
        .toList()
      ..sort((a, b) => a.state.sortOrder.compareTo(b.state.sortOrder));
    if (due.isNotEmpty) {
      final item = due.first;
      final attachment = maintenanceItemAttachment(vehicleId, item);
      if (item.state == MaintenanceDueState.overdue) {
        add('ما خدمات الصيانة المتأخرة لمركبتي؟',
            'Which maintenance services are overdue?',
            category: 'maintenance',
            reason: item.item.title,
            attachment: attachment);
      }
      add('كم بقي على موعد «${_clip(item.item.title, 40)}»؟',
          'How long until "${_clip(item.item.title, 40)}" is due?',
          category: 'maintenance',
          reason: item.state.label,
          attachment: attachment);
      add('ما الصيانة الإضافية التي يجب إجراؤها معها؟',
          'What additional maintenance should be done with it?',
          category: 'maintenance');
    }

    // انحراف عن خط الأساس (من مقارنة الخادم).
    final deviation = baseline?.deviations
        .where((item) => (item.deviationPct ?? 0).abs() >= 10)
        .firstOrNull;
    if (deviation != null) {
      final label = HealthSensorKeys.label(deviation.sensorKey);
      final attachment = baselineAttachment(vehicleId, remote: baseline);
      add('لماذا تغيّر أداء $label عن المعتاد لمركبتي؟',
          'Why has $label changed from my vehicle\'s normal?',
          category: 'history',
          reason: _ar ? 'انحراف عن خط الأساس' : 'Baseline deviation',
          attachment: attachment);
      add('هل يشير هذا الانحراف إلى مشكلة محتملة؟',
          'Could this deviation indicate a potential problem?',
          category: 'history', attachment: attachment);
    }

    // درجة صحة منخفضة.
    if (healthScore != null && healthScore < 60) {
      add('لماذا انخفضت درجة صحة مركبتي؟',
          'Why has my vehicle\'s health score decreased?',
          category: 'history', reason: '${healthScore.round()}/100');
      add('كيف أحسّن حالة مركبتي؟',
          'How can I improve my vehicle\'s condition?',
          category: 'maintenance');
    }

    if (liveAvailable) {
      add('هل حرارة المحرك الحالية طبيعية؟',
          'Is my current engine temperature normal?',
          category: 'live');
      add('هل جهد البطارية الحالي طبيعي؟',
          'Is my current battery voltage normal?',
          category: 'live');
    }

    // أسئلة عامة احتياطية.
    add('ما المشكلة الحالية في مركبتي؟',
        'What is currently wrong with my vehicle?',
        category: 'general', origin: AssistantSuggestionOrigin.general);
    add('ما الصيانة التي تنصح بها لمركبتي؟',
        'What maintenance do you recommend for my vehicle?',
        category: 'general', origin: AssistantSuggestionOrigin.general);
    add('ماذا أخبر الميكانيكي عن حالة مركبتي؟',
        'What should I tell my mechanic?',
        category: 'general', origin: AssistantSuggestionOrigin.general);
    add('هل تحسنت حالة مركبتي مقارنة بالشهر الماضي؟',
        'Has my vehicle\'s condition improved compared with last month?',
        category: 'general', origin: AssistantSuggestionOrigin.general);
    return List<AssistantSuggestion>.unmodifiable(result);
  }

  // ------------------------------------------------------------ helpers

  static String _vehicle(String vehicleId) {
    final id = vehicleId.trim();
    if (!id.startsWith('vehicle:') || id.length <= 'vehicle:'.length) {
      throw ArgumentError('record is not linked to a registered vehicle');
    }
    return id;
  }

  static String _date(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)}';
  }

  static String _clip(String text, int max) {
    final trimmed = text.trim();
    return trimmed.length <= max ? trimmed : '${trimmed.substring(0, max)}…';
  }

  static String? _clean(String text, int max) =>
      HealthBackendApi.sanitizeUserText(text, maxLength: max);
}
