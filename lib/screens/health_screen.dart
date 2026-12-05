import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../controllers/app_controller.dart';
import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/vehicle_health.dart';
import '../theme/app_colors.dart';
import '../widgets/common.dart';
import 'diagnostic_common.dart';
import '../widgets/app_motion.dart';
import '../widgets/health_chart.dart';
import '../widgets/remote_health_score_card.dart';
import 'vehicle_assistant_screen.dart';

/// تبويب صحة المركبة: لوحة تقييم مبنية على بيانات محفوظة فعلاً،
/// مع توضيح التغطية والثقة والقيود.
///
/// لا تعرض هذه الشاشة أي درجة عند نقص البيانات ([SystemHealth.score]
/// و[VehicleHealthAssessment.overallScore] يساويان null)، ولا تنسب
/// استنتاجات التطبيق إلى ECU.
class HealthScreen extends StatelessWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('صحة المركبة'),
        actions: [
          IconButton(
            tooltip: 'تحديث التقييم',
            onPressed: controller.healthLoading
                ? null
                : () => controller.loadHealthData(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'خيارات سجل الصحة',
            onSelected: (value) async {
              if (value == 'methodology') {
                _showMethodology(context, controller);
              } else if (value == 'delete') {
                await _confirmDelete(context, controller);
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'methodology',
                child: Text('المنهجية والقيود'),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Text('حذف سجل هذه المركبة'),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (controller.healthError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: ErrorBanner(
                message: controller.healthError!,
                onRetry: controller.healthLoading
                    ? null
                    : () => controller.loadHealthData(),
              ),
            ),
          if (controller.healthScanning)
            const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _buildBody(context, controller, palette)),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppController controller,
    Palette palette,
  ) {
    if (controller.healthLoading && !controller.healthLoaded) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.xxl),
        children: [
          Text('جارٍ تحميل سجل الصحة...',
              style: TextStyle(
                  fontSize: AppFontSize.bodySmall, color: palette.textMuted)),
          const SizedBox(height: AppSpace.md),
          const SkeletonList(
            count: 3,
            itemHeight: 88,
            label: 'جارٍ تحميل سجل الصحة',
            leading: MotionSkeleton(height: 150),
          ),
        ],
      );
    }

    final assessment = controller.healthAssessment;
    if (!controller.healthLoaded &&
        assessment == null &&
        controller.healthError != null) {
      // فشل التحميل حالة مختلفة عن «لا بيانات بعد»: شرح + إعادة محاولة.
      return ListView(
        padding: const EdgeInsets.all(AppSpace.xxl),
        children: [
          EmptyState.kind(
            StateKind.error,
            title: 'تعذر تحميل سجل الصحة',
            message: FriendlyError.from(controller.healthError!).message,
            onRetry: controller.healthLoading
                ? null
                : () => controller.loadHealthData(),
          ),
        ],
      );
    }
    if (!controller.healthLoaded || assessment == null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          EmptyState(
            icon: Icons.health_and_safety_outlined,
            title: 'لا يوجد تقييم صحي بعد',
            message: 'سيُبنى التقييم من جلسات الفحص وقراءات الحساسات '
                'المحفوظة لهذه المركبة. لا تُعرض درجات دون بيانات كافية.',
            action: SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: controller.healthLoading
                    ? null
                    : () => controller.loadHealthData(),
                icon: const Icon(Icons.refresh_rounded, size: 19),
                label: const Text('تحميل سجل الصحة'),
              ),
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: () => controller.loadHealthData(showLoading: false),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
        children: [
          MotionEntrance(
              child: _OverviewCard(
                  assessment: assessment, controller: controller)),
          const SizedBox(height: 12),
          // درجة الخادم منفصلة عن التقدير المحلي أعلاه (§11).
          const RemoteHealthScoreCard(),
          const SizedBox(height: 8),
          // §11 (مواصفة المساعد): درجة الصحة ← المساعد الذكي.
          if (controller.assistantVehicleId != null)
            AskAssistantButton(
              source: 'vehicle_health_score',
              attachments: (c, language) => [
                c.assistantHealthScoreAttachment(language),
                c.assistantBaselineAttachment(language),
              ],
              promptAr: 'لماذا درجة صحة مركبتي بهذا المستوى، وكيف أحسّنها؟',
              promptEn: "Why is my vehicle's health score at this level, and "
                  'how can I improve it?',
            ),
          const SizedBox(height: 12),
          MotionEntrance(
              index: 1,
              child:
                  _QuickStats(assessment: assessment, controller: controller)),
          const SizedBox(height: 12),
          MotionEntrance(index: 2, child: _ActionRow(controller: controller)),
          const SizedBox(height: 12),
          // الإجراءات مجمّعة في بطاقة واحدة بدل أزرار متتالية بنفس الوزن.
          DiagCard(
            title: 'التقرير والحفظ',
            subtitle: 'معاينة تقرير PDF أو حفظ آخر جلسة فحص',
            icon: Icons.save_alt_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: controller.reportGenerating ||
                          !controller.hasReadDtc
                      ? null
                      : () async {
                          var bytes = await controller.generateReportPdf();
                          if (!context.mounted) return;
                          if (bytes == null &&
                              controller.reportAnalysisIncomplete) {
                            final proceed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                      title: const Text(
                                          'بعض شروحات الأعطال غير متاحة'),
                                      content: const Text(
                                          'يمكنك إعادة المحاولة أو إنشاء التقرير بالبيانات المتاحة مع توضيح الشروحات المفقودة.'),
                                      actions: [
                                        TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context, false),
                                            child: const Text(
                                                'إعادة المحاولة لاحقاً')),
                                        FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(context, true),
                                            child:
                                                const Text('المتابعة بالمتاح'))
                                      ],
                                    ));
                            if (!context.mounted) return;
                            if (proceed != true) return;
                            bytes = await controller.generateReportPdf(
                                allowIncomplete: true);
                            if (!context.mounted) return;
                          }
                          if (bytes == null) {
                            showFeedback(
                                context,
                                FriendlyError.from(controller.reportError ??
                                        'تعذر إنشاء التقرير.')
                                    .message,
                                tone: StatusTone.critical);
                            return;
                          }
                          final reportBytes = bytes;
                          await Printing.layoutPdf(
                              onLayout: (_) async => reportBytes);
                        },
                  icon: controller.reportGenerating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.picture_as_pdf_outlined),
                  label: Text(controller.reportGenerating
                      ? 'جارٍ تجهيز التقرير وتحليل الأكواد...'
                      : 'معاينة وطباعة تقرير الصحة PDF'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: controller.healthSaving ||
                          controller.healthScanning
                      ? null
                      : () async {
                          final saved =
                              await controller.saveLatestHealthScanOnDevice();
                          if (!context.mounted) return;
                          showFeedback(
                            context,
                            saved
                                ? 'تم حفظ جلسة الفحص والتحقق منها على هذا الجهاز فقط.'
                                : FriendlyError.from(controller.healthError ??
                                        'تعذر حفظ جلسة الفحص.')
                                    .message,
                            tone: saved
                                ? StatusTone.healthy
                                : StatusTone.critical,
                          );
                        },
                  icon: controller.healthSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  label: Text(controller.healthSaving
                      ? 'جارٍ الحفظ على الجهاز...'
                      : 'حفظ جلسة الفحص على الجهاز'),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: controller.healthRemoteSaving ||
                          controller.healthScanning
                      ? null
                      : () async {
                          final saved =
                              await controller.saveLatestHealthScanToServer();
                          if (!context.mounted) return;
                          showFeedback(
                            context,
                            saved
                                ? 'أكد الخادم وجود جلسة الفحص لهذه المركبة.'
                                : FriendlyError.from(
                                        controller.healthRemoteError ??
                                            'تعذر حفظ الفحص على الخادم.')
                                    .message,
                            tone: saved
                                ? StatusTone.healthy
                                : StatusTone.critical,
                          );
                        },
                  icon: controller.healthRemoteSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.cloud_upload_outlined),
                  label: Text(controller.healthRemoteSaving
                      ? 'جارٍ الحفظ على الخادم...'
                      : 'حفظ جلسة الفحص على الخادم'),
                ),
                const SizedBox(height: 6),
                Text(
                    'تنبيه: خدمة سجل الفحص البعيدة عامة حالياً ولا توفر خصوصية الحساب.',
                    style: TextStyle(
                        color: palette.textMuted, fontSize: AppFontSize.micro)),
              ],
            ),
          ),
          if (assessment.findings.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader(
              title: 'ملاحظات وتنبيهات',
              subtitle:
                  '${assessment.findings.length} ملاحظة — مرتّبة حسب الشدة',
              icon: Icons.insights_rounded,
            ),
            const SizedBox(height: 8),
            ...assessment.findings
                .take(8)
                .map((finding) => _FindingCard(finding: finding)),
          ],
          const SizedBox(height: 20),
          SectionHeader(
            title: 'تقييم الأنظمة',
            subtitle: 'الدرجة تظهر فقط عند توفر بيانات كافية',
            icon: Icons.directions_car_filled_rounded,
          ),
          const SizedBox(height: 8),
          _SystemsGrid(systems: assessment.systems),
          if (assessment.trends.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader(
              title: 'اتجاهات الحساسات',
              subtitle:
                  '${assessment.readingCount} قراءة محفوظة — بلا استيفاء أو قيم مصطنعة',
              icon: Icons.show_chart_rounded,
            ),
            const SizedBox(height: 8),
            ...assessment.trends.take(6).map((trend) => _TrendCard(
                  trend: trend,
                  readings: controller.healthReadings
                      .where((item) => item.key == trend.key)
                      .map((item) => item.value.toDouble())
                      .toList(growable: false),
                )),
          ],
          const SizedBox(height: 20),
          SectionHeader(
            title: 'سجل أكواد الأعطال',
            subtitle: 'أول/آخر مشاهدة سجّلها هذا التطبيق — لا تاريخ ECU الكامل',
            icon: Icons.timeline_rounded,
          ),
          const SizedBox(height: 8),
          _DtcTimeline(records: controller.healthDtcRecords),
          const SizedBox(height: 20),
          _MaintenanceSection(controller: controller),
          const SizedBox(height: 20),
          SectionHeader(
            title: 'جلسات الفحص',
            subtitle: 'كل الجلسات قراءة فقط — بلا مسح أو برمجة',
            icon: Icons.fact_check_outlined,
          ),
          const SizedBox(height: 8),
          _ScanSessions(scans: controller.healthScans),
          const SizedBox(height: 20),
          _LimitationsCard(assessment: assessment),
          const SizedBox(height: 12),
          Text(
            'سجل الصحة محفوظ محلياً على هذا الجهاز افتراضياً. '
            'يمكن حذفه نهائياً من قائمة الخيارات أعلى الشاشة.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppFontSize.micro,
                color: palette.textMuted,
                height: 1.5),
          ),
        ],
      ),
    );
  }

  void _showMethodology(BuildContext context, AppController controller) {
    final assessment = controller.healthAssessment;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('المنهجية والقيود'),
        content: SingleChildScrollView(
          child: Text(
            <String>[
              if (assessment != null) assessment.methodology,
              '',
              'مصادر البيانات:',
              '• ردود ECU عبر OBD-II (أكواد، MIL، جاهزية، قراءات PID).',
              '• جهد البطارية من جسر OBD إن ردّ به الجهاز.',
              '• سجل الصيانة إدخال مستخدم وليس قياساً من المركبة.',
              '',
              'قيود صريحة:',
              if (assessment != null)
                ...assessment.limitations.map((item) => '• $item'),
              '• التعلّم الآلي غير مستخدم؛ لا توجد نماذج تنبؤية مُتحقَّقة.',
            ].where((line) => line.isNotEmpty).join('\n'),
            style:
                const TextStyle(height: 1.6, fontSize: AppFontSize.bodySmall),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AppController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف سجل صحة المركبة؟'),
        content: const Text(
          'سيُحذف نهائياً من هذا الجهاز: ملف المركبة، جلسات الفحص، '
          'سجل الأكواد، قراءات الحساسات، وسجل الصيانة. '
          'لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف نهائياً'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deleteHealthRecord();
    }
  }
}

// ============================================================
// نظرة عامة
// ============================================================

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.assessment, required this.controller});

  final VehicleHealthAssessment assessment;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final statusColor =
        palette.readable(_statusColor(assessment.overallStatus));
    final profile = controller.healthProfile;
    final dateFormat = DateFormat('d MMM yyyy • HH:mm', 'ar');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _ScoreRing(
                score: assessment.overallScore,
                color: statusColor,
                label: assessment.overallScore == null ? '—' : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile?.vehicleLabel ??
                          controller.vehicleLabel ??
                          'مركبة غير مسجّلة',
                      style: TextStyle(
                        fontSize: AppFontSize.title,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                        border: Border.all(
                            color: statusColor.withValues(alpha: 0.30)),
                      ),
                      child: Text(
                        assessment.overallStatus.label,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: AppFontSize.caption,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      assessment.overallScore == null
                          ? 'لا توجد بيانات كافية لإصدار درجة — لم تُخترع درجة بديلة.'
                          : 'درجة مرجّحة من الأنظمة ذات البيانات المتاحة فقط.',
                      style: TextStyle(
                        fontSize: AppFontSize.micro,
                        color: palette.textMuted,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _PercentBar(
            label: 'تغطية البيانات',
            value: assessment.dataCoverage,
            color: palette.onPrimary,
          ),
          const SizedBox(height: 8),
          _PercentBar(
            label: 'ثقة التقييم',
            value: assessment.overallConfidence,
            color: statusColor,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 14, color: palette.textMuted),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  assessment.scanCount == 0
                      ? 'لم تُسجَّل جلسة فحص بعد'
                      : 'آخر تحديث: ${dateFormat.format(assessment.generatedAt.toLocal())}',
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                ),
                child: Text(
                  'قراءة فقط',
                  style: TextStyle(
                    fontSize: AppFontSize.micro,
                    fontWeight: FontWeight.w700,
                    color: palette.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScoreRing extends StatelessWidget {
  const _ScoreRing({required this.score, required this.color, this.label});

  final double? score;
  final Color color;
  final String? label;

  @override
  Widget build(BuildContext context) => ScoreRing(
        score: score,
        color: color,
        size: 96,
        caption: score == null ? (label ?? 'بلا بيانات') : 'من 100',
        semanticsLabel: 'تقييم الصحة',
      );
}

class _PercentBar extends StatelessWidget {
  const _PercentBar({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final percent = (value.clamp(0, 1) * 100).round();
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted),
              ),
            ),
            Text(
              '$percent%',
              style: TextStyle(
                fontSize: AppFontSize.micro,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        AnimatedProgressBar(
          value: value.clamp(0, 1).toDouble(),
          color: color,
          height: 6,
          semanticsLabel: label,
        ),
      ],
    );
  }
}

class _QuickStats extends StatelessWidget {
  const _QuickStats({required this.assessment, required this.controller});

  final VehicleHealthAssessment assessment;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final active = controller.healthDtcRecords
        .where((record) => record.activeInLatestScan)
        .length;
    return Row(
      children: [
        _MiniStat(
          label: 'جلسات',
          value: '${assessment.scanCount}',
          icon: Icons.fact_check_outlined,
        ),
        const SizedBox(width: 8),
        _MiniStat(
          label: 'أكواد نشطة',
          value: '$active',
          icon: Icons.warning_amber_rounded,
          color: active > 0 ? AppColors.warning : null,
        ),
        const SizedBox(width: 8),
        _MiniStat(
          label: 'قراءات',
          value: '${assessment.readingCount}',
          icon: Icons.sensors_rounded,
        ),
        const SizedBox(width: 8),
        _MiniStat(
          label: 'صيانة',
          value: '${controller.healthMaintenance.length}',
          icon: Icons.build_circle_outlined,
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.icon,
    this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          children: [
            Icon(icon, size: 18, color: color ?? palette.onPrimary),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: AppFontSize.title,
                fontWeight: FontWeight.w800,
                color: palette.text,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                  fontSize: AppFontSize.tick, color: palette.textMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 44,
            child: ElevatedButton.icon(
              onPressed: controller.healthScanning || controller.busy
                  ? null
                  : () => controller.runHealthScan(),
              icon: controller.healthScanning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.playlist_add_check_circle_outlined,
                      size: 19),
              label: Text(
                controller.healthScanning ? 'جارٍ الفحص...' : 'فحص أعطال جديد',
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: controller.connected
                  ? () => controller.toggleLive(!controller.liveEnabled)
                  : null,
              icon: Icon(
                controller.liveEnabled
                    ? Icons.pause_circle_outline_rounded
                    : Icons.timeline_rounded,
                size: 19,
              ),
              label: Text(
                controller.liveEnabled ? 'إيقاف التسجيل' : 'تسجيل قراءات حية',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// الأنظمة والملاحظات
// ============================================================

class _SystemsGrid extends StatelessWidget {
  const _SystemsGrid({required this.systems});

  final List<SystemHealth> systems;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 520 ? 3 : 2;
        final spacing = 8.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final system in systems)
              SizedBox(width: width, child: _SystemCard(system: system)),
          ],
        );
      },
    );
  }
}

class _SystemCard extends StatelessWidget {
  const _SystemCard({required this.system});

  final SystemHealth system;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = palette.readable(_statusColor(system.status));
    return InkWell(
      borderRadius: BorderRadius.circular(kRadiusSmall),
      onTap: () => _showSystemDetails(context),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_systemIcon(system.system), size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    system.system.label,
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  system.score == null ? '—' : system.score!.round().toString(),
                  style: TextStyle(
                    fontSize: AppFontSize.display,
                    fontWeight: FontWeight.w900,
                    color: system.score == null ? palette.textMuted : color,
                  ),
                ),
                if (system.score != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '/100',
                      style: TextStyle(
                          fontSize: AppFontSize.tick, color: palette.textMuted),
                    ),
                  ),
                const Spacer(),
                Text(
                  system.status.label,
                  style: TextStyle(
                    fontSize: AppFontSize.tick,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            AnimatedProgressBar(
              value: system.score == null ? null : system.score! / 100,
              color: color,
              height: 4,
              semanticsLabel: 'درجة ${system.system.label}',
            ),
            const SizedBox(height: 5),
            Text(
              'تغطية ${(system.coverage * 100).round()}% • ثقة '
              '${(system.confidence * 100).round()}%',
              style: TextStyle(
                  fontSize: AppFontSize.tick, color: palette.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  void _showSystemDetails(BuildContext context) {
    final palette = Palette.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          children: [
            Text(
              system.system.label,
              style: TextStyle(
                fontSize: AppFontSize.titleLarge,
                fontWeight: FontWeight.w800,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${system.status.label} • الدرجة: '
              '${system.score?.round() ?? 'غير متاحة'} • '
              'العينات: ${system.sampleCount}',
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted),
            ),
            const SizedBox(height: 14),
            _PercentBar(
              label: 'تغطية البيانات',
              value: system.coverage,
              color: palette.onPrimary,
            ),
            const SizedBox(height: 8),
            _PercentBar(
              label: 'الثقة',
              value: system.confidence,
              color: palette.readable(_statusColor(system.status)),
            ),
            const SizedBox(height: 16),
            Text(
              'المنهجية',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: AppFontSize.bodySmall,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              system.methodology,
              style: TextStyle(
                fontSize: AppFontSize.caption,
                height: 1.55,
                color: palette.textMuted,
              ),
            ),
            if (system.findings.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'الملاحظات',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: AppFontSize.bodySmall,
                  color: palette.text,
                ),
              ),
              const SizedBox(height: 6),
              ...system.findings.map(
                (finding) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _FindingCard(finding: finding, compact: true),
                ),
              ),
            ],
            if (system.limitations.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'القيود',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: AppFontSize.bodySmall,
                  color: palette.text,
                ),
              ),
              const SizedBox(height: 6),
              ...system.limitations.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(
                    '• $item',
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      height: 1.5,
                      color: palette.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FindingCard extends StatelessWidget {
  const _FindingCard({required this.finding, this.compact = false});

  final HealthFinding finding;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = palette.readable(_severityColor(finding.severity));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 9, color: color),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  finding.title,
                  style: TextStyle(
                    fontSize:
                        compact ? AppFontSize.caption : AppFontSize.bodySmall,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                ),
                child: Text(
                  finding.severity.label,
                  style: TextStyle(
                    fontSize: AppFontSize.tick,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            finding.explanation,
            style: TextStyle(
              fontSize: compact ? AppFontSize.micro : AppFontSize.caption,
              height: 1.55,
              color: palette.textMuted,
            ),
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Text(
                finding.kind.label,
                style: TextStyle(
                    fontSize: AppFontSize.tick, color: palette.textMuted),
              ),
              const Spacer(),
              Text(
                'ثقة ${(finding.confidence * 100).round()}%',
                style: TextStyle(
                  fontSize: AppFontSize.tick,
                  fontWeight: FontWeight.w600,
                  color: palette.textMuted,
                ),
              ),
            ],
          ),
          if (finding.evidence.isNotEmpty) ...[
            const SizedBox(height: 7),
            ...finding.evidence.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '• $item',
                  style: TextStyle(
                    fontSize: AppFontSize.micro,
                    height: 1.45,
                    color: palette.textMuted,
                  ),
                ),
              ),
            ),
          ],
          if (finding.recommendedTests.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'اقتراحات للتأكيد (ليست تشخيصاً نهائياً)',
                    style: TextStyle(
                      fontSize: AppFontSize.tick,
                      fontWeight: FontWeight.w700,
                      color: palette.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  ...finding.recommendedTests.map(
                    (item) => Text(
                      '• $item',
                      style: TextStyle(
                        fontSize: AppFontSize.micro,
                        height: 1.45,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// الاتجاهات
// ============================================================

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.trend, required this.readings});

  final SensorTrendSummary trend;
  final List<double> readings;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final values = readings.length > 80
        ? readings.sublist(readings.length - 80)
        : readings;
    final color = palette.readable(_trendColor(trend.key));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  trend.label,
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              Text(
                '${_fmtNumber(trend.latest)} ${trend.unit}',
                style: TextStyle(
                  fontSize: AppFontSize.bodySmall,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SensorSparkline(values: values, color: color),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                'أدنى ${_fmtNumber(trend.min)}',
                style: TextStyle(
                    fontSize: AppFontSize.tick, color: palette.textMuted),
              ),
              const SizedBox(width: 10),
              Text(
                'متوسط ${_fmtNumber(trend.mean)}',
                style: TextStyle(
                    fontSize: AppFontSize.tick, color: palette.textMuted),
              ),
              const SizedBox(width: 10),
              Text(
                'أعلى ${_fmtNumber(trend.max)}',
                style: TextStyle(
                    fontSize: AppFontSize.tick, color: palette.textMuted),
              ),
              const Spacer(),
              Text(
                '${trend.sampleCount} قراءة',
                style: TextStyle(
                    fontSize: AppFontSize.tick, color: palette.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// أكواد الأعطال
// ============================================================

class _DtcTimeline extends StatelessWidget {
  const _DtcTimeline({required this.records});

  final List<DtcRecord> records;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    if (records.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: palette.border),
        ),
        child: Text(
          'لا توجد أكواد مسجّلة في سجل هذا التطبيق بعد. غياب الكود لا يثبت '
          'سلامة الأنظمة غير المقروءة عبر OBD-II العام.',
          style: TextStyle(
            fontSize: AppFontSize.caption,
            height: 1.55,
            color: palette.textMuted,
          ),
        ),
      );
    }
    final active = records.where((item) => item.activeInLatestScan).toList();
    final history = records.where((item) => !item.activeInLatestScan).toList();
    final dateFormat = DateFormat('d MMM yyyy', 'ar');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (active.isNotEmpty) ...[
            Text(
              'ظاهرة في آخر فحص (${active.length})',
              style: TextStyle(
                fontSize: AppFontSize.micro,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 6),
            ...active.map((record) => _DtcRow(
                  record: record,
                  dateFormat: dateFormat,
                  active: true,
                )),
          ],
          if (history.isNotEmpty) ...[
            if (active.isNotEmpty) const SizedBox(height: 10),
            Text(
              'تاريخية — لم تُبلَّغ في آخر فحص (${history.length})',
              style: TextStyle(
                fontSize: AppFontSize.micro,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 6),
            ...history.take(20).map((record) => _DtcRow(
                  record: record,
                  dateFormat: dateFormat,
                  active: false,
                )),
          ],
          const SizedBox(height: 6),
          Text(
            'هذه مشاهدات سجّلها التطبيق عند الفحص، وليست تاريخاً كاملاً من '
            'ذاكرة ECU. «تاريخي» يعني عدم ظهوره في آخر فحص ناجح فقط.',
            style: TextStyle(
              fontSize: AppFontSize.tick,
              height: 1.45,
              color: palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _DtcRow extends StatelessWidget {
  const _DtcRow({
    required this.record,
    required this.dateFormat,
    required this.active,
  });

  final DtcRecord record;
  final DateFormat dateFormat;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = active ? AppColors.warning : palette.textMuted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          DtcCodeBadge(code: record.code, compact: true),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  active ? record.status.label : 'تاريخي',
                  style: TextStyle(
                    fontSize: AppFontSize.micro,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                Text(
                  'أول مشاهدة ${dateFormat.format(record.firstSeenAt.toLocal())}'
                  ' • آخر ${dateFormat.format(record.lastSeenAt.toLocal())}'
                  ' • ${record.occurrenceCount} مرة',
                  style: TextStyle(
                      fontSize: AppFontSize.tick, color: palette.textMuted),
                ),
              ],
            ),
          ),
          if (record.freezeFrame)
            Tooltip(
              message: 'ظهر ضمن إطار التجميد',
              child: Icon(Icons.ac_unit_rounded,
                  size: 14, color: palette.textMuted),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// الصيانة
// ============================================================

class _MaintenanceSection extends StatelessWidget {
  const _MaintenanceSection({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'سجل الصيانة والإصلاح',
          subtitle: 'إدخال مستخدم — التحقق يتم بفحص لاحق',
          icon: Icons.build_circle_outlined,
          action: TextButton.icon(
            onPressed: () => _showAddDialog(context, controller),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('إضافة'),
          ),
        ),
        const SizedBox(height: 8),
        if (controller.healthMaintenance.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(kRadiusSmall),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              'لا يوجد سجل صيانة. أضف الإصلاحات لاحقاً لمقارنة ما قبل وبعد '
              'ومحاولة التحقق من النتيجة ببيانات فعلية.',
              style: TextStyle(
                fontSize: AppFontSize.micro,
                height: 1.5,
                color: palette.textMuted,
              ),
            ),
          )
        else
          ...controller.healthMaintenance.take(10).map(
                (record) => _MaintenanceCard(
                  record: record,
                  controller: controller,
                ),
              ),
      ],
    );
  }

  Future<void> _showAddDialog(
    BuildContext context,
    AppController controller,
  ) async {
    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    final odometerController = TextEditingController();
    final workshopController = TextEditingController();
    var type = MaintenanceType.maintenance;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('إضافة سجل صيانة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'العنوان (إلزامي)',
                    hintText: 'مثال: استبدال حساس الأكسجين',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<MaintenanceType>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'النوع'),
                  items: [
                    for (final item in MaintenanceType.values)
                      DropdownMenuItem(
                        value: item,
                        child: Text(item.label),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => type = value);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descriptionController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'الوصف (اختياري)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: odometerController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'قراءة العداد بالكيلومتر (اختياري)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: workshopController,
                  decoration: const InputDecoration(
                    labelText: 'الورشة (اختياري)',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'ستُحفظ درجة التقييم والأكواد النشطة الحالية كلقطة «قبل» '
                  'للمقارنة عند التحقق لاحقاً.',
                  style: TextStyle(
                    fontSize: AppFontSize.micro,
                    height: 1.45,
                    color: Palette.of(context).textMuted,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                final record = await controller.addMaintenanceRecord(
                  type: type,
                  title: titleController.text,
                  description: descriptionController.text,
                  odometerKm: double.tryParse(odometerController.text.trim()),
                  workshop: workshopController.text,
                );
                if (context.mounted) {
                  Navigator.pop(context, record != null);
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    titleController.dispose();
    descriptionController.dispose();
    odometerController.dispose();
    workshopController.dispose();
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حُفظ سجل الصيانة مع لقطة ما قبل.')),
      );
    }
  }
}

class _MaintenanceCard extends StatelessWidget {
  const _MaintenanceCard({required this.record, required this.controller});

  final MaintenanceRecord record;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final dateFormat = DateFormat('d MMM yyyy', 'ar');
    final verification = record.verification;
    final outcomeColor = verification == null
        ? palette.textMuted
        : switch (verification.outcome) {
            RepairOutcome.improved => AppColors.success,
            RepairOutcome.unchanged => AppColors.warning,
            RepairOutcome.worse => AppColors.error,
            RepairOutcome.insufficientData => palette.textMuted,
          };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  record.title,
                  style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'خيارات سجل الصيانة',
                onSelected: (value) async {
                  if (value == 'delete') {
                    final ok = await confirmAction(
                      context,
                      title: 'حذف سجل الصيانة؟',
                      message: 'سيُحذف «${record.title}» من سجل هذه المركبة '
                          'على هذا الجهاز. لا يمكن التراجع.',
                      confirmLabel: 'حذف السجل',
                      destructive: true,
                      icon: Icons.delete_outline_rounded,
                    );
                    if (ok) {
                      await controller.deleteMaintenanceRecord(record.id);
                    }
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('حذف السجل'),
                  ),
                ],
              ),
            ],
          ),
          Text(
            '${record.type.label} • ${dateFormat.format(record.performedAt.toLocal())}'
            '${record.odometerKm != null ? ' • ${record.odometerKm!.round()} كم' : ''}',
            style:
                TextStyle(fontSize: AppFontSize.tick, color: palette.textMuted),
          ),
          if (record.description.trim().isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              record.description,
              style: TextStyle(
                fontSize: AppFontSize.micro,
                height: 1.45,
                color: palette.textMuted,
              ),
            ),
          ],
          if (record.dtcCodesBefore.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 5,
              runSpacing: 4,
              children: record.dtcCodesBefore
                  .map((code) => DtcCodeBadge(code: code, compact: true))
                  .toList(),
            ),
          ],
          const SizedBox(height: 8),
          if (verification == null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'غير مُتحقَّق بعد — نفّذ فحصاً لاحقاً ثم اضغط تحقق.',
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.textMuted),
                  ),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: () => _verify(context),
                  child: const Text('تحقق'),
                ),
              ],
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: outcomeColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: outcomeColor.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'نتيجة التحقق: ${verification.outcome.label}',
                    style: TextStyle(
                      fontSize: AppFontSize.micro,
                      fontWeight: FontWeight.w700,
                      color: outcomeColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'قبل: ${verification.scoreBefore?.round() ?? '—'} • '
                    'بعد: ${verification.scoreAfter?.round() ?? '—'} • '
                    'ثقة ${((verification.confidenceAfter ?? 0) * 100).round()}%',
                    style: TextStyle(
                        fontSize: AppFontSize.tick, color: palette.textMuted),
                  ),
                  if (verification.resolvedCodes.isNotEmpty)
                    Text(
                      'أكواد اختفت: ${verification.resolvedCodes.join('، ')}',
                      style: TextStyle(
                          fontSize: AppFontSize.tick, color: palette.textMuted),
                    ),
                  if (verification.persistingCodes.isNotEmpty)
                    Text(
                      'أكواد مستمرة: ${verification.persistingCodes.join('، ')}',
                      style: TextStyle(
                          fontSize: AppFontSize.tick, color: palette.textMuted),
                    ),
                  if (verification.newCodes.isNotEmpty)
                    Text(
                      'أكواد جديدة: ${verification.newCodes.join('، ')}',
                      style: TextStyle(
                          fontSize: AppFontSize.tick, color: palette.textMuted),
                    ),
                  const SizedBox(height: 3),
                  Text(
                    verification.notes,
                    style: TextStyle(
                      fontSize: AppFontSize.tick,
                      height: 1.4,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _verify(BuildContext context) async {
    final updated = await controller.verifyMaintenanceRecord(record.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          updated?.verification == null
              ? (controller.healthError ?? 'تعذر التحقق من الإصلاح.')
              : 'نتيجة التحقق: ${updated!.verification!.outcome.label}',
        ),
      ),
    );
  }
}

// ============================================================
// الجلسات والقيود
// ============================================================

class _ScanSessions extends StatelessWidget {
  const _ScanSessions({required this.scans});

  final List<DiagnosticScanSession> scans;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    if (scans.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: palette.border),
        ),
        child: Text(
          'لم تُحفظ جلسة فحص بعد. عند الاتصال يُنفَّذ فحص أول للقراءة فقط، '
          'وتُحفظ كل جلسة مع وقتها وردودها الخام.',
          style: TextStyle(
            fontSize: AppFontSize.micro,
            height: 1.5,
            color: palette.textMuted,
          ),
        ),
      );
    }
    final dateFormat = DateFormat('d MMM yyyy • HH:mm', 'ar');
    return Column(
      children: [
        for (final scan in scans.take(5))
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(kRadiusSmall),
              border: Border.all(color: palette.border),
            ),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(
                scan.mode.label,
                style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
              subtitle: Text(
                '${dateFormat.format(scan.startedAt.toLocal())} • '
                '${scan.status.label} • ${scan.dtcCodes.length} كود',
                style: TextStyle(
                    fontSize: AppFontSize.tick, color: palette.textMuted),
              ),
              trailing: Icon(
                scan.readOnly ? Icons.visibility_rounded : Icons.edit_rounded,
                size: 16,
                color: palette.textMuted,
              ),
              children: [
                if (scan.dtcCodes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 5,
                      runSpacing: 4,
                      children: scan.dtcCodes
                          .map(
                              (code) => DtcCodeBadge(code: code, compact: true))
                          .toList(),
                    ),
                  ),
                ...scan.rawRecords.take(6).map(
                      (record) => Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          '${record.command} → '
                          '${record.rawResponse.isEmpty ? 'لا رد' : record.rawResponse}'
                          '${record.decodedSummary.isEmpty ? '' : ' (${record.decodedSummary})'}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontSize: AppFontSize.tick,
                            fontFamily: 'monospace',
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                if (scan.unavailable.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  ...scan.unavailable.take(5).map(
                        (item) => Text(
                          '• ${item.feature}: ${item.reason}',
                          style: TextStyle(
                            fontSize: AppFontSize.tick,
                            height: 1.4,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                ],
                const SizedBox(height: 5),
                Text(
                  'تغطية الجلسة: ${(scan.dataCoverage * 100).round()}% • '
                  '${scan.readOnly ? 'قراءة فقط' : 'تعديل'} • '
                  '${scan.adapterName.isEmpty ? 'جهاز غير محدد' : scan.adapterName}',
                  style: TextStyle(
                      fontSize: AppFontSize.tick, color: palette.textMuted),
                ),
              ],
            ),
          ),
        if (scans.length > 5)
          Text(
            'تُعرض آخر 5 جلسات من أصل ${scans.length}.',
            style:
                TextStyle(fontSize: AppFontSize.tick, color: palette.textMuted),
          ),
      ],
    );
  }
}

class _LimitationsCard extends StatelessWidget {
  const _LimitationsCard({required this.assessment});

  final VehicleHealthAssessment assessment;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 16, color: palette.onPrimary),
              const SizedBox(width: 6),
              Text(
                'حدود التقييم',
                style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...assessment.limitations.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• $item',
                style: TextStyle(
                  fontSize: AppFontSize.micro,
                  height: 1.45,
                  color: palette.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'تعلّم آلي مستخدم: ${assessment.machineLearningUsed ? 'نعم' : 'لا'} — '
            'لا تُقدَّر تواريخ فشل المكوّنات.',
            style: TextStyle(
              fontSize: AppFontSize.tick,
              fontWeight: FontWeight.w600,
              color: palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// أدوات عرض
// ============================================================

Color _statusColor(HealthStatus status) {
  switch (status) {
    case HealthStatus.good:
      return AppColors.success;
    case HealthStatus.attention:
      return AppColors.info;
    case HealthStatus.warning:
      return AppColors.warning;
    case HealthStatus.critical:
      return AppColors.error;
    case HealthStatus.insufficientData:
      return AppColors.secondary;
  }
}

Color _severityColor(FindingSeverity severity) {
  switch (severity) {
    case FindingSeverity.info:
    case FindingSeverity.low:
      return AppColors.info;
    case FindingSeverity.medium:
      return AppColors.warning;
    case FindingSeverity.high:
    case FindingSeverity.critical:
      return AppColors.error;
  }
}

Color _trendColor(String key) {
  switch (key) {
    // ألوان تمييز فئوية محايدة (ليست حالة صحية).
    case HealthSensorKeys.coolant:
      return AppColors.accent;
    case HealthSensorKeys.battery:
      return AppColors.info;
    case HealthSensorKeys.stft:
    case HealthSensorKeys.ltft:
      return AppColors.maintenance;
    default:
      return AppColors.primary;
  }
}

IconData _systemIcon(HealthSystem system) {
  switch (system) {
    case HealthSystem.engine:
      return Icons.settings_suggest_rounded;
    case HealthSystem.transmission:
      return Icons.sync_alt_rounded;
    case HealthSystem.brakes:
      return Icons.disc_full_rounded;
    case HealthSystem.electrical:
      return Icons.electric_bolt_rounded;
    case HealthSystem.battery:
      return Icons.battery_charging_full_rounded;
    case HealthSystem.sensors:
      return Icons.sensors_rounded;
    case HealthSystem.emissions:
      return Icons.eco_rounded;
    case HealthSystem.cooling:
      return Icons.ac_unit_rounded;
    case HealthSystem.body:
      return Icons.car_repair_rounded;
  }
}

String _fmtNumber(double value) {
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toStringAsFixed(value.abs() >= 100 ? 0 : 1);
}
