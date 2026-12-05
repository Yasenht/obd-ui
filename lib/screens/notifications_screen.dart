import 'dart:async';

import 'package:flutter/material.dart';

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
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.center,
    this.vehicleId,
    this.onOpenLink,
    this.onAskAssistant,
    this.thresholds = const AlertThresholds(),
  });

  final NotificationCenter center;

  /// عند تمريره تُعرض تنبيهات هذه المركبة وتنبيهات مستوى الجهاز فقط.
  final String? vehicleId;
  final void Function(NotificationLink link)? onOpenLink;

  /// سؤال المساعد الذكي عن تنبيه (§11 — اختياري).
  final void Function(VehicleNotification notification)? onAskAssistant;

  /// تُعرض قيمها في التفضيلات كحدود أمان عامة.
  final AlertThresholds thresholds;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  NotificationCenter get _center => widget.center;

  @override
  void initState() {
    super.initState();
    unawaited(_center.load());
  }

  List<VehicleNotification> get _visible => widget.vehicleId == null
      ? _center.notifications
      : _center.forVehicle(widget.vehicleId!);

  int get _unread => widget.vehicleId == null
      ? _center.unreadCount
      : _center.unreadFor(widget.vehicleId!);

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
      await _center.clearAll(vehicleId: widget.vehicleId);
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
                        _center.markAllRead(vehicleId: widget.vehicleId),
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
            ),
          ),
          ListenableBuilder(
            listenable: _center,
            builder: (context, _) => PopupMenuButton<String>(
              tooltip: 'المزيد',
              enabled: _visible.isNotEmpty,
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
    final header = <Widget>[
      if (_center.loadIssue != null) ...[
        ErrorBanner(
          message: _center.loadIssue!,
          onDismiss: _center.clearLoadIssue,
        ),
        const SizedBox(height: 12),
      ],
      const _DetectionNote(),
    ];

    if (items.isEmpty) {
      return ListView(
        padding: kScreenPadding,
        children: [
          ...header,
          const SizedBox(height: 24),
          const EmptyState(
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
          canOpen: notification.link != null && widget.onOpenLink != null,
          onTap: () => _open(notification),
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
    this.onAsk,
  });

  final VehicleNotification notification;
  final bool canOpen;
  final VoidCallback onTap;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final n = notification;
    final color = notificationSeverityColor(n.severity, palette);
    final unread = !n.read;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MotionPress(
        child: Material(
          color: palette.card,
          borderRadius: BorderRadius.circular(kRadiusSmall),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(kRadiusSmall),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(kRadiusSmall),
                border: Border.all(
                  color: color.withValues(alpha: unread ? 0.45 : 0.20),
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
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      notificationTypeIcon(n.type),
                      size: 19,
                      color: color,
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
  });

  final NotificationCenter center;
  final AlertThresholds thresholds;
  final ScrollController controller;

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
