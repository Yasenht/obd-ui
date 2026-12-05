import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../data/pending_submission_queue.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'diagnostic_common.dart';

/// حالة المزامنة مع الخادم (صندوق الإرسال المؤجل).
///
/// تعرض ما ينتظر الإرسال وما رفضه الخادم كما هو في [PendingSubmissionQueue]:
/// لا يُحذف شيء دون تأكيد صريح من المستخدم.
class SyncStatusScreen extends StatefulWidget {
  const SyncStatusScreen({super.key});

  @override
  State<SyncStatusScreen> createState() => _SyncStatusScreenState();
}

class _SyncStatusScreenState extends State<SyncStatusScreen> {
  bool _initialized = false;
  bool _syncRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final outbox = context.controller.outbox;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(outbox.load());
    });
  }

  void _snack(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _syncNow(AppController controller) async {
    setState(() => _syncRequested = true);
    final sent = await controller.syncPendingSubmissions();
    if (!mounted) return;
    setState(() => _syncRequested = false);
    final outbox = controller.outbox;
    _snack(sent > 0
        ? 'أُرسل $sent عنصر إلى الخادم.'
        : outbox.pendingCount == 0 && outbox.failedCount == 0
            ? 'لا توجد بيانات بانتظار الإرسال.'
            : 'لم يُرسل أي عنصر الآن — راجع آخر خطأ لكل عنصر.');
  }

  Future<void> _retry(AppController controller, PendingSubmission item) async {
    final ok = await controller.outbox.retryFailed(item.id);
    if (!mounted) return;
    if (!ok) {
      _snack('تعذر إعادة العنصر إلى قائمة الإرسال.');
      return;
    }
    _snack('أُعيد العنصر إلى قائمة الإرسال.');
    unawaited(controller.syncPendingSubmissions());
  }

  Future<void> _discard(
      AppController controller, PendingSubmission item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف العنصر نهائياً؟'),
        content: Text(
          'سيُحذف «${PendingSubmissionKind.label(item.kind)}» من هذا الجهاز '
          'ولن يُرسل إلى الخادم. لا يمكن التراجع عن ذلك.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف نهائي'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await controller.outbox.discard(item.id);
    if (!mounted) return;
    _snack(ok ? 'حُذف العنصر.' : 'العنصر لم يعد موجوداً.');
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final outbox = controller.outbox;
    return Scaffold(
      appBar: AppBar(title: const Text('حالة المزامنة')),
      body: ListenableBuilder(
        listenable: outbox,
        builder: (context, _) {
          final palette = Palette.of(context);
          final pending = outbox.items;
          final failed = outbox.failed;
          final flushing = outbox.flushing || _syncRequested;
          final activeVehicle = controller.vehicleDetails;
          String vehicleLabel(String vehicleId) {
            if (activeVehicle != null &&
                vehicleId == 'vehicle:${activeVehicle.id.trim()}') {
              return activeVehicle.name;
            }
            return vehicleId;
          }

          return ListView(
            padding: kScreenPadding,
            children: [
              const SizedBox(height: 4),
              const DiagNotice(
                icon: Icons.phone_android_rounded,
                title: 'البيانات تبقى على جهازك حتى يقبلها الخادم',
                message: 'الرحلات وقراءات العداد ودفعات خط الأساس وجلسات '
                    'الفحص تُحفظ هنا أولاً ثم تُرسل تلقائياً. بعض واجهات '
                    'الخادم قد لا تكون منشورة بعد؛ عندها تُؤجَّل العناصر '
                    '24 ساعة دون حذفها.',
              ),
              const SizedBox(height: 12),
              if (outbox.loadIssue != null) ...[
                ErrorBanner(
                  message: outbox.loadIssue!,
                  onDismiss: outbox.clearLoadIssue,
                ),
                const SizedBox(height: 12),
              ],
              if (outbox.warning != null) ...[
                _DismissibleNotice(
                  message: outbox.warning!,
                  onDismiss: outbox.clearWarning,
                ),
                const SizedBox(height: 12),
              ],
              _SummaryCard(
                pending: outbox.pendingCount,
                failed: outbox.failedCount,
                loaded: outbox.isLoaded,
                flushing: flushing,
                onSync: flushing ? null : () => unawaited(_syncNow(controller)),
              ),
              const SizedBox(height: 14),
              if (outbox.isLoaded && pending.isEmpty && failed.isEmpty)
                const Card(
                  child: EmptyState(
                    icon: Icons.cloud_done_outlined,
                    title: 'لا توجد بيانات بانتظار الإرسال',
                    message: 'كل ما سُجّل على هذا الجهاز أُرسل إلى الخادم، أو '
                        'لم تُسجَّل بيانات بعد.',
                  ),
                ),
              if (failed.isNotEmpty) ...[
                SectionHeader(
                  title: 'رفضها الخادم (${failed.length})',
                  subtitle: 'تنتظر قرارك: أعد المحاولة بعد التصحيح أو احذفها',
                  icon: Icons.report_problem_outlined,
                ),
                const SizedBox(height: 10),
                for (final item in failed)
                  _SubmissionCard(
                    item: item,
                    vehicleLabel: vehicleLabel(item.vehicleId),
                    failed: true,
                    onRetry: () => unawaited(_retry(controller, item)),
                    onDiscard: () => unawaited(_discard(controller, item)),
                  ),
                const SizedBox(height: 8),
              ],
              if (pending.isNotEmpty) ...[
                SectionHeader(
                  title: 'بانتظار الإرسال (${pending.length})',
                  subtitle: 'بالترتيب الذي ستُرسل به',
                  icon: Icons.schedule_send_rounded,
                ),
                const SizedBox(height: 10),
                for (final item in pending)
                  _SubmissionCard(
                    item: item,
                    vehicleLabel: vehicleLabel(item.vehicleId),
                    failed: false,
                  ),
              ],
              if (!outbox.isLoaded) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'جارٍ قراءة قائمة الإرسال المحفوظة…',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.textMuted),
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                const SkeletonList(
                    count: 2,
                    itemHeight: 88,
                    label: 'جارٍ قراءة قائمة الإرسال'),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _DismissibleNotice extends StatelessWidget {
  const _DismissibleNotice({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        DiagNotice(
          color: AppColors.warning,
          icon: Icons.warning_amber_rounded,
          title: 'تنبيه',
          message: message,
        ),
        PositionedDirectional(
          top: 0,
          end: 0,
          child: IconButton(
            tooltip: 'إخفاء',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded,
                size: 16, color: AppColors.warning),
            onPressed: onDismiss,
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.pending,
    required this.failed,
    required this.loaded,
    required this.flushing,
    required this.onSync,
  });

  final int pending;
  final int failed;
  final bool loaded;
  final bool flushing;
  final VoidCallback? onSync;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    Widget counter(String label, String value, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(kRadiusSmall),
              border: Border.all(color: color.withValues(alpha: 0.25)),
            ),
            child: Column(
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: AppFontSize.titleLarge,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted),
                ),
              ],
            ),
          ),
        );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                counter('بانتظار الإرسال', loaded ? '$pending' : '…',
                    palette.onPrimary),
                const SizedBox(width: 10),
                counter('رفضها الخادم', loaded ? '$failed' : '…',
                    failed > 0 ? AppColors.error : palette.textMuted),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 46,
              child: ElevatedButton.icon(
                onPressed: onSync,
                icon: flushing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 19),
                label: Text(flushing ? 'جارٍ المزامنة…' : 'مزامنة الآن'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool _isEndpointUnavailable(PendingSubmission item) {
  final kind = item.lastErrorKind;
  return kind == 'endpointUnavailable' ||
      kind == 'http404' ||
      kind == 'http405' ||
      kind == 'http501';
}

class _SubmissionCard extends StatelessWidget {
  const _SubmissionCard({
    required this.item,
    required this.vehicleLabel,
    required this.failed,
    this.onRetry,
    this.onDiscard,
  });

  final PendingSubmission item;
  final String vehicleLabel;
  final bool failed;
  final VoidCallback? onRetry;
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final now = DateTime.now().toUtc();
    final next = item.nextAttemptAt;
    final unavailable = _isEndpointUnavailable(item);
    final accent = failed ? AppColors.error : palette.onPrimary;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  failed
                      ? Icons.cloud_off_rounded
                      : Icons.cloud_upload_outlined,
                  size: 20,
                  color: accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    PendingSubmissionKind.label(item.kind),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppFontSize.body,
                      color: palette.text,
                    ),
                  ),
                ),
                if (unavailable)
                  DiagTag(
                    label: 'الواجهة غير منشورة بعد',
                    color: palette.textMuted,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            DiagInfoRow(label: 'المركبة', value: vehicleLabel, labelWidth: 100),
            DiagInfoRow(
              label: 'أُنشئ',
              value: formatRecordTime(item.createdAt.toLocal()),
              labelWidth: 100,
            ),
            DiagInfoRow(
              label: 'المحاولات',
              value: '${item.attempts}',
              labelWidth: 100,
            ),
            if (failed)
              DiagInfoRow(
                label: 'رُفض في',
                value: item.failedAt == null
                    ? 'غير مسجّل'
                    : formatRecordTime(item.failedAt!.toLocal()),
                labelWidth: 100,
              )
            else
              DiagInfoRow(
                label: 'المحاولة التالية',
                value: next == null || !now.isBefore(next)
                    ? 'مستحق الآن'
                    : formatRecordTime(next.toLocal()),
                labelWidth: 100,
              ),
            if (item.lastError != null)
              // الرسالة المفهومة أولاً؛ النص التقني (رموز HTTP) في الملاحظة.
              DiagInfoRow(
                label: 'آخر خطأ',
                value: FriendlyError.from(item.lastError!).message,
                note: FriendlyError.from(item.lastError!).details,
                valueColor: failed && !unavailable ? AppColors.error : null,
                labelWidth: 100,
              ),
            if (failed)
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: onDiscard,
                    style:
                        TextButton.styleFrom(foregroundColor: AppColors.error),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('حذف'),
                  ),
                  TextButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
