/// نماذج بطاقة العطل المختصرة: ملاحظة العطل، المكوّن المشتبه به، الإجراء،
/// العلاقة المحتملة بين الأعطال، والخلاصة المعروضة في `DiagnosticFaultCard`.
///
/// نماذج فقط — بلا شبكة ولا واجهة. التعبئة في `DTCAnalysisResponseMapper`.
library;

import 'diagnostic_scan.dart';
import 'vehicle_health.dart';

/// رتبة الخطورة المعروضة (مستقلة عن حالة الكود: دائم ليس أخطر من معلّق).
enum FaultSeverityLevel {
  unknown,
  info,
  warning,
  high,
  critical;

  bool atLeast(FaultSeverityLevel other) => index >= other.index;

  static FaultSeverityLevel max(FaultSeverityLevel a, FaultSeverityLevel b) =>
      a.index >= b.index ? a : b;
}

/// القاعدة الوحيدة لتحويل خطورة الخدمة (نص و/أو نسبة) إلى رتبة.
/// `severityToneOf` (لون الشارة) يبني عليها.
FaultSeverityLevel faultSeverityOf(String? severity, [double? percentage]) {
  final text = (severity ?? '').toLowerCase();
  if (RegExp(r'critical|حرج').hasMatch(text)) {
    return FaultSeverityLevel.critical;
  }
  if (RegExp(r'severe|high|خطير|عال').hasMatch(text)) {
    return FaultSeverityLevel.high;
  }
  if (RegExp(r'medium|moderate|متوسط').hasMatch(text)) {
    return FaultSeverityLevel.warning;
  }
  if (RegExp(r'low|minor|منخفض|بسيط').hasMatch(text)) {
    return FaultSeverityLevel.info;
  }
  if (percentage != null) {
    if (percentage >= 85) return FaultSeverityLevel.critical;
    if (percentage >= 70) return FaultSeverityLevel.high;
    if (percentage >= 40) return FaultSeverityLevel.warning;
    return FaultSeverityLevel.info;
  }
  return FaultSeverityLevel.unknown;
}

// ============================================================
// الملاحظة
// ============================================================

/// عطل واحد كما أبلغت به وحدة تحكم واحدة — وحدة العرض في القائمة.
///
/// الكود نفسه من وحدتين = ملاحظتان منفصلتان (لا تُدمجان). الكود نفسه من
/// الوحدة نفسها بأكثر من حالة (مخزّن + دائم) = ملاحظة واحدة بشارتين.
class FaultObservation {
  const FaultObservation({
    required this.code,
    this.ecuId = '',
    this.moduleName,
    this.entries = const <ScannedDtc>[],
  });

  final String code;

  /// معرّف رد وحدة التحكم (7E8…)، أو فارغ إن لم يُعرف.
  final String ecuId;

  /// اسم الوحدة كما أبلغت به (Mode 09 0A)، إن وُجد.
  final String? moduleName;
  final List<ScannedDtc> entries;

  String get id => '${code.toUpperCase()}|${ecuId.toUpperCase()}';

  List<DtcState> get states => <DtcState>{
        for (final entry in entries) entry.state,
      }.toList(growable: false);

  /// وصف الوحدة للعرض، أو null إن لم تُعرف.
  String? get moduleLabel {
    if (ecuId.isEmpty) return null;
    final name = moduleName?.trim() ?? '';
    return name.isEmpty ? 'ECU $ecuId' : '$name ($ecuId)';
  }

  /// هل [module] (كما أرسله الخادم) هو هذه الوحدة؟
  bool isModule(String module) {
    final value = module.toUpperCase();
    if (ecuId.isNotEmpty && value.contains(ecuId.toUpperCase())) return true;
    final name = moduleName?.trim().toUpperCase() ?? '';
    return name.isNotEmpty && value == name;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'observationId': id,
        'code': code.toUpperCase(),
        if (ecuId.isNotEmpty) 'module': ecuId,
        if (moduleName?.trim().isNotEmpty == true)
          'moduleName': moduleName!.trim(),
        'statuses': states.map((state) => state.name).toList(),
        if (entries.any((e) => e.failureType != null))
          'failureTypes': <int>{
            for (final entry in entries)
              if (entry.failureType != null) entry.failureType!,
          }.toList(),
      };

  /// يجمّع قراءات الفحص إلى ملاحظات (كود + وحدة تحكم) بترتيب ظهورها.
  /// كود من [codes] بلا قراءة مفصّلة يظهر أيضاً ولا يُفقد.
  static List<FaultObservation> group(
    Iterable<ScannedDtc> scanned, {
    Iterable<String> codes = const <String>[],
    Iterable<DiscoveredEcu> ecus = const <DiscoveredEcu>[],
  }) {
    final wanted = <String>[
      for (final code in codes)
        if (code.trim().isNotEmpty) code.trim().toUpperCase(),
    ];
    final groups = <String, List<ScannedDtc>>{};
    for (final entry in scanned) {
      final code = entry.code.toUpperCase();
      if (wanted.isNotEmpty && !wanted.contains(code)) continue;
      groups
          .putIfAbsent(
              '$code|${entry.ecuId.toUpperCase()}', () => <ScannedDtc>[])
          .add(entry);
    }
    String? nameOf(String ecuId) {
      for (final ecu in ecus) {
        if (ecu.id.toUpperCase() != ecuId.toUpperCase()) continue;
        return ecu.name?.trim().isNotEmpty == true ? ecu.name!.trim() : null;
      }
      return null;
    }

    final result = <FaultObservation>[
      for (final entries in groups.values)
        FaultObservation(
          code: entries.first.code.toUpperCase(),
          ecuId: entries.first.ecuId,
          moduleName: nameOf(entries.first.ecuId),
          entries: List<ScannedDtc>.unmodifiable(entries),
        ),
    ];
    final covered = result.map((item) => item.code).toSet();
    return <FaultObservation>[
      ...result,
      for (final code in wanted.toSet())
        if (!covered.contains(code)) FaultObservation(code: code),
    ];
  }
}

// ============================================================
// المكوّن المشتبه به والإجراء
// ============================================================

/// مكوّن **مشتبه به** — لا يعني أنه تالف قبل فحصه.
class SuspectedComponent {
  const SuspectedComponent({required this.name, this.reason});

  final String name;

  /// لماذا يُشتبه به (دليل من المركبة)، إن وُجد.
  final String? reason;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        if (reason != null) 'reason': reason,
      };

  static List<SuspectedComponent> listFromJson(Object? raw) {
    if (raw is! List) return const <SuspectedComponent>[];
    return <SuspectedComponent>[
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty)
          SuspectedComponent(name: item.trim())
        else if (item is Map &&
            '${item['name'] ?? item['component'] ?? ''}'.trim().isNotEmpty)
          SuspectedComponent(
            name: '${item['name'] ?? item['component']}'.trim(),
            reason: '${item['reason'] ?? ''}'.trim().isEmpty
                ? null
                : '${item['reason']}'.trim(),
          ),
    ];
  }
}

/// نوع الإجراء (يحدد أيقونته فقط؛ النص هو المرجع).
enum FaultActionKind {
  inspect,
  test,
  wiring,
  powerSupply,
  leak,
  clean,
  repair,
  replace,
  monitor,
  professional,
  stopDriving;

  static FaultActionKind parse(Object? raw) {
    final value = '$raw'.trim().toLowerCase().replaceAll(RegExp(r'[_\- ]'), '');
    for (final kind in FaultActionKind.values) {
      if (kind.name.toLowerCase() == value) return kind;
    }
    return switch (value) {
      'checkwiring' || 'connectors' => FaultActionKind.wiring,
      'power' || 'voltage' || 'checkpower' => FaultActionKind.powerSupply,
      'leaks' || 'checkleak' => FaultActionKind.leak,
      'stop' || 'stopsafely' => FaultActionKind.stopDriving,
      'technician' || 'workshop' => FaultActionKind.professional,
      _ => FaultActionKind.inspect,
    };
  }
}

class FaultAction {
  const FaultAction(this.kind, this.text);

  final FaultActionKind kind;
  final String text;

  Map<String, dynamic> toJson() =>
      <String, dynamic>{'type': kind.name, 'text': text};

  /// نص أو `{type, text}`.
  static FaultAction? fromJson(Object? raw) {
    if (raw is String) {
      final text = raw.trim();
      return text.isEmpty ? null : FaultAction(FaultActionKind.inspect, text);
    }
    if (raw is! Map) return null;
    final text =
        '${raw['text'] ?? raw['description'] ?? raw['action'] ?? ''}'.trim();
    if (text.isEmpty) return null;
    return FaultAction(FaultActionKind.parse(raw['type'] ?? raw['kind']), text);
  }
}

/// علاقة **محتملة** بين أعطال ظهرت معاً. لا تُلغي بطاقاتها المنفصلة.
class RelatedFaultGroup {
  const RelatedFaultGroup({
    required this.codes,
    required this.summary,
    this.nextAction,
    this.fromServer = false,
  });

  final List<String> codes;
  final String summary;
  final String? nextAction;
  final bool fromServer;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'codes': codes,
        'summary': summary,
        if (nextAction != null) 'nextAction': nextAction,
      };

  static List<RelatedFaultGroup> listFromJson(Object? raw) {
    if (raw is! List) return const <RelatedFaultGroup>[];
    final groups = <RelatedFaultGroup>[];
    for (final item in raw.whereType<Map>()) {
      final rawCodes = item['codes'];
      if (rawCodes is! List) continue;
      final codes = <String>{
        for (final code in rawCodes)
          if ('$code'.trim().isNotEmpty) '$code'.trim().toUpperCase(),
      }.toList();
      final summary = '${item['summary'] ?? ''}'.trim();
      if (codes.length < 2 || summary.isEmpty) continue;
      final next = FaultAction.fromJson(item['nextAction'])?.text;
      groups.add(RelatedFaultGroup(
        codes: codes,
        summary: summary,
        nextAction: next,
        fromServer: true,
      ));
    }
    return List<RelatedFaultGroup>.unmodifiable(groups);
  }
}

// ============================================================
// الخلاصة المعروضة
// ============================================================

/// مصدر محتوى البطاقة وحالة تحليله.
enum FaultInsightSource {
  /// تحليل الخادم (Gemini) لهذا الكود.
  ai,

  /// التحليل جارٍ؛ المعروض إرشاد محلي مبدئي.
  loading,

  /// تعذّر التحليل مؤقتاً؛ المعروض إرشاد محلي مبدئي.
  unavailable,

  /// لم يُطلب التحليل أو لم يُرجع الخادم هذا الكود.
  local,

  /// الكود نفسه غير صالح الصيغة (مثل `P4000`): لا تحليل له.
  invalidCode,
}

/// محتوى بطاقة عطل واحدة، جاهز للعرض (مختصر أصلاً).
class FaultInsight {
  const FaultInsight({
    required this.observation,
    required this.title,
    required this.severity,
    required this.source,
    this.summary,
    this.severityReason,
    this.likelyCauses = const <String>[],
    this.suspectedComponents = const <SuspectedComponent>[],
    this.nextAction,
    this.repairAction,
    this.replacementCondition,
    this.safetyNote,
    this.confidence,
    this.manufacturerSpecific = false,
    this.knownDefinition = true,
  });

  final FaultObservation observation;
  final String title;
  final String? summary;
  final FaultSeverityLevel severity;
  final String? severityReason;

  /// ≤ 2.
  final List<String> likelyCauses;

  /// ≤ 2.
  final List<SuspectedComponent> suspectedComponents;
  final FaultAction? nextAction;

  /// إصلاح أو تنظيف مناسب، بعد الفحص.
  final FaultAction? repairAction;

  /// متى يُستبدل المكوّن (دائماً مشروط بتأكيد العطل).
  final String? replacementCondition;

  /// لا يُختصر أبداً.
  final String? safetyNote;
  final FaultInsightSource source;
  final double? confidence;
  final bool manufacturerSpecific;

  /// false: لا تعريف موثوق لهذا الكود محلياً ولا من الخادم.
  final bool knownDefinition;

  String get code => observation.code;
}
