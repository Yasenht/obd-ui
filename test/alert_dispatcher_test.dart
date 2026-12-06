import 'dart:async';

import 'package:drive_scope/models/monitoring.dart';
import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/services/alert_dispatcher.dart';
import 'package:drive_scope/services/monitoring_settings.dart';
import 'package:drive_scope/services/notification_center.dart';
import 'package:drive_scope/services/system_notifier.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  late DateTime now;
  VehicleNotification alert(
    String id,
    NotificationSeverity severity, {
    NotificationOrigin origin = NotificationOrigin.local,
    DateTime? createdAt,
    String? condition,
  }) =>
      VehicleNotification(
        id: id,
        vehicleId: 'vehicle:1',
        type: VehicleNotificationType.criticalFault,
        severity: severity,
        title: 'T $id',
        body: 'B $id',
        createdAt: createdAt ?? now,
        dedupeKey: 'k:$id',
        origin: origin,
        conditionKey: condition ?? 'c:$id',
        system: 'نظام تبريد المحرك',
        recommendation: 'أوقف المركبة',
      );

  ({
    NotificationCenter center,
    MonitoringSettings settings,
    NoopSystemNotifier notifier,
    AlertDispatcher dispatcher,
    List<VehicleNotification> inApp,
  }) build(FakeAsync async,
      {MonitoringPreferences prefs = const MonitoringPreferences(),
      bool foreground = true}) {
    final center = NotificationCenter(clock: () => now);
    final settings = MonitoringSettings();
    unawaited(settings.load());
    async.flushMicrotasks();
    unawaited(settings.update(prefs));
    unawaited(center.load());
    async.flushMicrotasks();
    final notifier = NoopSystemNotifier();
    final inApp = <VehicleNotification>[];
    final dispatcher = AlertDispatcher(
      center: center,
      settings: settings,
      notifier: notifier,
      isForeground: () => foreground,
      onInAppAlert: inApp.add,
      clock: () => now,
    )..start();
    return (
      center: center,
      settings: settings,
      notifier: notifier,
      dispatcher: dispatcher,
      inApp: inApp,
    );
  }

  test('critical: immediate sticky system alert with critical sound', () {
    fakeAsync((async) {
      now = DateTime.utc(2026, 12, 1, 9);
      final d = build(async);
      unawaited(d.center.post(alert('a', NotificationSeverity.critical)));
      async.flushMicrotasks();
      final shown = d.notifier.shown.single;
      expect(shown.critical, isTrue);
      expect(shown.sticky, isTrue);
      expect(shown.sound, isTrue);
      expect(shown.body, contains('النظام: نظام تبريد المحرك'));
      expect(shown.body, contains('الإجراء: أوقف المركبة'));
      expect(d.inApp.single.id, 'a');
      d.dispatcher.dispose();
    });
  });

  test('respects minimum severity, sound/vibration and the master switch', () {
    fakeAsync((async) {
      now = DateTime.utc(2026, 12, 1, 9);
      final d = build(async,
          prefs: const MonitoringPreferences(
              sound: false, minSystemSeverity: NotificationSeverity.high));
      unawaited(d.center.post(alert('low', NotificationSeverity.medium)));
      unawaited(d.center.post(alert('hi', NotificationSeverity.high)));
      async.flushMicrotasks();
      expect(d.notifier.shown.map((a) => a.notificationId), ['hi']);
      expect(d.notifier.shown.single.sound, isFalse);
      expect(d.notifier.shown.single.vibration, isTrue);

      unawaited(d.settings
          .update(const MonitoringPreferences(systemNotifications: false)));
      async.flushMicrotasks();
      unawaited(d.center.post(alert('off', NotificationSeverity.critical)));
      async.flushMicrotasks();
      expect(d.notifier.shown, hasLength(1));
      // داخل التطبيق يبقى ظاهراً.
      expect(d.inApp.map((n) => n.id), containsAll(['hi', 'off']));
      d.dispatcher.dispose();
    });
  });

  test('stale server notifications do not ring', () {
    fakeAsync((async) {
      now = DateTime.utc(2026, 12, 1, 9);
      final d = build(async);
      unawaited(d.center.ingestBackend([
        {
          'id': 'old',
          'vehicleId': 'vehicle:1',
          'type': 'healthScoreDropped',
          'severity': 'high',
          'createdAt': '2026-11-01T00:00:00Z',
        }
      ]));
      async.flushMicrotasks();
      expect(d.notifier.shown, isEmpty);
      d.dispatcher.dispose();
    });
  });

  test('resolution or acknowledgement removes the system notification', () {
    fakeAsync((async) {
      now = DateTime.utc(2026, 12, 1, 9);
      final d = build(async);
      unawaited(d.center.post(alert('a', NotificationSeverity.critical)));
      unawaited(d.center.post(alert('b', NotificationSeverity.critical)));
      async.flushMicrotasks();
      unawaited(d.center.resolveCondition('vehicle:1', conditionKey: 'c:a'));
      unawaited(d.center.acknowledge('b'));
      async.flushMicrotasks();
      expect(d.notifier.cancelled, containsAll(['a', 'b']));
      d.dispatcher.dispose();
    });
  });

  test('reminders repeat for unresolved high alerts, at most 3 times', () {
    fakeAsync((async) {
      now = DateTime.utc(2026, 12, 1, 9);
      final d = build(async,
          prefs: const MonitoringPreferences(
              reminderInterval: Duration(minutes: 5)));
      unawaited(d.center.post(alert('a', NotificationSeverity.high)));
      async.flushMicrotasks();
      expect(d.notifier.shown, hasLength(1));
      for (var minute = 0; minute < 40; minute++) {
        now = now.add(const Duration(minutes: 1));
        async.elapse(const Duration(minutes: 1));
      }
      final reminders =
          d.notifier.shown.where((a) => a.title.startsWith('تذكير'));
      expect(reminders, hasLength(3));

      // بعد الحل: لا تذكير ولا مؤقت.
      unawaited(d.center.resolveCondition('vehicle:1', conditionKey: 'c:a'));
      async.flushMicrotasks();
      final count = d.notifier.shown.length;
      async.elapse(const Duration(minutes: 30));
      expect(d.notifier.shown.length, count);
      d.dispatcher.dispose();
      expect(async.periodicTimerCount, 0);
    });
  });

  test('no reminder timer when reminders are disabled', () {
    fakeAsync((async) {
      now = DateTime.utc(2026, 12, 1, 9);
      final d = build(async,
          prefs: const MonitoringPreferences(reminderInterval: null));
      unawaited(d.center.post(alert('a', NotificationSeverity.critical)));
      async.flushMicrotasks();
      expect(async.periodicTimerCount, 0);
      d.dispatcher.dispose();
    });
  });

  test('system notification ids are stable, positive and non-colliding', () {
    expect(systemNotificationIdFor('abc'), systemNotificationIdFor('abc'));
    expect(systemNotificationIdFor('abc'), isNot(systemNotificationIdFor('abd')));
    expect(systemNotificationIdFor('x'), greaterThan(0));
  });
}
