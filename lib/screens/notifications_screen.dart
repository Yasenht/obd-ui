import 'dart:async';

import 'package:flutter/material.dart';

import '../models/monitoring.dart';
import '../models/vehicle_notification.dart';
import '../services/local_alert_rules.dart';
import '../services/notification_center.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';

/// لون موحّد لمستويات خطورة التنبيه.
Color notificationSeverityColor(
  NotificationSeverity severity,
  Palette palette,
) {
  switch (severity) {
    case NotificationSeverity.critical:
      return AppColors.error;
    case NotificationSeverity.high:
      return Color.lerp(AppColors.warning, AppColors.error, 0.55)!;
    case NotificationSeverity.medium:
      return AppColors.warning;
    case NotificationSeverity.low:
      return palette.onPrimary;
    case NotificationSeverity.info:
      return palette.textMuted;
  }
}

/// أيقونة موحّدة لكل نوع تنبيه.
IconData notificationTypeIcon(VehicleNotificationType type) {
  switch (type) {
    case VehicleNotificationType.newFault:
      return Icons.error_outline_rounded;
    case VehicleNotificationType.recurringFault:
      return Icons.repeat_rounded;
    case VehicleNotificationType.criticalFault:
      return Icons.report_rounded;
    case VehicleNotificationType.highCoolantTemp:
      return Icons.thermostat_rounded;
    case VehicleNotificationType.lowBatteryVoltage:
      return Icons.battery_alert_rounded;
    case VehicleNotificationType.highBatteryVoltage:
      return Icons.bolt_rounded;
    case VehicleNotificationType.chargingSystemSuspected:
      return Icons.electrical_services_rounded;
    case VehicleNotificationType.abnormalReading:
      return Icons.query_stats_rounded;
    case VehicleNotificationType.maintenanceUpcoming:
      return Icons.event_rounded;
    case VehicleNotificationType.maintenanceOverdue:
      return Icons.build_circle_rounded;
    case VehicleNotificationType.deviceDisconnected:
      return Icons.bluetooth_disabled_rounded;
    case VehicleNotificationType.vehicleCommunicationLost:
      return Icons.portable_wifi_off_rounded;
    case VehicleNotificationType.healthScoreDropped:
      return Icons.trending_down_rounded;
    case VehicleNotificationType.baselineDeviation:
      return Icons.stacked_line_chart_rounded;
    case VehicleNotificationType.lowFuel:
      return Icons.local_gas_station_rounded;
    case VehicleNotificationType.highOilTemp:
      return Icons.oil_barrel_rounded;
    case VehicleNotificationType.faultStatusChanged:
      return Icons.published_with_changes_rounded;
  }
}

IconData _originIcon(NotificationOrigin origin) =>
    origin == NotificationOrigin.local
        ? Icons.phone_android_rounded
        : Icons.cloud_outlined;

/// مركز التنبيهات داخل التطبيق.
///
/// النقر على تنبيه يعلّمه مقروءاً ثم يستدعي [onOpenLink] (إن وُجد رابط)
/// للانتقال مباشرة إلى المشكلة المرتبطة. السحب يحذف التنبيه.
///
/// يدعم التصفية حسب المركبة والخطورة والفئة والتاريخ؛ والتنبيهات الحرجة
/// النشطة تبقى ظاهرة أعلى القائمة حتى تُحل أو يُقرّ بها المستخدم.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.center,
    this.vehicleId,
    this.onOpenLink,
    this.onAskAssistant,
    this.thresholds = const AlertThresholds(),
    this.vehicleLabels = const <String, String>{},
    this.monitoringStatus,
    this.onOpenMonitoringSettings,
  });

  final NotificationCenter center;

  /// عند تمريره تُعرض تنبيهات هذه المركبة وتنبيهات مستوى الجهاز فقط
  /// (افتراضياً — يمكن للمستخدم اختيار "كل المركبات").
  final String? vehicleId;
  final void Function(NotificationLink link)? onOpenLink;

  /// سؤال المساعد الذكي عن تنبيه (§11 — اختياري).
  final void Function(VehicleNotification notification)? onAskAssistant;

  /// تُعرض قيمها في التفضيلات كحدود أمان عامة.
  final AlertThresholds thresholds;

  /// أسماء المركبات (`vehicle:<id>` → الاسم) للعرض والتصفية.
  final Map<String, String> vehicleLabels;

  /// حالة المراقبة التلقائية (تُعرض أعلى القائمة إن مُرّرت).
  final MonitoringStatusResult? monitoringStatus;
  final VoidCallback? onOpenMonitoringSettings;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

/// نطاق التاريخ في التصفية.
enum _DateRange { all, day, week, month }

extension on _DateRange {
  String get label => switch (this) {
        _DateRange.all => 'كل التواريخ',
        _DateRange.day => 'آخر 24 ساعة',
        _DateRange.week => 'آخر 7 أيام',
        _DateRange.month => 'آخر 30 يوماً',
      };

  Duration? get span => switch (this) {
        _DateRange.all => null,
        _DateRange.day => const Duration(hours: 24),
        _DateRange.week => const Duration(days: 7),
        _DateRange.month => const Duration(days: 30),
      };
}

/// قيمة خاصة لاختيار "كل المركبات" في التصفية.
const String _allVehicles = '*';

class _NotificationsScreenState extends State<NotificationsScreen> {
  NotificationCenter get _center => widget.center;

  /// null = المركبة الافتراضية للشاشة ([NotificationsScreen.vehicleId]).
  String? _vehicleFilter;
  final Set<NotificationSeverity> _severities = <NotificationSeverity>{};
  NotificationCategory? _category;
  _DateRange _range = _DateRange.all;

  @override
  void initState() {
    super.initState();
    unawaited(_center.load());
  }

  /// المركبة المختارة فعلياً (null = كل المركبات).
  String? get _scopeVehicle {
    final filter = _vehicleFilter;
    if (filter == _allVehicles) return null;
    return filter ?? widget.vehicleId;
  }

  bool get _filtersActive =>
      _vehicleFilter != null ||
      _severities.isNotEmpty ||
      _category != null ||
      _range != _DateRange.all;

  void _clearFilters() => setState(() {
        _vehicleFilter = null;
        _severities.clear();
        _category = null;
        _range = _DateRange.all;
      });

  List<VehicleNotification> get _scoped {
    final vehicle = _scopeVehicle;
    return vehicle == null
        ? _center.notifications
        : _center.forVehicle(vehicle);
  }

  List<VehicleNotification> get _visible {
    final span = _range.span;
    final since = span == null ? null : DateTime.now().toUtc().subtract(span);
    return _scoped.where((n) {
      if (_severities.isNotEmpty && !_severities.contains(n.severity)) {
        return false;
      }
      if (_category != null && n.type.category != _category) return false;
      if (since != null && n.createdAt.isBefore(since)) return false;
      return true;
    }).toList(growable: false);
  }

  int get _unread => _scopeVehicle == null
      ? _center.unreadCount
      : _center.unreadFor(_scopeVehicle!);

  String? _vehicleName(String? vehicleId) {
    if (vehicleId == null) return null;
    final label = widget.vehicleLabels[vehicleId];
    if (label != null && label.trim().isNotEmpty) return label;
    return null;
  }

  void _open(VehicleNotification notification) {
    unawaited(_center.markRead(notification.id));
    final link = notification.link;
    if (link != null) widget.onOpenLink?.call(link);
  }

  void _delete(VehicleNotification notification) {
    unawaited(_center.delete(notification.id));
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      const SnackBar(content: Text('تم حذف التنبيه')),
    );
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف كل التنبيهات؟'),
        content: const Text(
          'ستُحذف التنبيهات المعروضة من السجل نهائياً ولا يمكن التراجع.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _center.clearAll(vehicleId: _scopeVehicle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: const Text('التنبيهات'),
        actions: [
          ListenableBuilder(
            listenable: _center,
            builder: (context, _) => IconButton(
              tooltip: 'تعليم الكل كمقروء',
              icon: const Icon(Icons.done_all_rounded),
              onPressed: _unread == 0
                  ? null
                  : () => unawaited(
                        _center.markAllRead(vehicleId: _scopeVehicle),
                      ),
            ),
          ),
          IconButton(
            tooltip: 'تفضيلات التنبيهات',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showNotificationPreferencesSheet(
              context,
              center: _center,
              thresholds: widget.thresholds,
              onOpenMonitoringSettings: widget.onOpenMonitoringSettings,
            ),
          ),
          ListenableBuilder(
            listenable: _center,
            builder: (context, _) => PopupMenuButton<String>(
              tooltip: 'المزيد',
              enabled: _scoped.isNotEmpty,
              onSelected: (value) {
                if (value == 'clear') unawaited(_confirmClearAll());
              },
              itemBuilder: (context) => const [
                PopupMenuItem<String>(
                  value: 'clear',
                  child: Row(
                    children: [
                      Icon(Icons.delete_sweep_rounded, size: 20),
                      SizedBox(width: 10),
                      Text('حذف كل التنبيهات'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _center,
        builder: (context, _) => _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (!_center.isLoaded) {
      return ListView(
        padding: kScreenPadding,
        children: const [
          SizedBox(height: 8),
          MotionSkeleton(height: 84),
          SizedBox(height: 10),
          MotionSkeleton(height: 84),
          SizedBox(height: 10),
          MotionSkeleton(height: 84),
        ],
      );
    }

    final items = _visible;
    final critical = _center.activeCritical(vehicleId: _scopeVehicle);
    final status = widget.monitoringStatus;
    final header = <Widget>[
      if (_center.loadIssue != null) ...[
        ErrorBanner(
          message: _center.loadIssue!,
          onDismiss: _center.clearLoadIssue,
        ),
        const SizedBox(height: 12),
      ],
      if (status != null) ...[
        MonitoringStatusStrip(
          status: status,
          onTap: widget.onOpenMonitoringSettings,
        ),
        const SizedBox(height: 10),
      ],
      if (critical.isNotEmpty) ...[
        _ActiveCriticalPanel(
          items: critical,
          vehicleName: _vehicleName,
          onOpen: _open,
          onAcknowledge: (n) => unawaited(_center.acknowledge(n.id)),
        ),
        const SizedBox(height: 10),
      ],
      _FiltersBar(
        vehicleOptions: <String, String>{
          for (final entry in widget.vehicleLabels.entries)
            entry.key: entry.value,
          if (widget.vehicleId != null &&
              !widget.vehicleLabels.containsKey(widget.vehicleId))
            widget.vehicleId!: 'المركبة الحالية',
        },
        vehicle: _scopeVehicle,
        defaultVehicle: widget.vehicleId,
        onVehicle: (value) => setState(() => _vehicleFilter = value),
        severities: _severities,
        onToggleSeverity: (severity) => setState(() {
          if (!_severities.remove(severity)) _severities.add(severity);
        }),
        category: _category,
        onCategory: (value) => setState(() => _category = value),
        range: _range,
        onRange: (value) => setState(() => _range = value),
        active: _filtersActive,
        onClear: _clearFilters,
      ),
      const SizedBox(height: 10),
      const _DetectionNote(),
    ];

    if (items.isEmpty) {
      return ListView(
        padding: kScreenPadding,
        children: [
          ...header,
          const SizedBox(height: 24),
          _filtersActive && _scoped.isNotEmpty
              ? EmptyState(
                  icon: Icons.filter_alt_off_rounded,
                  title: 'لا نتائج لهذه التصفية',
                  message: 'غيّر عوامل التصفية أو امسحها لعرض كل التنبيهات.',
                  action: TextButton.icon(
                    onPressed: _clearFilters,
                    icon: const Icon(Icons.clear_all_rounded),
                    label: const Text('مسح التصفية'),
                  ),
                )
              : const EmptyState(
                  icon: Icons.notifications_none_rounded,
                  title: 'لا توجد تنبيهات',
                  message: 'ستظهر هنا التنبيهات الناتجة عن فحوصات الأعطال '
                      'والقراءات الحية وحالة الصيانة والاتصال.',
                ),
        ],
      );
    }

    final rows = <Object>[...header];
    final now = DateTime.now();
    String? currentDay;
    for (final item in items) {
      final label = _dayLabel(item.createdAt.toLocal(), now);
      if (label != currentDay) {
        currentDay = label;
        rows.add(_DayLabel(label));
      }
      rows.add(item);
    }
    final showVehicle = _scopeVehicle == null;

    return ListView.builder(
      padding: kScreenPadding,
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];
        if (row is Widget) return row;
        if (row is _DayLabel) return _DayHeader(label: row.label);
        final notification = row as VehicleNotification;
        final ask = widget.onAskAssistant;
        final card = _NotificationCard(
          notification: notification,
          vehicleName:
              showVehicle ? _vehicleName(notification.vehicleId) : null,
          canOpen: notification.link != null && widget.onOpenLink != null,
          onTap: () => _open(notification),
          onAcknowledge: notification.isActiveCritical
              ? () => unawaited(_center.acknowledge(notification.id))
              : null,
          onAsk: ask == null || notification.vehicleId == null
              ? null
              : () => ask(notification),
        );
        return Dismissible(
          key: ValueKey<String>('notification-${notification.id}'),
          background: const _DismissBackground(
            alignment: AlignmentDirectional.centerStart,
          ),
          secondaryBackground: const _DismissBackground(
            alignment: AlignmentDirectional.centerEnd,
          ),
          onDismissed: (_) => _delete(notification),
          child: index < 8 ? MotionEntrance(index: index, child: card) : card,
        );
      },
    );
  }
}

/// شريط حالة المراقبة التلقائية (يُستخدم في مركز الإشعارات والرئيسية).
class MonitoringStatusStrip extends StatelessWidget {
  const MonitoringStatusStrip({super.key, required this.status, this.onTap});

  final MonitoringStatusResult status;
  final VoidCallback? onTap;

  static Color colorFor(MonitoringStatus status, Palette palette) =>
      switch (status) {
        MonitoringStatus.active => AppColors.success,
        MonitoringStatus.paused => AppColors.warning,
        MonitoringStatus.vehicleDisconnected => AppColors.warning,
        MonitoringStatus.bluetoothDisconnected => palette.textMuted,
        MonitoringStatus.backgroundUnavailable => AppColors.info,
      };

  static IconData iconFor(MonitoringStatus status) => switch (status) {
        MonitoringStatus.active => Icons.radar_rounded,
        MonitoringStatus.paused => Icons.pause_circle_outline_rounded,
        MonitoringStatus.vehicleDisconnected => Icons.car_crash_outlined,
        MonitoringStatus.bluetoothDisconnected =>
          Icons.bluetooth_disabled_rounded,
        MonitoringStatus.backgroundUnavailable => Icons.mobile_off_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = colorFor(status.status, palette);
    return Semantics(
      container: true,
      label: '${status.status.label}. ${status.detail}',
      button: onTap != null,
      child: Material(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRadiusSmall),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StatusDot(color: color, pulsing: status.status.isActive),
                const SizedBox(width: 10),
                Icon(iconFor(status.status), size: 18, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status.status.label,
                        style: TextStyle(
                          fontSize: AppFontSize.body,
                          fontWeight: FontWeight.w800,
                          color: palette.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        status.detail,
                        style: TextStyle(
                          fontSize: AppFontSize.caption,
                          height: 1.45,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_left_rounded,
                      size: 18, color: palette.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// نقطة حالة بنبض خفيف (يتوقف مع تقليل الحركة).
class _StatusDot extends StatefulWidget {
  const _StatusDot({required this.color, required this.pulsing});

  final Color color;
  final bool pulsing;

  @override
  State<_StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<_StatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _StatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  bool _pulsed = false;

  /// نبضات قليلة عند التفعيل فقط ثم نقطة ثابتة — لا حركة دائمة تستهلك
  /// البطارية أو تشتت السائق.
  void _sync() {
    final animate = widget.pulsing && !AppMotion.reduced(context);
    if (!widget.pulsing) _pulsed = false;
    if (animate && !_pulsed && !_controller.isAnimating) {
      _pulsed = true;
      _controller.repeat(reverse: true, count: 6).whenCompleteOrCancel(() {
        if (mounted) _controller.value = 1;
      });
    } else if (!animate) {
      _controller
        ..stop()
        ..value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: FadeTransition(
        opacity: Tween<double>(begin: 0.35, end: 1).animate(_controller),
        child: Container(
          width: 9,
          height: 9,
          decoration:
              BoxDecoration(color: widget.color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

/// التنبيهات الحرجة النشطة: تبقى أعلى القائمة حتى تُحل أو يُقرّ بها.
class _ActiveCriticalPanel extends StatelessWidget {
  const _ActiveCriticalPanel({
    required this.items,
    required this.vehicleName,
    required this.onOpen,
    required this.onAcknowledge,
  });

  final List<VehicleNotification> items;
  final String? Function(String? vehicleId) vehicleName;
  final void Function(VehicleNotification n) onOpen;
  final void Function(VehicleNotification n) onAcknowledge;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'تنبيهات حرجة نشطة: ${items.length}',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: AppColors.error, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    items.length == 1
                        ? 'تنبيه حرج نشط'
                        : '${items.length} تنبيهات حرجة نشطة',
                    style: const TextStyle(
                      fontSize: AppFontSize.body,
                      fontWeight: FontWeight.w800,
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ),
            for (final n in items.take(3)) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => onOpen(n),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            n.title,
                            style: TextStyle(
                              fontSize: AppFontSize.bodySmall,
                              fontWeight: FontWeight.w700,
                              color: palette.text,
                            ),
                          ),
                          if (n.recommendation != null)
                            Text(
                              n.recommendation!,
                              style: TextStyle(
                                fontSize: AppFontSize.caption,
                                height: 1.45,
                                color: palette.textMuted,
                              ),
                            ),
                          if (vehicleName(n.vehicleId) != null)
                            Text(
                              vehicleName(n.vehicleId)!,
                              style: TextStyle(
                                fontSize: AppFontSize.micro,
                                color: palette.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => onAcknowledge(n),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.error,
                      minimumSize: const Size(64, 44),
                    ),
                    child: const Text('تم الاطلاع'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// شريط التصفية: المركبة، الخطورة، الفئة، التاريخ.
class _FiltersBar extends StatelessWidget {
  const _FiltersBar({
    required this.vehicleOptions,
    required this.vehicle,
    required this.defaultVehicle,
    required this.onVehicle,
    required this.severities,
    required this.onToggleSeverity,
    required this.category,
    required this.onCategory,
    required this.range,
    required this.onRange,
    required this.active,
    required this.onClear,
  });

  final Map<String, String> vehicleOptions;
  final String? vehicle;
  final String? defaultVehicle;
  final ValueChanged<String?> onVehicle;
  final Set<NotificationSeverity> severities;
  final ValueChanged<NotificationSeverity> onToggleSeverity;
  final NotificationCategory? category;
  final ValueChanged<NotificationCategory?> onCategory;
  final _DateRange range;
  final ValueChanged<_DateRange> onRange;
  final bool active;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final vehicleLabel = vehicle == null
        ? 'كل المركبات'
        : (vehicleOptions[vehicle] ?? 'المركبة الحالية');
    final severityLabel = severities.isEmpty
        ? 'كل المستويات'
        : severities.length == 1
            ? severities.first.label
            : '${severities.length} مستويات';
    // زر مسح التصفية ثابت خارج الشريط المتمرّر حتى يبقى ظاهراً دائماً.
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _FilterMenu<String>(
                  icon: Icons.directions_car_outlined,
                  label: vehicleLabel,
                  selected: vehicle != defaultVehicle,
                  tooltip: 'تصفية حسب المركبة',
                  items: <(String, String)>[
                    if (defaultVehicle != null)
                      (
                        defaultVehicle!,
                        vehicleOptions[defaultVehicle] ?? 'المركبة الحالية'
                      ),
                    (_allVehicles, 'كل المركبات'),
                    for (final entry in vehicleOptions.entries)
                      if (entry.key != defaultVehicle) (entry.key, entry.value),
                  ],
                  onSelected: (value) =>
                      onVehicle(value == defaultVehicle ? null : value),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<NotificationSeverity>(
                  tooltip: 'تصفية حسب الخطورة',
                  onSelected: onToggleSeverity,
                  itemBuilder: (context) => [
                    for (final severity in NotificationSeverity.values)
                      CheckedPopupMenuItem<NotificationSeverity>(
                        value: severity,
                        checked: severities.contains(severity),
                        child: Row(
                          children: [
                            Icon(Icons.circle,
                                size: 10,
                                color: notificationSeverityColor(
                                    severity, palette)),
                            const SizedBox(width: 8),
                            Text(severity.label),
                          ],
                        ),
                      ),
                  ],
                  child: _FilterPill(
                    icon: Icons.priority_high_rounded,
                    label: severityLabel,
                    selected: severities.isNotEmpty,
                  ),
                ),
                const SizedBox(width: 6),
                _FilterMenu<NotificationCategory?>(
                  icon: Icons.category_outlined,
                  label: category?.label ?? 'كل الفئات',
                  selected: category != null,
                  tooltip: 'تصفية حسب الفئة',
                  items: <(NotificationCategory?, String)>[
                    (null, 'كل الفئات'),
                    for (final value in NotificationCategory.values)
                      (value, value.label),
                  ],
                  onSelected: onCategory,
                ),
                const SizedBox(width: 6),
                _FilterMenu<_DateRange>(
                  icon: Icons.date_range_rounded,
                  label: range.label,
                  selected: range != _DateRange.all,
                  tooltip: 'تصفية حسب التاريخ',
                  items: <(_DateRange, String)>[
                    for (final value in _DateRange.values) (value, value.label),
                  ],
                  onSelected: onRange,
                ),
              ],
            ),
          ),
          if (active)
            IconButton(
              tooltip: 'مسح التصفية',
              icon: const Icon(Icons.filter_alt_off_rounded, size: 20),
              onPressed: onClear,
            ),
        ],
      ),
    );
  }
}

class _FilterMenu<T> extends StatelessWidget {
  const _FilterMenu({
    required this.icon,
    required this.label,
    required this.selected,
    required this.tooltip,
    required this.items,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final String tooltip;
  final List<(T, String)> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      tooltip: tooltip,
      onSelected: (index) => onSelected(items[index].$1),
      itemBuilder: (context) => [
        for (var i = 0; i < items.length; i++)
          PopupMenuItem<int>(value: i, child: Text(items[i].$2)),
      ],
      child: _FilterPill(icon: icon, label: label, selected: selected),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.icon,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = selected ? palette.onPrimary : palette.textMuted;
    return AnimatedContainer(
      duration: AppMotion.duration(context, const Duration(milliseconds: 180)),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: selected
            ? palette.onPrimary.withValues(alpha: 0.12)
            : palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
            color: selected
                ? palette.onPrimary.withValues(alpha: 0.5)
                : palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontSize.caption,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? palette.text : palette.textMuted,
            ),
          ),
          const SizedBox(width: 2),
          Icon(Icons.arrow_drop_down_rounded, size: 18, color: color),
        ],
      ),
    );
  }
}

class _DayLabel {
  const _DayLabel(this.label);
  final String label;
}

String _dayLabel(DateTime local, DateTime nowLocal) {
  final day = DateTime.utc(local.year, local.month, local.day);
  final today = DateTime.utc(nowLocal.year, nowLocal.month, nowLocal.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'اليوم';
  if (diff == 1) return 'أمس';
  return kDateFormatter.format(DateTime(local.year, local.month, local.day));
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: TextStyle(
            fontSize: AppFontSize.bodySmall,
            fontWeight: FontWeight.w700,
            color: palette.textMuted,
          ),
        ),
      ),
    );
  }
}

class _DetectionNote extends StatelessWidget {
  const _DetectionNote();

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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: palette.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'تنبيهات «محلي» تُكتشف على هذا الجهاز من قراءات المحوّل ونتائج '
              'الفحص وحدود أمان عامة (ليست النطاق الطبيعي الخاص بمركبتك). '
              'تنبيهات «يتطلب تحليل الخادم» تعتمد على تحليل سجل المركبة '
              'على الخادم.',
              style: TextStyle(
                fontSize: AppFontSize.caption,
                height: 1.55,
                color: palette.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DismissBackground extends StatelessWidget {
  const _DismissBackground({required this.alignment});

  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      alignment: alignment,
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(kRadiusSmall),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.delete_outline_rounded, color: AppColors.error, size: 20),
          SizedBox(width: 6),
          Text(
            'حذف',
            style: TextStyle(
              color: AppColors.error,
              fontWeight: FontWeight.w700,
              fontSize: AppFontSize.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.canOpen,
    required this.onTap,
    this.vehicleName,
    this.onAsk,
    this.onAcknowledge,
  });

  final VehicleNotification notification;
  final bool canOpen;
  final VoidCallback onTap;

  /// اسم المركبة (يُعرض فقط حين تشمل القائمة أكثر من مركبة).
  final String? vehicleName;
  final VoidCallback? onAsk;

  /// زر "تم الاطلاع" للتنبيه الحرج النشط.
  final VoidCallback? onAcknowledge;

  static String _formatValue(num value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final n = notification;
    final color = notificationSeverityColor(n.severity, palette);
    final unread = !n.read;
    final settled = n.isResolved;
    final details = <Widget>[
      if (n.dtcCode != null)
        _Chip(
          label: n.dtcCode!,
          color: palette.text,
          icon: Icons.qr_code_2_rounded,
        ),
      if (n.sensorValue != null)
        _Chip(
          label: '${_formatValue(n.sensorValue!)}'
              '${n.sensorUnit == null ? '' : ' ${n.sensorUnit}'}',
          color: color,
          icon: Icons.speed_rounded,
        ),
      if (n.system != null)
        _Chip(
          label: n.system!,
          color: palette.textMuted,
          icon: Icons.settings_suggest_outlined,
        ),
      if (n.odometerKm != null)
        _Chip(
          label: '${n.odometerKm!.toStringAsFixed(0)} كم',
          color: palette.textMuted,
          icon: Icons.av_timer_rounded,
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MotionPress(
        child: Material(
          color: palette.card,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(kRadiusSmall),
            child: AnimatedContainer(
              duration: AppMotion.duration(
                  context, const Duration(milliseconds: 220)),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(kRadiusSmall),
                border: Border.all(
                  color: color.withValues(
                      alpha: settled ? 0.12 : (unread ? 0.45 : 0.20)),
                  width: unread ? 1.2 : 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: settled ? 0.06 : 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      notificationTypeIcon(n.type),
                      size: 19,
                      color: settled ? palette.textMuted : color,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                n.title,
                                style: TextStyle(
                                  fontSize: AppFontSize.body,
                                  fontWeight: unread
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: palette.text,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              kTimeFormatter.format(n.createdAt.toLocal()),
                              style: TextStyle(
                                fontSize: AppFontSize.micro,
                                color: palette.textMuted,
                              ),
                            ),
                            if (unread) ...[
                              const SizedBox(width: 6),
                              Semantics(
                                label: 'غير مقروء',
                                child: Container(
                                  margin: const EdgeInsets.only(top: 4),
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: palette.onPrimary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (vehicleName != null) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(Icons.directions_car_outlined,
                                  size: 12, color: palette.textMuted),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  vehicleName!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: AppFontSize.micro,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (n.body.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            n.body,
                            style: TextStyle(
                              fontSize: AppFontSize.caption,
                              height: 1.55,
                              color: palette.textMuted,
                            ),
                          ),
                        ],
                        if (details.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(spacing: 6, runSpacing: 6, children: details),
                        ],
                        if (n.recommendation != null && !settled) ...[
                          const SizedBox(height: 8),
                          _Recommendation(
                              text: n.recommendation!, color: color),
                        ],
                        if (n.isResolved) ...[
                          const SizedBox(height: 8),
                          _Resolution(notification: n),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _Chip(
                              label: n.severity.label,
                              color: color,
                              icon: n.severity == NotificationSeverity.critical
                                  ? Icons.priority_high_rounded
                                  : null,
                            ),
                            _Chip(
                              label: n.origin.label,
                              color: palette.textMuted,
                              icon: _originIcon(n.origin),
                            ),
                            if (n.isAcknowledged && !n.isResolved)
                              _Chip(
                                label: 'أُقرّ به',
                                color: palette.textMuted,
                                icon: Icons.task_alt_rounded,
                              ),
                            if (onAcknowledge != null)
                              Semantics(
                                button: true,
                                child: InkWell(
                                  onTap: onAcknowledge,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.xl),
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(minHeight: 44),
                                    child: const Center(
                                      widthFactor: 1,
                                      child: _Chip(
                                        label: 'تم الاطلاع',
                                        color: AppColors.error,
                                        icon: Icons.check_rounded,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (onAsk != null)
                              // مساحة لمس ≥ 44 وزر معلَن لقارئ الشاشة.
                              Semantics(
                                button: true,
                                child: InkWell(
                                  onTap: onAsk,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.xl),
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(minHeight: 44),
                                    child: Center(
                                      widthFactor: 1,
                                      child: _Chip(
                                        label: 'اسأل المساعد',
                                        color: palette.onPrimary,
                                        icon: Icons.psychology_alt_rounded,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (canOpen)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    n.link!.kind.actionLabel,
                                    style: TextStyle(
                                      fontSize: AppFontSize.micro,
                                      fontWeight: FontWeight.w700,
                                      color: palette.onPrimary,
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: palette.onPrimary,
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Recommendation extends StatelessWidget {
  const _Recommendation({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_outline_rounded, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: AppFontSize.caption,
                height: 1.5,
                color: palette.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Resolution extends StatelessWidget {
  const _Resolution({required this.notification});

  final VehicleNotification notification;

  @override
  Widget build(BuildContext context) {
    final at = notification.resolvedAt!.toLocal();
    final note = notification.resolutionNote;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.check_circle_rounded,
            size: 15, color: AppColors.success),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'زالت الحالة ${kTimeFormatter.format(at)}'
            '${note == null ? '' : ' — $note'}',
            style: const TextStyle(
              fontSize: AppFontSize.caption,
              height: 1.45,
              fontWeight: FontWeight.w600,
              color: AppColors.success,
            ),
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontSize.micro,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// تفضيلات التنبيهات
// ============================================================

/// ورقة سفلية لتفعيل/تعطيل كل نوع تنبيه، مع توضيح ما يُكتشف محلياً وما
/// يتطلب تحليل الخادم، وأن حدود التنبيهات المحلية حدود أمان عامة.
Future<void> showNotificationPreferencesSheet(
  BuildContext context, {
  required NotificationCenter center,
  AlertThresholds thresholds = const AlertThresholds(),
  VoidCallback? onOpenMonitoringSettings,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, controller) => ListenableBuilder(
        listenable: center,
        builder: (context, _) => _PreferencesList(
          center: center,
          thresholds: thresholds,
          controller: controller,
          onOpenMonitoringSettings: onOpenMonitoringSettings,
        ),
      ),
    ),
  );
}

class _PreferencesList extends StatelessWidget {
  const _PreferencesList({
    required this.center,
    required this.thresholds,
    required this.controller,
    this.onOpenMonitoringSettings,
  });

  final NotificationCenter center;
  final AlertThresholds thresholds;
  final ScrollController controller;
  final VoidCallback? onOpenMonitoringSettings;

  String? _thresholdHint(VehicleNotificationType type) {
    final n = thresholds.consecutiveSamplesRequired;
    final rpm = thresholds.runningRpmMin.toStringAsFixed(0);
    switch (type) {
      case VehicleNotificationType.highCoolantTemp:
        return 'حد أمان عام: ${thresholds.coolantHighC.toStringAsFixed(0)}°م '
            'فأكثر لـ $n قراءات متتالية.';
      case VehicleNotificationType.lowBatteryVoltage:
        return 'حد أمان عام: أقل من '
            '${thresholds.lowBatteryRestingV.toStringAsFixed(1)} فولت والمحرك '
            'متوقف، لـ $n قراءات متتالية.';
      case VehicleNotificationType.chargingSystemSuspected:
        return 'حد عام: أقل من '
            '${thresholds.chargingLowRunningV.toStringAsFixed(1)} فولت عند '
            '$rpm د/د فأكثر، لـ $n قراءات متتالية.';
      case VehicleNotificationType.highBatteryVoltage:
        return 'حد أمان عام: أعلى من '
            '${thresholds.highVoltageV.toStringAsFixed(1)} فولت عند $rpm د/د '
            'فأكثر، لـ $n قراءات متتالية.';
      case VehicleNotificationType.lowFuel:
        return 'منخفض عند ${thresholds.lowFuelPct.toStringAsFixed(0)}٪، حرج '
            'عند ${thresholds.criticalFuelPct.toStringAsFixed(0)}٪ (قابل '
            'للضبط من إعدادات المراقبة).';
      case VehicleNotificationType.highOilTemp:
        return 'حد عام: ${thresholds.oilTempHighC.toStringAsFixed(0)}°م '
            'مرتفع، ${thresholds.oilTempCriticalC.toStringAsFixed(0)}°م حرج.';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final local = VehicleNotificationType.values
        .where((t) => t.detection == NotificationOrigin.local);
    final backend = VehicleNotificationType.values
        .where((t) => t.detection == NotificationOrigin.backend);

    Widget tile(VehicleNotificationType type) {
      final hint = _thresholdHint(type);
      return SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        value: center.isEnabled(type),
        onChanged: (value) => unawaited(center.setEnabled(type, value)),
        secondary: Icon(
          notificationTypeIcon(type),
          color: palette.onPrimary,
          size: 22,
        ),
        title: Text(
          type.label,
          style: TextStyle(
            fontSize: AppFontSize.body,
            fontWeight: FontWeight.w700,
            color: palette.text,
          ),
        ),
        subtitle: Text(
          [
            type.description,
            if (hint != null) hint,
            type.detection.detectionLabel,
          ].join('\n'),
          style: TextStyle(
            fontSize: AppFontSize.micro,
            height: 1.5,
            color: palette.textMuted,
          ),
        ),
        isThreeLine: true,
      );
    }

    Widget groupTitle(String title, IconData icon) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Row(
            children: [
              Icon(icon, size: 16, color: palette.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    fontWeight: FontWeight.w800,
                    color: palette.textMuted,
                  ),
                ),
              ),
            ],
          ),
        );

    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        const SectionHeader(
          title: 'تفضيلات التنبيهات',
          subtitle: 'اختر أنواع التنبيهات التي تريد استلامها داخل التطبيق',
          icon: Icons.tune_rounded,
        ),
        if (onOpenMonitoringSettings != null) ...[
          const SizedBox(height: 8),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(Icons.radar_rounded, color: palette.onPrimary),
            title: const Text('المراقبة التلقائية والصوت والحدود'),
            subtitle: const Text(
                'الفحص كل 60 ثانية، إشعارات الجهاز، الاهتزاز، وحدود مركبتك'),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () {
              Navigator.of(context).pop();
              onOpenMonitoringSettings!();
            },
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(kRadiusSmall),
            border: Border.all(color: palette.border),
          ),
          child: Text(
            'حدود التنبيهات المحلية حدود أمان عامة لمعظم المركبات، وليست '
            'النطاق الطبيعي الخاص بمركبتك. المقارنة بسلوك مركبتك نفسها '
            '(خط الأساس ودرجة الصحة) تتطلب تحليل الخادم.',
            style: TextStyle(
              fontSize: AppFontSize.caption,
              height: 1.55,
              color: palette.textMuted,
            ),
          ),
        ),
        groupTitle(
          NotificationOrigin.local.detectionLabel,
          _originIcon(NotificationOrigin.local),
        ),
        ...local.map(tile),
        groupTitle(
          NotificationOrigin.backend.detectionLabel,
          _originIcon(NotificationOrigin.backend),
        ),
        ...backend.map(tile),
      ],
    );
  }
}

// ============================================================
// زر الجرس لشريط التطبيق
// ============================================================

/// زر جرس مع شارة بعدد غير المقروء — للاستخدام في أي AppBar.
class NotificationBellButton extends StatelessWidget {
  const NotificationBellButton({
    super.key,
    required this.center,
    required this.onPressed,
    this.vehicleId,
  });

  final NotificationCenter center;
  final VoidCallback onPressed;

  /// عند تمريره يُحسب غير المقروء لهذه المركبة (+ مستوى الجهاز) فقط.
  final String? vehicleId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: center,
      builder: (context, _) {
        final count = vehicleId == null
            ? center.unreadCount
            : center.unreadFor(vehicleId!);
        return IconButton(
          tooltip: count == 0 ? 'التنبيهات' : 'التنبيهات: $count غير مقروء',
          onPressed: onPressed,
          icon: Badge(
            isLabelVisible: count > 0,
            backgroundColor: AppColors.error,
            label: Text(count > 99 ? '99+' : '$count'),
            child: Icon(
              count > 0
                  ? Icons.notifications_rounded
                  : Icons.notifications_none_rounded,
            ),
          ),
        );
      },
    );
  }
}
