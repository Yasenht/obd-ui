/// تسليم التنبيهات خارج القائمة: إشعار النظام، الصوت، الاهتزاز، التنبيه
/// داخل التطبيق، وتذكير التصعيد.
///
/// يستمع إلى `NotificationCenter.posted` — أي أن ما يصل هنا اجتاز منع
/// التكرار والتهدئة وحالة "الحالة قائمة" مسبقاً، فلا منطق تكرار ثانٍ هنا.
/// التنبيه الحرج المحلي يُسلَّم فور قبوله ولا ينتظر أي طلب شبكة.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/vehicle_notification.dart';
import 'monitoring_settings.dart';
import 'notification_center.dart';
import 'system_notifier.dart';

class AlertDispatcher {
  AlertDispatcher({
    required this.center,
    required this.settings,
    required this.notifier,
    required this.isForeground,
    this.onInAppAlert,
    this.reminderCheck = const Duration(minutes: 1),
    this.maxReminders = 3,
    this.staleBackendAfter = const Duration(hours: 1),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final NotificationCenter center;
  final MonitoringSettings settings;
  final SystemNotifier notifier;

  /// التطبيق ظاهر للمستخدم الآن.
  final bool Function() isForeground;

  /// عرض تنبيه داخل التطبيق (شريط/اهتزاز لمسي) وهو في الواجهة.
  final void Function(VehicleNotification notification)? onInAppAlert;
  final Duration reminderCheck;
  final int maxReminders;

  /// تنبيهات الخادم الأقدم من ذلك لا تُطلق إشعار نظام (مزامنة متأخرة).
  final Duration staleBackendAfter;
  final DateTime Function() _clock;

  StreamSubscription<VehicleNotification>? _postedSub;
  StreamSubscription<List<VehicleNotification>>? _changedSub;
  Timer? _reminderTimer;
  final Map<String, DateTime> _lastAlerted = <String, DateTime>{};
  final Map<String, int> _reminders = <String, int>{};
  bool _disposed = false;

  DateTime _now() => _clock().toUtc();

  void start() {
    if (_disposed || _postedSub != null) return;
    _postedSub = center.posted.listen(_onPosted);
    _changedSub = center.changed.listen(_onChanged);
    _syncReminderTimer();
  }

  void _onPosted(VehicleNotification n) {
    if (_disposed) return;
    if (n.origin == NotificationOrigin.backend &&
        _now().difference(n.createdAt) > staleBackendAfter) {
      return;
    }
    _deliver(n, reminder: false);
    if (isForeground() && n.severity.rank >= NotificationSeverity.medium.rank) {
      onInAppAlert?.call(n);
    }
    _syncReminderTimer();
  }

  void _deliver(VehicleNotification n, {required bool reminder}) {
    final prefs = settings.preferences;
    _lastAlerted[n.id] = _now();
    if (!prefs.systemNotifications ||
        n.severity.rank < prefs.minSystemSeverity.rank) {
      return;
    }
    unawaited(notifier.show(SystemAlert(
      notificationId: n.id,
      title: reminder ? 'تذكير: ${n.title}' : n.title,
      body: systemBodyFor(n),
      severity: n.severity,
      sound: prefs.sound,
      vibration: prefs.vibration,
      sticky: n.isActiveCritical,
    )));
  }

  /// نص الإشعار: الوصف + النظام + الإجراء الموصى به (مختصراً).
  static String systemBodyFor(VehicleNotification n) {
    final parts = <String>[
      n.body,
      if (n.system != null) 'النظام: ${n.system}',
      if (n.recommendation != null) 'الإجراء: ${n.recommendation}',
    ];
    return parts.where((p) => p.trim().isNotEmpty).join('\n');
  }

  void _onChanged(List<VehicleNotification> items) {
    if (_disposed) return;
    for (final n in items) {
      final done = n.isResolved || n.isAcknowledged;
      // المقروء غير الحرج يُزال من لوحة الإشعارات؛ الحرج يبقى حتى يُحل أو
      // يُقرّ به.
      if (done || (n.read && !n.isActiveCritical)) {
        unawaited(notifier.cancel(n.id));
      }
      if (done) {
        _lastAlerted.remove(n.id);
        _reminders.remove(n.id);
      }
    }
    _syncReminderTimer();
  }

  /// مؤقت التذكير يعمل فقط حين يوجد ما يُذكَّر به والتذكير مفعّل.
  void _syncReminderTimer() {
    if (_disposed) return;
    final interval = settings.preferences.reminderInterval;
    final pending = center.unresolvedHighPriority
        .where((n) => n.origin == NotificationOrigin.local);
    if (interval == null || pending.isEmpty) {
      _reminderTimer?.cancel();
      _reminderTimer = null;
      return;
    }
    _reminderTimer ??= Timer.periodic(reminderCheck, (_) => checkReminders());
  }

  /// يعيد تنبيه الحالات المرتفعة/الحرجة القائمة غير المُقرّ بها بعد
  /// الفترة المضبوطة، بحد أقصى [maxReminders] لكل تنبيه.
  @visibleForTesting
  void checkReminders() {
    if (_disposed) return;
    final interval = settings.preferences.reminderInterval;
    if (interval == null) {
      _syncReminderTimer();
      return;
    }
    final now = _now();
    for (final n in center.unresolvedHighPriority) {
      if (n.origin != NotificationOrigin.local) continue;
      final count = _reminders[n.id] ?? 0;
      if (count >= maxReminders) continue;
      final last = _lastAlerted[n.id] ?? n.createdAt;
      if (now.difference(last) < interval) continue;
      _reminders[n.id] = count + 1;
      _deliver(n, reminder: true);
      if (isForeground()) onInAppAlert?.call(n);
    }
    _syncReminderTimer();
  }

  void dispose() {
    _disposed = true;
    unawaited(_postedSub?.cancel());
    unawaited(_changedSub?.cancel());
    _reminderTimer?.cancel();
    _reminderTimer = null;
  }
}
