/// نماذج استجابة خدمة تحليل أكواد الأعطال:
/// `POST https://backend-obd.onrender.com/api/analyze/dtc`
///
/// الحقول الأساسية مطابقة حرفياً لـ `AnalyzeDtcSchema` و`DtcFaultSchema`
/// المرسلين من الخادم. الحقول المنظّمة المختصرة (`summary`، `likelyCauses`،
/// `nextAction`…) اختيارية: وصفها في
/// `AI_DIAGNOSTICS_AND_ASSISTANT_BACKEND_REQUIREMENTS.md`، والنتائج القديمة
/// المحفوظة بلا هذه الحقول تبقى صالحة كما هي.
library;

import 'fault_insight.dart';

/// صيغة كود العطل المقبولة لدى الخادم (SAE J2012): حرف النظام ثم رقم من 0
/// إلى 3 ثم ثلاث خانات ست عشرية. `P4000` وما شابهه غير صالح.
final RegExp dtcCodePattern = RegExp(r'^[PCBU][0-3][0-9A-F]{3}$');

bool isValidDtcCode(String code) =>
    dtcCodePattern.hasMatch(code.trim().toUpperCase());

double? _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int? _asInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

List<String> _asStringList(dynamic value) {
  if (value is! List) return const <String>[];
  return value
      .map((item) => item?.toString() ?? '')
      .where((item) => item.trim().isNotEmpty)
      .toList(growable: false);
}

String? _asText(dynamic value) {
  if (value == null || value is Map || value is List) return null;
  final text = '$value'.trim();
  return text.isEmpty || text.toLowerCase() == 'null' ? null : text;
}

/// نص أو كائن `{text|description|action|name: ...}` → النص.
String? _asTextOrField(dynamic value) {
  if (value is! Map) return _asText(value);
  for (final key in const ['text', 'description', 'action', 'title', 'name']) {
    final text = _asText(value[key]);
    if (text != null) return text;
  }
  return null;
}

List<String> _asTextList(dynamic value) {
  final items = value is List ? value : <dynamic>[value];
  return <String>[
    for (final item in items)
      if (_asTextOrField(item) case final String text) text,
  ];
}

/// عطل واحد من `faults` في الاستجابة.
///
/// ملاحظة: عند فشل تحليل كود معيّن يرسل الخادم كائناً مختصراً
/// `{code, success: false, error}` بدل `DtcFaultSchema` الكامل؛
/// لذلك كل حقول التفاصيل هنا قابلة للعدم.
class DtcFault {
  const DtcFault({
    required this.code,
    this.success = true,
    this.error,
    this.category,
    this.type,
    this.nameEn,
    this.title,
    this.description,
    this.system,
    this.meaning,
    this.severity,
    this.severityPercentage,
    this.severityExplanation,
    this.possibleCauses = const <String>[],
    this.possibleSymptoms = const <String>[],
    this.diagnosticSteps = const <String>[],
    this.solutions = const <String>[],
    this.status,
    this.confidence,
    this.observationId,
    this.module,
    this.statuses = const <String>[],
    this.summary,
    this.severityReason,
    this.likelyCauses = const <String>[],
    this.suspectedComponents = const <SuspectedComponent>[],
    this.nextAction,
    this.repairAction,
    this.replacementCondition,
    this.evidenceIds = const <String>[],
    this.safetyNote,
  });

  /// قاعدة واحدة للعطل «الحرج» من تحليل الخادم، لكل الشاشات والتنبيهات.
  bool get isCritical =>
      !failed &&
      ((severityPercentage ?? 0) >= 85 ||
          faultSeverityOf(severity) == FaultSeverityLevel.critical ||
          nextAction?.kind == FaultActionKind.stopDriving);

  final String code;
  final bool success;
  final String? error;

  final String? category;
  final String? type;
  final String? nameEn;
  final String? title;
  final String? description;
  final String? system;
  final String? meaning;
  final String? severity;
  final double? severityPercentage;
  final String? severityExplanation;
  final List<String> possibleCauses;
  final List<String> possibleSymptoms;
  final List<String> diagnosticSteps;
  final List<String> solutions;
  final String? status;
  final double? confidence;

  // ---- الحقول المنظّمة المختصرة (اختيارية) ----

  /// `FaultObservation.id` كما أرسله التطبيق («الكود|وحدة التحكم»).
  final String? observationId;

  /// وحدة التحكم (ECU) التي يخصّها هذا التحليل، إن حدّدها الخادم.
  final String? module;
  final List<String> statuses;
  final String? summary;
  final String? severityReason;
  final List<String> likelyCauses;
  final List<SuspectedComponent> suspectedComponents;
  final FaultAction? nextAction;
  final FaultAction? repairAction;
  final String? replacementCondition;
  final List<String> evidenceIds;
  final String? safetyNote;

  bool get failed => success == false;

  /// مدخل فشل لأن الكود نفسه غير صالح الصيغة (لا لتعذّر التحليل).
  bool get invalidCode => failed && !isValidDtcCode(code);

  /// نسخة قابلة للحفظ من نتيجة التحليل كما وصلت من الخادم. تحفظ داخل
  /// جلسة الفحص حتى لا تضيع الأسباب والشروحات بعد إغلاق التطبيق.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'success': success,
        'error': error,
        'category': category,
        'type': type,
        'nameEn': nameEn,
        'title': title,
        'description': description,
        'system': system,
        'meaning': meaning,
        'severity': severity,
        'severityPercentage': severityPercentage,
        'severityExplanation': severityExplanation,
        'possibleCauses': possibleCauses,
        'possibleSymptoms': possibleSymptoms,
        'diagnosticSteps': diagnosticSteps,
        'solutions': solutions,
        'status': status,
        'confidence': confidence,
        // لا تُكتب الحقول الاختيارية الغائبة: شكل النتائج القديمة لا يتغيّر.
        if (observationId != null) 'observationId': observationId,
        if (module != null) 'module': module,
        if (statuses.isNotEmpty) 'statuses': statuses,
        if (summary != null) 'summary': summary,
        if (severityReason != null) 'severityReason': severityReason,
        if (likelyCauses.isNotEmpty) 'likelyCauses': likelyCauses,
        if (suspectedComponents.isNotEmpty)
          'suspectedComponents':
              suspectedComponents.map((item) => item.toJson()).toList(),
        if (nextAction != null) 'nextAction': nextAction!.toJson(),
        if (repairAction != null) 'repairAction': repairAction!.toJson(),
        if (replacementCondition != null)
          'replacementCondition': replacementCondition,
        if (evidenceIds.isNotEmpty) 'evidenceIds': evidenceIds,
        if (safetyNote != null) 'safetyNote': safetyNote,
      };

  factory DtcFault.fromJson(Map<String, dynamic> json) {
    return DtcFault(
      code: json['code']?.toString() ?? '',
      success: json['success'] is bool ? json['success'] as bool : true,
      error: json['error']?.toString(),
      category: json['category']?.toString(),
      type: json['type']?.toString(),
      nameEn: json['nameEn']?.toString(),
      title: json['title']?.toString(),
      description: json['description']?.toString(),
      system: json['system']?.toString(),
      meaning: json['meaning']?.toString(),
      severity: json['severity']?.toString(),
      severityPercentage: _asDouble(json['severityPercentage']),
      severityExplanation: json['severityExplanation']?.toString(),
      possibleCauses: _asStringList(json['possibleCauses']),
      possibleSymptoms: _asStringList(json['possibleSymptoms']),
      diagnosticSteps: _asStringList(json['diagnosticSteps']),
      solutions: _asStringList(json['solutions']),
      status: json['status']?.toString(),
      confidence: _asDouble(json['confidence']),
      observationId: _asText(json['observationId']),
      module: _asTextOrField(json['module'] ?? json['ecu']),
      statuses: _asTextList(json['statuses']),
      summary: _asText(json['summary']),
      severityReason: _asText(json['severityReason']),
      likelyCauses: _asTextList(json['likelyCauses']),
      suspectedComponents:
          SuspectedComponent.listFromJson(json['suspectedComponents']),
      nextAction: FaultAction.fromJson(json['nextAction']),
      repairAction: FaultAction.fromJson(json['repairAction']),
      replacementCondition: _asTextOrField(json['replacementCondition']),
      evidenceIds: _asTextList(json['evidenceIds']),
      safetyNote: _asText(json['safetyNote']),
    );
  }

  /// بحث مطابق للكود (حروف كبيرة).
  bool matches(String other) => code.toUpperCase() == other.toUpperCase();
}

/// الاستجابة النهائية لتحليل مجموعة أكواد.
class DtcAnalysisResult {
  const DtcAnalysisResult({
    required this.success,
    required this.status,
    required this.title,
    required this.description,
    required this.totalFaults,
    required this.codes,
    required this.faults,
    this.relatedFaults = const <RelatedFaultGroup>[],
    this.vehicleId,
  });

  final bool success;
  final String status;
  final String title;
  final String description;
  final int totalFaults;
  final List<String> codes;
  final List<DtcFault> faults;

  /// علاقات محتملة بين الأعطال كما أرسلها الخادم (تُتحقَّق قبل العرض).
  final List<RelatedFaultGroup> relatedFaults;

  /// صدى هوية المركبة إن أعادها الخادم (للتحقق من الربط).
  final String? vehicleId;

  bool get healthy => status == 'healthy';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'success': success,
        'status': status,
        'title': title,
        'description': description,
        'totalFaults': totalFaults,
        'codes': codes,
        'faults': faults.map((fault) => fault.toJson()).toList(),
        if (relatedFaults.isNotEmpty)
          'relatedFaults': relatedFaults.map((item) => item.toJson()).toList(),
        if (vehicleId != null) 'vehicleId': vehicleId,
      };

  DtcFault? faultForCode(String code) {
    for (final fault in faults) {
      if (fault.matches(code)) return fault;
    }
    return null;
  }

  /// تحليل ملاحظة بعينها (كود + وحدة تحكم).
  ///
  /// الأدق أولاً: معرّف الملاحظة ← الوحدة نفسها ← تحليل عام للكود بلا وحدة.
  /// تحليل منسوب إلى وحدة **أخرى** لا يُعرض لهذه الملاحظة إطلاقاً.
  DtcFault? faultForObservation(FaultObservation observation) {
    final matching = faults.where((f) => f.matches(observation.code)).toList();
    for (final fault in matching) {
      if (fault.observationId?.toUpperCase() == observation.id) return fault;
    }
    for (final fault in matching) {
      if (fault.observationId == null &&
          fault.module != null &&
          observation.isModule(fault.module!)) {
        return fault;
      }
    }
    for (final fault in matching) {
      if (fault.observationId == null &&
          (fault.module == null || observation.ecuId.isEmpty)) {
        return fault;
      }
    }
    return null;
  }

  /// نسخة تقتصر على أكواد الطلب: كود لم يُرسله الجهاز لا يُعرض أبداً.
  DtcAnalysisResult restrictedTo(Iterable<String> requested) {
    final allowed = requested.map((code) => code.trim().toUpperCase()).toSet();
    final kept = faults
        .where((f) => allowed.contains(f.code.trim().toUpperCase()))
        .toList(growable: false);
    final related = relatedFaults
        .where((group) => group.codes.every(allowed.contains))
        .toList(growable: false);
    if (kept.length == faults.length &&
        related.length == relatedFaults.length) {
      return this;
    }
    return DtcAnalysisResult(
      success: success,
      status: status,
      title: title,
      description: description,
      totalFaults: kept.length,
      codes: codes
          .where((code) => allowed.contains(code.trim().toUpperCase()))
          .toList(growable: false),
      faults: kept,
      relatedFaults: related,
      vehicleId: vehicleId,
    );
  }

  factory DtcAnalysisResult.fromJson(Map<String, dynamic> json) {
    final rawFaults = json['faults'];
    final parsedFaults = rawFaults is List
        ? rawFaults
            .whereType<Map>()
            .map((item) => DtcFault.fromJson(Map<String, dynamic>.from(item)))
            .toList(growable: false)
        : const <DtcFault>[];

    final status = json['status']?.toString() ?? '';
    return DtcAnalysisResult(
      // `success` قد يغيب عن `data` في غلاف المشروع `{status: true, data}`:
      // يُستنتج من حالة التحليل (`analysis_failed` وحدها فشل).
      success: json['success'] is bool
          ? json['success'] as bool
          : status.isNotEmpty
              ? status != 'analysis_failed'
              : rawFaults is List,
      status: status,
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      totalFaults: _asInt(json['totalFaults']) ?? parsedFaults.length,
      codes: _asStringList(json['codes']),
      faults: parsedFaults,
      relatedFaults: RelatedFaultGroup.listFromJson(json['relatedFaults']),
      vehicleId: _asText(json['vehicleId']),
    );
  }
}
