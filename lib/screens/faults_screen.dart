import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/ai_usage.dart';
import '../models/dtc_analysis.dart';
import '../models/fault_insight.dart';
import '../services/concise_text.dart';
import '../services/dtc_analysis_response_mapper.dart';
import '../services/related_faults_analyzer.dart';
import '../theme/app_colors.dart';
import '../widgets/ai_usage.dart';
import '../widgets/common.dart';
import '../widgets/app_motion.dart';
import '../widgets/diagnostic_fault_card.dart';
import 'diagnostic_common.dart';
import 'fault_details_screen.dart';
import 'vehicle_assistant_screen.dart';

/// أنظمة الكود المعيارية (تُستخدم فقط في شاشة التفاصيل اليدوية
/// عند غياب بيانات خدمة التحليل — لا تُعرض ضمن بيانات الأعطال).
enum DtcSystem {
  powertrain('P', 'المحرك / ناقل الحركة', Icons.car_repair_rounded),
  chassis('C', 'الشاسي', Icons.directions_rounded),
  body('B', 'هيكل السيارة', Icons.accessibility_new_rounded),
  network('U', 'الشبكة والاتصالات', Icons.settings_input_antenna_rounded),
  unknown('', 'نظام غير معروف', Icons.help_outline_rounded);

  const DtcSystem(this.prefix, this.displayName, this.icon);
  final String prefix;
  final String displayName;
  final IconData icon;

  static DtcSystem fromCode(String code) {
    if (code.isEmpty) return unknown;
    for (final s in DtcSystem.values) {
      if (s.prefix.isNotEmpty && s.prefix == code[0].toUpperCase()) return s;
    }
    return unknown;
  }
}

/// الشاشة الثانية: قائمة أعطال السيارة من آخر فحص فعلي، مع تفاصيل
/// كل كود من استجابة `POST /api/analyze/dtc`.
///
/// للعرض فقط (قرار المالك، 2026-12-17): إطار التجميد ومسح الأكواد وتقرير
/// التشخيص في «الفحص الشامل»، والتقارير في «مركز التقارير» أيضاً.
class FaultsScreen extends StatelessWidget {
  const FaultsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('أعطال السيارة'),
        actions: [
          IconButton(
            tooltip: controller.connected
                ? 'فحص جديد'
                : 'فحص جديد (يتطلب الاتصال بالجهاز)',
            onPressed: controller.busy ||
                    controller.vehicleDetails == null ||
                    !controller.connected
                ? null
                : () => controller.readDtc(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          if (controller.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: ErrorBanner(
                message: controller.error!,
                onDismiss: controller.clearError,
              ),
            ),
          Expanded(
            child: _buildBody(context, controller, palette),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppController controller,
    Palette palette,
  ) {
    if (controller.busy) {
      // هيكل القائمة بدل مؤشر دوّار في منتصف الشاشة: لا قفزة في التخطيط.
      return ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.lg, AppSpace.xs, AppSpace.lg, AppSpace.xxl),
        children: [
          Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpace.sm + 2),
              Expanded(
                child: Text('جارٍ قراءة الأكواد من الجهاز...',
                    style: TextStyle(
                        fontSize: AppFontSize.bodySmall,
                        color: palette.textMuted)),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          const SkeletonList(
              count: 3, itemHeight: 96, label: 'جارٍ قراءة الأكواد'),
        ],
      );
    }

    if (!controller.hasReadDtc) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.xxl),
        children: [
          Center(
            child: EmptyState(
              compact: true,
              icon: Icons.pending_actions_rounded,
              title: 'لم يُجرَ فحص بعد',
              message: 'لا يمكن عرض الأعطال قبل تنفيذ فحص فعلي عبر '
                  'الاتصال بجهاز التشخيص OBD-II.',
              action: SizedBox(
                height: AppSizes.minTouchTarget,
                child: ElevatedButton.icon(
                  onPressed: controller.busy ||
                          controller.vehicleDetails == null ||
                          !controller.connected
                      ? null
                      : () => controller.readDtc(),
                  icon: const Icon(Icons.bolt_rounded, size: 20),
                  label: const Text('فحص أكواد الأعطال الآن'),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final codes = controller.dtcCodes;
    final analysis = controller.dtcAnalysis;

    if (codes.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          EmptyState(
            icon: Icons.verified_rounded,
            title: analysis?.title.isNotEmpty == true
                ? analysis!.title
                : 'لا توجد أعطال مسجلة',
            message: analysis?.description.isNotEmpty == true
                ? analysis!.description
                : 'نتيجة الفحص الفعلي (${_scanTimeText(controller.lastDtcScanTime)}) '
                    'تُبيّن أن نظام المركبة لا يحتفظ بأكواد أعطال حالياً.',
            compact: true,
          ),
          if (controller.dtcAnalysisLoading) ...[
            const SizedBox(height: 14),
            const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ],
          if (controller.dtcAnalysisError != null) ...[
            const SizedBox(height: 14),
            AiLimitGate(
              controller: controller.aiUsage,
              use: AiUse.analyses,
              refusal: controller.dtcAnalysisRefusal,
              child: _AnalysisErrorCard(
                message: controller.dtcAnalysisError!,
                onRetry: () => controller.analyzeDtcCodes(codes),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'لا يمكن اعتبار ذلك ضماناً دائماً — كرر الفحص دورياً.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
        ],
      );
    }

    // بطاقة لكل ملاحظة (كود + وحدة تحكم)، الأشد خطورة أولاً.
    final en = FaultStrings.of(context).en;
    final mapper = DTCAnalysisResponseMapper(en: en);
    final observations = controller.faultObservations;
    final insights = <FaultInsight>[
      for (final observation in observations)
        mapper.map(
          observation,
          analysis: analysis,
          loading: controller.dtcAnalysisLoading,
          unavailable: controller.dtcAnalysisError != null,
        ),
    ];
    final order = <FaultInsight, int>{
      for (var i = 0; i < insights.length; i++) insights[i]: i,
    };
    insights.sort((a, b) {
      final bySeverity = b.severity.index.compareTo(a.severity.index);
      return bySeverity != 0 ? bySeverity : order[a]! - order[b]!;
    });
    final related = RelatedFaultsAnalyzer.analyze(
      observations,
      server: analysis?.relatedFaults ?? const <RelatedFaultGroup>[],
      en: en,
    );

    return RefreshIndicator(
      onRefresh: () => controller.readDtc(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (!controller.connected) ...[
            DiagNotice(
              icon: Icons.history_toggle_off_rounded,
              title: 'نتيجة آخر قراءة محفوظة',
              message: 'قُرئت في ${_scanTimeText(controller.lastDtcScanTime)}. '
                  'الجهاز غير متصل الآن، لذا قد لا تعكس الحالة الراهنة.',
            ),
            const SizedBox(height: AppSpace.sm + 2),
          ],
          // ملخص استجابة الخدمة (العنوان/الوصف/العدد) كما وردت.
          if (analysis != null) _AnalysisHeader(analysis: analysis),

          if (controller.dtcAnalysisLoading) ...[
            const SizedBox(height: 8),
            _AnalysisLoadingBar(count: codes.length),
          ],

          if (controller.dtcAnalysisError != null) ...[
            const SizedBox(height: 8),
            AiLimitGate(
              controller: controller.aiUsage,
              use: AiUse.analyses,
              refusal: controller.dtcAnalysisRefusal,
              child: _AnalysisErrorCard(
                message: controller.dtcAnalysisError!,
                onRetry: () => controller.analyzeDtcCodes(codes),
              ),
            ),
          ],

          const SizedBox(height: 4),
          RelatedFaultsSummary(groups: related),
          for (final item in insights)
            MotionEntrance(
              key: ValueKey('fault-${item.observation.id}'),
              child: DiagnosticFaultCard(
                insight: item,
                fault: analysis?.faultForObservation(item.observation),
                footer: _failureNote(
                    context, analysis?.faultForObservation(item.observation)),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => FaultDetailsScreen(
                      code: item.code,
                      ecuId: item.observation.ecuId,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          // §11: سؤال المساعد عن الأعطال الحالية مع تقرير الفحص.
          AskAssistantButton(
            source: 'faults_list',
            attachments: (c, language) => [
              ...c.assistantActiveDtcAttachments(language),
              c.assistantCurrentReportAttachment(language),
            ],
            promptAr: 'ما المشكلة الحالية في مركبتي؟ وما الأعطال التي يجب '
                'إصلاحها أولاً؟',
            promptEn: 'What is currently wrong with my vehicle, and which '
                'faults should be repaired first?',
          ),
        ],
      ),
    );
  }

  /// سبب فشل تحليل كود بعينه كما أرسله الخادم (بصيغة مفهومة).
  Widget? _failureNote(BuildContext context, DtcFault? fault) {
    if (fault == null || !fault.failed) return null;
    return _StatusLine(
      icon: Icons.error_outline_rounded,
      color: Palette.of(context).error,
      text: FriendlyError.from(fault.error?.isNotEmpty == true
              ? fault.error!
              : 'تعذر تحليل رمز العطل')
          .message,
    );
  }

  String _scanTimeText(DateTime? time) =>
      time == null ? 'غير معروف' : formatRecordTime(time.toLocal());
}

// ============================================================
// ترويسة استجابة الخدمة
// ============================================================

class _AnalysisHeader extends StatelessWidget {
  const _AnalysisHeader({required this.analysis});

  final DtcAnalysisResult analysis;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: palette.tint(palette.error),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(Icons.report_gmailerrorred_rounded,
                    color: palette.error, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      analysis.title.isNotEmpty
                          ? analysis.title
                          : '${analysis.totalFaults} أعطال',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: AppFontSize.body,
                        color: palette.text,
                      ),
                    ),
                    if (analysis.description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        conciseText(analysis.description, maxChars: 140),
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: palette.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpace.sm - 2),
                    DiagTag(
                      label: 'عدد الأعطال المحلَّلة: ${analysis.totalFaults}',
                      color: palette.textMuted,
                      icon: Icons.format_list_numbered_rounded,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnalysisLoadingBar extends StatelessWidget {
  const _AnalysisLoadingBar({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'جارٍ تحليل $count ${count == 1 ? 'كود' : 'أكواد'} عبر خدمة التحليل...',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnalysisErrorCard extends StatelessWidget {
  const _AnalysisErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    // رسالة مفهومة أولاً، والنص التقني خلف «التفاصيل التقنية».
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm + 2),
      child: ErrorBanner(
        message: 'التحليل الذكي غير متاح مؤقتاً. الأكواد معروضة مع إرشاد '
            'مبدئي: $message',
        onRetry: onRetry,
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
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
