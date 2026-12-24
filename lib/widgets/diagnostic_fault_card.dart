import 'package:flutter/material.dart';

import '../models/dtc_analysis.dart';
import '../models/fault_insight.dart';
import '../models/vehicle_health.dart';
import '../screens/diagnostic_common.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';
import 'common.dart';

/// بطاقة عطل مختصرة واحدة لكل ملاحظة (كود + وحدة تحكم) ومكوّناتها.
///
/// الافتراضي: الكود، الاسم، الخطورة، الحالة، شرح من جملة أو جملتين، السبب
/// المرجّح، المكوّن المشتبه به، الخطوة التالية، ثم الإصلاح المشروط. كل الحقول
/// التقنية الأصلية محفوظة خلف [FaultDetailsExpandButton] وشاشة التفاصيل.
class FaultStrings {
  const FaultStrings._(this.en);

  final bool en;

  static FaultStrings of(BuildContext context) => FaultStrings._(
      Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  String get likelyCause => _t('السبب المرجّح', 'Likely cause');
  String get suspected => _t('المكوّن المشتبه به', 'Suspected component');
  String get nextStep => _t('الخطوة التالية', 'Next step');
  String get repair => _t('الإصلاح', 'Repair');
  String get replace => _t('الاستبدال', 'Replacement');
  String get technical => _t('تفاصيل تقنية', 'Technical details');
  String get openDetails => _t('فتح تفاصيل العطل', 'Open fault details');
  String get manufacturer => _t('خاص بالصانع', 'Manufacturer-specific');
  String get related => _t('قد تكون أعطالاً مرتبطة', 'Possibly related faults');
  String get relatedNote =>
      _t('ارتباط محتمل غير مؤكد', 'Possible, unconfirmed');
  String get fieldTitle => _t('العنوان', 'Title');
  String get fieldDescription => _t('الوصف', 'Description');
  String get fieldMeaning => _t('المعنى', 'Meaning');
  String get fieldSystem => _t('النظام', 'System');
  String get fieldSeverity => _t('الخطورة', 'Severity');
  String get fieldSeverityPct => _t('نسبة الخطورة', 'Severity score');
  String get fieldStatus => _t('الحالة', 'Status');
  String get fieldConfidence => _t('الثقة', 'Confidence');
  String get fieldReason => _t('سبب الخطورة', 'Severity reason');

  String severity(FaultSeverityLevel level) => switch (level) {
        FaultSeverityLevel.critical => _t('حرج', 'Critical'),
        FaultSeverityLevel.high => _t('خطورة مرتفعة', 'High'),
        FaultSeverityLevel.warning => _t('تحذير', 'Warning'),
        FaultSeverityLevel.info => _t('معلومة', 'Informational'),
        FaultSeverityLevel.unknown => _t('خطورة غير محددة', 'Unknown severity'),
      };

  String severityA11y(FaultSeverityLevel level) =>
      _t('الخطورة: ${severity(level)}', 'Severity: ${severity(level)}');

  String status(DtcState state) => en
      ? switch (state) {
          DtcState.stored => 'Stored',
          DtcState.pending => 'Pending',
          DtcState.confirmed => 'Confirmed',
          DtcState.permanent => 'Permanent',
          DtcState.intermittent => 'Intermittent',
          DtcState.historical => 'Historical',
          DtcState.unknown => 'Unknown status',
        }
      : state.label;

  String statusA11y(DtcState state) =>
      _t('الحالة: ${status(state)}', 'Status: ${status(state)}');

  /// سطر حالة التحليل تحت البطاقة (null = تحليل الخادم حاضر).
  String? sourceNote(FaultInsight insight) => switch (insight.source) {
        FaultInsightSource.ai => null,
        FaultInsightSource.loading => _t('إرشاد مبدئي — جارٍ التحليل الذكي…',
            'Initial guidance — AI analysis in progress…'),
        FaultInsightSource.unavailable => _t(
            'التحليل الذكي غير متاح مؤقتاً — المعروض إرشاد مبدئي.',
            'AI analysis is temporarily unavailable — showing initial '
                'guidance.'),
        FaultInsightSource.local => _t('إرشاد مبدئي قبل التحليل الذكي.',
            'Initial guidance before AI analysis.'),
        FaultInsightSource.invalidCode => _t(
            'رمز العطل غير صالح — تحقق من الكود المُدخل.',
            'Invalid fault code — check the code entered.'),
      };

  String cardLabel(FaultInsight insight) => _t(
      'كود ${insight.code}: ${insight.title}',
      'Code ${insight.code}: ${insight.title}');
}

IconData faultActionIcon(FaultActionKind kind) => switch (kind) {
      FaultActionKind.inspect => Icons.search_rounded,
      FaultActionKind.test => Icons.speed_rounded,
      FaultActionKind.wiring => Icons.cable_rounded,
      FaultActionKind.powerSupply => Icons.bolt_rounded,
      FaultActionKind.leak => Icons.air_rounded,
      FaultActionKind.clean => Icons.cleaning_services_rounded,
      FaultActionKind.repair => Icons.build_rounded,
      FaultActionKind.replace => Icons.swap_horiz_rounded,
      FaultActionKind.monitor => Icons.visibility_rounded,
      FaultActionKind.professional => Icons.engineering_rounded,
      FaultActionKind.stopDriving => Icons.dangerous_rounded,
    };

// ============================================================
// DiagnosticFaultCard
// ============================================================

class DiagnosticFaultCard extends StatelessWidget {
  const DiagnosticFaultCard({
    super.key,
    required this.insight,
    this.fault,
    this.onTap,
    this.showDetails = true,
    this.margin = const EdgeInsets.only(bottom: AppSpace.sm + 2),
    this.footer,
    this.embedded = false,
    this.showHeader = true,
  });

  final FaultInsight insight;

  /// تحليل الخادم الأصلي (لقسم التفاصيل التقنية) — بلا حذف أي حقل.
  final DtcFault? fault;

  /// فتح شاشة التفاصيل؛ null = البطاقة نفسها داخل شاشة التفاصيل.
  final VoidCallback? onTap;
  final bool showDetails;
  final EdgeInsetsGeometry margin;

  /// سطر إضافي أسفل البطاقة (حالة التحليل في شاشة الفحص مثلاً).
  final Widget? footer;

  /// داخل بطاقة أخرى: سطح هادئ بدل بطاقة داخل بطاقة.
  final bool embedded;

  /// false داخل شاشة التفاصيل: ترويستها تعرض الكود والاسم أصلاً.
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = FaultStrings.of(context);
    final note = s.sourceNote(insight);
    final body = Padding(
      padding: const EdgeInsets.all(AppSpace.lg - 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHeader) ...[
            FaultCodeHeader(insight: insight, navigable: onTap != null),
            const SizedBox(height: AppSpace.sm),
          ],
          Wrap(
            spacing: AppSpace.sm - 2,
            runSpacing: AppSpace.xs,
            children: [
              FaultSeverityBadge(level: insight.severity),
              for (final state in insight.observation.states)
                FaultStatusBadge(state: state),
              if (insight.observation.moduleLabel case final String module)
                DiagTag(
                  label: module,
                  color: palette.textMuted,
                  icon: Icons.memory_rounded,
                ),
              if (insight.observation.entries
                  .any((entry) => entry.sourceMode == 'UDS19'))
                DiagTag(label: 'UDS', color: palette.textMuted),
              if (insight.manufacturerSpecific)
                DiagTag(
                  label: s.manufacturer,
                  color: palette.textMuted,
                  icon: Icons.factory_rounded,
                ),
            ],
          ),
          if (insight.summary != null) ...[
            const SizedBox(height: AppSpace.sm),
            FaultBriefDescription(text: insight.summary!),
          ],
          if (insight.safetyNote != null) ...[
            const SizedBox(height: AppSpace.sm),
            DiagNotice(
              icon: Icons.warning_amber_rounded,
              color: palette.error,
              message: insight.safetyNote!,
            ),
          ],
          if (insight.likelyCauses.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            FaultLikelyCauses(causes: insight.likelyCauses),
          ],
          if (insight.suspectedComponents.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm - 2),
            SuspectedComponentSection(components: insight.suspectedComponents),
          ],
          if (insight.nextAction != null) ...[
            const SizedBox(height: AppSpace.sm + 2),
            FaultRecommendedAction(action: insight.nextAction!),
          ],
          if (insight.repairAction != null ||
              insight.replacementCondition != null) ...[
            const SizedBox(height: AppSpace.sm),
            FaultRepairRecommendation(
              action: insight.repairAction,
              replacement: insight.replacementCondition,
            ),
          ],
          if (note != null) ...[
            const SizedBox(height: AppSpace.sm),
            _FaultNote(
              text: note,
              loading: insight.source == FaultInsightSource.loading,
              warning: insight.source == FaultInsightSource.unavailable ||
                  insight.source == FaultInsightSource.invalidCode,
            ),
          ],
          if (footer != null) ...[
            const SizedBox(height: AppSpace.sm - 2),
            footer!,
          ],
          if (showDetails && fault != null && !fault!.failed)
            FaultDetailsExpandButton(fault: fault!),
        ],
      ),
    );

    final content = onTap == null
        ? body
        : InkWell(
            borderRadius: embedded ? BorderRadius.circular(kRadiusSmall) : null,
            onTap: () {
              AppHaptics.selection(context);
              onTap!();
            },
            child: body,
          );
    final card = embedded
        ? Material(
            color: palette.surface,
            borderRadius: BorderRadius.circular(kRadiusSmall),
            child: content,
          )
        : Card(margin: EdgeInsets.zero, child: content);
    return Padding(
      padding: margin,
      child: onTap == null
          ? card
          : Semantics(
              button: true,
              label: s.cardLabel(insight),
              hint: s.openDetails,
              child: MotionPress(scale: .985, child: card),
            ),
    );
  }
}

/// الكود (قابل للنسخ) واسم العطل.
class FaultCodeHeader extends StatelessWidget {
  const FaultCodeHeader(
      {super.key, required this.insight, this.navigable = false});

  final FaultInsight insight;
  final bool navigable;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final latin = !RegExp(r'[؀-ۿ]').hasMatch(insight.title);
    return Row(
      children: [
        DtcCodeBadge(code: insight.code),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(
            insight.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: AppFontSize.body,
              color: palette.text,
              height: 1.35,
            ),
            textDirection: latin ? TextDirection.ltr : TextDirection.rtl,
            textAlign: Directionality.of(context) == TextDirection.rtl
                ? TextAlign.right
                : TextAlign.left,
          ),
        ),
        if (navigable)
          Icon(Icons.chevron_right_rounded, color: palette.textMuted, size: 20),
      ],
    );
  }
}

/// الخطورة: أيقونة + نص + لون دلالي (لا تعتمد على اللون وحده).
class FaultSeverityBadge extends StatelessWidget {
  const FaultSeverityBadge({super.key, required this.level});

  final FaultSeverityLevel level;

  @override
  Widget build(BuildContext context) {
    final s = FaultStrings.of(context);
    final tone = faultSeverityTone(level);
    return Semantics(
      label: s.severityA11y(level),
      excludeSemantics: true,
      child: DiagTag(
        label: s.severity(level),
        color: tone.color(Palette.of(context)),
        icon: level == FaultSeverityLevel.unknown
            ? Icons.help_outline_rounded
            : tone.icon,
      ),
    );
  }
}

/// حالة الكود في وحدة التحكم — لون محايد عمداً: الحالة ليست خطورة.
class FaultStatusBadge extends StatelessWidget {
  const FaultStatusBadge({super.key, required this.state});

  final DtcState state;

  @override
  Widget build(BuildContext context) {
    final s = FaultStrings.of(context);
    return Semantics(
      label: s.statusA11y(state),
      excludeSemantics: true,
      child: DiagTag(
        label: s.status(state),
        color: Palette.of(context).textMuted,
        icon: switch (state) {
          DtcState.pending ||
          DtcState.intermittent =>
            Icons.hourglass_top_rounded,
          DtcState.permanent => Icons.push_pin_rounded,
          DtcState.historical => Icons.history_rounded,
          DtcState.unknown => Icons.help_outline_rounded,
          DtcState.stored || DtcState.confirmed => Icons.save_rounded,
        },
      ),
    );
  }
}

class FaultBriefDescription extends StatelessWidget {
  const FaultBriefDescription({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: AppFontSize.bodySmall,
          color: Palette.of(context).text,
          height: 1.5,
        ),
      );
}

class FaultLikelyCauses extends StatelessWidget {
  const FaultLikelyCauses({super.key, required this.causes});

  final List<String> causes;

  @override
  Widget build(BuildContext context) => _FaultLine(
        icon: Icons.lightbulb_outline_rounded,
        label: FaultStrings.of(context).likelyCause,
        text: causes.join(FaultStrings.of(context).en ? '; ' : '؛ '),
      );
}

class SuspectedComponentSection extends StatelessWidget {
  const SuspectedComponentSection({super.key, required this.components});

  final List<SuspectedComponent> components;

  @override
  Widget build(BuildContext context) {
    final en = FaultStrings.of(context).en;
    return _FaultLine(
      icon: Icons.settings_suggest_rounded,
      label: FaultStrings.of(context).suspected,
      text: components.map((item) => item.name).join(en ? ', ' : '، '),
      detail: components.map((item) => item.reason).nonNulls.firstOrNull,
    );
  }
}

/// الخطوة التالية — أبرز عنصر في البطاقة بعد الكود.
class FaultRecommendedAction extends StatelessWidget {
  const FaultRecommendedAction({super.key, required this.action});

  final FaultAction action;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final urgent = action.kind == FaultActionKind.stopDriving;
    final color = urgent ? palette.error : palette.onPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.sm + 2),
      decoration: BoxDecoration(
        color: palette.tint(color),
        borderRadius: AppRadius.mdAll,
      ),
      child: _FaultLine(
        icon: faultActionIcon(action.kind),
        iconColor: color,
        label: FaultStrings.of(context).nextStep,
        labelColor: color,
        text: action.text,
        strong: true,
      ),
    );
  }
}

/// الإصلاح أو التنظيف المناسب، ومتى يُستبدل المكوّن (بعد تأكيد العطل).
class FaultRepairRecommendation extends StatelessWidget {
  const FaultRepairRecommendation({super.key, this.action, this.replacement});

  final FaultAction? action;
  final String? replacement;

  @override
  Widget build(BuildContext context) {
    final s = FaultStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (action != null)
          _FaultLine(
            icon: faultActionIcon(action!.kind),
            label: s.repair,
            text: action!.text,
          ),
        if (action != null && replacement != null)
          const SizedBox(height: AppSpace.sm - 2),
        if (replacement != null)
          _FaultLine(
            icon: faultActionIcon(FaultActionKind.replace),
            label: s.replace,
            text: replacement!,
          ),
      ],
    );
  }
}

/// ملخص إضافي لأعطال قد يجمعها سبب واحد — لا يُغني عن بطاقاتها.
class RelatedFaultsSummary extends StatelessWidget {
  const RelatedFaultsSummary({super.key, required this.groups});

  final List<RelatedFaultGroup> groups;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) return const SizedBox.shrink();
    final palette = Palette.of(context);
    final s = FaultStrings.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm + 2),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg - 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.hub_rounded, size: 18, color: palette.info),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        s.related,
                        style: TextStyle(
                          fontSize: AppFontSize.bodySmall,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              for (final group in groups) ...[
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: AppSpace.sm - 2,
                  runSpacing: AppSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final code in group.codes)
                      Text(
                        code,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: AppFontSize.caption,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  group.nextAction == null
                      ? group.summary
                      : '${group.summary} ${group.nextAction}',
                  style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    color: palette.text,
                    height: 1.5,
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.xs),
              Text(
                s.relatedNote,
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// كل حقول التحليل الأصلية كما وردت من الخادم، عند الطلب.
class FaultDetailsExpandButton extends StatelessWidget {
  const FaultDetailsExpandButton({super.key, required this.fault});

  final DtcFault fault;

  @override
  Widget build(BuildContext context) {
    final s = FaultStrings.of(context);
    final fields = <(String, String?)>[
      (s.fieldTitle, fault.title),
      if (fault.nameEn?.trim() != fault.title?.trim()) ('SAE', fault.nameEn),
      (s.fieldMeaning, fault.meaning),
      if (fault.description?.trim() != fault.meaning?.trim())
        (s.fieldDescription, fault.description),
      (s.fieldSystem, fault.system),
      (s.fieldSeverity, fault.severity),
      (
        s.fieldSeverityPct,
        fault.severityPercentage == null
            ? null
            : '${fault.severityPercentage!.toStringAsFixed(0)}%',
      ),
      (s.fieldReason, fault.severityReason ?? fault.severityExplanation),
      (s.fieldStatus, fault.status),
      (
        s.fieldConfidence,
        fault.confidence == null
            ? null
            : '${(fault.confidence! * 100).toStringAsFixed(0)}%',
      ),
    ].where((item) => item.$2?.trim().isNotEmpty == true).toList();
    if (fields.isEmpty) return const SizedBox.shrink();
    return MotionExpandable(
      title: s.technical,
      icon: Icons.data_object_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, value) in fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: '$label: ',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Palette.of(context).textMuted,
                    ),
                  ),
                  TextSpan(text: value!.trim()),
                ]),
                style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: Palette.of(context).text,
                  height: 1.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// داخلي
// ============================================================

/// سطر «أيقونة — تسمية: نص».
class _FaultLine extends StatelessWidget {
  const _FaultLine({
    required this.icon,
    required this.label,
    required this.text,
    this.detail,
    this.iconColor,
    this.labelColor,
    this.strong = false,
  });

  final IconData icon;
  final String label;
  final String text;
  final String? detail;
  final Color? iconColor;
  final Color? labelColor;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 17, color: iconColor ?? palette.textMuted),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: '$label: ',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: labelColor ?? palette.textMuted,
                    ),
                  ),
                  TextSpan(text: text),
                ]),
                style: TextStyle(
                  fontSize: AppFontSize.bodySmall,
                  fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                  color: palette.text,
                  height: 1.5,
                ),
              ),
              if (detail != null)
                Text(
                  detail!,
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    color: palette.textMuted,
                    height: 1.45,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FaultNote extends StatelessWidget {
  const _FaultNote({
    required this.text,
    this.loading = false,
    this.warning = false,
  });

  final String text;
  final bool loading;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color =
        warning ? palette.readable(palette.warning) : palette.textMuted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          warning
              ? Icons.cloud_off_rounded
              : loading
                  ? Icons.hourglass_top_rounded
                  : Icons.info_outline_rounded,
          size: 15,
          color: color,
        ),
        const SizedBox(width: AppSpace.sm - 2),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
                fontSize: AppFontSize.caption, color: color, height: 1.45),
          ),
        ),
      ],
    );
  }
}
