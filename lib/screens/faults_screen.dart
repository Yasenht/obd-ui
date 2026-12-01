import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/diagnostic_scan.dart';
import '../models/dtc_analysis.dart';
import '../models/vehicle_health.dart';
import '../theme/app_colors.dart';
import '../widgets/common.dart';
import '../widgets/app_motion.dart';
import 'fault_details_screen.dart';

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
            tooltip: 'فحص جديد',
            onPressed: controller.busy || controller.vehicleDetails == null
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
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text('جارٍ قراءة الأكواد من الجهاز...'),
          ],
        ),
      );
    }

    if (!controller.hasReadDtc) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: EmptyState(
              icon: Icons.pending_actions_rounded,
              title: 'لم يُجرَ فحص بعد',
              message: 'لا يمكن عرض الأعطال قبل تنفيذ فحص فعلي عبر '
                  'الاتصال بجهاز التشخيص OBD-II.',
              action: SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed:
                      controller.busy || controller.vehicleDetails == null
                          ? null
                          : () => controller.readDtc(),
                  icon: const Icon(Icons.bolt_rounded, size: 20),
                  label: const Text('فحص أكواد الأعطال الآن'),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _FreezeFrameSection(),
          const SizedBox(height: 12),
          const _ClearFaultsSection(),
          const SizedBox(height: 12),
          const _ExportReportSection(),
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
            _AnalysisErrorCard(
              message: controller.dtcAnalysisError!,
              onRetry: () => controller.analyzeDtcCodes(codes),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'لا يمكن اعتبار ذلك ضماناً دائماً — كرر الفحص دورياً.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: palette.textMuted),
          ),
          const SizedBox(height: 16),
          const _FreezeFrameSection(),
          const SizedBox(height: 12),
          const _ClearFaultsSection(),
          const SizedBox(height: 12),
          const _ExportReportSection(),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: () => controller.readDtc(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          // ملخص استجابة الخدمة (العنوان/الوصف/العدد) كما وردت.
          if (analysis != null) _AnalysisHeader(analysis: analysis),

          if (controller.dtcAnalysisLoading) ...[
            const SizedBox(height: 8),
            _AnalysisLoadingBar(count: codes.length),
          ],

          if (controller.dtcAnalysisError != null) ...[
            const SizedBox(height: 8),
            _AnalysisErrorCard(
              message: controller.dtcAnalysisError!,
              onRetry: () => controller.analyzeDtcCodes(codes),
            ),
          ],

          const SizedBox(height: 4),
          ...codes.map((code) {
            return MotionEntrance(
                key: ValueKey(code),
                child: _FaultTile(
                  code: code,
                  entries: controller.dtcEntries(code),
                  fault: analysis?.faultForCode(code),
                  analysisLoading: controller.dtcAnalysisLoading,
                  analysisFailed: controller.dtcAnalysisError != null,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FaultDetailsScreen(code: code),
                      ),
                    );
                  },
                ));
          }),
          const SizedBox(height: 16),
          const _FreezeFrameSection(),
          const SizedBox(height: 12),
          const _ClearFaultsSection(),
          const SizedBox(height: 12),
          const _ExportReportSection(),
        ],
      ),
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
                  color: AppColors.error.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.report_gmailerrorred_rounded,
                    color: AppColors.error, size: 21),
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
                        fontSize: 13.5,
                        color: palette.text,
                      ),
                    ),
                    if (analysis.description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        analysis.description,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      'totalFaults: ${analysis.totalFaults} • status: ${analysis.status}',
                      style: TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: palette.textMuted,
                      ),
                      textDirection: TextDirection.ltr,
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
                'جارٍ تحليل $count ${count == 1 ? 'كود' : 'أكواد'} عبر خدمة /api/analyze/dtc...',
                style: TextStyle(fontSize: 12, color: palette.textMuted),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.cloud_off_rounded,
                color: AppColors.warning, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.warning, height: 1.45),
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('إعادة تحليل الأكواد'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
/// بطاقة عطل واحدة: كود + بيانات الاستجابة لكل كود.
/// ============================================================

class _FaultTile extends StatelessWidget {
  const _FaultTile({
    required this.code,
    required this.fault,
    this.entries = const <ScannedDtc>[],
    required this.analysisLoading,
    required this.analysisFailed,
    required this.onTap,
  });

  final String code;
  final DtcFault? fault;

  /// حالة الكود كما أبلغ بها ECU (مخزّن/معلّق/دائم) ووحدة التحكم المبلّغة.
  final List<ScannedDtc> entries;
  final bool analysisLoading;
  final bool analysisFailed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final data = fault;
    final useEnglishName = data?.nameEn?.isNotEmpty == true;
    final headline = useEnglishName
        ? data!.nameEn!
        : (data?.title?.isNotEmpty == true ? data!.title! : code);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  DtcCodeBadge(code: code),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: palette.text,
                      ),
                      textDirection: useEnglishName ? TextDirection.ltr : null,
                    ),
                  ),
                  Icon(Icons.chevron_left_rounded,
                      color: palette.textMuted, size: 18),
                ],
              ),
              if (entries.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final entry in entries)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        '${entry.state.label}'
                        '${entry.ecuId.isEmpty ? '' : ' • ECU ${entry.ecuId}'}'
                        '${entry.sourceMode == 'UDS19' ? ' • UDS' : ''}',
                        style: const TextStyle(fontSize: 10.5),
                      ),
                    ),
                ]),
              ],
              const SizedBox(height: 8),
              if (data == null)
                _StatusLine(
                  icon: analysisFailed
                      ? Icons.error_outline_rounded
                      : Icons.hourglass_top_rounded,
                  color: analysisFailed ? AppColors.warning : palette.textMuted,
                  text: analysisFailed
                      ? 'تعذر جلب تفاصيل هذا الكود من خدمة التحليل.'
                      : analysisLoading
                          ? 'جارٍ جلب التفاصيل من الخدمة...'
                          : 'لم تُرجع الخدمة تفاصيل لهذا الكود.',
                )
              else if (data.failed)
                _StatusLine(
                  icon: Icons.error_outline_rounded,
                  color: AppColors.error,
                  text: data.error?.isNotEmpty == true
                      ? data.error!
                      : 'تعذر تحليل رمز العطل',
                )
              else ...[
                // كل حقل معروض كما ورد من الاستجابة (بلا حقول مضافة).
                if (data.title?.isNotEmpty == true)
                  _FieldLine(label: 'العنوان', value: data.title!),
                if (data.description?.isNotEmpty == true)
                  _FieldLine(label: 'الوصف', value: data.description!),
                if (data.system?.isNotEmpty == true)
                  _FieldLine(label: 'النظام', value: data.system!),
                if (data.severity?.isNotEmpty == true)
                  _FieldLine(label: 'الخطورة', value: data.severity!),
                if (data.severityPercentage != null)
                  _FieldLine(
                    label: 'نسبة الخطورة',
                    value: '${data.severityPercentage!.toStringAsFixed(0)}%',
                  ),
                if (data.status?.isNotEmpty == true)
                  _FieldLine(label: 'الحالة', value: data.status!),
                if (data.confidence != null)
                  _FieldLine(
                    label: 'الثقة',
                    value: '${(data.confidence! * 100).toStringAsFixed(0)}%',
                  ),
                const SizedBox(height: 4),
                Text(
                  'اضغط لعرض بقية التفاصيل',
                  style: TextStyle(fontSize: 10, color: palette.textMuted),
                ),
              ],
            ],
          ),
        ),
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
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 11.5, color: color, height: 1.45),
          ),
        ),
      ],
    );
  }
}

/// سطر «التسمية: القيمة» — يعرض حقل الاستجابة بقيمته.
class _FieldLine extends StatelessWidget {
  const _FieldLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              '$label:',
              style: TextStyle(
                fontSize: 10.5,
                color: palette.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11.5,
                color: palette.text,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// قسم تصدير تقرير التشخيص PDF — يجمع نتائج آخر فحص فعلي
// (المركبة وVIN، وقت الفحص، الأكواد، إطار التجميد، MIL/I-M،
// البيانات الحية، شرح الأعطال والتوصيات) ويشاركه كمستند PDF.
// ============================================================

class _ExportReportSection extends StatelessWidget {
  const _ExportReportSection();

  Future<void> _export(BuildContext context) async {
    final controller = context.controller;
    var bytes = await controller.generateReportPdf();
    if (!context.mounted) return;
    if (bytes == null && controller.reportAnalysisIncomplete) {
      final proceed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('بعض شروحات الأعطال غير متاحة'),
                content: const Text(
                    'يمكنك إعادة المحاولة أو إنشاء التقرير بالبيانات المتاحة مع توضيح الشروحات المفقودة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('إعادة المحاولة لاحقاً')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('المتابعة بالمتاح'))
                ],
              ));
      if (!context.mounted) return;
      if (proceed != true) return;
      bytes = await controller.generateReportPdf(allowIncomplete: true);
      if (!context.mounted) return;
    }
    if (bytes == null) {
      await showResultSheet(
        context,
        title: 'تصدير تقرير PDF',
        success: false,
        summary:
            controller.reportError ?? 'تعذر توليد التقرير — راجع رسالة الخطأ.',
      );
      return;
    }

    // مشاركة/حفظ المستند عبر نافذة النظام (كتابة/بريد/سحابة).
    final filename = 'DriveScope-report-'
        '${DateTime.now().toIso8601String().split('T').first}.pdf';
    final shared = await Printing.sharePdf(
      bytes: bytes,
      filename: filename,
      subject: 'تقرير تشخيص المركبة',
    );
    if (!context.mounted) return;
    await showResultSheet(
      context,
      title: 'تصدير تقرير PDF',
      success: shared,
      summary: shared
          ? 'تولّد التقرير ووصلت نافذة المشاركة — اختر تطبيقاً لحفظه '
              'أو إرساله.'
          : 'أُغلق نموذج المشاركة دون حفظ — أعد المحاولة.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final controller = context.controller;
    // التقرير من بيانات آخر فحص فعلي — لا معنى له قبل أي فحص.
    final enabled = controller.hasReadDtc &&
        controller.vehicleDetails != null &&
        !controller.busy &&
        !controller.reportGenerating;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: palette.onPrimary.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(Icons.picture_as_pdf_rounded,
                      color: palette.onPrimary, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تقرير تشخيص PDF',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: palette.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'يجمع في مستند واحد: معلومات المركبة ورقم الهيكل '
                        '(VIN)، تاريخ الفحص، الأكواد المكتشفة، إطار '
                        'التجميد، حالة MIL وجاهزية I/M، البيانات الحية، '
                        'وشرح الأعطال مع توصيات الإصلاح.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: enabled ? () => _export(context) : null,
                icon: controller.reportGenerating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.ios_share_rounded, size: 19),
                label: Text(controller.hasReadDtc
                    ? 'تصدير التقرير ومشاركته'
                    : 'أجرِ فحصاً أولاً'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// قسم قراءة أكواد إطار التجميد (أمر 02) — وضع Freeze Frame:
// الأكواد التي كانت سارية لحظة تخزين الإطار المجمد. أمر قراءة
// آمن بلا تأكيد (لا يحذف شيئاً)، بنقرة واحدة بلا إدخال يدوي.
// ============================================================

class _FreezeFrameSection extends StatelessWidget {
  const _FreezeFrameSection();

  Future<void> _read(BuildContext context) async {
    final controller = context.controller;
    final raw = await controller.readDtcFreezeFrame();
    if (!context.mounted) return;
    if (raw != null) {
      await showResultSheet(
        context,
        title: 'قراءة إطار التجميد',
        success: true,
        summary: 'قُرئ إطار التجميد الحقيقي (Mode 02): الكود الذي سجّله '
            'وقيم الحساسات لحظة تسجيله. قائمة الأعطال الحالية لم تتغير.',
        raw: raw,
      );
    } else {
      await showResultSheet(
        context,
        title: 'قراءة إطار التجميد',
        success: false,
        summary: controller.error ?? 'فشلت قراءة إطار التجميد — راجع رسالة الخطأ.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final controller = context.controller;
    final enabled = controller.connected &&
        controller.vehicleDetails != null &&
        !controller.busy &&
        !controller.vehicleUnsupported;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.olive.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(Icons.camera_roll_rounded,
                      color: AppColors.olive, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'إطار التجميد (Mode 02)',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: palette.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'يقرأ الكود الذي سجّل إطار التجميد وقيم الحساسات '
                        'المحفوظة لحظة تسجيل العطل — قراءة آمنة لا تغيّر شيئاً. '
                        'يتطلب فيرموير v2 على الجهاز.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: enabled ? () => _read(context) : null,
                icon: const Icon(Icons.photo_camera_rounded, size: 20),
                label: Text(controller.connected
                    ? 'قراءة إطار التجميد'
                    : 'اتصل بالجهاز أولاً'),
              ),
            ),
            for (final frame in controller.freezeFrames) ...[
              const SizedBox(height: 12),
              Text(
                'الكود المسبب: ${frame.triggerDtc ?? 'غير محدد'}'
                '${frame.ecuId.isEmpty ? '' : ' • ECU ${frame.ecuId}'}',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: palette.text),
              ),
              const SizedBox(height: 6),
              if (frame.values.isEmpty)
                Text('لم تُقرأ قيم من هذا الإطار.',
                    style: TextStyle(fontSize: 11.5, color: palette.textMuted))
              else
                for (final value in frame.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      Expanded(
                        child: Text(value.label,
                            style: TextStyle(
                                fontSize: 11.5, color: palette.textMuted)),
                      ),
                      Text('${value.value} ${value.unit}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: palette.text)),
                    ]),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// قسم مسح أكواد الأعطال المخزنة (أمر DTCCLR) — إرسال بنقرة واحدة
// بعد تأكيد صريح من المستخدم، بلا إدخال يدوي.
// ============================================================

class _ClearFaultsSection extends StatelessWidget {
  const _ClearFaultsSection();

  /// نافذة تأكيد إجبارية قبل الإرسال: المسح يزيل الأكواد وإطار
  /// التجميد من ذاكرة وحدة التحكم نهائياً ولا يمكن التراجع عنه.
  Future<bool> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد مسح الأعطال'),
        content: const Text(
          'سيُرسَل الأمر DTCCLR إلى وحدة التحكم وستُحذف كل أكواد الأعطال '
          'المخزنة مع بيانات إطار التجميد نهائياً، وتُعاد مراقبات جاهزية '
          'الانبعاثات إلى "غير مكتملة".\n\n'
          '• المسح لا يُصلح أي عطل؛ قد تعود الأكواد إن بقي السبب.\n'
          '• سجل الأعطال في التطبيق يبقى محفوظاً.\n'
          '• لا يُنفَّذ أثناء حركة المركبة.\n\n'
          'هل أنت متأكد من رغبتك في حذف هذه الأعطال؟ لا يمكن التراجع.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'نعم، امسح الأكواد',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _clear(BuildContext context) async {
    final controller = context.controller;
    if (!await _confirmClear(context)) return;

    final raw = await controller.clearFaultCodes();
    if (!context.mounted) return;
    if (raw != null) {
      await showResultSheet(
        context,
        title: 'مسح أكواد الأعطال',
        success: true,
        summary: 'نُفّذ الأمر DTCCLR — ذاكرة الأكواد في وحدة التحكم مُمسحة. '
            'انتظر بضع ثوانٍ ثم نفّذ «فحص أكواد الأعطال» للاطمئنان على النتيجة.',
        raw: raw,
      );
    } else {
      await showResultSheet(
        context,
        title: 'مسح أكواد الأعطال',
        success: false,
        summary:
            controller.error ?? 'فشل إرسال الأمر DTCCLR — راجع رسالة الخطأ.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final controller = context.controller;
    final enabled = controller.connected &&
        !controller.busy &&
        !controller.vehicleUnsupported;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(Icons.delete_forever_rounded,
                      color: AppColors.error, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'مسح أكواد الأعطال (أمر DTCCLR)',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: palette.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'يُرسل الأمر DTCCLR إلى وحدة التحكم لمسح كل الأكواد '
                        'المخزنة وإطار التجميد — يُنفَّذ بعد تأكيدك فقط '
                        'ولا يمكن التراجع عنه.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textMuted,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.error,
                ),
                onPressed: enabled ? () => _clear(context) : null,
                icon: const Icon(Icons.delete_sweep_rounded, size: 20),
                label: Text(controller.connected
                    ? 'مسح الأكواد المخزنة'
                    : 'اتصل بالجهاز أولاً'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
