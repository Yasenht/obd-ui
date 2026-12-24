// نماذج المساعد الذكي للمركبة (AI Vehicle Assistant).
//
// جزء من مكتبة `backend_analysis.dart` حتى يعيد استخدام أدوات التحليل
// المتسامحة نفسها (`_pick`، `_str`، `_date`…) بدل نسخها.
//
// المبادئ:
// - كل استجابة تأتي من الخادم (الذي وحده يستدعي Gemini). التطبيق لا يولّد
//   إجابات ولا مصادر ولا قراءات.
// - الحقل الغائب أو غير الصالح يبقى `null` أو قائمة فارغة — لا قيم افتراضية
//   تُعرض كأنها بيانات حقيقية.
// - نوع إجراء غير معروف يُحفظ كما هو مع `type == null` ولا يُنفَّذ أبداً.
part of 'backend_analysis.dart';

// ============================================================
// تعدادات
// ============================================================

enum AssistantRole { user, assistant }

/// حالة الرسالة: محلية (أثناء الإرسال) أو كما أعلنها الخادم.
enum AssistantMessageStatus {
  /// رسالة المستخدم لم يؤكد الخادم استلامها بعد.
  sending,

  /// الخادم استلم الطلب ولم يبدأ الرد.
  pending,

  /// الرد يصل تدريجياً.
  streaming,
  completed,
  failed,
  cancelled,

  /// انقطع البث ولم يُسترجع الرد النهائي.
  incomplete,
}

AssistantMessageStatus? _assistantStatus(Object? raw) {
  switch (_normalized(raw)) {
    case 'sending':
      return AssistantMessageStatus.sending;
    case 'pending':
    case 'queued':
    case 'accepted':
    case 'processing':
    case 'running':
      return AssistantMessageStatus.pending;
    case 'streaming':
    case 'generating':
    case 'inprogress':
      return AssistantMessageStatus.streaming;
    case 'completed':
    case 'complete':
    case 'done':
    case 'success':
    case 'succeeded':
      return AssistantMessageStatus.completed;
    case 'failed':
    case 'error':
      return AssistantMessageStatus.failed;
    case 'cancelled':
    case 'canceled':
      return AssistantMessageStatus.cancelled;
    case 'incomplete':
    case 'partial':
      return AssistantMessageStatus.incomplete;
  }
  return null;
}

/// أنواع المعلومات التي يجب أن يميّز بينها الرد (§3، §9 في المواصفة).
enum AssistantInfoKind {
  /// معلومة خاصة بهذه المركبة (ملفها، عدادها، قدراتها).
  vehicleSpecific,

  /// بيانات تشخيصية مؤكدة (كود مؤكد، قراءة مسجّلة).
  confirmedDiagnostic,

  /// معلومة تاريخية من سجل المركبة.
  historical,

  /// تفسير مولّد بالذكاء الاصطناعي.
  interpretation,

  /// سبب محتمل (غير مؤكد).
  possibleCause,

  /// افتراض غير متحقق منه.
  assumption,

  /// معرفة عامة عن السيارات (ليست من بيانات هذه المركبة).
  generalKnowledge,

  /// معلومة غير متاحة أو ناقصة.
  unavailable,
}

AssistantInfoKind? _infoKind(Object? raw) {
  switch (_normalized(raw)) {
    case 'vehiclespecific':
    case 'vehicle':
    case 'vehicledata':
      return AssistantInfoKind.vehicleSpecific;
    case 'confirmeddiagnostic':
    case 'confirmed':
    case 'confirmeddata':
    case 'confirmedvehicledata':
      return AssistantInfoKind.confirmedDiagnostic;
    case 'historical':
    case 'history':
      return AssistantInfoKind.historical;
    case 'interpretation':
    case 'aiinterpretation':
    case 'analysis':
      return AssistantInfoKind.interpretation;
    case 'possiblecause':
    case 'potentialcause':
    case 'possiblecauses':
    case 'cause':
      return AssistantInfoKind.possibleCause;
    case 'assumption':
    case 'unverifiedassumption':
    case 'unverified':
      return AssistantInfoKind.assumption;
    case 'generalknowledge':
    case 'general':
      return AssistantInfoKind.generalKnowledge;
    case 'unavailable':
    case 'missing':
    case 'missinginformation':
    case 'unavailableinformation':
      return AssistantInfoKind.unavailable;
  }
  return null;
}

/// مستوى الثقة الذي يعلنه الخادم.
enum AssistantConfidence { low, moderate, high }

AssistantConfidence? _confidenceLevel(Object? raw) {
  switch (_normalized(raw)) {
    case 'low':
      return AssistantConfidence.low;
    case 'moderate':
    case 'medium':
      return AssistantConfidence.moderate;
    case 'high':
      return AssistantConfidence.high;
  }
  return null;
}

/// كفاية البيانات التي بُني عليها الرد.
enum AssistantDataSufficiency { sufficient, partial, insufficient, none }

AssistantDataSufficiency? _sufficiency(Object? raw) {
  switch (_normalized(raw)) {
    case 'sufficient':
    case 'complete':
    case 'full':
      return AssistantDataSufficiency.sufficient;
    case 'partial':
      return AssistantDataSufficiency.partial;
    case 'insufficient':
    case 'limited':
      return AssistantDataSufficiency.insufficient;
    case 'none':
    case 'nodata':
      return AssistantDataSufficiency.none;
  }
  return null;
}

FindingSeverity? _assistantSeverity(Object? raw) {
  switch (_normalized(raw)) {
    case 'info':
    case 'none':
    case 'informational':
      return FindingSeverity.info;
    case 'low':
    case 'minor':
      return FindingSeverity.low;
    case 'medium':
    case 'moderate':
      return FindingSeverity.medium;
    case 'high':
    case 'major':
      return FindingSeverity.high;
    case 'critical':
    case 'severe':
      return FindingSeverity.critical;
  }
  return null;
}

/// نوع السجل الذي يستند إليه الرد (مصدر/دليل).
enum AssistantSourceType {
  diagnosticSession,
  dtc,
  sensorReading,
  freezeFrame,
  maintenanceRecord,
  maintenancePlanItem,
  baseline,
  aiReport,
  healthScore,
  trip,
  liveSnapshot,
  liveRecording,
  notification,
  diagnosticReport,
  vehicleProfile,
}

AssistantSourceType? _sourceType(Object? raw) {
  switch (_normalized(raw)) {
    case 'diagnosticsession':
    case 'session':
    case 'scan':
    case 'scansession':
      return AssistantSourceType.diagnosticSession;
    case 'dtc':
    case 'fault':
    case 'faultcode':
    case 'dtcrecord':
      return AssistantSourceType.dtc;
    case 'sensor':
    case 'sensorreading':
    case 'reading':
    case 'sensorhistory':
      return AssistantSourceType.sensorReading;
    case 'freezeframe':
      return AssistantSourceType.freezeFrame;
    case 'maintenance':
    case 'maintenancerecord':
    case 'repair':
      return AssistantSourceType.maintenanceRecord;
    case 'maintenanceplanitem':
    case 'maintenanceitem':
    case 'maintenanceplan':
      return AssistantSourceType.maintenancePlanItem;
    case 'baseline':
    case 'baselinecomparison':
    case 'baselinedeviation':
    case 'healthbaseline':
      return AssistantSourceType.baseline;
    case 'aireport':
    case 'aianalysis':
    case 'analysis':
    case 'multisessionanalysis':
      return AssistantSourceType.aiReport;
    case 'healthscore':
    case 'vehiclehealthscore':
      return AssistantSourceType.healthScore;
    case 'trip':
      return AssistantSourceType.trip;
    case 'livesnapshot':
    case 'livedata':
      return AssistantSourceType.liveSnapshot;
    case 'liverecording':
    case 'recording':
      return AssistantSourceType.liveRecording;
    case 'notification':
      return AssistantSourceType.notification;
    case 'report':
    case 'diagnosticreport':
      return AssistantSourceType.diagnosticReport;
    case 'vehicle':
    case 'vehicleprofile':
      return AssistantSourceType.vehicleProfile;
  }
  return null;
}

/// الإجراءات المسموح بها فقط (قائمة سماح ثابتة في التطبيق — §12.1).
///
/// لا يوجد إجراء لمسح الأكواد أو تعديل بيانات المركبة أو إرسال أوامر ECU،
/// وأي نوع آخر يرسله الخادم يُعرض كإجراء غير مدعوم ولا يُنفَّذ.
enum AssistantActionType {
  startDiagnosticScan('START_DIAGNOSTIC_SCAN'),
  viewDtcDetails('VIEW_DTC_DETAILS'),
  openDiagnosticSession('OPEN_DIAGNOSTIC_SESSION'),
  openLiveData('VIEW_LIVE_DATA'),
  recordSensorData('RECORD_SENSOR_DATA'),
  compareDiagnosticSessions('COMPARE_DIAGNOSTIC_SESSIONS'),
  viewHealthBaseline('VIEW_HEALTH_BASELINE'),
  openMaintenanceSchedule('OPEN_MAINTENANCE_SCHEDULE'),
  addMaintenanceRecord('ADD_MAINTENANCE_RECORD'),
  generatePdfReport('GENERATE_PDF_REPORT'),
  openNotification('OPEN_NOTIFICATION'),
  viewSensorHistory('VIEW_SENSOR_HISTORY'),
  viewHealthScore('VIEW_HEALTH_SCORE'),
  viewTrips('VIEW_TRIPS');

  const AssistantActionType(this.wireName);

  /// الاسم في عقد الخادم.
  final String wireName;

  /// إجراءات تبدأ عملية أو تنشئ بيانات: تتطلب تأكيداً صريحاً من المستخدم.
  bool get requiresConfirmation =>
      this == startDiagnosticScan ||
      this == recordSensorData ||
      this == addMaintenanceRecord;

  static AssistantActionType? parse(Object? raw) {
    final wanted = _normalized(raw);
    if (wanted.isEmpty) return null;
    for (final value in values) {
      if (_normalized(value.wireName) == wanted) return value;
    }
    // أسماء بديلة شائعة لنفس الإجراء.
    switch (wanted) {
      case 'openlivedata':
      case 'livedata':
        return openLiveData;
      case 'viewdiagnosticsession':
      case 'opensession':
        return openDiagnosticSession;
      case 'viewbaseline':
      case 'openbaseline':
        return viewHealthBaseline;
      case 'viewmaintenance':
      case 'openmaintenance':
      case 'viewmaintenanceschedule':
        return openMaintenanceSchedule;
      case 'generatereport':
      case 'createpdfreport':
        return generatePdfReport;
      case 'comparesessions':
        return compareDiagnosticSessions;
      case 'startscan':
      case 'startnewdiagnosticscan':
        return startDiagnosticScan;
    }
    return null;
  }
}

/// أنواع تقييم الرد (§18).
enum AssistantFeedbackType {
  helpful('helpful'),
  notHelpful('not_helpful'),
  incorrect('incorrect_information'),
  missingInformation('missing_information');

  const AssistantFeedbackType(this.wireName);
  final String wireName;

  static AssistantFeedbackType? parse(Object? raw) {
    final wanted = _normalized(raw);
    for (final value in values) {
      if (_normalized(value.wireName) == wanted ||
          value.name.toLowerCase() == wanted) {
        return value;
      }
    }
    if (wanted == 'incorrect') return incorrect;
    if (wanted == 'missing') return missingInformation;
    return null;
  }
}

/// مصدر الاقتراح: الخادم، أو مشتق محلياً من بيانات فعلية، أو سؤال عام.
enum AssistantSuggestionOrigin { server, localData, general }

/// حالة مزامنة سجل مرفق مع الخادم (§16).
enum AssistantSyncStatus {
  synced('synced'),
  pending('pending'),
  localOnly('local_only'),
  unknown('unknown');

  const AssistantSyncStatus(this.wireName);
  final String wireName;
}

/// أنواع السياق التي يمكن إرفاقها برسالة (§13.3).
enum AssistantAttachmentType {
  diagnosticSession,
  dtc,
  freezeFrame,
  sensor,
  liveSnapshot,
  liveRecording,
  maintenanceRecord,
  maintenancePlanItem,
  baselineReport,
  aiAnalysis,
  trip,
  diagnosticReport,
  healthScore,
  notification,
}

// ============================================================
// المحادثات
// ============================================================

class AssistantConversation {
  const AssistantConversation({
    required this.id,
    required this.vehicleId,
    required this.title,
    this.createdAt,
    this.updatedAt,
    this.lastMessagePreview,
    this.messageCount,
  });

  final String id;
  final String vehicleId;
  final String title;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? lastMessagePreview;
  final int? messageCount;

  DateTime? get sortTime => updatedAt ?? createdAt;

  AssistantConversation copyWith({
    String? title,
    DateTime? updatedAt,
    String? lastMessagePreview,
    int? messageCount,
  }) =>
      AssistantConversation(
        id: id,
        vehicleId: vehicleId,
        title: title ?? this.title,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
        messageCount: messageCount ?? this.messageCount,
      );

  /// null إن غاب المعرّف أو هوية المركبة (لا نعرض محادثة بلا مالك).
  static AssistantConversation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final id = _str(_pick(map, 'conversationId') ?? map['id']);
    final vehicleId = _str(_pick(map, 'vehicleId'));
    if (id == null || vehicleId == null) return null;
    return AssistantConversation(
      id: id,
      vehicleId: vehicleId,
      title: _str(map['title']) ?? '',
      createdAt: _date(_pick(map, 'createdAt')),
      updatedAt: _date(_pick(map, 'updatedAt') ?? _pick(map, 'lastMessageAt')),
      lastMessagePreview: _str(_pick(map, 'lastMessagePreview')),
      messageCount: _nonNegativeInt(_pick(map, 'messageCount')),
    );
  }
}

// ============================================================
// المصادر والإجراءات والمكوّنات المنظّمة
// ============================================================

/// مرجع إلى سجل فعلي استند إليه الرد (§9).
class AssistantSource {
  const AssistantSource({
    required this.rawType,
    this.type,
    this.id,
    this.label,
    this.code,
    this.sensorKey,
    this.value,
    this.unit,
    this.collectedAt,
    this.kind,
    this.note,
    this.vehicleId,
  });

  /// النوع كما أرسله الخادم (يُعرض إن لم يكن معروفاً).
  final String rawType;
  final AssistantSourceType? type;
  final String? id;
  final String? label;
  final String? code;
  final String? sensorKey;
  final double? value;
  final String? unit;
  final DateTime? collectedAt;
  final AssistantInfoKind? kind;
  final String? note;
  final String? vehicleId;

  /// المفتاح الذي تشير إليه أقسام الرد (`sourceIds`).
  String get ref => id ?? code ?? sensorKey ?? rawType;

  static AssistantSource? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final rawType = _str(map['type']) ?? '';
    final id = _str(map['id'] ?? _pick(map, 'recordId'));
    final code = _str(map['code'])?.toUpperCase();
    final sensorKey = _str(_pick(map, 'sensorKey') ?? map['parameter']);
    if (rawType.isEmpty && id == null && code == null) return null;
    return AssistantSource(
      rawType: rawType,
      type: _sourceType(rawType),
      id: id,
      label: _str(map['label'] ?? map['title']),
      code: code,
      sensorKey: sensorKey,
      value: _finite(map['value']),
      unit: _str(map['unit']),
      collectedAt: _date(_pick(map, 'collectedAt') ??
          _pick(map, 'recordedAt') ??
          map['date'] ??
          _pick(map, 'sampledAt')),
      kind: _infoKind(map['kind'] ?? _pick(map, 'infoKind')),
      note: _str(map['note']),
      vehicleId: _str(_pick(map, 'vehicleId')),
    );
  }
}

/// إجراء مقترح من الخادم. لا يُنفَّذ إلا إن كان [type] من قائمة السماح
/// وتحقق التطبيق من معاملاته وملكيتها للمركبة.
class AssistantAction {
  const AssistantAction({
    required this.rawType,
    required this.label,
    this.type,
    this.targetId,
    this.targetIds = const <String>[],
    this.params = const <String, String>{},
  });

  final String rawType;
  final AssistantActionType? type;
  final String label;
  final String? targetId;
  final List<String> targetIds;

  /// معاملات نصية فقط (أي قيمة غير نصية/رقمية تُهمل).
  final Map<String, String> params;

  bool get supported => type != null;

  static AssistantAction? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final rawType = _str(map['type'] ?? map['action']);
    if (rawType == null) return null;
    final params = <String, String>{};
    final rawParams = map['params'] ?? map['parameters'];
    if (rawParams is Map) {
      for (final entry in rawParams.entries) {
        final value = entry.value;
        if (value is String || value is num || value is bool) {
          final text = '$value'.trim();
          if (text.isNotEmpty && text.length <= 200) {
            params['${entry.key}'] = text;
          }
        }
      }
    }
    return AssistantAction(
      rawType: rawType,
      type: AssistantActionType.parse(rawType),
      label: _str(map['label'] ?? map['title']) ?? rawType,
      targetId: _str(_pick(map, 'targetId')),
      targetIds: _texts(_pick(map, 'targetIds')),
      params: Map<String, String>.unmodifiable(params),
    );
  }
}

/// قسم من الرد مصنّف بنوع المعلومة.
class AssistantAnswerSection {
  const AssistantAnswerSection({
    required this.kind,
    required this.text,
    this.title,
    this.sourceRefs = const <String>[],
  });

  final AssistantInfoKind kind;
  final String? title;

  /// Markdown.
  final String text;
  final List<String> sourceRefs;

  static AssistantAnswerSection? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final kind = _infoKind(map['kind'] ?? map['type']);
    final text = _str(map['text'] ?? map['content'] ?? map['body']);
    if (kind == null || text == null) return null;
    return AssistantAnswerSection(
      kind: kind,
      title: _str(map['title']),
      text: text,
      sourceRefs: _texts(_pick(map, 'sourceIds') ?? _pick(map, 'sources')),
    );
  }
}

/// بطاقة كود عطل ضمن الرد.
class AssistantDtcCard {
  const AssistantDtcCard({
    required this.code,
    this.title,
    this.description,
    this.severity,
    this.state,
    this.ecu,
    this.system,
    this.firstSeen,
    this.lastSeen,
    this.occurrences,
    this.recordId,
    this.likelyCause,
    this.suspectedComponent,
    this.nextAction,
  });

  final String code;
  final String? title;
  final String? description;
  final FindingSeverity? severity;
  final DtcState? state;
  final String? ecu;
  final String? system;
  final DateTime? firstSeen;
  final DateTime? lastSeen;
  final int? occurrences;
  final String? recordId;

  /// حقول مختصرة اختيارية لكل كود (سبب مرجّح، مكوّن مشتبه به، خطوة تالية).
  final String? likelyCause;
  final String? suspectedComponent;
  final String? nextAction;

  static AssistantDtcCard? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final code = _str(map['code'])?.toUpperCase();
    if (code == null) return null;
    return AssistantDtcCard(
      code: code,
      title: _str(map['title']),
      description: _str(map['description']),
      severity: _assistantSeverity(map['severity']),
      state: _matchEnum(DtcState.values, map['state'] ?? map['status']),
      ecu: _str(map['ecu']),
      system: _str(map['system']),
      firstSeen: _date(_pick(map, 'firstSeen') ?? _pick(map, 'firstSeenAt')),
      lastSeen: _date(_pick(map, 'lastSeen') ?? _pick(map, 'lastSeenAt')),
      occurrences:
          _nonNegativeInt(map['occurrences'] ?? _pick(map, 'occurrenceCount')),
      recordId: _str(_pick(map, 'recordId') ?? map['id']),
      likelyCause: _capped(_pick(map, 'likelyCause'), maxLikelyCause),
      suspectedComponent:
          _capped(_pick(map, 'suspectedComponent'), maxSuspectedComponent),
      nextAction: _capped(_pick(map, 'nextAction'), maxNextAction),
    );
  }

  /// حدود الخادم لحقول البطاقة (AI_DIAGNOSTICS_FRONTEND_CHANGES §7).
  static const int maxLikelyCause = 90;
  static const int maxSuspectedComponent = 60;
  static const int maxNextAction = 130;

  /// نص أو `{text}`، مقصوصاً عند حدّه إن تجاوزه (الحقول اختيارية دائماً).
  static String? _capped(Object? raw, int max) {
    final text = raw is Map ? _str(raw['text']) : _str(raw);
    if (text == null) return null;
    final value = text.replaceAll(RegExp(r'\s+'), ' ');
    if (value.length <= max) return value;
    final cut = value.substring(0, max - 1);
    final space = cut.lastIndexOf(' ');
    return '${(space > max * 0.6 ? cut.substring(0, space) : cut).trimRight()}…';
  }
}

/// تقييم قراءة كما أعلنه الخادم.
enum AssistantReadingStatus { normal, attention, abnormal }

AssistantReadingStatus? _readingStatus(Object? raw) {
  switch (_normalized(raw)) {
    case 'normal':
    case 'ok':
    case 'withinrange':
      return AssistantReadingStatus.normal;
    case 'attention':
    case 'borderline':
    case 'warning':
      return AssistantReadingStatus.attention;
    case 'abnormal':
    case 'outofrange':
    case 'high':
    case 'low':
      return AssistantReadingStatus.abnormal;
  }
  return null;
}

/// بطاقة قراءة حساس ضمن الرد.
class AssistantSensorCard {
  const AssistantSensorCard({
    required this.key,
    this.label,
    this.value,
    this.unit,
    this.min,
    this.max,
    this.average,
    this.sampledAt,
    this.periodStart,
    this.periodEnd,
    this.status,
    this.referenceRange,
    this.isLive,
  });

  final String key;
  final String? label;
  final double? value;
  final String? unit;
  final double? min;
  final double? max;
  final double? average;
  final DateTime? sampledAt;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final AssistantReadingStatus? status;
  final String? referenceRange;

  /// true: قراءة حية مرفقة؛ false: تاريخية؛ null: لم يحدد الخادم.
  final bool? isLive;

  static AssistantSensorCard? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final key = _str(map['parameter'] ?? map['key'] ?? _pick(map, 'sensorKey'));
    if (key == null) return null;
    return AssistantSensorCard(
      key: key,
      label: _str(map['label']),
      value: _finite(map['value']),
      unit: _str(map['unit']),
      min: _finite(map['min']),
      max: _finite(map['max']),
      average: _finite(map['avg'] ?? map['average'] ?? map['mean']),
      sampledAt: _date(_pick(map, 'sampledAt') ?? _pick(map, 'recordedAt')),
      periodStart: _date(_pick(map, 'periodStart') ?? _pick(map, 'from')),
      periodEnd: _date(_pick(map, 'periodEnd') ?? map['to']),
      status: _readingStatus(map['status']),
      referenceRange: _str(_pick(map, 'referenceRange')),
      isLive: _bool(_pick(map, 'isLive') ?? map['live']),
    );
  }
}

/// بطاقة صيانة ضمن الرد.
class AssistantMaintenanceCard {
  const AssistantMaintenanceCard({
    required this.title,
    this.id,
    this.state,
    this.nextDueKm,
    this.remainingKm,
    this.nextDueDate,
    this.lastDoneAt,
    this.lastDoneKm,
    this.note,
  });

  final String title;
  final String? id;

  /// ok / upcoming / dueNow / overdue / unknown (نص كما أرسله الخادم).
  final String? state;
  final double? nextDueKm;
  final double? remainingKm;
  final DateTime? nextDueDate;
  final DateTime? lastDoneAt;
  final double? lastDoneKm;
  final String? note;

  static AssistantMaintenanceCard? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final title = _str(map['title'] ?? map['name']);
    if (title == null) return null;
    return AssistantMaintenanceCard(
      title: title,
      id: _str(map['id'] ?? _pick(map, 'recordId') ?? _pick(map, 'itemId')),
      state: _str(map['state'] ?? map['status']),
      nextDueKm: _finite(_pick(map, 'nextDueKm')),
      remainingKm: _finite(_pick(map, 'remainingKm')),
      nextDueDate: _date(_pick(map, 'nextDueDate')),
      lastDoneAt: _date(_pick(map, 'lastDoneAt')),
      lastDoneKm: _finite(_pick(map, 'lastDoneKm')),
      note: _str(map['note']),
    );
  }
}

/// نقطة في سلسلة تاريخية.
class AssistantChartPoint {
  const AssistantChartPoint(this.value, {this.at});
  final double value;
  final DateTime? at;
}

/// سلسلة قراءات تاريخية لرسمها (من الخادم، من بيانات مسجّلة فعلاً).
class AssistantChart {
  const AssistantChart({
    required this.key,
    required this.points,
    this.label,
    this.unit,
  });

  final String key;
  final String? label;
  final String? unit;
  final List<AssistantChartPoint> points;

  static AssistantChart? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final key = _str(map['parameter'] ?? map['key'] ?? _pick(map, 'sensorKey'));
    final rawPoints = map['points'] ?? map['series'];
    if (key == null || rawPoints is! List) return null;
    final points = <AssistantChartPoint>[];
    for (final item in rawPoints) {
      if (item is num) {
        final value = _finite(item);
        if (value != null) points.add(AssistantChartPoint(value));
      } else if (item is Map) {
        final value = _finite(item['value'] ?? item['v']);
        if (value != null) {
          points.add(AssistantChartPoint(value,
              at: _date(item['at'] ??
                  item['t'] ??
                  _pick(Map<String, dynamic>.from(item), 'recordedAt'))));
        }
      }
    }
    if (points.isEmpty) return null;
    return AssistantChart(
      key: key,
      label: _str(map['label']),
      unit: _str(map['unit']),
      points: List<AssistantChartPoint>.unmodifiable(points),
    );
  }
}

/// ملخص صحة المركبة ضمن الرد.
class AssistantHealthSummary {
  const AssistantHealthSummary({
    this.score,
    this.status,
    this.activeFaults,
    this.generatedAt,
    this.note,
  });

  final double? score;
  final String? status;
  final int? activeFaults;
  final DateTime? generatedAt;
  final String? note;

  static AssistantHealthSummary? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final summary = AssistantHealthSummary(
      score: _score(map['score'] ?? _pick(map, 'overallScore')),
      status: _str(map['status']),
      activeFaults: _nonNegativeInt(_pick(map, 'activeFaults')),
      generatedAt: _date(_pick(map, 'generatedAt')),
      note: _str(map['note']),
    );
    if (summary.score == null &&
        summary.status == null &&
        summary.activeFaults == null &&
        summary.note == null) {
      return null;
    }
    return summary;
  }
}

/// ملخص مرفق ظهر مع رسالة المستخدم (للعرض في الفقاعة).
class AssistantAttachmentRef {
  const AssistantAttachmentRef({
    required this.type,
    required this.id,
    required this.label,
  });

  final AssistantAttachmentType type;
  final String id;
  final String label;

  Map<String, dynamic> toJson() =>
      <String, dynamic>{'type': type.name, 'id': id, 'label': label};

  static AssistantAttachmentRef? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final type = _matchEnum(AssistantAttachmentType.values, map['type']);
    final id = _str(map['id']);
    if (type == null || id == null) return null;
    return AssistantAttachmentRef(
        type: type, id: id, label: _str(map['label']) ?? id);
  }
}

// ============================================================
// الرسالة
// ============================================================

class AssistantMessage {
  const AssistantMessage({
    required this.id,
    required this.conversationId,
    required this.vehicleId,
    required this.role,
    required this.status,
    required this.content,
    this.createdAt,
    this.requestId,
    this.severity,
    this.confidenceLevel,
    this.confidence,
    this.dataSufficiency,
    this.dataAsOf,
    this.sections = const <AssistantAnswerSection>[],
    this.sources = const <AssistantSource>[],
    this.suggestedActions = const <AssistantAction>[],
    this.followUpQuestions = const <String>[],
    this.limitations = const <String>[],
    this.recommendedTests = const <String>[],
    this.dtcCards = const <AssistantDtcCard>[],
    this.sensorCards = const <AssistantSensorCard>[],
    this.maintenanceCards = const <AssistantMaintenanceCard>[],
    this.charts = const <AssistantChart>[],
    this.healthSummary,
    this.attachments = const <AssistantAttachmentRef>[],
    this.feedback,
    this.errorMessage,
    this.local = false,
  });

  final String id;
  final String conversationId;
  final String vehicleId;
  final AssistantRole role;
  final AssistantMessageStatus status;

  /// نص الرسالة (Markdown لردود المساعد).
  final String content;
  final DateTime? createdAt;
  final String? requestId;
  final FindingSeverity? severity;
  final AssistantConfidence? confidenceLevel;

  /// 0..1 إن أرسله الخادم.
  final double? confidence;
  final AssistantDataSufficiency? dataSufficiency;

  /// أحدث تاريخ للبيانات التي بُني عليها الرد (عمر البيانات — §17).
  final DateTime? dataAsOf;
  final List<AssistantAnswerSection> sections;
  final List<AssistantSource> sources;
  final List<AssistantAction> suggestedActions;
  final List<String> followUpQuestions;
  final List<String> limitations;
  final List<String> recommendedTests;
  final List<AssistantDtcCard> dtcCards;
  final List<AssistantSensorCard> sensorCards;
  final List<AssistantMaintenanceCard> maintenanceCards;
  final List<AssistantChart> charts;
  final AssistantHealthSummary? healthSummary;
  final List<AssistantAttachmentRef> attachments;
  final AssistantFeedbackType? feedback;
  final String? errorMessage;

  /// رسالة أنشأها التطبيق ولم يؤكدها الخادم بعد (معرّفها محلي).
  final bool local;

  bool get isUser => role == AssistantRole.user;
  bool get isAssistant => role == AssistantRole.assistant;
  bool get inProgress =>
      status == AssistantMessageStatus.sending ||
      status == AssistantMessageStatus.pending ||
      status == AssistantMessageStatus.streaming;

  AssistantMessage copyWith({
    String? id,
    String? conversationId,
    AssistantMessageStatus? status,
    String? content,
    DateTime? createdAt,
    AssistantFeedbackType? feedback,
    bool clearFeedback = false,
    String? errorMessage,
    bool clearError = false,
    bool? local,
    List<AssistantAttachmentRef>? attachments,
  }) =>
      AssistantMessage(
        id: id ?? this.id,
        conversationId: conversationId ?? this.conversationId,
        vehicleId: vehicleId,
        role: role,
        status: status ?? this.status,
        content: content ?? this.content,
        createdAt: createdAt ?? this.createdAt,
        requestId: requestId,
        severity: severity,
        confidenceLevel: confidenceLevel,
        confidence: confidence,
        dataSufficiency: dataSufficiency,
        dataAsOf: dataAsOf,
        sections: sections,
        sources: sources,
        suggestedActions: suggestedActions,
        followUpQuestions: followUpQuestions,
        limitations: limitations,
        recommendedTests: recommendedTests,
        dtcCards: dtcCards,
        sensorCards: sensorCards,
        maintenanceCards: maintenanceCards,
        charts: charts,
        healthSummary: healthSummary,
        attachments: attachments ?? this.attachments,
        feedback: clearFeedback ? null : (feedback ?? this.feedback),
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        local: local ?? this.local,
      );

  /// يحلل رسالة من الخادم. null إن غاب المعرّف أو الدور أو هوية المركبة.
  static AssistantMessage? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final id = _str(_pick(map, 'messageId') ?? map['id']);
    final role = _matchEnum(AssistantRole.values, map['role']);
    final vehicleId = _str(_pick(map, 'vehicleId'));
    final conversationId = _str(_pick(map, 'conversationId'));
    if (id == null ||
        role == null ||
        vehicleId == null ||
        conversationId == null) {
      return null;
    }
    final content =
        _str(map['content'] ?? map['answer'] ?? map['text'] ?? map['message']);
    final structured = map['components'] is Map
        ? Map<String, dynamic>.from(map['components'] as Map)
        : map;
    return AssistantMessage(
      id: id,
      conversationId: conversationId,
      vehicleId: vehicleId,
      role: role,
      status: _assistantStatus(map['status']) ??
          (content == null
              ? AssistantMessageStatus.pending
              : AssistantMessageStatus.completed),
      content: content ?? '',
      createdAt: _date(_pick(map, 'createdAt')),
      requestId: _str(_pick(map, 'requestId')),
      severity: _assistantSeverity(map['severity']),
      confidenceLevel: _confidenceLevel(_pick(map, 'confidenceLevel')),
      confidence: _unit(map['confidence']),
      dataSufficiency: _sufficiency(_pick(map, 'dataSufficiency')),
      dataAsOf: _date(_pick(map, 'dataAsOf')),
      sections: List<AssistantAnswerSection>.unmodifiable(
          _objects(map['sections'], AssistantAnswerSection.fromJson)),
      sources: List<AssistantSource>.unmodifiable(_objects(
          map['sources'] ?? map['evidence'], AssistantSource.fromJson)),
      suggestedActions: List<AssistantAction>.unmodifiable(
          _objects(_pick(map, 'suggestedActions'), AssistantAction.fromJson)),
      followUpQuestions: _texts(_pick(map, 'followUpQuestions')),
      limitations: _texts(map['limitations']),
      recommendedTests: _texts(_pick(map, 'recommendedTests')),
      dtcCards: List<AssistantDtcCard>.unmodifiable(_objects(
          structured['dtcs'] ?? _pick(structured, 'dtcCards'),
          AssistantDtcCard.fromJson)),
      sensorCards: List<AssistantSensorCard>.unmodifiable(_objects(
          structured['sensors'] ?? _pick(structured, 'sensorReadings'),
          AssistantSensorCard.fromJson)),
      maintenanceCards: List<AssistantMaintenanceCard>.unmodifiable(_objects(
          structured['maintenance'] ?? _pick(structured, 'maintenanceItems'),
          AssistantMaintenanceCard.fromJson)),
      charts: List<AssistantChart>.unmodifiable(
          _objects(structured['charts'], AssistantChart.fromJson)),
      healthSummary:
          AssistantHealthSummary.fromJson(_pick(structured, 'healthSummary')),
      attachments: List<AssistantAttachmentRef>.unmodifiable(
          _objects(map['attachments'], AssistantAttachmentRef.fromJson)),
      feedback: AssistantFeedbackType.parse(map['feedback']),
      errorMessage: _str(_pick(map, 'errorMessage') ?? map['error']),
    );
  }
}

/// نتيجة إرسال رسالة بلا بث: إما الرد مكتملاً أو حالة طلب معلّق.
class AssistantExchange {
  const AssistantExchange({
    required this.requestId,
    required this.status,
    this.userMessage,
    this.assistantMessage,
    this.conversationId,
  });

  final String requestId;
  final AssistantMessageStatus status;
  final AssistantMessage? userMessage;
  final AssistantMessage? assistantMessage;
  final String? conversationId;

  static AssistantExchange fromJson(Map<String, dynamic> map,
      {required String requestId}) {
    final assistant = AssistantMessage.fromJson(
        _pick(map, 'assistantMessage') ?? map['message'] ?? map['reply']);
    final user = AssistantMessage.fromJson(_pick(map, 'userMessage'));
    return AssistantExchange(
      requestId: _str(_pick(map, 'requestId')) ?? requestId,
      status: _assistantStatus(map['status']) ??
          (assistant == null
              ? AssistantMessageStatus.pending
              : assistant.status),
      userMessage: user,
      assistantMessage: assistant,
      conversationId: _str(_pick(map, 'conversationId')),
    );
  }
}

/// حالة طلب تحليل (`GET .../assistant/requests/{requestId}`).
class AssistantRequestStatus {
  const AssistantRequestStatus({
    required this.requestId,
    required this.status,
    this.stage,
    this.message,
    this.errorMessage,
    this.retryable,
  });

  final String requestId;
  final AssistantMessageStatus status;

  /// مرحلة المعالجة: retrieving_context / analyzing / generating …
  final String? stage;
  final AssistantMessage? message;
  final String? errorMessage;
  final bool? retryable;

  bool get finished =>
      status == AssistantMessageStatus.completed ||
      status == AssistantMessageStatus.failed ||
      status == AssistantMessageStatus.cancelled;

  static AssistantRequestStatus fromJson(Map<String, dynamic> map,
      {required String requestId}) {
    final message = AssistantMessage.fromJson(
        _pick(map, 'assistantMessage') ?? map['message']);
    final error = map['error'];
    return AssistantRequestStatus(
      requestId: _str(_pick(map, 'requestId')) ?? requestId,
      status: _assistantStatus(map['status']) ??
          (message?.status ?? AssistantMessageStatus.pending),
      stage: _str(map['stage']),
      message: message,
      errorMessage: error is Map
          ? _str(error['message'])
          : _str(error ?? _pick(map, 'errorMessage')),
      retryable: error is Map ? _bool(error['retryable']) : null,
    );
  }
}

/// موضوع المحادثة: مركبة (`vehicle:<id>`) أو أسطول كامل (`fleet:<id>`).
bool isAssistantScope(String id) =>
    (id.startsWith('vehicle:') && id.length > 'vehicle:'.length) ||
    (id.startsWith('fleet:') && id.length > 'fleet:'.length);

/// سؤال مقترح.
class AssistantSuggestion {
  const AssistantSuggestion({
    required this.text,
    required this.origin,
    this.category,
    this.reason,
    this.attachments = const <AssistantAttachment>[],
  });

  final String text;
  final AssistantSuggestionOrigin origin;

  /// diagnostic / maintenance / live / history / safety / general.
  final String? category;

  /// لماذا اقتُرح (مثل "عطل نشط P0300") — للعرض فقط.
  final String? reason;

  /// سياق يُرفق تلقائياً عند اختيار الاقتراح (من بيانات فعلية).
  final List<AssistantAttachment> attachments;

  static AssistantSuggestion? fromJson(Object? raw) {
    if (raw is String) {
      final text = _str(raw);
      return text == null
          ? null
          : AssistantSuggestion(
              text: text, origin: AssistantSuggestionOrigin.server);
    }
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final text = _str(map['text'] ?? map['question']);
    if (text == null) return null;
    return AssistantSuggestion(
      text: text,
      origin: AssistantSuggestionOrigin.server,
      category: _str(map['category']),
      reason: _str(map['reason']),
    );
  }
}

// ============================================================
// البث (Server-Sent Events)
// ============================================================

enum AssistantStreamEventType { ack, status, delta, message, error, done }

class AssistantStreamEvent {
  const AssistantStreamEvent({
    required this.type,
    this.requestId,
    this.seq,
    this.text,
    this.stage,
    this.message,
    this.userMessage,
    this.conversationId,
    this.userMessageId,
    this.assistantMessageId,
    this.errorCode,
    this.errorMessage,
    this.retryable,
  });

  final AssistantStreamEventType type;
  final String? requestId;
  final int? seq;
  final String? text;
  final String? stage;
  final AssistantMessage? message;
  final AssistantMessage? userMessage;
  final String? conversationId;
  final String? userMessageId;
  final String? assistantMessageId;
  final String? errorCode;
  final String? errorMessage;
  final bool? retryable;

  /// null لأي حدث غير معروف أو بيانات غير صالحة (يُتجاهل).
  static AssistantStreamEvent? parse(String event, Object? data) {
    final type = _matchEnum(AssistantStreamEventType.values, event);
    if (type == null) return null;
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    switch (type) {
      case AssistantStreamEventType.ack:
        return AssistantStreamEvent(
          type: type,
          requestId: _str(_pick(map, 'requestId')),
          conversationId: _str(_pick(map, 'conversationId')),
          userMessageId: _str(_pick(map, 'userMessageId')),
          assistantMessageId: _str(_pick(map, 'assistantMessageId')),
          userMessage: AssistantMessage.fromJson(_pick(map, 'userMessage')),
        );
      case AssistantStreamEventType.status:
        return AssistantStreamEvent(
            type: type,
            requestId: _str(_pick(map, 'requestId')),
            stage: _str(map['stage']));
      case AssistantStreamEventType.delta:
        final text = map['text'] ?? map['delta'];
        if (text is! String) return null;
        return AssistantStreamEvent(
          type: type,
          requestId: _str(_pick(map, 'requestId')),
          seq: _nonNegativeInt(map['seq']),
          text: text,
        );
      case AssistantStreamEventType.message:
        final message = AssistantMessage.fromJson(
            _pick(map, 'assistantMessage') ?? map['message'] ?? map);
        if (message == null) return null;
        return AssistantStreamEvent(
          type: type,
          requestId: _str(_pick(map, 'requestId')) ?? message.requestId,
          message: message,
          userMessage: AssistantMessage.fromJson(_pick(map, 'userMessage')),
        );
      case AssistantStreamEventType.error:
        return AssistantStreamEvent(
          type: type,
          requestId: _str(_pick(map, 'requestId')),
          errorCode: _str(map['code']),
          errorMessage: _str(map['message']),
          retryable: _bool(map['retryable']),
        );
      case AssistantStreamEventType.done:
        return AssistantStreamEvent(
            type: type, requestId: _str(_pick(map, 'requestId')));
    }
  }
}

// ============================================================
// السياق المرفق (من التطبيق إلى الخادم)
// ============================================================

/// قراءة واحدة في لقطة بيانات حية.
class AssistantLiveReading {
  const AssistantLiveReading({
    required this.parameter,
    required this.label,
    required this.value,
    required this.unit,
    required this.unitLabel,
    required this.source,
    required this.sampledAt,
    this.pid,
    this.min,
    this.max,
    this.average,
    this.count,
  });

  final String parameter;
  final String label;
  final num value;

  /// رمز وحدة موحّد للعقد (celsius، rpm، kph، volt، percent…).
  final String unit;

  /// الوحدة كما تعرضها الواجهة (°C، RPM…).
  final String unitLabel;

  /// obd (رد ECU) أو adapter (مقاس بالجهاز).
  final String source;
  final DateTime sampledAt;
  final int? pid;
  final num? min;
  final num? max;
  final double? average;
  final int? count;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'parameter': parameter,
        'label': label,
        'value': value,
        'unit': unit,
        'unitLabel': unitLabel,
        'source': source,
        'sampledAt': sampledAt.toUtc().toIso8601String(),
        if (pid != null) 'pid': pid,
        if (min != null) 'min': min,
        if (max != null) 'max': max,
        if (average != null) 'avg': average,
        if (count != null) 'count': count,
      };
}

/// نوع لقطة البيانات الحية.
enum AssistantLiveSnapshotMode {
  /// آخر قيمة حديثة لكل حساس مختار.
  instant,

  /// ملخص منذ بداية جلسة القراءة الحية الحالية (أدنى/أعلى/متوسط).
  session,

  /// ملخص تسجيل محفوظ (فترة محددة).
  recording,
}

/// لقطة قراءات مأخوذة من خدمة البيانات الحية الحالية (لا أوامر OBD جديدة).
class AssistantLiveSnapshot {
  const AssistantLiveSnapshot({
    required this.mode,
    required this.capturedAt,
    required this.readings,
    this.windowStart,
    this.windowEnd,
    this.operatingCondition,
    this.operatingConditionLabel,
    this.excludedStale = const <String>[],
    this.recordingId,
  });

  final AssistantLiveSnapshotMode mode;
  final DateTime capturedAt;
  final List<AssistantLiveReading> readings;
  final DateTime? windowStart;
  final DateTime? windowEnd;

  /// اسم الظرف من `OperatingCondition` (idle، cruise…) إن صُنّف.
  final String? operatingCondition;
  final String? operatingConditionLabel;

  /// مفاتيح استُبعدت لأنها قديمة (لا تُعرض كقراءات حالية).
  final List<String> excludedStale;
  final String? recordingId;

  bool get isLive => mode != AssistantLiveSnapshotMode.recording;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'available': true,
        'mode': mode.name,
        'isLive': isLive,
        'capturedAt': capturedAt.toUtc().toIso8601String(),
        if (windowStart != null)
          'windowStart': windowStart!.toUtc().toIso8601String(),
        if (windowEnd != null)
          'windowEnd': windowEnd!.toUtc().toIso8601String(),
        if (operatingCondition != null)
          'operatingCondition': operatingCondition,
        if (recordingId != null) 'recordingId': recordingId,
        'readings': [for (final reading in readings) reading.toJson()],
        if (excludedStale.isNotEmpty) 'excludedStale': excludedStale,
      };
}

/// عنصر سياق يرفقه المستخدم برسالته.
///
/// [id] معرّف السجل الفعلي (أو الكود للأعطال، أو مفتاح الحساس). [inline]
/// ملخص مختصر يُرسل فقط إن لم يكن السجل مؤكداً على الخادم.
class AssistantAttachment {
  const AssistantAttachment({
    required this.type,
    required this.id,
    required this.vehicleId,
    required this.label,
    this.subtitle,
    this.collectedAt,
    this.syncStatus = AssistantSyncStatus.unknown,
    this.inline,
    this.snapshot,
    this.sessionId,
  });

  final AssistantAttachmentType type;
  final String id;
  final String vehicleId;
  final String label;
  final String? subtitle;
  final DateTime? collectedAt;
  final AssistantSyncStatus syncStatus;
  final Map<String, dynamic>? inline;
  final AssistantLiveSnapshot? snapshot;

  /// الجلسة التي ينتمي إليها كود/إطار تجميد إن عُرفت.
  final String? sessionId;

  String get key => '${type.name}:$id';

  AssistantAttachmentRef get ref =>
      AssistantAttachmentRef(type: type, id: id, label: label);
}

/// مستوى تفصيل رد المساعد: مختصر افتراضياً، ومفصّل حين يطلب المستخدم ذلك.
enum AIResponseDetailMode {
  concise,
  detailed;

  static final RegExp _wantsDetail = RegExp(
    r'بالتفصيل|بتفصيل|تفصيلي|مفصّل|مفصل|تفاصيل\s+أكثر|مزيد(?:اً|ا)?\s+من\s+(?:ال)?(?:تفاصيل|شرح)'
    r'|اشرح\s+(?:لي\s+)?أكثر|وضّح\s+أكثر|وضح\s+أكثر|خطوة\s+بخطوة|توسّع|توسع'
    r'|\bin\s+(?:more\s+)?detail\b|\bmore\s+details?\b|\bdetailed\b|\belaborate\b'
    r'|\bexplain\s+(?:it\s+|this\s+)?(?:more|further|fully)\b|\bstep[\s-]by[\s-]step\b'
    r'|\bfull\s+explanation\b',
    caseSensitive: false,
  );

  /// من نص السؤال نفسه («اشرح بالتفصيل»، "in detail"…).
  static AIResponseDetailMode forQuestion(String? question) =>
      question != null && _wantsDetail.hasMatch(question) ? detailed : concise;
}

/// طلب رسالة جديدة (الحمولة المرسلة إلى الخادم — §16، §19.4).
class AssistantMessageRequest {
  AssistantMessageRequest({
    required this.vehicleId,
    required this.conversationId,
    required this.requestId,
    required String message,
    required this.language,
    this.source,
    this.attachments = const <AssistantAttachment>[],
    this.liveDataUnavailableReason,
    AIResponseDetailMode? detailMode,
  })  : message = message.trim(),
        detailMode = detailMode ?? AIResponseDetailMode.forQuestion(message) {
    if (!isAssistantScope(vehicleId)) {
      throw ArgumentError('vehicleId must be a registered vehicle id');
    }
    if (conversationId.trim().isEmpty || requestId.trim().isEmpty) {
      throw ArgumentError('conversationId and requestId are required');
    }
    if (this.message.isEmpty || this.message.length > maxMessageLength) {
      throw ArgumentError('message must be 1..$maxMessageLength characters');
    }
    if (attachments.length > maxAttachments) {
      throw ArgumentError('at most $maxAttachments attachments');
    }
    for (final attachment in attachments) {
      if (attachment.vehicleId != vehicleId) {
        throw ArgumentError('attachment belongs to another vehicle');
      }
    }
    if (language != 'ar' && language != 'en') {
      throw ArgumentError('language must be ar or en');
    }
  }

  static const int maxMessageLength = 4000;
  static const int maxAttachments = 20;

  final String vehicleId;
  final String conversationId;
  final String requestId;
  final String message;
  final String language;

  /// الشاشة التي فُتح منها المساعد (vehicle_dashboard، dtc_details…).
  final String? source;
  final List<AssistantAttachment> attachments;

  /// سبب عدم توفر البيانات الحية (لا اتصال بالمركبة…)، إن لم تُرفق لقطة.
  final String? liveDataUnavailableReason;

  /// مستوى التفصيل المطلوب من الخادم (يُستنتج من السؤال).
  final AIResponseDetailMode detailMode;

  /// الجسم يُبنى مرة واحدة: إعادة المحاولة بالمفتاح نفسه (`Idempotency-Key`)
  /// ترسل الجسم نفسه حرفياً، وإلا أجاب الخادم `409 IDEMPOTENCY_KEY_REUSED`.
  /// `responseMode` يُرسل دائماً صراحةً (غيابه و`concise` جسمان مختلفان).
  late final Map<String, dynamic> _body = Map.unmodifiable(_buildBody());

  Map<String, dynamic> toJson() => _body;

  Map<String, dynamic> _buildBody() {
    List<String> idsOf(AssistantAttachmentType type) => <String>[
          for (final item in attachments)
            if (item.type == type) item.id,
        ];
    final snapshot = attachments
        .where((item) => item.type == AssistantAttachmentType.liveSnapshot)
        .map((item) => item.snapshot)
        .whereType<AssistantLiveSnapshot>()
        .firstOrNull;
    final local = <Map<String, dynamic>>[
      for (final item in attachments)
        if (item.inline != null &&
            item.syncStatus != AssistantSyncStatus.synced)
          <String, dynamic>{
            'type': item.type.name,
            'id': item.id,
            'source': 'app',
            if (item.collectedAt != null)
              'collectedAt': item.collectedAt!.toUtc().toIso8601String(),
            'syncStatus': item.syncStatus.wireName,
            'data': item.inline,
          },
    ];
    if (vehicleId.startsWith('fleet:')) {
      // الخادم يقرأ سيارات الأسطول بنفسه، ولا يستعمل سياق الهاتف.
      return <String, dynamic>{
        'vehicleId': vehicleId,
        'conversationId': conversationId,
        'requestId': requestId,
        'message': message,
        'language': language,
        'responseMode': detailMode.name,
        'context': const <String, dynamic>{},
        'liveData': const <String, dynamic>{
          'available': false,
          'reason': 'fleet',
        },
      };
    }
    return <String, dynamic>{
      'vehicleId': vehicleId,
      'conversationId': conversationId,
      'requestId': requestId,
      'message': message,
      'language': language,
      'responseMode': detailMode.name,
      'context': <String, dynamic>{
        if (source != null) 'source': source,
        'diagnosticSessionIds':
            idsOf(AssistantAttachmentType.diagnosticSession),
        'maintenanceRecordIds':
            idsOf(AssistantAttachmentType.maintenanceRecord),
        'maintenancePlanItemIds':
            idsOf(AssistantAttachmentType.maintenancePlanItem),
        'faultReferences': <Map<String, dynamic>>[
          for (final item in attachments)
            if (item.type == AssistantAttachmentType.dtc)
              <String, dynamic>{
                'code': item.id,
                if (item.sessionId != null) 'sessionId': item.sessionId,
                if (item.inline?['recordId'] != null)
                  'recordId': item.inline!['recordId'],
                if (item.inline?['state'] != null)
                  'state': item.inline!['state'],
              },
        ],
        'freezeFrameReferences': <Map<String, dynamic>>[
          for (final item in attachments)
            if (item.type == AssistantAttachmentType.freezeFrame)
              <String, dynamic>{
                'id': item.id,
                if (item.sessionId != null) 'sessionId': item.sessionId,
              },
        ],
        'sensorReferences': <Map<String, dynamic>>[
          for (final item in attachments)
            if (item.type == AssistantAttachmentType.sensor)
              <String, dynamic>{'key': item.id, 'label': item.label},
        ],
        'liveRecordingIds': idsOf(AssistantAttachmentType.liveRecording),
        'tripIds': idsOf(AssistantAttachmentType.trip),
        'analysisIds': idsOf(AssistantAttachmentType.aiAnalysis),
        'notificationIds': idsOf(AssistantAttachmentType.notification),
        'reportIds': idsOf(AssistantAttachmentType.diagnosticReport),
        'includeBaseline': attachments
            .any((item) => item.type == AssistantAttachmentType.baselineReport),
        'includeHealthScore': attachments
            .any((item) => item.type == AssistantAttachmentType.healthScore),
        if (local.isNotEmpty) 'localRecords': local,
      },
      'liveData': snapshot != null
          ? snapshot.toJson()
          : <String, dynamic>{
              'available': false,
              if (liveDataUnavailableReason != null)
                'reason': liveDataUnavailableReason,
            },
    };
  }
}
