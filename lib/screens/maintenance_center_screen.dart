import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../controllers/app_scope.dart';
import '../models/maintenance_plan.dart';
import '../models/odometer.dart';
import '../models/vehicle_health.dart';
import '../services/maintenance_center_controller.dart';
import '../services/odometer_conflict_resolver.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import '../widgets/odometer_sync_widgets.dart';
import '../widgets/page_information.dart';
import 'diagnostic_common.dart';

/// مركز الصيانة: العداد، البنود المستحقة/القريبة، الجدول الكامل،
/// وسجل الصيانة الموحّد ([history] = سجلات `MaintenanceRecord` الحالية).
///
/// لا تعرض الشاشة أرقاماً مخترعة: أي بند تنقصه بيانات يظهر بحالة
/// "بيانات غير كافية" مع الأسباب.
class MaintenanceCenterScreen extends StatefulWidget {
  const MaintenanceCenterScreen({
    super.key,
    required this.controller,
    required this.history,
    this.vehicleLabel,
    this.onAskAssistant,
    this.updateOdometerOnOpen = false,
  });

  final MaintenanceCenterController controller;

  /// فتح حوار تحديث العداد فور ظهور الشاشة (من بطاقة العودة).
  final bool updateOdometerOnOpen;

  /// فتح المساعد الذكي لهذه المركبة: `null` لسؤال عام عن الصيانة، أو معرّف
  /// بند لسؤال "لماذا هذه الصيانة مهمة لمركبتي؟" (§11). اختياري.
  final void Function(String? itemId)? onAskAssistant;

  /// سجل الصيانة الموحّد للمركبة (من مستودع سجل الصحة).
  final List<MaintenanceRecord> history;
  final String? vehicleLabel;

  @override
  State<MaintenanceCenterScreen> createState() =>
      _MaintenanceCenterScreenState();
}

class _MaintenanceCenterScreenState extends State<MaintenanceCenterScreen> {
  static const int _historyPreview = 10;
  bool _showAllHistory = false;

  MaintenanceCenterController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    if (!widget.updateOdometerOnOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _c.vehicleId != null) _openOdometerDialog();
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final hasVehicle = _c.vehicleId != null;
        final label = widget.vehicleLabel?.trim() ?? '';
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('مركز الصيانة'),
                if (label.isNotEmpty)
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      fontWeight: FontWeight.w500,
                      color: Palette.of(context).textMuted,
                    ),
                  ),
              ],
            ),
            actions: [
              if (hasVehicle && widget.onAskAssistant != null)
                IconButton(
                  tooltip: 'اسأل المساعد الذكي',
                  onPressed: () => widget.onAskAssistant!(null),
                  icon: const Icon(Icons.psychology_alt_rounded),
                ),
              if (hasVehicle)
                IconButton(
                  tooltip: 'إضافة بند صيانة',
                  onPressed: _c.loading ? null : () => _openItemDialog(),
                  icon: const Icon(Icons.add_rounded),
                ),
              if (hasVehicle)
                PopupMenuButton<String>(
                  tooltip: 'خيارات مركز الصيانة',
                  onSelected: (value) {
                    if (value == 'defaults') {
                      _confirmDefaults();
                    } else if (value == 'about') {
                      showPageInformation(context, PageInfo.maintenance);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'defaults',
                      child: Text('إضافة البنود الافتراضية العامة'),
                    ),
                    PopupMenuItem(
                      value: 'about',
                      child: Text('كيف يُحسب الاستحقاق؟'),
                    ),
                  ],
                ),
              const PageInformationButton(page: PageInfo.maintenance),
              const SizedBox(width: 4),
            ],
          ),
          body: _buildBody(context),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_c.vehicleId == null) {
      return ListView(
        padding: kScreenPadding,
        children: [
          if (_c.error != null) ...[
            ErrorBanner(message: _c.error!, onDismiss: _c.clearError),
            const SizedBox(height: 10),
          ],
          const EmptyState(
            icon: Icons.directions_car_outlined,
            title: 'لا توجد مركبة محددة',
            message: 'اختر مركبة مسجّلة لعرض خطة صيانتها وسجل عدادها. '
                'تُحفظ الخطة لكل مركبة على حدة.',
          ),
        ],
      );
    }

    if (_c.loading && _c.items.isEmpty && _c.odometerHistory.isEmpty) {
      return ListView(
        padding: kScreenPadding,
        children: const [
          Text('جارٍ تحميل خطة الصيانة...'),
          SizedBox(height: AppSpace.md),
          SkeletonList(
            count: 3,
            itemHeight: 96,
            label: 'جارٍ تحميل خطة الصيانة',
            leading: MotionSkeleton(height: 120),
          ),
        ],
      );
    }

    final statuses = _c.statuses;
    final attention = statuses
        .where((status) =>
            status.state == MaintenanceDueState.overdue ||
            status.state == MaintenanceDueState.dueNow)
        .toList();
    final upcoming = statuses
        .where((status) => status.state == MaintenanceDueState.upcoming)
        .toList();
    final disabled = _c.disabledItems;
    final overdueCount = statuses
        .where((status) => status.state == MaintenanceDueState.overdue)
        .length;
    final dueNowCount = attention.length - overdueCount;

    return RefreshIndicator(
      onRefresh: () => _c.load(_c.vehicleId!),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: kScreenPadding,
        children: [
          if (_c.loading)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (_c.error != null) ...[
            ErrorBanner(message: _c.error!, onDismiss: _c.clearError),
            const SizedBox(height: 10),
          ],
          if (_c.odometerWarning != null) ...[
            _WarningBanner(
              message: _c.odometerWarning!,
              onDismiss: _c.clearOdometerWarning,
            ),
            const SizedBox(height: 10),
          ],
          MotionEntrance(
            child: _OdometerCard(
              controller: _c,
              onManualUpdate: _openOdometerDialog,
            ),
          ),
          if (_c.items.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            // ملخص سريع: كم بنداً متأخراً/مستحقاً/قريباً/سليماً (أيقونة + عدد).
            MotionEntrance(
              index: 1,
              child: _SummaryStrip(
                overdue: overdueCount,
                dueNow: dueNowCount,
                upcoming: upcoming.length,
                ok: statuses.length - attention.length - upcoming.length,
              ),
            ),
          ],
          const SizedBox(height: 18),
          if (_c.items.isEmpty)
            MotionEntrance(
              index: 1,
              child: _CardShell(
                child: EmptyState(
                  compact: true,
                  icon: Icons.build_circle_outlined,
                  title: 'لا توجد خطة صيانة بعد',
                  message:
                      'أضف بنود الصيانة الدورية لمركبتك مع فتراتها، أو ابدأ '
                      'بمجموعة افتراضية عامة ثم عدّلها حسب جدول الشركة '
                      'المصنّعة.',
                  action: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _c.loading ? null : _confirmDefaults,
                        icon: const Icon(Icons.playlist_add_rounded, size: 19),
                        label: const Text('إضافة البنود الافتراضية العامة'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _c.loading ? null : () => _openItemDialog(),
                        icon: const Icon(Icons.add_rounded, size: 19),
                        label: const Text('إضافة بند'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else ...[
            if (attention.isNotEmpty) ...[
              SectionHeader(
                title: 'مستحق أو متأخر',
                subtitle: '${_itemsPhrase(attention.length)} يحتاج صيانة الآن',
                icon: Icons.error_outline_rounded,
              ),
              const SizedBox(height: 8),
              for (final status in attention)
                _DueRow(
                  status: status,
                  onServiced: () => _openServicedDialog(status.item),
                ),
              const SizedBox(height: 14),
            ],
            if (upcoming.isNotEmpty) ...[
              const SectionHeader(
                title: 'يقترب موعده',
                subtitle: 'خلال 14 يوماً أو ضمن هامش المسافة الأخير',
                icon: Icons.schedule_rounded,
              ),
              const SizedBox(height: 8),
              for (final status in upcoming)
                _DueRow(
                  status: status,
                  onServiced: () => _openServicedDialog(status.item),
                ),
              const SizedBox(height: 14),
            ],
            SectionHeader(
              title: 'جدول الصيانة الكامل',
              subtitle: 'الفترات قابلة للتعديل — اعتمد جدول الشركة المصنّعة',
              icon: Icons.event_note_rounded,
              action: IconButton(
                tooltip: 'إضافة بند',
                onPressed: _c.loading ? null : () => _openItemDialog(),
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < statuses.length; i++)
              MotionEntrance(
                index: i + 1,
                child: _PlanItemCard(
                  item: statuses[i].item,
                  status: statuses[i],
                  onServiced: () => _openServicedDialog(statuses[i].item),
                  onEdit: () => _openItemDialog(statuses[i].item),
                  onToggle: () => _c.setItemEnabled(statuses[i].item.id, false),
                  onRemove: () => _confirmRemove(statuses[i].item),
                  onAsk: widget.onAskAssistant == null
                      ? null
                      : () => widget.onAskAssistant!(statuses[i].item.id),
                ),
              ),
            for (final item in disabled)
              _PlanItemCard(
                item: item,
                status: null,
                onServiced: null,
                onEdit: () => _openItemDialog(item),
                onToggle: () => _c.setItemEnabled(item.id, true),
                onRemove: () => _confirmRemove(item),
              ),
          ],
          const SizedBox(height: 20),
          _buildHistory(context),
        ],
      ),
    );
  }

  Widget _buildHistory(BuildContext context) {
    final records = [...widget.history]
      ..sort((a, b) => b.performedAt.compareTo(a.performedAt));
    final visible = _showAllHistory
        ? records
        : records.take(_historyPreview).toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'سجل الصيانة',
          subtitle: records.isEmpty
              ? 'السجل الموحّد للصيانة والإصلاح'
              : '${_operationsPhrase(records.length)} — السجل الموحّد',
          icon: Icons.history_rounded,
        ),
        const SizedBox(height: 8),
        if (records.isEmpty)
          const _CardShell(
            child: EmptyState(
              compact: true,
              icon: Icons.receipt_long_outlined,
              title: 'لا توجد سجلات صيانة بعد',
              message: 'ستظهر هنا عمليات الصيانة والإصلاح المسجّلة لهذه '
                  'المركبة مع التاريخ وقراءة العداد.',
            ),
          )
        else ...[
          for (final record in visible) _HistoryTile(record: record),
          if (records.length > _historyPreview)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () =>
                    setState(() => _showAllHistory = !_showAllHistory),
                child: Text(_showAllHistory
                    ? 'عرض أقل'
                    : 'عرض الكل (${records.length})'),
              ),
            ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------------
  // الإجراءات
  // ------------------------------------------------------------------

  Future<void> _openItemDialog([MaintenancePlanItem? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PlanItemDialog(controller: _c, existing: existing),
    );
    if (saved == true) {
      _snack(existing == null ? 'أُضيف البند إلى الخطة.' : 'حُدِّث البند.');
    }
  }

  Future<void> _openServicedDialog(MaintenancePlanItem item) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _MarkServicedDialog(controller: _c, item: item),
    );
    if (saved == true) {
      _snack(_c.logsToHistory
          ? 'سُجّلت الصيانة وأُضيفت إلى سجل الصيانة.'
          : 'سُجّلت الصيانة في الخطة.');
    }
  }

  Future<void> _openOdometerDialog() async {
    // القراءة من السيارة متاحة فقط داخل التطبيق (AppScope)؛ الشاشة تعمل
    // بدونها أيضاً (إدخال يدوي فقط).
    final app = AppScope.maybeOf(context);
    final result = await showDialog<(double, OdometerSource)>(
      context: context,
      builder: (_) => _OdometerDialog(
        current: _c.currentOdometer,
        onReadFromVehicle: app == null
            ? null
            : () async {
                final km = await app.readOdometerFromVehicle();
                return (
                  km: km,
                  error: km == null
                      ? vehicleReadFailureMessage(
                          app.lastVehicleReadError, VehicleReadTarget.odometer)
                      : null,
                );
              },
      ),
    );
    if (result == null || !mounted) return;
    final (km, picked) = result;
    var note = picked == OdometerSource.ecu ? 'PID 01A6' : '';
    final current = _c.currentOdometer;
    var source = picked;
    if (const OdometerConflictResolver()
        .needsDownwardConfirmation(current?.km, km)) {
      // أي نقص يحتاج سبباً: الخادم يعتمد القراءة الأقل فقط إن كانت يدوية
      // ومعها سبب، فقراءة السيارة الأقل تُحفظ كتصحيح يدوي بسببه.
      final reason = await showDialog<String>(
        context: context,
        builder: (_) => _OdometerDecreaseDialog(
          current: current!.km,
          next: km,
          fromVehicle: picked == OdometerSource.ecu,
        ),
      );
      if (reason == null || reason.trim().isEmpty) return;
      source = OdometerSource.manual;
      note = reason.trim();
    }
    final ok = await _c.recordOdometer(OdometerReading(
      km: km,
      source: source,
      recordedAt: _c.now().toUtc(),
      note: note,
    ));
    if (ok) {
      _snack(source == OdometerSource.ecu
          ? 'حُفظت قراءة العداد كما أبلغ بها كمبيوتر السيارة.'
          : 'حُفظت قراءة العداد كإدخال يدوي.');
    }
  }

  Future<void> _confirmRemove(MaintenancePlanItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف البند من الخطة؟'),
        content: Text(
          'سيُحذف «${item.title}» من خطة الصيانة. لن يُحذف أي سجل من '
          'سجل الصيانة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final ok = await _c.removeItem(item.id);
    if (ok) _snack('حُذف البند من الخطة.');
  }

  Future<void> _confirmDefaults() async {
    final existing = _c.items.map((item) => item.category).toSet();
    final pending = MaintenanceCategory.defaultSet
        .where((category) => !existing.contains(category))
        .toList(growable: false);
    if (pending.isEmpty) {
      _snack('كل البنود الافتراضية موجودة في الخطة بالفعل.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final palette = Palette.of(context);
        return AlertDialog(
          title: const Text('إضافة البنود الافتراضية العامة؟'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  kGenericIntervalsDisclaimer,
                  style: TextStyle(
                    color: AppColors.warning,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'سيُضاف ${_itemsPhrase(pending.length)} دون عداد أو تاريخ '
                  'آخر صيانة، وستظهر بحالة «بيانات غير كافية» حتى تسجّل '
                  'آخر صيانة لكل بند.',
                  style: TextStyle(height: 1.5, color: palette.text),
                ),
                const SizedBox(height: 10),
                for (final category in pending)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '• ${category.label}: ${_intervalPhrase(
                        category.suggestedIntervalKm,
                        category.suggestedIntervalMonths,
                      )}',
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: palette.textMuted),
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
              onPressed: () => Navigator.pop(context, true),
              child: const Text('إضافة وتعديلها لاحقاً'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    final added = await _c.addSuggestedDefaults();
    if (added > 0) {
      _snack('أُضيف ${_itemsPhrase(added)} — عدّل الفترات حسب جدول الشركة '
          'المصنّعة.');
    }
  }

}

// ============================================================
// أدوات تنسيق
// ============================================================

String _formatDay(DateTime date) => DateFormat('yyyy/MM/dd', 'ar').format(date);

/// تاريخ تقويمي محفوظ كمنتصف ليل UTC يُعرض بحقوله كما هي.
String _formatCalendarDay(DateTime date) =>
    _formatDay(maintenanceCalendarDate(date));

/// لحظة زمنية فعلية تُعرض بالتوقيت المحلي.
String _formatInstantDay(DateTime instant) => _formatDay(instant.toLocal());

String _daysPhrase(int n) {
  if (n == 1) return 'يوم واحد';
  if (n == 2) return 'يومان';
  if (n >= 3 && n <= 10) return '$n أيام';
  return '$n يوماً';
}

String _monthsEvery(int n) {
  if (n == 1) return 'كل شهر';
  if (n == 2) return 'كل شهرين';
  if (n >= 3 && n <= 10) return 'كل $n أشهر';
  return 'كل $n شهراً';
}

String _itemsPhrase(int n) {
  if (n == 1) return 'بند واحد';
  if (n == 2) return 'بندان';
  if (n >= 3 && n <= 10) return '$n بنود';
  return '$n بنداً';
}

String _operationsPhrase(int n) {
  if (n == 1) return 'عملية واحدة';
  if (n == 2) return 'عمليتان';
  if (n >= 3 && n <= 10) return '$n عمليات';
  return '$n عملية';
}

String _intervalPhrase(double? km, int? months) {
  final parts = <String>[
    if (km != null) 'كل ${formatMaintenanceKm(km)} كم',
    if (months != null) _monthsEvery(months),
  ];
  return parts.isEmpty ? 'بدون فترة محددة' : parts.join(' أو ');
}

String? _remainingKmText(MaintenanceDueStatus status) {
  final remaining = status.remainingKm;
  if (remaining == null) return null;
  if (remaining > 0) return 'متبقٍ ${formatMaintenanceKm(remaining)} كم';
  if (remaining.round() == 0) return 'مستحق عند العداد الحالي';
  return 'متأخر ${formatMaintenanceKm(-remaining)} كم';
}

String? _remainingDaysText(MaintenanceDueStatus status) {
  final days = status.remainingDays;
  if (days == null) return null;
  if (days > 0) return 'متبقٍ ${_daysPhrase(days)}';
  if (days == 0) return 'مستحق اليوم';
  return 'متأخر ${_daysPhrase(-days)}';
}

String _lastServiceText(MaintenancePlanItem item) {
  final km = item.lastServiceKm;
  final at = item.lastServiceAt;
  if (km == null && at == null) return 'آخر صيانة: غير مسجّلة';
  final parts = <String>[
    if (km != null)
      '${formatMaintenanceKm(km)} كم'
          '${item.lastServiceOdometerSource != null ? ' (${item.lastServiceOdometerSource!.label})' : ''}',
    if (at != null) _formatCalendarDay(at),
  ];
  return 'آخر صيانة: ${parts.join(' • ')}';
}

// ---- واجهة عامة لملخص الرئيسية (MaintenanceOverviewPage) ----
// تفوّض إلى دوال هذه الشاشة نفسها: نفس الألوان والأيقونات والنصوص دون تكرار.

/// لون حالة الاستحقاق كما في مركز الصيانة.
Color maintenanceStateColor(MaintenanceDueState state, Palette palette) =>
    _stateColor(state, palette);

/// أيقونة حالة الاستحقاق كما في مركز الصيانة.
IconData maintenanceStateIcon(MaintenanceDueState state) => _stateIcon(state);

/// أيقونة فئة البند كما في مركز الصيانة.
IconData maintenanceCategoryIcon(MaintenanceCategory category) =>
    _categoryIcon(category);

/// المتبقي/المتأخر حسب الأساس الذي حدّد الحالة (مسافة أو زمن)، أو null إن
/// لم يُحسب بموثوقية. [english] للواجهة الإنجليزية في الرئيسية.
String? maintenanceRemainingText(MaintenanceDueStatus status,
    {bool english = false}) {
  final byTime = status.basis == MaintenanceDueBasis.time;
  if (!english) {
    return byTime
        ? _remainingDaysText(status) ?? _remainingKmText(status)
        : _remainingKmText(status) ?? _remainingDaysText(status);
  }
  String? km() {
    final remaining = status.remainingKm;
    if (remaining == null) return null;
    if (remaining.round() == 0) return 'Due at current odometer';
    final text = '${formatMaintenanceKm(remaining.abs())} km';
    return remaining > 0 ? '$text left' : '$text overdue';
  }

  String? days() {
    final d = status.remainingDays;
    if (d == null) return null;
    if (d == 0) return 'Due today';
    final text = '${d.abs()} ${d.abs() == 1 ? 'day' : 'days'}';
    return d > 0 ? '$text left' : '$text overdue';
  }

  return byTime ? days() ?? km() : km() ?? days();
}

Color _stateColor(MaintenanceDueState state, Palette palette) {
  switch (state) {
    case MaintenanceDueState.overdue:
    case MaintenanceDueState.dueNow:
      return AppColors.error;
    case MaintenanceDueState.upcoming:
      return AppColors.warning;
    case MaintenanceDueState.ok:
      return palette.isDark ? AppColors.oliveLight : AppColors.success;
    case MaintenanceDueState.unknown:
      return palette.textMuted;
  }
}

IconData _stateIcon(MaintenanceDueState state) {
  switch (state) {
    case MaintenanceDueState.overdue:
      return Icons.error_rounded;
    case MaintenanceDueState.dueNow:
      return Icons.warning_rounded;
    case MaintenanceDueState.upcoming:
      return Icons.schedule_rounded;
    case MaintenanceDueState.ok:
      return Icons.check_circle_rounded;
    case MaintenanceDueState.unknown:
      return Icons.help_outline_rounded;
  }
}

IconData _categoryIcon(MaintenanceCategory category) {
  switch (category) {
    case MaintenanceCategory.engineOil:
      return Icons.oil_barrel_outlined;
    case MaintenanceCategory.oilFilter:
    case MaintenanceCategory.fuelFilter:
      return Icons.filter_alt_outlined;
    case MaintenanceCategory.airFilter:
      return Icons.air_rounded;
    case MaintenanceCategory.cabinAirFilter:
      return Icons.ac_unit_rounded;
    case MaintenanceCategory.transmissionFluid:
      return Icons.settings_outlined;
    case MaintenanceCategory.sparkPlugs:
      return Icons.bolt_rounded;
    case MaintenanceCategory.coolant:
      return Icons.thermostat_rounded;
    case MaintenanceCategory.brakeFluid:
      return Icons.water_drop_outlined;
    case MaintenanceCategory.brakeService:
      return Icons.album_outlined;
    case MaintenanceCategory.battery:
      return Icons.battery_charging_full_rounded;
    case MaintenanceCategory.tireReplacement:
      return Icons.tire_repair_rounded;
    case MaintenanceCategory.tireRotation:
      return Icons.autorenew_rounded;
    case MaintenanceCategory.belts:
      return Icons.linear_scale_rounded;
    case MaintenanceCategory.custom:
      return Icons.build_outlined;
  }
}

/// يقبل الأرقام العربية-الهندية والفواصل العربية.
/// يُبقي الاسم المحلي المستخدم في هذه الشاشة؛ التنفيذ مشترك في
/// [parseLocalizedNumber] (models/odometer.dart) ليستعمله نموذج إضافة المركبة.
double? _parseNumber(String input) => parseLocalizedNumber(input);

String _numberText(num? value) {
  if (value == null) return '';
  return value == value.roundToDouble()
      ? value.round().toString()
      : value.toString();
}

// ============================================================
// مكوّنات العرض
// ============================================================

/// شريط ملخص حالة الخطة: عدد البنود في كل حالة، بأيقونة ونص لكل حالة.
class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({
    required this.overdue,
    required this.dueNow,
    required this.upcoming,
    required this.ok,
  });

  final int overdue;
  final int dueNow;
  final int upcoming;
  final int ok;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    Widget cell(String label, int count, StatusTone tone) {
      final color = count == 0 ? palette.textMuted : tone.color(palette);
      return Semantics(
        label: '$label: $count',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(
              vertical: AppSpace.sm + 2, horizontal: AppSpace.sm),
          decoration: BoxDecoration(
            color: palette.tint(color, 0.07),
            borderRadius: AppRadius.mdAll,
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Column(
            children: [
              Icon(tone.icon, size: 18, color: color),
              const SizedBox(height: AppSpace.xs),
              AnimatedNumber(
                value: count,
                format: (v) => '${v.round()}',
                style: TextStyle(
                    fontSize: AppFontSize.headline,
                    fontWeight: FontWeight.w900,
                    color: count == 0 ? palette.textMuted : palette.text),
              ),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted)),
            ],
          ),
        ),
      );
    }

    return AdaptiveTileGrid(
      minTileWidth: 74,
      maxColumns: 4,
      spacing: AppSpace.sm,
      children: [
        cell('متأخر', overdue, StatusTone.critical),
        cell('مستحق الآن', dueNow, StatusTone.warning),
        cell('قريب', upcoming, StatusTone.maintenance),
        cell('ضمن الموعد', ok, StatusTone.healthy),
      ],
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: palette.border),
      ),
      child: child,
    );
  }
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.message, this.onDismiss});

  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          const Icon(Icons.speed_rounded, color: AppColors.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.warning,
                fontSize: AppFontSize.bodySmall,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'إخفاء',
              icon: const Icon(Icons.close_rounded,
                  size: 16, color: AppColors.warning),
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: AppFontSize.micro,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final effective = color ?? palette.textMuted;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: effective),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  height: 1.45,
                  color: effective),
            ),
          ),
        ],
      ),
    );
  }
}

class _OdometerCard extends StatelessWidget {
  const _OdometerCard({required this.controller, required this.onManualUpdate});

  final MaintenanceCenterController controller;
  final VoidCallback onManualUpdate;

  Color _sourceColor(OdometerSource source, Palette palette) {
    switch (source) {
      case OdometerSource.ecu:
        return palette.isDark ? AppColors.oliveLight : AppColors.success;
      case OdometerSource.manual:
        return palette.onPrimary;
      case OdometerSource.estimated:
        return AppColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final reading = controller.currentOdometer;
    final average = controller.averageDailyKm;

    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.onPrimary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(Icons.speed_rounded, color: palette.onPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'عداد المسافة',
                      style: TextStyle(
                          fontSize: AppFontSize.caption,
                          color: palette.textMuted),
                    ),
                    Text(
                      reading == null
                          ? '—'
                          : '${formatMaintenanceKm(reading.km)} كم',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppFontSize.display,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: onManualUpdate,
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('تحديث يدوي'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (reading == null)
            Text(
              'لا توجد قراءة عداد مسجّلة بعد. تُسجَّل من وحدة التحكم (ECU) '
              'إن دعمتها المركبة، أو أدخلها يدوياً.',
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  height: 1.45,
                  color: palette.textMuted),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _Pill(
                  label: reading.source.label,
                  color: _sourceColor(reading.source, palette),
                  icon: reading.source == OdometerSource.ecu
                      ? Icons.memory_rounded
                      : reading.source == OdometerSource.manual
                          ? Icons.edit_note_rounded
                          : Icons.calculate_outlined,
                ),
                _Pill(
                  label: formatRecordTime(reading.recordedAt.toLocal()),
                  color: palette.textMuted,
                  icon: Icons.event_outlined,
                ),
              ],
            ),
            if (reading.isEstimated)
              const _InfoLine(
                icon: Icons.info_outline_rounded,
                text: 'قيمة تقديرية من التطبيق وليست قراءة مباشرة من العداد.',
                color: AppColors.warning,
              ),
          ],
          _OdometerSyncRow(vehicleId: controller.vehicleId),
          const SizedBox(height: 6),
          _InfoLine(
            icon: Icons.timeline_rounded,
            text: average == null
                ? 'متوسط القيادة اليومي: بيانات غير كافية (يلزم قراءتان '
                    'فعليتان يفصل بينهما 7 أيام على الأقل).'
                : 'متوسط القيادة اليومي: '
                    '${average.toStringAsFixed(average < 10 ? 1 : 0)} كم/يوم '
                    '(من قراءات العداد الفعلية المسجّلة).',
          ),
        ],
      ),
    );
  }
}

/// حالة مزامنة العداد وسجل تحديثاته، ومسافة الرحلات المنتظرة أول قراءة.
class _OdometerSyncRow extends StatelessWidget {
  const _OdometerSyncRow({required this.vehicleId});

  final String? vehicleId;

  @override
  Widget build(BuildContext context) {
    // الشاشة تعمل أيضاً خارج شجرة التطبيق (بلا AppScope).
    final app = AppScope.maybeOf(context);
    final id = vehicleId;
    if (app == null || id == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: app.odometerSync,
      builder: (context, _) {
        final pending = app.odometerSync.pendingTripKm(id);
        final added = app.odometerSync.accumulatedKm(id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pending >= 0.1)
              _InfoLine(
                icon: Icons.route_rounded,
                text: 'سجّلنا ${pending.toStringAsFixed(1)} كم من رحلاتك. '
                    'أدخل قراءة العداد الحالية لتُحسب الرحلات القادمة '
                    'تلقائياً.',
              ),
            if (added >= 0.1)
              _InfoLine(
                icon: Icons.route_rounded,
                text: 'تشمل ${added.toStringAsFixed(1)} كم من رحلات سُجّلت '
                    'بعد آخر قراءة مؤكدة.',
              ),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OdometerSyncStatusIndicator(vehicleId: id),
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('odometer-history'),
                  onPressed: () => showOdometerUpdateHistory(context, id),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: const Text('سجل التحديثات'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _DueRow extends StatelessWidget {
  const _DueRow({required this.status, required this.onServiced});

  final MaintenanceDueStatus status;
  final VoidCallback onServiced;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = _stateColor(status.state, palette);
    final details = <String>[
      status.state.label,
      if (_remainingKmText(status) != null) _remainingKmText(status)!,
      if (_remainingDaysText(status) != null) _remainingDaysText(status)!,
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          Icon(_stateIcon(status.state), color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.item.title,
                  style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  details.join(' • '),
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: color, height: 1.4),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onServiced, child: const Text('تسجيل')),
        ],
      ),
    );
  }
}

class _PlanItemCard extends StatelessWidget {
  const _PlanItemCard({
    required this.item,
    required this.status,
    required this.onServiced,
    required this.onEdit,
    required this.onToggle,
    required this.onRemove,
    this.onAsk,
  });

  final MaintenancePlanItem item;

  /// سؤال المساعد الذكي عن هذا البند (اختياري).
  final VoidCallback? onAsk;

  /// null للبنود المعطّلة.
  final MaintenanceDueStatus? status;
  final VoidCallback? onServiced;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final current = status;
    final disabled = !item.enabled || current == null;
    final state = current?.state ?? MaintenanceDueState.unknown;
    final color = disabled ? palette.textMuted : _stateColor(state, palette);
    final attention = !disabled && state.needsAttention;

    String? kmLine;
    String? dateLine;
    if (current != null) {
      final nextKm = current.nextDueKm;
      if (nextKm != null) {
        final remaining = _remainingKmText(current);
        kmLine = 'بالمسافة: الاستحقاق عند ${formatMaintenanceKm(nextKm)} كم'
            '${remaining == null ? '' : ' — $remaining'}';
      }
      final nextDate = current.nextDueDate;
      if (nextDate != null) {
        final remaining = _remainingDaysText(current);
        dateLine = 'بالزمن: الاستحقاق في ${_formatCalendarDay(nextDate)}'
            '${remaining == null ? '' : ' — $remaining'}';
      }
    }

    return Opacity(
      opacity: disabled ? 0.7 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 10),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(
            color: attention ? color.withValues(alpha: 0.40) : palette.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(_categoryIcon(item.category),
                      color: color, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          fontSize: AppFontSize.body,
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                        ),
                      ),
                      Text(
                        _intervalPhrase(item.intervalKm, item.intervalMonths),
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _Pill(
                  label: disabled ? 'معطّل' : state.label,
                  color: color,
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات البند',
                  onSelected: (value) {
                    switch (value) {
                      case 'serviced':
                        onServiced?.call();
                      case 'edit':
                        onEdit();
                      case 'toggle':
                        onToggle();
                      case 'remove':
                        onRemove();
                      case 'ask':
                        onAsk?.call();
                    }
                  },
                  itemBuilder: (context) => [
                    if (onAsk != null)
                      const PopupMenuItem(
                        value: 'ask',
                        child: Text('اسأل المساعد عن أهميته'),
                      ),
                    if (!disabled && onServiced != null)
                      const PopupMenuItem(
                        value: 'serviced',
                        child: Text('تسجيل صيانة'),
                      ),
                    const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                    PopupMenuItem(
                      value: 'toggle',
                      child:
                          Text(disabled ? 'تفعيل المتابعة' : 'إيقاف المتابعة'),
                    ),
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('حذف من الخطة'),
                    ),
                  ],
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!disabled && current.progress != null) ...[
                    const SizedBox(height: 10),
                    // يمتلئ حتى النسبة الفعلية؛ المتأخر يبقى ممتلئاً بلون
                    // الخطر ويُذكر تجاوزه نصاً في السطر أدناه.
                    AnimatedProgressBar(
                      value: current.progress!.clamp(0, 1).toDouble(),
                      color: color,
                      trackColor: color.withValues(alpha: 0.14),
                      semanticsLabel: 'نسبة استهلاك الفترة',
                    ),
                  ],
                  const SizedBox(height: 4),
                  _InfoLine(
                    icon: Icons.history_toggle_off_rounded,
                    text: _lastServiceText(item),
                  ),
                  if (disabled)
                    const _InfoLine(
                      icon: Icons.pause_circle_outline_rounded,
                      text: 'المتابعة متوقفة — لا يُحسب الاستحقاق ولا تصل '
                          'تنبيهات لهذا البند.',
                    )
                  else ...[
                    if (kmLine != null)
                      _InfoLine(
                        icon: Icons.route_outlined,
                        text: kmLine,
                        color: current.basis == MaintenanceDueBasis.distance
                            ? palette.text
                            : null,
                      ),
                    if (dateLine != null)
                      _InfoLine(
                        icon: Icons.event_outlined,
                        text: dateLine,
                        color: current.basis == MaintenanceDueBasis.time
                            ? palette.text
                            : null,
                      ),
                    if (current.estimatedDueDate != null)
                      _InfoLine(
                        icon: Icons.insights_outlined,
                        text: 'تاريخ تقديري حسب متوسط قيادتك الفعلي: '
                            '${_formatCalendarDay(current.estimatedDueDate!)}',
                      ),
                    if (current.remainingKm != null &&
                        current.remainingDays != null &&
                        current.basis != null)
                      _InfoLine(
                        icon: Icons.compare_arrows_rounded,
                        text: 'الحالة محسوبة بالأقرب للاستحقاق: '
                            '${current.basis == MaintenanceDueBasis.distance ? 'المسافة' : 'الزمن'}.',
                      ),
                    for (final reason in current.reasons)
                      _InfoLine(
                        icon: Icons.info_outline_rounded,
                        text: reason,
                        color: state == MaintenanceDueState.unknown
                            ? AppColors.warning
                            : null,
                      ),
                  ],
                  if (item.notes.trim().isNotEmpty)
                    _InfoLine(
                      icon: Icons.sticky_note_2_outlined,
                      text: item.notes.trim(),
                    ),
                ],
              ),
            ),
            if (!disabled && onServiced != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: onServiced,
                  icon: const Icon(Icons.task_alt_rounded, size: 18),
                  label: const Text('تسجيل صيانة'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.record});

  final MaintenanceRecord record;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final km = record.odometerKm;
    final meta = <String>[
      record.type.label,
      _formatInstantDay(record.performedAt),
      if (km != null && km.isFinite && km >= 0) '${formatMaintenanceKm(km)} كم',
    ];
    final details = [record.description.trim(), record.notes.trim()]
        .where((text) => text.isNotEmpty)
        .join('\n');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.build_circle_outlined, size: 20, color: palette.onPrimary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.title.trim().isEmpty ? 'سجل صيانة' : record.title,
                  style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta.join(' • '),
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    details,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.micro,
                      height: 1.45,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// الحوارات
// ============================================================

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onPick,
    this.onClear,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Row(
      children: [
        Icon(Icons.event_outlined, size: 18, color: palette.textMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$label: ${value == null ? 'غير محدد' : _formatCalendarDay(value!)}',
            style:
                TextStyle(fontSize: AppFontSize.bodySmall, color: palette.text),
          ),
        ),
        TextButton(onPressed: onPick, child: const Text('اختيار')),
        if (value != null && onClear != null)
          IconButton(
            tooltip: 'مسح التاريخ',
            visualDensity: VisualDensity.compact,
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
      ],
    );
  }
}

Future<DateTime?> _pickCalendarDate(
  BuildContext context, {
  required DateTime today,
  DateTime? initial,
}) async {
  final lastDate = DateTime(today.year, today.month, today.day);
  final start = initial == null
      ? lastDate
      : DateTime(initial.year, initial.month, initial.day);
  final picked = await showDatePicker(
    context: context,
    initialDate: start.isAfter(lastDate) ? lastDate : start,
    firstDate: DateTime(1980),
    lastDate: lastDate,
    helpText: 'تاريخ الصيانة',
  );
  return picked == null ? null : maintenanceCalendarDate(picked);
}

class _PlanItemDialog extends StatefulWidget {
  const _PlanItemDialog({required this.controller, this.existing});

  final MaintenanceCenterController controller;
  final MaintenancePlanItem? existing;

  @override
  State<_PlanItemDialog> createState() => _PlanItemDialogState();
}

class _PlanItemDialogState extends State<_PlanItemDialog> {
  late MaintenanceCategory _category;
  late final TextEditingController _title;
  late final TextEditingController _intervalKm;
  late final TextEditingController _intervalMonths;
  late final TextEditingController _lastKm;
  late final TextEditingController _notes;
  DateTime? _lastAt;
  late bool _enabled;
  String? _error;
  bool _saving = false;

  MaintenancePlanItem? get _existing => widget.existing;

  /// تُحسب مرة واحدة عند الفتح: بعد الحفظ تتغير بنود المتحكم بينما
  /// الحوار ما زال يُعاد بناؤه أثناء الإغلاق، ويجب أن تبقى الفئة المختارة
  /// ضمن القائمة.
  late final List<MaintenanceCategory> _availableCategories;

  @override
  void initState() {
    super.initState();
    final existing = _existing;
    final used = widget.controller.items
        .where((item) => item.id != existing?.id)
        .map((item) => item.category)
        .toSet();
    _availableCategories = MaintenanceCategory.values
        .where((category) =>
            category == MaintenanceCategory.custom || !used.contains(category))
        .toList(growable: false);
    _category = existing?.category ?? _availableCategories.first;
    _title = TextEditingController(text: existing?.customTitle ?? '');
    _intervalKm = TextEditingController(
      text: _numberText(existing == null
          ? _category.suggestedIntervalKm
          : existing.intervalKm),
    );
    _intervalMonths = TextEditingController(
      text: _numberText(existing == null
          ? _category.suggestedIntervalMonths
          : existing.intervalMonths),
    );
    _lastKm = TextEditingController(text: _numberText(existing?.lastServiceKm));
    _notes = TextEditingController(text: existing?.notes ?? '');
    _lastAt = existing?.lastServiceAt;
    _enabled = existing?.enabled ?? true;
  }

  @override
  void dispose() {
    _title.dispose();
    _intervalKm.dispose();
    _intervalMonths.dispose();
    _lastKm.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _onCategoryChanged(MaintenanceCategory? value) {
    if (value == null || value == _category) return;
    final previous = _category;
    setState(() {
      _category = value;
      // نستبدل القيم المقترحة فقط إن لم يعدّلها المستخدم.
      if (_existing == null) {
        if (_intervalKm.text.trim().isEmpty ||
            _intervalKm.text.trim() ==
                _numberText(previous.suggestedIntervalKm)) {
          _intervalKm.text = _numberText(value.suggestedIntervalKm);
        }
        if (_intervalMonths.text.trim().isEmpty ||
            _intervalMonths.text.trim() ==
                _numberText(previous.suggestedIntervalMonths)) {
          _intervalMonths.text = _numberText(value.suggestedIntervalMonths);
        }
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await _pickCalendarDate(
      context,
      today: widget.controller.now(),
      initial: _lastAt,
    );
    if (picked != null && mounted) setState(() => _lastAt = picked);
  }

  Future<void> _save() async {
    String? parseError;
    double? optionalDouble(TextEditingController field, String label) {
      final text = field.text.trim();
      if (text.isEmpty) return null;
      final value = _parseNumber(text);
      if (value == null) parseError ??= 'قيمة غير صالحة في «$label».';
      return value;
    }

    final intervalKm = optionalDouble(_intervalKm, 'الفترة بالكيلومتر');
    final monthsRaw = optionalDouble(_intervalMonths, 'الفترة بالأشهر');
    final lastKm = optionalDouble(_lastKm, 'عداد آخر صيانة');
    if (monthsRaw != null && monthsRaw != monthsRaw.roundToDouble()) {
      parseError ??= 'الفترة بالأشهر يجب أن تكون عدداً صحيحاً.';
    }
    if (parseError != null) {
      setState(() => _error = parseError);
      return;
    }

    final existing = _existing;
    final keepSource =
        existing != null && existing.lastServiceKm == lastKm && lastKm != null;
    final item = MaintenancePlanItem(
      id: existing?.id ?? '',
      vehicleId: widget.controller.vehicleId ?? '',
      category: _category,
      customTitle:
          _category == MaintenanceCategory.custom ? _title.text.trim() : '',
      intervalKm: intervalKm,
      intervalMonths: monthsRaw?.round(),
      lastServiceKm: lastKm,
      lastServiceAt: _lastAt,
      lastServiceOdometerSource: keepSource
          ? existing.lastServiceOdometerSource
          : (lastKm == null ? null : OdometerSource.manual),
      notes: _notes.text.trim(),
      enabled: _enabled,
    );

    final invalid =
        widget.controller.validateItem(item, editingId: existing?.id);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = existing == null
        ? await widget.controller.addItem(item)
        : await widget.controller.updateItem(item);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = widget.controller.error ?? 'تعذّر حفظ البند.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final categories = _availableCategories;
    final suggestion = _category == MaintenanceCategory.custom
        ? null
        : _intervalPhrase(
            _category.suggestedIntervalKm,
            _category.suggestedIntervalMonths,
          );
    final hint = TextStyle(
        fontSize: AppFontSize.micro, height: 1.45, color: palette.textMuted);

    return AlertDialog(
      title: Text(_existing == null ? 'إضافة بند صيانة' : 'تعديل بند الصيانة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<MaintenanceCategory>(
              initialValue: _category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'البند'),
              items: [
                for (final category in categories)
                  DropdownMenuItem(
                    value: category,
                    child: Text(category.label,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _saving ? null : _onCategoryChanged,
            ),
            if (_category == MaintenanceCategory.custom) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'عنوان البند (إلزامي)',
                  hintText: 'مثال: تنظيف حساس MAF',
                ),
              ),
            ],
            if (suggestion != null) ...[
              const SizedBox(height: 8),
              Text(
                'المقترح العام: $suggestion — ليس جدول الشركة المصنّعة؛ '
                'عدّله حسب دليل مركبتك.',
                style: hint.copyWith(color: AppColors.warning),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _intervalKm,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'الفترة بالكيلومتر',
                suffixText: 'كم',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _intervalMonths,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'الفترة بالأشهر',
                suffixText: 'شهر',
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'اترك أحد الحقلين فارغاً إن لم ينطبق. عند تحديد الاثنين يُعتمد '
              'الأقرب للاستحقاق.',
              style: hint,
            ),
            const SizedBox(height: 14),
            Text(
              'آخر صيانة (اختياري — بدونها تظهر الحالة «بيانات غير كافية»)',
              style: TextStyle(
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _lastKm,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'عداد آخر صيانة',
                suffixText: 'كم',
              ),
            ),
            const SizedBox(height: 6),
            _DateField(
              label: 'تاريخ آخر صيانة',
              value: _lastAt,
              onPick: _saving ? () {} : _pickDate,
              onClear: _saving ? null : () => setState(() => _lastAt = null),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'ملاحظات (اختياري)',
                hintText: 'مثال: زيت 5W-30 حسب دليل المالك',
              ),
            ),
            if (_existing != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _enabled,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _enabled = value),
                title: const Text('متابعة هذا البند'),
                subtitle: const Text('عند الإيقاف لا يُحسب الاستحقاق ولا '
                    'تصل تنبيهات.'),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ'),
        ),
      ],
    );
  }
}

class _MarkServicedDialog extends StatefulWidget {
  const _MarkServicedDialog({required this.controller, required this.item});

  final MaintenanceCenterController controller;
  final MaintenancePlanItem item;

  @override
  State<_MarkServicedDialog> createState() => _MarkServicedDialogState();
}

class _MarkServicedDialogState extends State<_MarkServicedDialog> {
  late final TextEditingController _km;
  late final TextEditingController _notes;
  late DateTime _date;
  OdometerReading? _prefill;
  String? _prefillText;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _prefill = widget.controller.currentOdometer;
    _prefillText = _prefill?.km.round().toString();
    _km = TextEditingController(text: _prefillText ?? '');
    _notes = TextEditingController();
    _date = maintenanceCalendarDate(widget.controller.now());
  }

  @override
  void dispose() {
    _km.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await _pickCalendarDate(
      context,
      today: widget.controller.now(),
      initial: _date,
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final text = _km.text.trim();
    double? km;
    OdometerSource? source;
    final prefill = _prefill;
    if (text.isNotEmpty) {
      if (prefill != null && text == _prefillText) {
        // القيمة المعبّأة لم تُعدَّل: نستخدم القراءة الفعلية ومصدرها.
        km = prefill.km;
        source = prefill.source;
      } else {
        km = _parseNumber(text);
        source = OdometerSource.manual;
        if (km == null || km < 0) {
          setState(() => _error = 'أدخل قراءة عداد صحيحة غير سالبة.');
          return;
        }
      }
    }

    final now = widget.controller.now();
    final today = maintenanceCalendarDate(now);
    final at = _date == today ? now : _date;

    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await widget.controller.markServiced(
      widget.item.id,
      km: km,
      at: at,
      notes: _notes.text.trim(),
      kmSource: source,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = widget.controller.error ?? 'تعذّر تسجيل الصيانة.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final prefill = _prefill;
    final hint = TextStyle(
        fontSize: AppFontSize.micro, height: 1.45, color: palette.textMuted);
    return AlertDialog(
      title: Text('تسجيل صيانة: ${widget.item.title}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _km,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'قراءة العداد عند الصيانة',
                suffixText: 'كم',
                helperText: prefill == null
                    ? 'اختياري — بدونها لا يُحسب الاستحقاق بالمسافة.'
                    : 'مُعبّأة من آخر قراءة (${prefill.source.label}) — '
                        'عدّلها إن اختلفت.',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 8),
            _DateField(
              label: 'تاريخ الصيانة',
              value: _date,
              onPick: _saving ? () {} : _pickDate,
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'ملاحظات (اختياري)',
                hintText: 'مثال: الورشة، نوع الزيت، رقم القطعة',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.controller.logsToHistory
                  ? 'سيُحدَّث موعد البند التالي، وتُضاف العملية إلى سجل '
                      'الصيانة.'
                  : 'سيُحدَّث موعد البند التالي في الخطة.',
              style: hint,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'جارٍ الحفظ...' : 'تسجيل'),
        ),
      ],
    );
  }
}

/// تأكيد إنقاص العداد مع سببه (إلزامي). يعيد السبب، أو null عند الإلغاء.
class _OdometerDecreaseDialog extends StatefulWidget {
  const _OdometerDecreaseDialog({
    required this.current,
    required this.next,
    this.fromVehicle = false,
  });

  final double current;
  final double next;

  /// القراءة من السيارة: تُحفظ كتصحيح يدوي حتى يعتمدها الخادم.
  final bool fromVehicle;

  @override
  State<_OdometerDecreaseDialog> createState() =>
      _OdometerDecreaseDialogState();
}

class _OdometerDecreaseDialogState extends State<_OdometerDecreaseDialog> {
  static const String _other = 'سبب آخر';
  static const List<String> _reasons = <String>[
    'القراءة السابقة غير صحيحة',
    'استبدال لوحة العدادات',
    _other,
  ];
  String? _reason;
  final TextEditingController _otherText = TextEditingController();

  @override
  void dispose() {
    _otherText.dispose();
    super.dispose();
  }

  String? get _result {
    final reason = _reason;
    if (reason == null) return null;
    if (reason != _other) return reason;
    final text = _otherText.text.trim();
    return text.isEmpty ? null : text;
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final result = _result;
    return AlertDialog(
      title: const Text('إنقاص قراءة العداد؟'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'القراءة الجديدة ${formatMaintenanceKm(widget.next)} كم أقل '
              'من الحالية ${formatMaintenanceKm(widget.current)} كم. '
              'ستصبح هي المرجع، وتبقى السابقة في السجل.'
              '${widget.fromVehicle ? ' تُحفظ كتصحيح يدوي مع السبب.' : ''}',
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              'سبب التصحيح (مطلوب)',
              style: TextStyle(
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w700,
                color: palette.textMuted,
              ),
            ),
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (value) => setState(() => _reason = value),
              child: Column(
                children: [
                  for (final reason in _reasons)
                    RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      value: reason,
                      title: Text(reason),
                    ),
                ],
              ),
            ),
            if (_reason == _other)
              TextField(
                key: const ValueKey('odometer-decrease-other'),
                controller: _otherText,
                autofocus: true,
                maxLength: 200,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'اكتب السبب',
                  errorText: _otherText.text.trim().isEmpty
                      ? 'السبب مطلوب لتصحيح العداد إلى قيمة أقل.'
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const ValueKey('odometer-decrease-confirm'),
          onPressed: result == null
              ? null
              : () => Navigator.pop(context, result),
          child: const Text('تأكيد الإنقاص'),
        ),
      ],
    );
  }
}

class _OdometerDialog extends StatefulWidget {
  const _OdometerDialog({this.current, this.onReadFromVehicle});

  final OdometerReading? current;

  /// قراءة العداد من السيارة (PID 01A6)؛ null = غير متاحة هنا.
  final Future<({double? km, String? error})> Function()? onReadFromVehicle;

  @override
  State<_OdometerDialog> createState() => _OdometerDialogState();
}

class _OdometerDialogState extends State<_OdometerDialog> {
  final TextEditingController _km = TextEditingController();
  String? _error;

  /// النص كما عبّأته القراءة من السيارة؛ أي تعديل بعده يجعل المصدر يدوياً.
  String? _vehicleText;
  bool _reading = false;

  @override
  void dispose() {
    _km.dispose();
    super.dispose();
  }

  Future<void> _readFromVehicle() async {
    final read = widget.onReadFromVehicle;
    if (read == null || _reading) return;
    setState(() {
      _reading = true;
      _error = null;
    });
    final result = await read();
    if (!mounted) return;
    final km = result.km;
    setState(() {
      _reading = false;
      if (km != null) {
        _km.text = km.toStringAsFixed(km == km.roundToDouble() ? 0 : 1);
        _vehicleText = _km.text;
      } else {
        _error = result.error;
      }
    });
  }

  void _save() {
    final value = _parseNumber(_km.text);
    if (value == null || value < 0) {
      setState(() => _error = 'أدخل قراءة عداد صحيحة غير سالبة.');
      return;
    }
    if (value > kMaxOdometerKm) {
      setState(() => _error = 'القراءة أكبر من الحد المعقول — تحقّق منها.');
      return;
    }
    final source = _vehicleText != null && _km.text == _vehicleText
        ? OdometerSource.ecu
        : OdometerSource.manual;
    Navigator.pop(context, (value, source));
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final current = widget.current;
    return AlertDialog(
      title: Text(widget.onReadFromVehicle == null
          ? 'تحديث العداد يدوياً'
          : 'تحديث العداد'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _km,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'قراءة العداد الحالية',
                suffixText: 'كم',
                errorText: _error,
              ),
              onSubmitted: (_) => _save(),
            ),
            if (widget.onReadFromVehicle != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('odometer-read-from-vehicle'),
                onPressed: _reading ? null : _readFromVehicle,
                icon: _reading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.speed_rounded, size: 18),
                label: Text(_reading
                    ? 'جارٍ قراءة العداد...'
                    : 'قراءة العداد من السيارة'),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'أدخل القيمة كما تظهر على لوحة العدادات، أو اقرأها من السيارة '
              'إن كانت تدعم ذلك. تُحفظ بتاريخ اليوم مع مصدرها.',
              style: TextStyle(
                  fontSize: AppFontSize.micro,
                  height: 1.45,
                  color: palette.textMuted),
            ),
            if (current != null) ...[
              const SizedBox(height: 6),
              Text(
                'آخر قراءة: ${formatMaintenanceKm(current.km)} كم '
                '(${current.source.label}) • '
                '${_formatInstantDay(current.recordedAt)}',
                style: TextStyle(
                    fontSize: AppFontSize.micro,
                    height: 1.45,
                    color: palette.textMuted),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }
}
