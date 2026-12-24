import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/ai_usage.dart';
import '../models/dtc_analysis.dart';
import '../models/fault_insight.dart';
import '../services/dtc_analysis_response_mapper.dart';
import '../services/dtc_analysis_service.dart';
import '../theme/app_colors.dart';
import '../models/diagnostic_scan.dart';
import '../models/vehicle_health.dart';
import '../widgets/ai_usage.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import '../widgets/diagnostic_fault_card.dart';
import 'diagnostic_common.dart';
import 'faults_screen.dart';
import 'vehicle_assistant_screen.dart';

/// شاشة تفاصيل عطل واحد.
///
/// - الكود المُكتشف في آخر فحص: تُعرض حقول استجابة
///   `POST /api/analyze/dtc` كما وردت حرفياً (بلا حقول مضافة).
/// - الكود المُدخل يدوياً (مثل P4300): يُرسل وحده إلى الخدمة نفسها
///   (Gemini) وتُعرض محللاتها: الوصف/الأسباب/الأعراض/خطوات التشخيص/
///   الحلول/الخطورة.
class FaultDetailsScreen extends StatefulWidget {
  const FaultDetailsScreen({super.key, required this.code, this.ecuId});

  final String code;

  /// وحدة التحكم المبلّغة حين يظهر الكود نفسه في أكثر من وحدة.
  final String? ecuId;

  @override
  State<FaultDetailsScreen> createState() => _FaultDetailsScreenState();
}

enum _DetailsState { loading, loaded, notFound, error }

class _FaultDetailsScreenState extends State<FaultDetailsScreen> {
  _DetailsState _state = _DetailsState.loading;
  DtcFault? _fault;
  String? _errorText;
  AiRefusal? _refusal;
  bool _manualLoadStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // الأكواد المُكتشفة تُعرض من استجابة خدمة التحليل مباشرة،
    // لذا لا نرسل استعلاماً جديداً عنها.
    if (_manualLoadStarted || _detectedInScan) return;
    _manualLoadStarted = true;
    unawaited(_load());
  }

  bool get _detectedInScan => context.controller.dtcCodes
      .any((c) => c.toUpperCase() == widget.code.toUpperCase());

  FaultObservation _observation(AppController app) {
    final code = widget.code.toUpperCase();
    final matching =
        app.faultObservations.where((item) => item.code == code).toList();
    for (final item in matching) {
      if (widget.ecuId != null && item.ecuId == widget.ecuId) return item;
    }
    return matching.firstOrNull ?? FaultObservation(code: code);
  }

  FaultInsightSource _insightSource(
      AppController app, bool detected, DtcFault? fault) {
    if (!isValidDtcCode(widget.code)) return FaultInsightSource.invalidCode;
    if (detected) {
      if (fault != null && !fault.failed) return FaultInsightSource.ai;
      if (app.dtcAnalysisLoading) return FaultInsightSource.loading;
      return app.dtcAnalysisError != null || fault != null
          ? FaultInsightSource.unavailable
          : FaultInsightSource.local;
    }
    return switch (_state) {
      _DetailsState.loading => FaultInsightSource.loading,
      _DetailsState.loaded when _fault?.failed == false =>
        FaultInsightSource.ai,
      _DetailsState.notFound => FaultInsightSource.local,
      _ => FaultInsightSource.unavailable,
    };
  }

  /// إرسال الكود المُدخل يدوياً إلى `POST /api/analyze/dtc` واستخراج
  /// تحليل هذا الكود وحده من استجابة الخدمة.
  Future<void> _load() async {
    final controller = context.controller;
    final service = controller.dtcAnalysisService;
    // الصانع والطراز يساعدان في الأكواد الخاصة بالشركة.
    final evidence = controller.buildDtcAnalysisContext(
        [widget.code.toUpperCase()],
        trigger: 'manual_lookup');
    setState(() => _state = _DetailsState.loading);
    try {
      final result = await service
          .analyzeCodes([widget.code.toUpperCase()], context: evidence);
      controller.aiUsage.used();
      if (!mounted) return;
      final fault = result.faultForCode(widget.code);
      setState(() {
        _fault = fault;
        _state = fault == null ? _DetailsState.notFound : _DetailsState.loaded;
      });
    } on DtcAnalysisException catch (error) {
      if (error.refusal != null) await controller.aiUsage.refresh();
      if (!mounted) return;
      setState(() {
        _refusal = error.refusal;
        _errorText = error.message;
        _state = _DetailsState.error;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _refusal = null;
        _errorText = '$error';
        _state = _DetailsState.error;
      });
    }
  }

  void _retryAnalysis(AppController app) {
    app.analyzeDtcCodes(app.dtcCodes, force: true);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.controller;
    final detected = _detectedInScan;
    final observation = _observation(app);
    final fault =
        detected ? app.dtcAnalysis?.faultForObservation(observation) : null;
    final insight =
        DTCAnalysisResponseMapper(en: FaultStrings.of(context).en).mapFault(
      observation,
      fault: detected
          ? (fault?.failed == true ? null : fault)
          : (_fault?.failed == true ? null : _fault),
      source: _insightSource(app, detected, fault),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.code.toUpperCase(),
            style: const TextStyle(fontFamily: 'monospace', letterSpacing: 1)),
        actions: [
          IconButton(
            tooltip: detected ? 'إعادة تحليل الأكواد' : 'إعادة تحليل الكود',
            onPressed: detected
                ? (app.dtcAnalysisLoading ? null : () => _retryAnalysis(app))
                : (_state == _DetailsState.loading ? null : _load),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: kScreenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ترويسة الكود + المصدر (خدمة التحليل أو إدخال يدوي)
            _HeaderCard(
              code: widget.code.toUpperCase(),
              system: DtcSystem.fromCode(widget.code),
              detectedInScan: detected,
              level: insight.severity,
              fault: fault,
            ),
            const SizedBox(height: 10),
            // الخلاصة أولاً: السبب المرجّح، المكوّن، الخطوة التالية، الإصلاح.
            DiagnosticFaultCard(
              insight: insight,
              showDetails: false,
              showHeader: false,
              margin: const EdgeInsets.only(bottom: AppSpace.md),
            ),
            // §11: المساعد الذكي لهذه المركبة مع سياق العطل (وإطار التجميد
            // الذي سبّبه إن وُجد) — يُعرض للمستخدم قبل الإرسال.
            AskAssistantButton(
              source: 'dtc_details',
              attachments: (c, language) => [
                c.assistantDtcAttachment(widget.code, language),
                ...c.assistantFreezeFrameAttachments(language).where((item) =>
                    item.id
                        .toUpperCase()
                        .endsWith(':${widget.code.toUpperCase()}')),
              ],
              promptAr: 'اشرح هذا العطل باستخدام السجل التشخيصي لمركبتي.',
              promptEn:
                  "Explain this fault using my vehicle's diagnostic history.",
            ),
            const SizedBox(height: 16),

            if (detected)
              ..._buildAnalysisContent(context, app, fault)
            else
              ..._buildManualContent(context),

            const SizedBox(height: 16),

            // التفاصيل التقنية (حالة الكود، وحدة التحكم، إطار التجميد)
            // متاحة عند الطلب فقط — الإفصاح التدريجي.
            if (detected) ...[
              _TechnicalCard(
                code: widget.code.toUpperCase(),
                entries: app.dtcEntries(widget.code.toUpperCase()),
                frames: app.freezeFrames
                    .where((frame) =>
                        frame.triggerDtc?.toUpperCase() ==
                        widget.code.toUpperCase())
                    .toList(),
                fault: fault,
              ),
              const SizedBox(height: AppSpace.md),
            ] else if (_fault != null && !_fault!.failed) ...[
              _TechnicalCard(
                code: widget.code.toUpperCase(),
                entries: const <ScannedDtc>[],
                frames: const <FreezeFrameRecord>[],
                fault: _fault,
              ),
              const SizedBox(height: AppSpace.md),
            ],
            // إخلاء مسؤولية ثابت — إجباري لعدم التشخيص القاطع من الكود
            const DiagNotice(
              icon: Icons.info_outline_rounded,
              color: AppColors.warning,
              message: 'الأسباب المحتملة تحتاج فحصاً فعلياً لتأكيدها، وقد '
                  'تختلف تسميات ومعاني بعض الأكواد بحسب الشركة '
                  'الصانعة وطراز السيارة. لا تعتمد على الكود وحده '
                  'كقرار إصلاح نهائي.',
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  /// محتوى الكود المُكتشف: استجابة خدمة تحليل الأكواد فقط.
  List<Widget> _buildAnalysisContent(
    BuildContext context,
    AppController app,
    DtcFault? fault,
  ) {
    if (app.dtcAnalysisLoading && fault == null) {
      return const [_LoadingCard(message: 'جارٍ تحليل الكود عبر الخدمة...')];
    }

    if (app.dtcAnalysisError != null) {
      return [
        AiLimitGate(
          controller: app.aiUsage,
          use: AiUse.analyses,
          refusal: app.dtcAnalysisRefusal,
          child: _ErrorCard(
            message: app.dtcAnalysisError!,
            onRetry: () => _retryAnalysis(app),
          ),
        ),
      ];
    }

    if (fault == null) {
      return [
        _MissingAnalysisCard(
          message: app.dtcAnalysis == null
              ? 'لم يصل تحليل لهذا الكود من الخدمة بعد.'
              : 'لم تُرجع الخدمة تفاصيل لهذا الكود.',
        ),
      ];
    }

    if (fault.failed) {
      return [
        _MissingAnalysisCard(
          message: FriendlyError.from(fault.error?.isNotEmpty == true
                  ? fault.error!
                  : 'تعذر تحليل رمز العطل')
              .message,
          title: 'تعذر تحليل هذا الكود',
        ),
      ];
    }

    return [_DtcFaultCards(fault: fault)];
  }

  /// محتوى الكود اليدوي: نفس بطاقات تحليل الخدمة (Gemini).
  List<Widget> _buildManualContent(BuildContext context) {
    return [
      switch (_state) {
        _DetailsState.loading => const _LoadingCard(
            message: 'جارٍ تحليل الكود عبر الخدمة (قد يستغرق لحظات)...',
          ),
        _DetailsState.loaded => _fault?.failed ?? true
            ? _MissingAnalysisCard(
                message: _fault!.error?.isNotEmpty == true
                    ? _fault!.error!
                    : 'تعذر تحليل رمز العطل',
                title: 'تعذر تحليل هذا الكود',
              )
            : _DtcFaultCards(fault: _fault!),
        _DetailsState.notFound => _NotFoundCard(code: widget.code),
        _DetailsState.error => AiLimitGate(
            controller: context.controller.aiUsage,
            use: AiUse.analyses,
            refusal: _refusal,
            child: _ErrorCard(
              message: _errorText ?? 'خطأ غير معروف',
              onRetry: _load,
            ),
          ),
      },
    ];
  }
}

// ============================================================
// ترويسة الشاشة
// ============================================================

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.code,
    required this.system,
    required this.detectedInScan,
    required this.level,
    this.fault,
  });

  final String code;
  final DtcSystem system;

  /// درجة البطاقة التي تلي الترويسة نفسها، لا نص الخادم الخام.
  final FaultSeverityLevel level;
  final bool detectedInScan;
  final DtcFault? fault;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final data = fault;
    final useEnglishName = data?.nameEn?.isNotEmpty == true;

    final headline = useEnglishName
        ? data!.nameEn!
        : (data?.title?.isNotEmpty == true
            ? data!.title!
            : (detectedInScan ? code : system.displayName));

    final subtitle = detectedInScan
        ? (data?.system?.isNotEmpty == true
            ? 'النظام: ${data!.system}'
            : 'مُكتشف في آخر فحص فعلي')
        : 'كود مُدخل يدوياً';

    // لون الكود يتبع درجته المعروضة (لا أحمر افتراضي لكل كود).
    final tone = faultSeverityTone(level);
    final toneColor =
        tone == StatusTone.neutral ? palette.onPrimary : tone.color(palette);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md + 2, vertical: AppSpace.sm),
                  decoration: BoxDecoration(
                    color: palette.tint(toneColor),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border:
                        Border.all(color: toneColor.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    code,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w800,
                      fontSize: AppFontSize.headline,
                      letterSpacing: 2,
                      color: toneColor,
                    ),
                    textDirection: TextDirection.ltr,
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                IconButton(
                  tooltip: 'نسخ كود العطل',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('تم نسخ الكود $code')),
                    );
                  },
                  icon: Icon(Icons.copy_rounded,
                      size: 17, color: palette.textMuted),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headline,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                          fontSize: AppFontSize.body,
                        ),
                        textDirection:
                            useEnglishName ? TextDirection.ltr : null,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm - 2,
              children: [
                // شريحة النظام المعياري (من حرف الكود) تظهر دائماً.
                DiagTag(
                  icon: system.icon,
                  label: 'النظام: ${system.displayName}',
                  color: palette.onPrimary,
                ),
                // حقول الخطورة/الحالة/الثقة من بيانات الخدمة إن وُجدت
                // (كود مكتشف أو مُدخل يدوياً على حد سواء).
                if (data?.severity?.isNotEmpty == true ||
                    data?.severityPercentage != null)
                  FaultSeverityBadge(level: level),
                if (data?.status?.isNotEmpty == true)
                  DiagTag(
                    label: 'الحالة: ${data!.status}',
                    color: palette.textMuted,
                  ),
                if (data?.confidence != null)
                  DiagTag(
                    label:
                        'الثقة: ${(data!.confidence! * 100).toStringAsFixed(0)}%',
                    color: palette.textMuted,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// بطاقات استجابة /api/analyze/dtc
// ============================================================

/// يعرض كل حقول `DtcFault` التي أرجعتها الخدمة، بلا أي حقل مضاف.
class _DtcFaultCards extends StatelessWidget {
  const _DtcFaultCards({required this.fault});

  final DtcFault fault;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final tone = severityToneOf(fault.severity, fault.severityPercentage);
    final meaning = fault.meaning?.trim().isNotEmpty == true
        ? fault.meaning!.trim()
        : fault.description?.trim().isNotEmpty == true
            ? fault.description!.trim()
            : null;

    final listSections = <(String, String, IconData, List<String>)>[
      (
        'الأسباب المحتملة',
        'possibleCauses',
        Icons.help_outline_rounded,
        fault.possibleCauses,
      ),
      (
        'الأعراض المحتملة',
        'possibleSymptoms',
        Icons.sick_rounded,
        fault.possibleSymptoms,
      ),
      (
        'خطوات التشخيص المقترحة',
        'diagnosticSteps',
        Icons.checklist_rounded,
        fault.diagnosticSteps,
      ),
      (
        'الحلول المقترحة',
        'solutions',
        Icons.build_circle_outlined,
        fault.solutions,
      ),
    ];
    final present = listSections.where((s) => s.$4.isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ١) الشرح المبسّط أولاً: ماذا يعني العطل، وما خطورته.
        if (meaning != null ||
            fault.severityExplanation?.isNotEmpty == true ||
            fault.severityPercentage != null)
          DiagCard(
            title: 'ماذا يعني هذا العطل؟',
            icon: Icons.lightbulb_outline_rounded,
            iconColor: tone == StatusTone.neutral ? null : tone.color(palette),
            child: MotionExpandable(
              title: 'الشرح الكامل',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (meaning != null)
                    Text(
                      meaning,
                      style: TextStyle(
                        fontSize: AppFontSize.body,
                        color: palette.text,
                        height: 1.6,
                      ),
                    ),
                  if (fault.severityPercentage != null) ...[
                    const SizedBox(height: AppSpace.md),
                    Row(
                      children: [
                        Icon(tone.icon, size: 18, color: tone.color(palette)),
                        const SizedBox(width: AppSpace.sm - 2),
                        Expanded(
                          child: Text(
                            'الخطورة حسب خدمة التحليل',
                            style: TextStyle(
                                fontSize: AppFontSize.caption,
                                color: palette.textMuted,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          '${fault.severityPercentage!.toStringAsFixed(0)}%',
                          style: TextStyle(
                              fontSize: AppFontSize.bodySmall,
                              fontWeight: FontWeight.w800,
                              color: tone.color(palette)),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm - 2),
                    AnimatedProgressBar(
                      value: fault.severityPercentage! / 100,
                      color: tone.color(palette),
                      semanticsLabel: 'نسبة الخطورة',
                    ),
                  ],
                  if (fault.severityExplanation?.isNotEmpty == true) ...[
                    const SizedBox(height: AppSpace.md),
                    DiagNotice(
                      icon: tone.icon,
                      color: tone == StatusTone.neutral
                          ? null
                          : tone.color(palette),
                      title: 'شرح الخطورة',
                      message: fault.severityExplanation!,
                    ),
                  ],
                ],
              ),
            ),
          ),
        // ٢) الأقسام التفصيلية قابلة للطي؛ خلاصتها في البطاقة أعلاه.
        for (var i = 0; i < present.length; i++)
          _ApiListCard(
            title: present[i].$1,
            apiKey: present[i].$2,
            icon: present[i].$3,
            items: present[i].$4,
          ),
      ],
    );
  }

  /// كل الحقول النصية كما وردت من الخدمة (للعرض في التفاصيل التقنية).
  static List<MapEntry<String, String>> rawFields(DtcFault fault) {
    final fields = <String, String?>{
      'category': fault.category,
      'type': fault.type,
      'nameEn': fault.nameEn,
      'title': fault.title,
      'description': fault.description,
      'system': fault.system,
      'meaning': fault.meaning,
      'severity': fault.severity,
      'severityPercentage': fault.severityPercentage == null
          ? null
          : '${fault.severityPercentage!.toStringAsFixed(0)}%',
      'severityExplanation': fault.severityExplanation,
      'status': fault.status,
      'confidence': fault.confidence == null
          ? null
          : '${(fault.confidence! * 100).toStringAsFixed(0)}%',
    };
    return [
      for (final entry in fields.entries)
        if (entry.value != null && entry.value!.trim().isNotEmpty)
          MapEntry(entry.key, entry.value!),
    ];
  }
}

// ============================================================
// التفاصيل التقنية (عند الطلب)
// ============================================================

class _TechnicalCard extends StatelessWidget {
  const _TechnicalCard({
    required this.code,
    required this.entries,
    required this.frames,
    required this.fault,
  });

  final String code;
  final List<ScannedDtc> entries;
  final List<FreezeFrameRecord> frames;
  final DtcFault? fault;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final raw = fault == null || fault!.failed
        ? const <MapEntry<String, String>>[]
        : _DtcFaultCards.rawFields(fault!);
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: AppSpace.xs),
        child: MotionExpandable(
          title: 'التفاصيل التقنية',
          subtitle:
              'حالة الكود، وحدة التحكم، إطار التجميد، بيانات الخدمة الخام',
          icon: Icons.memory_rounded,
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SubHeading('حالة الكود كما أبلغت بها وحدات التحكم'),
                if (entries.isEmpty)
                  Text(
                    'لا توجد قراءة لهذا الكود في آخر فحص على هذا الجهاز.',
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.textMuted),
                  )
                else
                  for (final entry in entries)
                    DiagInfoRow(
                      label: entry.state.label,
                      value: [
                        if (entry.ecuId.isNotEmpty) 'ECU ${entry.ecuId}',
                        if (entry.sourceMode.isNotEmpty) entry.sourceMode,
                      ].join(' • '),
                      ltr: true,
                    ),
                const SizedBox(height: AppSpace.md),
                _SubHeading('إطار التجميد (Freeze Frame)'),
                if (frames.isEmpty)
                  Text(
                    'لم يُقرأ إطار تجميد مرتبط بهذا الكود. يمكنك قراءته من '
                    '«الفحص الشامل» عند الاتصال بالجهاز.',
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.textMuted,
                        height: 1.5),
                  )
                else
                  for (final frame in frames) ...[
                    Text(
                      'الإطار ${frame.frame}'
                      '${frame.ecuId.isEmpty ? '' : ' • ECU ${frame.ecuId}'}',
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          fontWeight: FontWeight.w700,
                          color: palette.textMuted),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    for (final value in frame.values)
                      DiagInfoRow(
                        label: value.label,
                        value: '${formatDiagNumber(value.value)} ${value.unit}'
                            .trim(),
                      ),
                    const SizedBox(height: AppSpace.sm),
                  ],
                if (raw.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.md),
                  _SubHeading('بيانات خدمة التحليل كما وردت'),
                  for (final entry in raw)
                    _ApiFieldRow(
                      label: entry.key,
                      value: entry.value,
                      ltr: entry.key == 'nameEn' ||
                          entry.key == 'category' ||
                          entry.key == 'type' ||
                          entry.key == 'severity' ||
                          entry.key == 'status',
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SubHeading extends StatelessWidget {
  const _SubHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm - 2),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: TextStyle(
            fontSize: AppFontSize.bodySmall,
            fontWeight: FontWeight.w800,
            color: palette.text,
          ),
        ),
      ),
    );
  }
}

/// سطر واحد من حقول الاستجابة — يعرض اسم الحقل كما ورد مع قيمته.
class _ApiFieldRow extends StatelessWidget {
  const _ApiFieldRow({
    required this.label,
    required this.value,
    this.ltr = false,
  });

  final String label;
  final String value;
  final bool ltr;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label:',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: AppFontSize.micro,
              color: palette.textMuted,
              fontWeight: FontWeight.w700,
            ),
            textDirection: TextDirection.ltr,
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: AppFontSize.bodySmall,
              color: palette.text,
              height: 1.5,
            ),
            textDirection: ltr ? TextDirection.ltr : null,
          ),
        ],
      ),
    );
  }
}

/// بطاقة قائمة (أسباب/أعراض/خطوات/حلول) من حقول الاستجابة — قابلة للطي.
class _ApiListCard extends StatelessWidget {
  const _ApiListCard({
    required this.title,
    required this.apiKey,
    required this.icon,
    required this.items,
  });

  final String title;

  /// اسم الحقل في استجابة الخدمة (يظهر صغيراً للمختصين).
  final String apiKey;
  final IconData icon;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.sm + 2),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: AppSpace.xs),
        child: MotionExpandable(
          title: '$title (${items.length})',
          subtitle: apiKey,
          icon: icon,
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: palette.tint(palette.onPrimary),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                                fontSize: AppFontSize.micro,
                                fontWeight: FontWeight.w800,
                                color: palette.onPrimary),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm + 2),
                        Expanded(
                          child: Text(
                            items[i],
                            style: TextStyle(
                              fontSize: AppFontSize.bodySmall,
                              color: palette.text,
                              height: 1.55,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// حالات المحتوى
// ============================================================

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({this.message = 'جارٍ استرجاع تفاصيل العطل...'});

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: AppSpace.sm + 2),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                    fontSize: AppFontSize.bodySmall, color: palette.textMuted),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        SkeletonList(
          count: 3,
          itemHeight: 64,
          label: message,
          leading: const MotionSkeleton(height: 120),
        ),
      ],
    );
  }
}

/// بطاقة توضح غياب بيانات الخدمة لهذا الكود تحديداً.
class _MissingAnalysisCard extends StatelessWidget {
  const _MissingAnalysisCard({
    required this.message,
    this.title = 'لا توجد تفاصيل لهذا الكود',
  });

  final String message;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: EmptyState(
          compact: true,
          icon: Icons.search_off_rounded,
          title: title,
          message: message,
        ),
      ),
    );
  }
}

class _NotFoundCard extends StatelessWidget {
  const _NotFoundCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            EmptyState(
              compact: true,
              icon: Icons.search_off_rounded,
              title: 'الكود غير موجود في قاعدة البيانات',
              message: 'لم تُرجع الخدمة معلومات للكود $code — قد يكون '
                  'خاصاً بمصنّع معين.',
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            EmptyState.kind(
              StateKind.error,
              compact: true,
              title: 'تعذر تحميل شرح العطل',
              message: FriendlyError.from(message).message,
              onRetry: onRetry,
            ),
            if (FriendlyError.from(message).details != null)
              MotionExpandable(
                title: 'التفاصيل التقنية',
                icon: Icons.code_rounded,
                child: SelectableText(
                  message,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                      fontFamily: 'monospace', fontSize: AppFontSize.caption),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
