import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models.dart';
import '../obd_protocol.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';

/// الشاشة الثالثة: سجل عمليات التشخيص السابقة (محفوظة محلياً).
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  String _query = '';
  bool _showAll = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// بحث تفاعلي مع مهلة تسويف قصيرة (300ms) لتخفيف ضغط الاستعلام.
  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted && value != _query) {
        setState(() => _query = value.trim().toLowerCase());
      }
    });
  }

  List<InspectionRecord> _filtered(List<InspectionRecord> records) {
    // السجل مرتب سلفاً من الأحدث إلى الأقدم في المستودع — نضمن
    // الترتيب هنا أيضاً لموقف إعادة التحميل.
    final sorted = [...records]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (_query.isEmpty) return sorted;
    return sorted.where((r) {
      final time = DateFormat('d MMM yyyy • HH:mm', 'ar').format(r.createdAt);
      return r.title.toLowerCase().contains(_query) ||
          r.result.toLowerCase().contains(_query) ||
          r.rawResponse.toLowerCase().contains(_query) ||
          time.contains(_query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('سجل التشخيص'),
        actions: [
          if (controller.history.isNotEmpty)
            IconButton(
              tooltip: 'مسح السجل',
              onPressed: () async {
                final confirmed = await confirmAction(
                  context,
                  title: 'مسح كامل السجل؟',
                  message: 'سيُحذف نهائياً سجل عمليات التشخيص من التطبيق. '
                      'هذا الإجراء لا يمكن التراجع عنه.',
                  confirmLabel: 'مسح نهائياً',
                  destructive: true,
                  icon: Icons.delete_forever_rounded,
                );
                if (confirmed) {
                  await controller.clearHistory();
                  if (context.mounted) {
                    showFeedback(context, 'تم مسح سجل التشخيص من هذا الجهاز.');
                  }
                }
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          // شريط البحث
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                _onSearchChanged(value);
                setState(() {});
              },
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'بحث في السجل',
                hintText: 'كود، نتيجة، عنوان، تاريخ...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح البحث',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                          setState(() {});
                        },
                      ),
                isDense: true,
              ),
            ),
          ),
          Expanded(child: _buildList(context, controller, palette)),
        ],
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    AppController controller,
    Palette palette,
  ) {
    if (controller.historyLoading) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.lg, 0, AppSpace.lg, AppSpace.xxl),
        children: const [
          Text('جارٍ تحميل السجل...'),
          SizedBox(height: AppSpace.md),
          SkeletonList(count: 5, itemHeight: 72, label: 'جارٍ تحميل السجل'),
        ],
      );
    }

    if (controller.historyError != null && controller.history.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpace.xxl),
        children: [
          EmptyState.kind(
            StateKind.error,
            title: 'تعذر تحميل السجل',
            message: FriendlyError.from(controller.historyError!).message,
            onRetry: controller.loadHistory,
          ),
        ],
      );
    }

    if (controller.history.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: EmptyState(
          icon: Icons.history_toggle_off_rounded,
          title: 'لا توجد سجلات بعد',
          message: 'ستظهر هنا كل عمليات الفحص التي تتم عبر جهاز التشخيص '
              '(قراءات، أوامر، أكواد أعطال) محفوظة على جهازك.',
        ),
      );
    }

    final filtered = _filtered(controller.history);
    if (filtered.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: EmptyState(
          compact: true,
          icon: Icons.search_off_rounded,
          title: 'لا نتائج مطابقة',
          message: 'جرّب كلمة أو كوداً آخر — البحث يشمل العنوان، '
              'النتيجة، الرد الخام والتاريخ.',
        ),
      );
    }

    final shown = _showAll ? filtered : filtered.take(10).toList();

    return RefreshIndicator(
      onRefresh: controller.loadHistory,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        itemCount: shown.length +
            (!_showAll && filtered.length > shown.length ? 1 : 0),
        itemBuilder: (context, index) {
          if (!_showAll &&
              filtered.length > shown.length &&
              index == shown.length) {
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _showAll = true),
                icon: const Icon(Icons.expand_more_rounded, size: 18),
                label: Text('عرض المزيد (${filtered.length - shown.length})'),
              ),
            );
          }
          return _RecordTile(
            record: shown[index],
            highlight: _query,
          );
        },
      ),
    );
  }
}

// ============================================================
/// بطاقة سجل عملية واحدة — يفتح التفاصيل الكاملة عند الضغط.
// ============================================================

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record, required this.highlight});

  final InspectionRecord record;
  final String highlight;

  bool get _isDtcScan => record.title.contains('أكواد الأعطال');

  /// هل الرد المسجل نتيجة فحص نهائية؟ إما رد وضع 03 بايتي يحمل علامة
  /// "43" (أو "42" لوضع 02)، أو أكواد نصية حرفية فكّها المحلل (بعض
  /// الجسور ترسل "P0128, P0420" بلا علامة 43 إطلاقاً).
  bool get _scanConclusive =>
      record.success &&
      (RegExp(r'\b4[23]\b').hasMatch(record.rawResponse) ||
          ObdParser.parseDtc(record.rawResponse).isNotEmpty);

  /// أكواد الأعطال الموجودة فعلاً في الرد المسجل — عبر نفس محلل الجهاز.
  List<String> get faultCodes {
    final codes = <String>{};
    if (record.rawResponse.isNotEmpty) {
      try {
        codes.addAll(ObdParser.parseDtc(record.rawResponse));
      } catch (_) {
        // رد غير قابل للفك — لا نستنتج شيئاً.
      }
    }
    codes.addAll(
      RegExp(r'[PCBU][0-3][0-9A-F]{3}')
          .allMatches('${record.result} ${record.rawResponse}')
          .map((m) => m.group(0)!),
    );
    return codes.toList();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => _openDetails(context, palette),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    record.success
                        ? Icons.check_circle_rounded
                        : Icons.error_rounded,
                    color: record.success ? palette.onPrimary : AppColors.error,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      record.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: AppFontSize.bodySmall,
                        color: palette.text,
                      ),
                    ),
                  ),
                  // وسم المصدر: السجل محلي بهذا الإصدار (لكل الأسطر).
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: palette.onPrimary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.phone_iphone_rounded,
                            size: 10, color: palette.onPrimary),
                        const SizedBox(width: 4),
                        Text(
                          'محلي',
                          style: TextStyle(
                            fontSize: AppFontSize.tick,
                            color: palette.onPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                record.result,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: palette.textMuted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 6),
              // ملخص فحص الأعطال (يُستخرج من الرد الفعلي المسجل فقط).
              if (_isDtcScan) ...[
                Row(
                  children: [
                    Icon(
                      !record.success
                          ? Icons.error_outline_rounded
                          : !_scanConclusive
                              ? Icons.help_outline_rounded
                              : faultCodes.isEmpty
                                  ? Icons.verified_rounded
                                  : Icons.warning_amber_rounded,
                      size: 12,
                      color: !record.success
                          ? AppColors.error
                          : (_scanConclusive && faultCodes.isEmpty)
                              ? palette.onPrimary
                              : AppColors.warning,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      !record.success
                          ? 'الفحص لم يكتمل'
                          : !_scanConclusive
                              ? 'نتيجة غير مكتملة'
                              : faultCodes.isEmpty
                                  ? 'لا أعطال مسجلة'
                                  : '${faultCodes.length} ${faultCodes.length == 1 ? 'عطل' : 'أعطال'}',
                      style: TextStyle(
                        fontSize: AppFontSize.micro,
                        color: palette.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
              ],
              Row(
                children: [
                  Icon(Icons.schedule_rounded,
                      size: 12, color: palette.textMuted),
                  const SizedBox(width: 4),
                  Text(
                    formatRecordTime(record.createdAt.toLocal()),
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.textMuted),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: theme.colorScheme.outline,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openDetails(BuildContext context, Palette palette) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) {
        // قابلة للتمرير: الرد الخام الطويل لا يفيض خارج الورقة.
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.85),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          record.title,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: AppFontSize.title,
                            color: palette.text,
                          ),
                        ),
                      ),
                      Icon(
                        record.success
                            ? Icons.check_circle_rounded
                            : Icons.error_rounded,
                        color: record.success
                            ? palette.onPrimary
                            : AppColors.error,
                        size: 20,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatRecordTime(record.createdAt.toLocal()),
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.textMuted),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'النتيجة',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: AppFontSize.caption,
                      color: palette.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    record.result,
                    style: TextStyle(
                        fontSize: AppFontSize.bodySmall,
                        color: palette.text,
                        height: 1.5,
                        fontFamily: 'monospace'),
                    textDirection: TextDirection.ltr,
                  ),
                  if (record.rawResponse.isNotEmpty &&
                      record.rawResponse != record.result) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text(
                          'الرد الخام',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: AppFontSize.caption,
                            color: palette.onPrimary,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: Icon(Icons.copy_rounded,
                              size: 18, color: palette.textMuted),
                          tooltip: 'نسخ الرد الخام',
                          onPressed: () {
                            Clipboard.setData(
                                ClipboardData(text: record.rawResponse));
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم النسخ')),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(kRadiusSmall),
                        border: Border.all(color: palette.border),
                      ),
                      child: SelectableText(
                        record.rawResponse,
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.text,
                            height: 1.5,
                            fontFamily: 'monospace'),
                        textDirection: TextDirection.ltr,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
