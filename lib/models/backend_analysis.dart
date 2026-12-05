/// نماذج استجابات الخادم للتحليل متعدد الجلسات ودرجة صحة المركبة.
///
/// - [MultiSessionAnalysisResult]: نتيجة `POST/GET .../analysis/...`
///   (الخادم وحده يستدعي نموذج الذكاء الاصطناعي؛ التطبيق لا يملك مفاتيحه).
/// - [RemoteHealthScore] و[HealthScorePoint]: نتيجة `.../health-score`.
///
/// التحليل متسامح: يقبل camelCase وsnake_case، والأرقام قد تصل نصوصاً.
/// كل حقل غائب أو غير صالح يبقى `null` (أو قائمة فارغة) — لا تُخترع قيم:
/// الثقة خارج 0..1 والدرجة خارج 0..100 تُعاد `null` بدل تحويل تخميني.
library;

import 'vehicle_health.dart';

// نماذج المساعد الذكي للمركبة: نفس المكتبة لتعيد استخدام أدوات التحليل أدناه.
part 'ai_assistant.dart';

// ============================================================
// التحليل متعدد الجلسات
// ============================================================

/// حالة مهمة التحليل لدى الخادم.
enum AnalysisJobStatus { pending, processing, completed, failed, unknown }

extension AnalysisJobStatusX on AnalysisJobStatus {
  String get label {
    switch (this) {
      case AnalysisJobStatus.pending:
        return 'بانتظار المعالجة';
      case AnalysisJobStatus.processing:
        return 'قيد التحليل';
      case AnalysisJobStatus.completed:
        return 'مكتمل';
      case AnalysisJobStatus.failed:
        return 'فشل التحليل';
      case AnalysisJobStatus.unknown:
        return 'حالة غير مُعلنة من الخادم';
    }
  }

  static AnalysisJobStatus parse(Object? raw) {
    final value = _normalized(raw);
    switch (value) {
      case 'pending':
      case 'queued':
      case 'accepted':
        return AnalysisJobStatus.pending;
      case 'processing':
      case 'running':
      case 'inprogress':
        return AnalysisJobStatus.processing;
      case 'completed':
      case 'complete':
      case 'done':
      case 'success':
      case 'succeeded':
        return AnalysisJobStatus.completed;
      case 'failed':
      case 'error':
        return AnalysisJobStatus.failed;
      default:
        return AnalysisJobStatus.unknown;
    }
  }
}

/// درجة ترجيح السبب الجذري. "مؤكد" لا يُعرض إلا إذا أعلنه الخادم صراحة.
enum CauseLikelihood { possible, likely, confirmed }

extension CauseLikelihoodX on CauseLikelihood {
  String get label {
    switch (this) {
      case CauseLikelihood.possible:
        return 'سبب محتمل';
      case CauseLikelihood.likely:
        return 'سبب مرجّح';
      case CauseLikelihood.confirmed:
        return 'سبب مؤكد';
    }
  }

  static CauseLikelihood? tryParse(Object? raw) {
    switch (_normalized(raw)) {
      case 'possible':
        return CauseLikelihood.possible;
      case 'likely':
      case 'probable':
        return CauseLikelihood.likely;
      case 'confirmed':
        return CauseLikelihood.confirmed;
      default:
        return null;
    }
  }
}

/// أعطال مترابطة. [causalityConfirmed] تبقى false ما لم يؤكدها الخادم.
class RelatedFaultGroup {
  const RelatedFaultGroup({
    this.codes = const <String>[],
    this.relationship,
    this.evidence = const <String>[],
    this.confidence,
    this.causalityConfirmed = false,
  });

  final List<String> codes;
  final String? relationship;
  final List<String> evidence;
  final double? confidence;
  final bool causalityConfirmed;

  static RelatedFaultGroup? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final codes = _codes(_pick(map, 'codes'));
    final relationship = _str(_pick(map, 'relationship'));
    if (codes.isEmpty && relationship == null) return null;
    return RelatedFaultGroup(
      codes: codes,
      relationship: relationship,
      evidence: _texts(_pick(map, 'evidence')),
      confidence: _unit(_pick(map, 'confidence')),
      causalityConfirmed: _bool(_pick(map, 'causalityConfirmed')) ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'codes': codes,
        'relationship': relationship,
        'evidence': evidence,
        'confidence': confidence,
        'causalityConfirmed': causalityConfirmed,
      };
}

class RootCauseHypothesis {
  const RootCauseHypothesis({
    required this.cause,
    this.likelihood,
    this.evidence = const <String>[],
    this.confidence,
    this.verificationTests = const <String>[],
  });

  final String cause;

  /// null إن لم يُرسل الخادم قيمة معروفة — لا تُرقّى إلى "مؤكد".
  final CauseLikelihood? likelihood;
  final List<String> evidence;
  final double? confidence;
  final List<String> verificationTests;

  bool get isConfirmed => likelihood == CauseLikelihood.confirmed;

  static RootCauseHypothesis? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final cause = _str(_pick(map, 'cause'));
    if (cause == null) return null;
    return RootCauseHypothesis(
      cause: cause,
      likelihood: CauseLikelihoodX.tryParse(_pick(map, 'likelihood')),
      evidence: _texts(_pick(map, 'evidence')),
      confidence: _unit(_pick(map, 'confidence')),
      verificationTests: _texts(_pick(map, 'verificationTests')),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'cause': cause,
        'likelihood': likelihood?.name,
        'evidence': evidence,
        'confidence': confidence,
        'verificationTests': verificationTests,
      };
}

class RecurringFaultInfo {
  const RecurringFaultInfo({
    required this.code,
    this.occurrences,
    this.firstSeen,
    this.lastSeen,
    this.returnedAfterRepair,
  });

  final String code;
  final int? occurrences;
  final DateTime? firstSeen;
  final DateTime? lastSeen;

  /// null عند غياب الحقل (غير معروف) — ليست false ضمنية.
  final bool? returnedAfterRepair;

  static RecurringFaultInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final code = _str(_pick(map, 'code'))?.toUpperCase();
    if (code == null) return null;
    return RecurringFaultInfo(
      code: code,
      occurrences: _nonNegativeInt(_pick(map, 'occurrences')),
      firstSeen: _date(_pick(map, 'firstSeen') ?? _pick(map, 'firstSeenAt')),
      lastSeen: _date(_pick(map, 'lastSeen') ?? _pick(map, 'lastSeenAt')),
      returnedAfterRepair: _bool(_pick(map, 'returnedAfterRepair')),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'occurrences': occurrences,
        'firstSeen': firstSeen?.toIso8601String(),
        'lastSeen': lastSeen?.toIso8601String(),
        'returnedAfterRepair': returnedAfterRepair,
      };
}

class SensorDegradationInfo {
  const SensorDegradationInfo({
    required this.sensorKey,
    this.trend,
    this.evidence = const <String>[],
    this.confidence,
  });

  /// مفتاح من [HealthSensorKeys] كما أرسله الخادم.
  final String sensorKey;
  final String? trend;
  final List<String> evidence;
  final double? confidence;

  String get label => HealthSensorKeys.label(sensorKey);

  static SensorDegradationInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final key = _str(_pick(map, 'sensorKey') ?? _pick(map, 'sensor'));
    if (key == null) return null;
    return SensorDegradationInfo(
      sensorKey: key,
      trend: _str(_pick(map, 'trend')),
      evidence: _texts(_pick(map, 'evidence')),
      confidence: _unit(_pick(map, 'confidence')),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sensorKey': sensorKey,
        'trend': trend,
        'evidence': evidence,
        'confidence': confidence,
      };
}

class RepairPriorityItem {
  const RepairPriorityItem({
    required this.action,
    this.priority,
    this.codes = const <String>[],
    this.rationale,
    this.safetyCritical,
  });

  /// 1 = الأعلى أولوية. null إن غاب.
  final int? priority;
  final String action;
  final List<String> codes;
  final String? rationale;

  /// null عند غياب الحقل — لا يُفترض أن البند غير متعلق بالسلامة.
  final bool? safetyCritical;

  static RepairPriorityItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final action = _str(_pick(map, 'action'));
    if (action == null) return null;
    return RepairPriorityItem(
      priority: _nonNegativeInt(_pick(map, 'priority')),
      action: action,
      codes: _codes(_pick(map, 'codes')),
      rationale: _str(_pick(map, 'rationale')),
      safetyCritical: _bool(_pick(map, 'safetyCritical')),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'priority': priority,
        'action': action,
        'codes': codes,
        'rationale': rationale,
        'safetyCritical': safetyCritical,
      };
}

class FutureRiskInfo {
  const FutureRiskInfo({
    required this.risk,
    this.evidence = const <String>[],
    this.confidence,
  });

  final String risk;
  final List<String> evidence;
  final double? confidence;

  static FutureRiskInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final risk = _str(_pick(map, 'risk'));
    if (risk == null) return null;
    return FutureRiskInfo(
      risk: risk,
      evidence: _texts(_pick(map, 'evidence')),
      confidence: _unit(_pick(map, 'confidence')),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'risk': risk,
        'evidence': evidence,
        'confidence': confidence,
      };
}

/// نتيجة التحليل متعدد الجلسات كما أرجعها الخادم.
///
/// قد تكون مهمة معلّقة ([AnalysisJobStatus.pending]) تحمل [analysisId] فقط؛
/// يُستعلم عنها لاحقاً عبر `GET .../analysis/{analysisId}`.
class MultiSessionAnalysisResult {
  const MultiSessionAnalysisResult({
    this.analysisId,
    this.status = AnalysisJobStatus.unknown,
    this.summary,
    this.overallConfidence,
    this.relatedFaults = const <RelatedFaultGroup>[],
    this.rootCauses = const <RootCauseHypothesis>[],
    this.recurringFaults = const <RecurringFaultInfo>[],
    this.sensorDegradation = const <SensorDegradationInfo>[],
    this.repairPriorities = const <RepairPriorityItem>[],
    this.recommendedTests = const <String>[],
    this.futureRisks = const <FutureRiskInfo>[],
    this.limitations = const <String>[],
    this.disclaimer,
    this.generatedAt,
    this.sessionIds = const <String>[],
    this.errorMessage,
    this.missingSections = const <String>[],
    this.partialFlag = false,
  });

  /// أقسام النتيجة المتوقعة في تحليل مكتمل.
  static const List<String> expectedSections = <String>[
    'summary',
    'relatedFaults',
    'rootCauses',
    'recurringFaults',
    'sensorDegradation',
    'repairPriorities',
    'recommendedTests',
    'futureRisks',
    'limitations',
  ];

  final String? analysisId;
  final AnalysisJobStatus status;
  final String? summary;

  /// 0..1 أو null.
  final double? overallConfidence;
  final List<RelatedFaultGroup> relatedFaults;
  final List<RootCauseHypothesis> rootCauses;
  final List<RecurringFaultInfo> recurringFaults;
  final List<SensorDegradationInfo> sensorDegradation;
  final List<RepairPriorityItem> repairPriorities;
  final List<String> recommendedTests;
  final List<FutureRiskInfo> futureRisks;
  final List<String> limitations;
  final String? disclaimer;
  final DateTime? generatedAt;
  final List<String> sessionIds;

  /// رسالة الخادم عند [AnalysisJobStatus.failed].
  final String? errorMessage;

  /// أقسام من [expectedSections] غابت تماماً عن الاستجابة.
  final List<String> missingSections;

  /// أعلن الخادم صراحةً أن النتيجة جزئية (`partial: true`).
  final bool partialFlag;

  bool get isPending =>
      status == AnalysisJobStatus.pending ||
      status == AnalysisJobStatus.processing;
  bool get isCompleted => status == AnalysisJobStatus.completed;
  bool get isFailed => status == AnalysisJobStatus.failed;

  /// نتيجة غير معلّقة وغير فاشلة لكن بعض أقسامها غائبة (أو أعلن الخادم
  /// أنها جزئية) — تُعرض مع تنبيه بأنها ناقصة.
  bool get isPartial =>
      !isPending && !isFailed && (partialFlag || missingSections.isNotEmpty);

  static MultiSessionAnalysisResult fromJson(Map<String, dynamic> json) {
    // يقبل النتيجة مسطّحة أو داخل `result`/`analysis`.
    final map = Map<String, dynamic>.from(json);
    for (final nestedKey in const <String>['result', 'analysis']) {
      final nested = map[nestedKey];
      if (nested is Map) {
        for (final entry in nested.entries) {
          map.putIfAbsent('${entry.key}', () => entry.value);
        }
      }
    }

    final missing = <String>[
      for (final section in expectedSections)
        if (_pick(map, section) == null) section,
    ];

    final rawStatus = _pick(map, 'status');
    var status = AnalysisJobStatusX.parse(rawStatus);
    if (status == AnalysisJobStatus.unknown &&
        rawStatus == null &&
        missing.length < expectedSections.length) {
      // استجابة متزامنة تحمل أقساماً بلا حقل status: هي نتيجة مكتملة.
      status = AnalysisJobStatus.completed;
    }

    return MultiSessionAnalysisResult(
      analysisId: _str(_pick(map, 'analysisId') ?? map['id']),
      status: status,
      summary: _str(_pick(map, 'summary')),
      overallConfidence: _unit(_pick(map, 'overallConfidence')),
      relatedFaults: _objects(_pick(map, 'relatedFaults'),
          RelatedFaultGroup.fromJson),
      rootCauses:
          _objects(_pick(map, 'rootCauses'), RootCauseHypothesis.fromJson),
      recurringFaults: _objects(
          _pick(map, 'recurringFaults'), RecurringFaultInfo.fromJson),
      sensorDegradation: _objects(
          _pick(map, 'sensorDegradation'), SensorDegradationInfo.fromJson),
      repairPriorities: _objects(
          _pick(map, 'repairPriorities'), RepairPriorityItem.fromJson)
        ..sort((a, b) =>
            (a.priority ?? 1 << 30).compareTo(b.priority ?? 1 << 30)),
      recommendedTests: _texts(_pick(map, 'recommendedTests')),
      futureRisks: _objects(_pick(map, 'futureRisks'), FutureRiskInfo.fromJson),
      limitations: _texts(_pick(map, 'limitations')),
      disclaimer: _str(_pick(map, 'disclaimer')),
      generatedAt: _date(_pick(map, 'generatedAt')),
      sessionIds: _texts(_pick(map, 'sessionIds')),
      errorMessage: _str(_pick(map, 'error') ?? _pick(map, 'errorMessage')),
      missingSections: List<String>.unmodifiable(missing),
      partialFlag: _bool(_pick(map, 'partial')) ?? false,
    );
  }

  /// للتخزين المحلي للنتيجة (camelCase). لا يُكتب [missingSections]:
  /// تُشتق من غياب الأقسام عند القراءة.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'analysisId': analysisId,
        'status': status.name,
        if (!missingSections.contains('summary')) 'summary': summary,
        'overallConfidence': overallConfidence,
        if (!missingSections.contains('relatedFaults'))
          'relatedFaults': relatedFaults.map((e) => e.toJson()).toList(),
        if (!missingSections.contains('rootCauses'))
          'rootCauses': rootCauses.map((e) => e.toJson()).toList(),
        if (!missingSections.contains('recurringFaults'))
          'recurringFaults': recurringFaults.map((e) => e.toJson()).toList(),
        if (!missingSections.contains('sensorDegradation'))
          'sensorDegradation':
              sensorDegradation.map((e) => e.toJson()).toList(),
        if (!missingSections.contains('repairPriorities'))
          'repairPriorities': repairPriorities.map((e) => e.toJson()).toList(),
        if (!missingSections.contains('recommendedTests'))
          'recommendedTests': recommendedTests,
        if (!missingSections.contains('futureRisks'))
          'futureRisks': futureRisks.map((e) => e.toJson()).toList(),
        if (!missingSections.contains('limitations'))
          'limitations': limitations,
        'disclaimer': disclaimer,
        'generatedAt': generatedAt?.toIso8601String(),
        'sessionIds': sessionIds,
        if (errorMessage != null) 'error': errorMessage,
        if (partialFlag) 'partial': true,
      };
}

// ============================================================
// درجة صحة المركبة من الخادم
// ============================================================

/// عامل مؤثر في الدرجة. [impact] سالب = خصم من الدرجة.
class HealthScoreFactor {
  const HealthScoreFactor({required this.factor, this.impact, this.description});

  final String factor;
  final double? impact;
  final String? description;

  bool get isPenalty => (impact ?? 0) < 0;

  static HealthScoreFactor? fromJson(Object? raw) {
    if (raw is String) {
      final text = _str(raw);
      return text == null ? null : HealthScoreFactor(factor: text);
    }
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final description = _str(_pick(map, 'description'));
    final factor = _str(_pick(map, 'factor') ?? map['name']) ?? description;
    if (factor == null) return null;
    return HealthScoreFactor(
      factor: factor,
      impact: _finite(_pick(map, 'impact')),
      description: description,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'factor': factor,
        'impact': impact,
        'description': description,
      };
}

/// درجة نظام فرعي. [score] null = لا درجة (غير مدعوم/بيانات غير كافية).
class RemoteSystemScore {
  const RemoteSystemScore({
    required this.system,
    this.score,
    this.status,
    this.confidence,
    this.coverage,
    this.supported,
    this.factors = const <HealthScoreFactor>[],
  });

  /// اسم النظام كما أرسله الخادم (مثل `engine` أو `abs`).
  final String system;
  final double? score;
  final String? status;
  final double? confidence;
  final double? coverage;

  /// false = النظام غير مدعوم/لم يُفحص — يجب ألا يُعرض كسليم.
  final bool? supported;
  final List<HealthScoreFactor> factors;

  /// مطابقة اختيارية مع [HealthSystem] لعرض الاسم العربي.
  HealthSystem? get healthSystem => _matchEnum(HealthSystem.values, system);

  HealthStatus? get healthStatus => _healthStatus(status);

  String get label => healthSystem?.label ?? system;

  static RemoteSystemScore? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final system = _str(_pick(map, 'system'));
    if (system == null) return null;
    return RemoteSystemScore(
      system: system,
      score: _score(_pick(map, 'score')),
      status: _str(_pick(map, 'status')),
      confidence: _unit(_pick(map, 'confidence')),
      coverage: _unit(_pick(map, 'coverage')),
      supported: _bool(_pick(map, 'supported')),
      factors: _objects(_pick(map, 'factors'), HealthScoreFactor.fromJson),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'system': system,
        'score': score,
        'status': status,
        'confidence': confidence,
        'coverage': coverage,
        'supported': supported,
        'factors': factors.map((e) => e.toJson()).toList(),
      };
}

/// درجة صحة المركبة كما حسبها الخادم.
class RemoteHealthScore {
  const RemoteHealthScore({
    this.overallScore,
    this.status,
    this.confidence,
    this.coverage,
    this.systems = const <RemoteSystemScore>[],
    this.factors = const <HealthScoreFactor>[],
    this.recommendations = const <String>[],
    this.limitations = const <String>[],
    this.generatedAt,
    this.basedOnScanId,
    this.insufficientData = true,
  });

  /// 0..100 أو null (لا تُعرض درجة وهمية).
  final double? overallScore;
  final String? status;
  final double? confidence;
  final double? coverage;
  final List<RemoteSystemScore> systems;
  final List<HealthScoreFactor> factors;
  final List<String> recommendations;
  final List<String> limitations;
  final DateTime? generatedAt;
  final String? basedOnScanId;

  /// true إن أعلنها الخادم، أو كانت الحالة `insufficient_data`، أو غابت
  /// الدرجة — لا يُدّعى اكتمال بيانات لم يؤكده الخادم.
  final bool insufficientData;

  HealthStatus? get healthStatus => _healthStatus(status);

  bool get hasScore => overallScore != null && !insufficientData;

  static RemoteHealthScore fromJson(Map<String, dynamic> json) {
    final map = Map<String, dynamic>.from(json);
    final score = _score(_pick(map, 'overallScore') ?? map['score']);
    final status = _str(_pick(map, 'status'));
    final flag = _bool(_pick(map, 'insufficientData'));
    final insufficient = flag == true ||
        _healthStatus(status) == HealthStatus.insufficientData ||
        score == null;
    return RemoteHealthScore(
      overallScore: score,
      status: status,
      confidence: _unit(_pick(map, 'confidence')),
      coverage: _unit(_pick(map, 'coverage')),
      systems: _objects(_pick(map, 'systems'), RemoteSystemScore.fromJson),
      factors: _objects(_pick(map, 'factors'), HealthScoreFactor.fromJson),
      recommendations: _texts(_pick(map, 'recommendations')),
      limitations: _texts(_pick(map, 'limitations')),
      generatedAt: _date(_pick(map, 'generatedAt')),
      basedOnScanId: _str(_pick(map, 'basedOnScanId')),
      insufficientData: insufficient,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'overallScore': overallScore,
        'status': status,
        'confidence': confidence,
        'coverage': coverage,
        'systems': systems.map((e) => e.toJson()).toList(),
        'factors': factors.map((e) => e.toJson()).toList(),
        'recommendations': recommendations,
        'limitations': limitations,
        'generatedAt': generatedAt?.toIso8601String(),
        'basedOnScanId': basedOnScanId,
        'insufficientData': insufficientData,
      };
}

/// نقطة في سجل درجة الصحة.
class HealthScorePoint {
  const HealthScorePoint({required this.at, required this.score});

  final DateTime at;

  /// 0..100.
  final double score;

  /// null إن غاب الوقت أو الدرجة — لا تُرسم نقطة مختلقة.
  static HealthScorePoint? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final at = _date(_pick(map, 'at') ??
        _pick(map, 'generatedAt') ??
        _pick(map, 'createdAt') ??
        map['timestamp']);
    final score = _score(map['score'] ?? _pick(map, 'overallScore'));
    if (at == null || score == null) return null;
    return HealthScorePoint(at: at, score: score);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'at': at.toIso8601String(),
        'score': score,
      };
}

// ============================================================
// أدوات تحليل داخلية
// ============================================================

/// يقرأ المفتاح بصيغة camelCase ثم snake_case.
Object? _pick(Map<String, dynamic> map, String camelKey) {
  final direct = map[camelKey];
  if (direct != null) return direct;
  final snake = camelKey.replaceAllMapped(
    RegExp('[A-Z]'),
    (match) => '_${match.group(0)!.toLowerCase()}',
  );
  return map[snake];
}

String _normalized(Object? raw) =>
    raw == null ? '' : '$raw'.replaceAll(RegExp(r'[_\-\s]'), '').toLowerCase();

String? _str(Object? raw) {
  if (raw == null || raw is Map || raw is List) return null;
  final text = '$raw'.trim();
  return text.isEmpty ? null : text;
}

double? _finite(Object? raw) {
  double? value;
  if (raw is num) {
    value = raw.toDouble();
  } else if (raw is String) {
    value = double.tryParse(raw.trim());
  }
  if (value == null || value.isNaN || value.isInfinite) return null;
  return value;
}

/// 0..1؛ ما هو خارج النطاق يُعاد null (لا تحويل تخميني من نسبة مئوية).
double? _unit(Object? raw) {
  final value = _finite(raw);
  if (value == null || value < 0 || value > 1) return null;
  return value;
}

/// 0..100؛ ما هو خارج النطاق يُعاد null.
double? _score(Object? raw) {
  final value = _finite(raw);
  if (value == null || value < 0 || value > 100) return null;
  return value;
}

int? _nonNegativeInt(Object? raw) {
  final value = _finite(raw);
  if (value == null || value < 0) return null;
  return value.round();
}

bool? _bool(Object? raw) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  if (raw is String) {
    switch (raw.trim().toLowerCase()) {
      case 'true':
      case '1':
      case 'yes':
        return true;
      case 'false':
      case '0':
      case 'no':
        return false;
    }
  }
  return null;
}

DateTime? _date(Object? raw) {
  if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
  if (raw is! String) return null;
  return DateTime.tryParse(raw.trim())?.toUtc();
}

/// قائمة نصوص؛ يقبل نصاً مفرداً، أو عناصر كائنات تحمل text/title/name.
List<String> _texts(Object? raw) {
  if (raw == null) return const <String>[];
  final items = raw is List ? raw : <Object?>[raw];
  final result = <String>[];
  for (final item in items) {
    String? text;
    if (item is Map) {
      text = _str(item['text'] ??
          item['title'] ??
          item['name'] ??
          item['test'] ??
          item['description']);
    } else {
      text = _str(item);
    }
    if (text != null) result.add(text);
  }
  return List<String>.unmodifiable(result);
}

List<String> _codes(Object? raw) {
  final seen = <String>{};
  return List<String>.unmodifiable(<String>[
    for (final text in _texts(raw))
      if (seen.add(text.toUpperCase())) text.toUpperCase(),
  ]);
}

List<T> _objects<T>(Object? raw, T? Function(Object?) parse) {
  if (raw is! List) return <T>[];
  return <T>[
    for (final item in raw)
      if (parse(item) case final T parsed) parsed,
  ];
}

T? _matchEnum<T extends Enum>(List<T> values, Object? raw) {
  final wanted = _normalized(raw);
  if (wanted.isEmpty) return null;
  for (final value in values) {
    if (value.name.toLowerCase() == wanted) return value;
  }
  return null;
}

HealthStatus? _healthStatus(String? raw) =>
    _matchEnum(HealthStatus.values, raw);
