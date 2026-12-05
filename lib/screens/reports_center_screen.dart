import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/vehicle_health.dart';
import '../services/report_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'ai_analysis_screen.dart';
import 'diagnostic_common.dart';
import 'report_preview.dart';
import 'vehicle_assistant_screen.dart';

/// مركز التقارير (§15، §16.9): كل أنواع التقارير مع وصفها وتوفرها.
///
/// النوع غير المتاح يُعطَّل مع سببه — لا يُبنى تقرير من بيانات غير موجودة.
/// التحليل الذكي ومقارنة الجلسات يُنشآن من شاشة التحليل الذكي.
class ReportsCenterScreen extends StatefulWidget {
  const ReportsCenterScreen({super.key});

  @override
  State<ReportsCenterScreen> createState() => _ReportsCenterScreenState();
}

/// توفر نوع تقرير في الحالة الحالية.
class _Availability {
  const _Availability({this.reason, this.note});

  /// سبب التعطيل (null = متاح).
  final String? reason;

  /// ملاحظة إضافية للنوع المتاح.
  final String? note;

  bool get enabled => reason == null;
}

String _description(ReportType type) {
  switch (type) {
    case ReportType.quick:
      return 'ملخص آخر فحص أكواد: الأكواد وحالة لمبة MIL والقراءات الأساسية.';
    case ReportType.comprehensive:
      return 'كل نتائج آخر فحص: الأنظمة، الأكواد بحالاتها، إطارات التجميد، '
          'الشروحات، والسجل المحفوظ.';
    case ReportType.dtc:
      return 'أكواد الأعطال المقروءة في آخر فحص مع شروحات الخادم.';
    case ReportType.aiAnalysis:
      return 'نتيجة التحليل الذكي لجلسات متعددة كما أعادها الخادم.';
    case ReportType.multiSession:
      return 'مقارنة جلسات فحص مختارة زمنياً مع دورة حياة الأكواد.';
    case ReportType.vehicleHealth:
      return 'آخر فحص مع التقييم الصحي المحلي وسجل الجلسات والصيانة.';
    case ReportType.maintenance:
      return 'جدول الصيانة وحالته وسجل الصيانة والإصلاح الفعلي.';
    case ReportType.baseline:
      return 'حالة جمع خط الأساس على الجهاز ونتيجة الخادم إن وُجدت.';
    case ReportType.prePostRepair:
      return 'مقارنة قبل/بعد إصلاح محدد من سجل الصيانة ونتيجة التحقق منه.';
  }
}

IconData _icon(ReportType type) {
  switch (type) {
    case ReportType.quick:
      return Icons.bolt_rounded;
    case ReportType.comprehensive:
      return Icons.fact_check_rounded;
    case ReportType.dtc:
      return Icons.error_outline_rounded;
    case ReportType.aiAnalysis:
      return Icons.psychology_rounded;
    case ReportType.multiSession:
      return Icons.compare_arrows_rounded;
    case ReportType.vehicleHealth:
      return Icons.monitor_heart_outlined;
    case ReportType.maintenance:
      return Icons.build_circle_outlined;
    case ReportType.baseline:
      return Icons.stacked_line_chart_rounded;
    case ReportType.prePostRepair:
      return Icons.published_with_changes_rounded;
  }
}

String _slug(ReportType type) {
  switch (type) {
    case ReportType.quick:
      return 'quick';
    case ReportType.comprehensive:
      return 'comprehensive';
    case ReportType.dtc:
      return 'dtc';
    case ReportType.aiAnalysis:
      return 'ai-analysis';
    case ReportType.multiSession:
      return 'sessions-comparison';
    case ReportType.vehicleHealth:
      return 'vehicle-health';
    case ReportType.maintenance:
      return 'maintenance';
    case ReportType.baseline:
      return 'baseline';
    case ReportType.prePostRepair:
      return 'pre-post-repair';
  }
}

/// نص زر الإجراء حسب النوع.
String reportActionLabel(ReportType type) {
  switch (type) {
    case ReportType.aiAnalysis:
      return 'فتح التحليل الذكي';
    case ReportType.multiSession:
      return 'اختيار الجلسات';
    case ReportType.prePostRepair:
      return 'اختيار الإصلاح';
    case ReportType.quick:
    case ReportType.comprehensive:
    case ReportType.dtc:
    case ReportType.vehicleHealth:
    case ReportType.maintenance:
    case ReportType.baseline:
      return 'إنشاء ومعاينة';
  }
}

/// سبب تعطيل التقارير المعتمدة على فحص أعطال قبل أي فحص.
const String kReportNeedsScanReason =
    'لا يوجد فحص أعطال في هذه الجلسة — نفّذ فحص الأكواد أولاً.';

class _ReportsCenterScreenState extends State<ReportsCenterScreen> {
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final controller = context.controller;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (controller.hasRegisteredVehicle &&
          !controller.healthLoaded &&
          !controller.healthLoading) {
        unawaited(controller.loadHealthData());
      }
    });
  }

  List<MaintenanceRecord> _repairs(AppController controller) {
    final vehicleId = controller.healthVehicleId;
    final records = controller.healthMaintenance
        .where((record) => vehicleId == null || record.vehicleId == vehicleId)
        .toList()
      ..sort((a, b) {
        // الإصلاحات المتحقق منها أولاً ثم الأحدث.
        if (a.verified != b.verified) return a.verified ? -1 : 1;
        return b.performedAt.compareTo(a.performedAt);
      });
    return records;
  }

  _Availability _availability(AppController controller, ReportType type) {
    if (!controller.hasRegisteredVehicle) {
      return const _Availability(reason: 'اختر مركبة مسجّلة أولاً.');
    }
    switch (type) {
      case ReportType.quick:
      case ReportType.comprehensive:
      case ReportType.dtc:
      case ReportType.vehicleHealth:
        if (!controller.hasReadDtc) {
          return const _Availability(reason: kReportNeedsScanReason);
        }
        return _Availability(
          note: controller.reportAnalysisIncomplete
              ? 'بعض شروحات الأكواد غير متاحة بعد؛ سيُسأل قبل المتابعة.'
              : null,
        );
      case ReportType.maintenance:
        return controller.maintenanceReportSections().isEmpty
            ? const _Availability(
                reason: 'لا توجد خطة صيانة ولا سجلات صيانة لهذه المركبة بعد.')
            : const _Availability();
      case ReportType.baseline:
        return controller.baselineReportSections().isEmpty
            ? const _Availability(
                reason: 'لم يبدأ جمع خط الأساس ولا توجد نتيجة من الخادم بعد.')
            : const _Availability();
      case ReportType.prePostRepair:
        final repairs = _repairs(controller);
        if (repairs.isEmpty) {
          return const _Availability(
              reason: 'لا توجد سجلات صيانة/إصلاح لهذه المركبة بعد.');
        }
        final verified = repairs.where((r) => r.verified).length;
        return _Availability(
          note: verified == 0
              ? 'لا يوجد إصلاح متحقق منه بعد — سيذكر التقرير ذلك صراحة.'
              : '$verified إصلاح متحقق منه.',
        );
      case ReportType.aiAnalysis:
        return _Availability(
          note: controller.multiAnalysisResult == null
              ? 'يُنشأ بعد إرسال جلستين أو أكثر للتحليل على الخادم.'
              : 'توجد نتيجة تحليل معروضة حالياً.',
        );
      case ReportType.multiSession:
        return _Availability(
          note: '${controller.healthScans.length} جلسة محفوظة.',
        );
    }
  }

  Future<void> _open(AppController controller, ReportType type) async {
    switch (type) {
      case ReportType.aiAnalysis:
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => AiAnalysisScreen(
            showResultsFirst: controller.multiAnalysisResult != null,
          ),
        ));
        return;
      case ReportType.multiSession:
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const AiAnalysisScreen(),
        ));
        return;
      case ReportType.prePostRepair:
        final record = await _pickRepair(controller);
        if (record == null || !mounted) return;
        final options = await showReportOptionsSheet(context, type);
        if (options == null || !mounted) return;
        await openPdfPreview(
          context,
          title: type.label,
          fileName: defaultReportFileName(_slug(type)),
          build: () => controller.generateSectionReport(
            options: options,
            sections: controller.prePostRepairSections(record.id),
            referenceTime:
                (record.verification?.verifiedAt ?? record.performedAt)
                    .toLocal(),
          ),
        );
        return;
      case ReportType.maintenance:
      case ReportType.baseline:
        final options = await showReportOptionsSheet(context, type);
        if (options == null || !mounted) return;
        await openPdfPreview(
          context,
          title: type.label,
          fileName: defaultReportFileName(_slug(type)),
          build: () => controller.generateSectionReport(
            options: options,
            sections: type == ReportType.maintenance
                ? controller.maintenanceReportSections()
                : controller.baselineReportSections(),
          ),
        );
        return;
      case ReportType.quick:
      case ReportType.comprehensive:
      case ReportType.dtc:
      case ReportType.vehicleHealth:
        final options = await showReportOptionsSheet(context, type);
        if (options == null || !mounted) return;
        await openPdfPreview(
          context,
          title: type.label,
          fileName: defaultReportFileName(_slug(type)),
          build: () => _scanReport(controller, options),
        );
        return;
    }
  }

  /// نفس سلوك شاشة الأعطال: إن نقصت شروحات بعض الأكواد يُسأل المستخدم
  /// قبل إنشاء التقرير بالبيانات المتاحة.
  Future<Uint8List?> _scanReport(
      AppController controller, ReportOptions options) async {
    var bytes = await controller.generateReportPdf(options: options);
    if (bytes != null || !controller.reportAnalysisIncomplete || !mounted) {
      return bytes;
    }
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
              child: const Text('المتابعة بالمتاح')),
        ],
      ),
    );
    if (proceed != true) return null;
    bytes = await controller.generateReportPdf(
        allowIncomplete: true, options: options);
    return bytes;
  }

  Future<MaintenanceRecord?> _pickRepair(AppController controller) {
    final repairs = _repairs(controller);
    return showModalBottomSheet<MaintenanceRecord>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final palette = Palette.of(context);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.8,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text(
                  'اختر الإصلاح',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: AppFontSize.title,
                    color: palette.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'المقارنة الموثوقة تتطلب فحصاً مكتملاً بعد الإصلاح '
                  '(تحقق مسجّل).',
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted),
                ),
                const SizedBox(height: 10),
                for (final record in repairs)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(kRadius),
                      onTap: () => Navigator.of(context).pop(record),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              record.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: AppFontSize.bodySmall,
                                color: palette.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${formatRecordTime(record.performedAt.toLocal())}'
                              ' • ${record.type.label}',
                              style: TextStyle(
                                  fontSize: AppFontSize.caption,
                                  color: palette.textMuted),
                            ),
                            const SizedBox(height: 6),
                            DiagTag(
                              label: record.verification == null
                                  ? 'لم يُتحقق بعد'
                                  : 'تحقق: ${record.verification!.outcome.label}',
                              color: record.verification == null
                                  ? AppColors.warning
                                  : palette.onPrimary,
                              icon: record.verification == null
                                  ? Icons.hourglass_empty_rounded
                                  : Icons.verified_rounded,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final busy = controller.reportGenerating;
    return Scaffold(
      appBar: AppBar(title: const Text('مركز التقارير')),
      body: ListView(
        padding: kScreenPadding,
        children: [
          const SizedBox(height: 4),
          const DiagNotice(
            icon: Icons.picture_as_pdf_outlined,
            message: 'تُبنى التقارير من بيانات فعلية مسجّلة فقط. بعد الإنشاء '
                'تظهر معاينة يمكن منها الطباعة أو المشاركة والحفظ.',
          ),
          const SizedBox(height: 10),
          if (busy) ...[
            const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 6),
            Text(
              'جارٍ توليد تقرير…',
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted),
            ),
            const SizedBox(height: 8),
          ],
          if (!controller.hasRegisteredVehicle) ...[
            const DiagNotice(
              color: AppColors.warning,
              icon: Icons.directions_car_outlined,
              title: 'لا توجد مركبة مسجّلة مختارة',
              message: 'كل التقارير مرتبطة بمركبة مسجّلة (اسم + رقم هيكل).',
            ),
            const SizedBox(height: 10),
          ],
          // §11: تقارير PDF ← المساعد الذكي مع تقرير التشخيص الحالي.
          if (controller.assistantCurrentReportAttachment('ar') != null) ...[
            AskAssistantButton(
              source: 'pdf_reports',
              label: 'اسأل المساعد عن تقرير التشخيص',
              attachments: (c, language) =>
                  [c.assistantCurrentReportAttachment(language)],
              promptAr: 'اشرح لي تقرير التشخيص هذا: ماذا أخبر الميكانيكي؟',
              promptEn: 'Explain this diagnostic report: what should I tell '
                  'my mechanic?',
            ),
            const SizedBox(height: 10),
          ],
          // التقارير مجمّعة في فئات واضحة بدل قائمة واحدة طويلة.
          for (final (title, subtitle, icon, types) in _categories) ...[
            const SizedBox(height: AppSpace.sm),
            SectionHeader(title: title, subtitle: subtitle, icon: icon),
            const SizedBox(height: AppSpace.sm + 2),
            for (var i = 0; i < types.length; i++)
              MotionEntrance(
                index: i,
                child: _ReportTile(
                  type: types[i],
                  availability: _availability(controller, types[i]),
                  busy: busy,
                  onOpen: () => unawaited(_open(controller, types[i])),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// فئات التقارير (عناوين الفئات لا تكرر أسماء التقارير).
const List<(String, String, IconData, List<ReportType>)> _categories = [
  (
    'تقارير الفحص والأعطال',
    'من آخر قراءة فعلية عبر جهاز التشخيص',
    Icons.fact_check_outlined,
    [
      ReportType.quick,
      ReportType.comprehensive,
      ReportType.dtc,
      ReportType.prePostRepair,
    ],
  ),
  (
    'تقارير التحليل الذكي',
    'من نتائج تحليل الخادم للجلسات',
    Icons.psychology_alt_outlined,
    [ReportType.aiAnalysis, ReportType.multiSession],
  ),
  (
    'الصحة والصيانة',
    'السجل الصحي والصيانة وخط الأساس',
    Icons.health_and_safety_outlined,
    [ReportType.vehicleHealth, ReportType.maintenance, ReportType.baseline],
  ),
];

class _ReportTile extends StatelessWidget {
  const _ReportTile({
    required this.type,
    required this.availability,
    required this.busy,
    required this.onOpen,
  });

  final ReportType type;
  final _Availability availability;
  final bool busy;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final enabled = availability.enabled;
    final navigates =
        type == ReportType.aiAnalysis || type == ReportType.multiSession;
    final accent = enabled ? palette.onPrimary : palette.textMuted;
    final canOpen = enabled && (navigates || !busy);
    // البطاقة كلها قابلة للضغط (إضافة لزر الإجراء الصريح أسفلها).
    return MotionPress(
      scale: .985,
      child: Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          onTap: canOpen
              ? () {
                  AppHaptics.selection(context);
                  onOpen();
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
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
                        color: accent.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(_icon(type), color: accent, size: 21),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            type.label,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: AppFontSize.body,
                              color: enabled ? palette.text : palette.textMuted,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _description(type),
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
                ),
                if (availability.reason != null ||
                    availability.note != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        enabled
                            ? Icons.info_outline_rounded
                            : Icons.block_rounded,
                        size: 15,
                        color: enabled ? palette.textMuted : palette.warning,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          availability.reason ?? availability.note!,
                          style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: enabled ? palette.textMuted : palette.text,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    key: ValueKey<String>('report-action-${type.name}'),
                    onPressed: enabled && (navigates || !busy) ? onOpen : null,
                    icon: Icon(
                      navigates
                          ? Icons.chevron_right_rounded
                          : Icons.picture_as_pdf_rounded,
                      size: 18,
                    ),
                    label: Text(reportActionLabel(type)),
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
