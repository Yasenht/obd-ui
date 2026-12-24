/// `DTCAnalysisResponseMapper` (المواصفة §17): يحوّل ملاحظة عطل + استجابة
/// `POST /api/analyze/dtc` (جديدة منظّمة أو قديمة مطوّلة أو غائبة) إلى
/// [FaultInsight] مختصرة جاهزة للبطاقة.
///
/// ترتيب المصادر لكل حقل: الحقول المنظّمة من الخادم ← اختصار حقوله القديمة ←
/// الإرشاد المحلي. لا يُخترع شيء: بلا دليل يبقى الحقل فارغاً وتظهر خطوة تحقق.
///
/// ضمانات السلامة:
/// - التصنيف المحلي الحرج لا تُخفّضه نتيجة الذكاء الاصطناعي؛
/// - العطل الذي لم يتأكد لا يُعد حرجاً ولا يأمر بالتوقف، كجواب «هل أقود؟»؛
/// - لا يُعرض استبدال قطعة إلا مشروطاً بتأكيد العطل؛
/// - تُحذف نصائح التنظيف غير المناسبة، والأسعار وأرقام القطع.
library;

import '../models/diagnostic_scan.dart';
import '../models/dtc_analysis.dart';
import '../models/fault_insight.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_notification.dart';
import 'concise_text.dart';
import 'dtc_classifier.dart';
import 'dtc_component_guide.dart';

class DTCAnalysisResponseMapper {
  const DTCAnalysisResponseMapper({this.en = false});

  final bool en;

  static const int maxCauses = 2;
  static const int maxComponents = 2;

  String _t(String ar, String english) => en ? english : ar;
  String _g(GuideText text) => en ? text.en : text.ar;

  /// أكواد تعرضها الشاشات حرجة. العدّادات تستخدمها حتى لا تخالف البطاقات.
  static Set<String> criticalCodes(
    Iterable<ScannedDtc> dtcs, {
    Iterable<String> codes = const <String>[],
    DtcAnalysisResult? analysis,
  }) {
    const mapper = DTCAnalysisResponseMapper();
    return <String>{
      for (final item in FaultObservation.group(dtcs, codes: codes))
        if (mapper.map(item, analysis: analysis).severity ==
            FaultSeverityLevel.critical)
          item.code,
    };
  }

  static const String criticalNote = 'عطل حرج: اطلب فحصه قبل مواصلة القيادة.';

  FaultInsight map(
    FaultObservation observation, {
    DtcAnalysisResult? analysis,
    bool loading = false,
    bool unavailable = false,
  }) {
    final raw = analysis?.faultForObservation(observation);
    final fault = raw == null || raw.failed ? null : raw;
    return mapFault(
      observation,
      fault: fault,
      source: fault != null
          ? FaultInsightSource.ai
          : raw?.invalidCode == true
              ? FaultInsightSource.invalidCode
              : loading
                  ? FaultInsightSource.loading
                  : unavailable || raw != null
                      ? FaultInsightSource.unavailable
                      : FaultInsightSource.local,
    );
  }

  FaultInsight mapFault(
    FaultObservation observation, {
    DtcFault? fault,
    FaultInsightSource? source,
  }) {
    final code = observation.code.toUpperCase();
    if (!isValidDtcCode(code)) return _invalid(observation);
    final manufacturer = isManufacturerSpecificDtc(code);
    final known = DtcComponentGuide.lookup(code);
    final guide = known ?? DtcComponentGuide.fallback(code);
    final local = _localAssessment(observation);
    final hasLocalDefinition =
        !manufacturer && (known != null || local.description != null);

    // --- الوصف ---
    final summary = _summary(fault);

    // --- الأسباب ---
    final rawCauses = fault == null
        ? const <String>[]
        : fault.likelyCauses.isNotEmpty
            ? fault.likelyCauses
            : fault.possibleCauses;
    final causes = <String>[
      for (final cause in rawCauses.take(maxCauses))
        conciseText(cause, maxSentences: 1, maxChars: 90),
      if (rawCauses.isEmpty && known?.cause != null) _g(known!.cause!),
    ];

    // --- المكوّن المشتبه به ---
    final components = <SuspectedComponent>[
      if (fault != null)
        for (final item in fault.suspectedComponents.take(maxComponents))
          SuspectedComponent(
            name: conciseText(item.name, maxSentences: 1, maxChars: 60),
            reason: item.reason == null
                ? null
                : conciseText(item.reason!, maxSentences: 1, maxChars: 90),
          ),
    ];
    if (components.isEmpty && known != null) {
      components.addAll(known.components
          .take(maxComponents)
          .map((item) => SuspectedComponent(name: _g(item))));
    }

    // --- الإجراءات ---
    final advice = _Advice();
    if (fault != null) {
      advice.addNext(fault.nextAction);
      for (final step in fault.diagnosticSteps) {
        advice.addNext(FaultAction(_kindOf(step), step));
      }
      advice.addRepair(fault.repairAction);
      for (final solution in fault.solutions) {
        advice.addRepair(FaultAction(_kindOf(solution), solution));
      }
    }
    final confirmed = _confirmed(observation);
    final stop = local.severity == NotificationSeverity.critical &&
        guide.nextKind == FaultActionKind.stopDriving;
    // الحرج محلياً: «أوقف بأمان» يسبق أي خطوة يقترحها التحليل.
    var next = stop || advice.next == null
        ? FaultAction(guide.nextKind, _g(guide.next))
        : _concise(advice.next!);
    if (!confirmed && next.kind == FaultActionKind.stopDriving) {
      next = FaultAction(
          FaultActionKind.inspect,
          _t(
              'لم يتأكد العطل بعد: افحصه قريباً، وتوقف بأمان إن ظهر ضوء أحمر.',
              'Not confirmed yet: have it checked soon, and stop safely if a '
                  'red light appears.'));
    }
    final repair = advice.repair != null
        ? _concise(advice.repair!)
        : guide.repair != null && advice.replacement == null
            ? FaultAction(guide.repairKind, _g(guide.repair!))
            : null;
    final replace = _clean(fault?.replacementCondition) ??
        advice.replacement ??
        (guide.replace == null ? null : _g(guide.replace!));

    final severity =
        _severity(fault, local, hasLocalDefinition, confirmed: confirmed);
    return FaultInsight(
      observation: observation,
      title: _title(observation, fault, known, local, manufacturer),
      summary: summary,
      severity: severity,
      severityReason: _shorten(fault?.severityReason ??
          (severity.atLeast(FaultSeverityLevel.high)
              ? fault?.severityExplanation
              : null)),
      likelyCauses: causes,
      suspectedComponents: components,
      nextAction: next,
      repairAction: repair?.text == next.text ? null : repair,
      replacementCondition: replace == null
          ? null
          : _conditional(conciseText(replace, maxSentences: 1, maxChars: 130)),
      safetyNote: _clean(fault?.safetyNote) ??
          (severity == FaultSeverityLevel.critical && !stop
              ? _t(criticalNote,
                  'Critical fault: have it checked before driving on.')
              : null),
      source: source ??
          (fault == null ? FaultInsightSource.local : FaultInsightSource.ai),
      confidence: fault?.confidence,
      manufacturerSpecific: manufacturer,
      knownDefinition: fault != null || hasLocalDefinition,
    );
  }

  /// كود غير صالح الصيغة (`P4000`…): لا تعريف ولا خطورة ولا إصلاح مخترع،
  /// والخطوة الوحيدة التحقق من الكود نفسه.
  FaultInsight _invalid(FaultObservation observation) => FaultInsight(
        observation: observation,
        title: _t('رمز عطل غير صالح', 'Invalid fault code'),
        severity: FaultSeverityLevel.unknown,
        nextAction: FaultAction(
            FaultActionKind.inspect,
            _t(
                'تحقق من الكود: حرف (P أو C أو B أو U) ثم رقم من 0 إلى 3 '
                    'ثم ثلاث خانات.',
                'Check the code: a letter (P, C, B or U), a digit from 0 to '
                    '3, then three characters.')),
        source: FaultInsightSource.invalidCode,
        knownDefinition: false,
      );

  // ------------------------------------------------------------

  /// أشد تصنيف محلي بين حالات الكود (المعلّق وحده أقل إلحاحاً بدرجة).
  LocalDtcAssessment _localAssessment(FaultObservation observation) {
    final states = observation.states;
    if (states.isEmpty) return DtcAlertClassifier.assess(observation.code);
    return states
        .map((state) =>
            DtcAlertClassifier.assess(observation.code, state: state))
        .reduce((a, b) => _rank(a.severity) >= _rank(b.severity) ? a : b);
  }

  /// بلا حالة معروفة (كود يدوي أو سجل قديم) يُعامل كالمؤكد.
  static bool _confirmed(FaultObservation observation) =>
      observation.states.isEmpty ||
      observation.states.any((state) => state.isConfirmed);

  static int _rank(NotificationSeverity severity) => _levelOf(severity).index;

  static FaultSeverityLevel _levelOf(NotificationSeverity severity) =>
      switch (severity) {
        NotificationSeverity.critical => FaultSeverityLevel.critical,
        NotificationSeverity.high => FaultSeverityLevel.high,
        NotificationSeverity.medium => FaultSeverityLevel.warning,
        NotificationSeverity.low ||
        NotificationSeverity.info =>
          FaultSeverityLevel.info,
      };

  FaultSeverityLevel _severity(
      DtcFault? fault, LocalDtcAssessment local, bool hasDefinition,
      {required bool confirmed}) {
    final localLevel =
        hasDefinition ? _levelOf(local.severity) : FaultSeverityLevel.unknown;
    var level = fault == null
        ? FaultSeverityLevel.unknown
        : faultSeverityOf(fault.severity, fault.severityPercentage);
    if (fault?.isCritical ?? false) level = FaultSeverityLevel.critical;
    if (level == FaultSeverityLevel.critical && !confirmed) {
      level = FaultSeverityLevel.high;
    }
    if (level == FaultSeverityLevel.unknown) return localLevel;
    // التحليل لا يُخفّض عطلاً حرجاً محلياً.
    return localLevel == FaultSeverityLevel.critical
        ? FaultSeverityLevel.critical
        : level;
  }

  static final RegExp _arabic = RegExp(r'[؀-ۿ]');

  String _title(FaultObservation observation, DtcFault? fault, DtcGuide? known,
      LocalDtcAssessment local, bool manufacturer) {
    final nameEn = _clean(fault?.nameEn);
    final title = _clean(fault?.title);
    String? pick;
    if (en) {
      pick = nameEn ??
          (title != null && !_arabic.hasMatch(title) ? title : null) ??
          (known?.title == null ? null : _g(known!.title!)) ??
          title;
    } else {
      pick = (title != null && _arabic.hasMatch(title) ? title : null) ??
          (manufacturer ? null : local.description) ??
          (known?.title == null ? null : _g(known!.title!)) ??
          title ??
          nameEn;
    }
    if (pick != null) return conciseText(pick, maxSentences: 1, maxChars: 80);
    if (manufacturer) {
      return _t('كود خاص بالشركة الصانعة', 'Manufacturer-specific code');
    }
    return _t('كود بلا تعريف متاح', 'No definition available');
  }

  String? _summary(DtcFault? fault) {
    if (fault == null) return null;
    final text = _clean(fault.summary) ??
        _clean(fault.meaning) ??
        _clean(fault.description);
    return text == null ? null : conciseText(text);
  }

  String? _shorten(String? value) {
    final text = _clean(value);
    return text == null
        ? null
        : conciseText(text, maxSentences: 1, maxChars: 120);
  }

  static String? _clean(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static FaultAction _concise(FaultAction action) => FaultAction(
      action.kind, conciseText(action.text, maxSentences: 1, maxChars: 130));

  /// كل جملة استبدال تصبح مشروطة بتأكيد العطل.
  String _conditional(String text) {
    if (_hasCondition.hasMatch(text)) return text;
    final base = text.replaceFirst(RegExp(r'[.…]+$'), '');
    return _t('$base — فقط بعد أن يؤكد الفحص تلفه.',
        '$base — only after testing confirms it has failed.');
  }

  static FaultActionKind _kindOf(String text) {
    final value = text.toLowerCase();
    bool has(String pattern) => RegExp(pattern).hasMatch(value);
    if (_isReplacement(value)) return FaultActionKind.replace;
    if (has(r'نظّف|نظف|تنظيف|\bclean')) return FaultActionKind.clean;
    if (has(r'تسريب|تسرب|\bleak')) return FaultActionKind.leak;
    if (has(r'أسلاك|سلك|وصلة|وصلات|توصيل|wiring|connector|harness')) {
      return FaultActionKind.wiring;
    }
    if (has(r'جهد|فولت|بطارية|تأريض|فيوز|voltage|battery|ground|fuse')) {
      return FaultActionKind.powerSupply;
    }
    if (has(r'قِس|قياس|اختبر|اختبار|\btest|measure')) {
      return FaultActionKind.test;
    }
    if (has(r'راقب|مراقبة|monitor|watch')) return FaultActionKind.monitor;
    if (has(r'أصلح|إصلاح|repair|\bfix')) return FaultActionKind.repair;
    if (has(r'مختص|فني|ورشة|technician|workshop')) {
      return FaultActionKind.professional;
    }
    return FaultActionKind.inspect;
  }
}

final RegExp _hasCondition = RegExp(
  r'إذا|إن\s(?:كان|فشل|ثبت|أكد)|فقط|لا\s(?:ي|ت)'
  r'|(?:بعد|عند|قبل)\s(?:أن|ال(?:تأكد|تأكيد|فحص|اختبار)|تأكيد|ثبوت|فشل|استبعاد)'
  r'|\bif\b|\bonly\b|\bafter (?:testing|confirm|it)|\bonce\b|\bunless\b'
  r'|\bdo not\b|\bbefore\b',
  caseSensitive: false,
);

final RegExp _replacement = RegExp(
  r'استبدل|استبدال|يُستبدل|تُستبدل|تبديل|غيّر|تغيير|\breplac|\bswap\s+out|\bchange the',
  caseSensitive: false,
);

bool _isReplacement(String text) => _replacement.hasMatch(text);

/// نصائح لا تُعرض في البطاقة: أسعار، أرقام قطع، أو تنظيف مكوّن لا يُنظَّف.
bool _isUnsafeAdvice(String text) {
  final value = text.toLowerCase();
  if (RegExp(r'\d+\s*(?:\$|€|usd|sar|aed|egp|ريال|درهم|دولار|جنيه|دينار)'
          r'|[\$€]\s*\d|رقم القطعة|part\s*(?:no|number|#)')
      .hasMatch(value)) {
    return true;
  }
  return RegExp(r'نظّف|نظف|تنظيف|\bclean').hasMatch(value) &&
      RegExp(r'أكسجين|oxygen|\bo2\b|حفاز|catalytic|وحدة التحكم|\becu\b|\becm\b'
              r'|\bpcm\b|وساد|airbag|\bsrs\b')
          .hasMatch(value);
}

/// يوزّع نصائح الخادم: تحقق أولاً، ثم إصلاح، والاستبدال في خانته المشروطة.
class _Advice {
  FaultAction? next;
  FaultAction? repair;
  String? replacement;

  void addNext(FaultAction? action) {
    if (action == null || next != null || _isUnsafeAdvice(action.text)) return;
    if (action.kind == FaultActionKind.replace || _isReplacement(action.text)) {
      replacement ??= action.text;
      return;
    }
    next = action;
  }

  void addRepair(FaultAction? action) {
    if (action == null || _isUnsafeAdvice(action.text)) return;
    if (action.kind == FaultActionKind.replace || _isReplacement(action.text)) {
      replacement ??= action.text;
      return;
    }
    repair ??= action;
  }
}
