import 'dart:convert';

import 'package:drive_scope/models/vehicle_notification.dart';
import 'package:drive_scope/services/notification_center.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now;
  var seq = 0;

  NotificationCenter makeCenter({int historyCap = 300}) =>
      NotificationCenter(clock: () => now, historyCap: historyCap);

  VehicleNotification make({
    String? id,
    String? vehicleId = 'v1',
    VehicleNotificationType type = VehicleNotificationType.highCoolantTemp,
    NotificationSeverity severity = NotificationSeverity.high,
    String dedupeKey = 'sensor:coolant_high',
    NotificationOrigin origin = NotificationOrigin.local,
    NotificationLink? link,
  }) {
    seq++;
    return VehicleNotification(
      id: id ?? 'n$seq',
      vehicleId: vehicleId,
      type: type,
      severity: severity,
      title: 'عنوان $seq',
      body: 'نص $seq',
      createdAt: now,
      dedupeKey: dedupeKey,
      origin: origin,
      link: link,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    now = DateTime.utc(2026, 12, 1, 9);
    seq = 0;
  });

  group('dedupe & cooldown', () {
    test('same dedupeKey inside the cooldown is suppressed', () async {
      final center = makeCenter();
      expect(await center.post(make()), isTrue);
      expect(await center.post(make()), isFalse);
      expect(center.notifications, hasLength(1));
    });

    test('dedupe is per vehicle', () async {
      final center = makeCenter();
      expect(await center.post(make(vehicleId: 'v1')), isTrue);
      expect(await center.post(make(vehicleId: 'v2')), isTrue);
    });

    test('sensor cooldown (30 min) expires with the injected clock', () async {
      final center = makeCenter();
      expect(await center.post(make()), isTrue);
      now = now.add(const Duration(minutes: 29));
      expect(await center.post(make()), isFalse);
      now = now.add(const Duration(minutes: 2));
      expect(await center.post(make()), isTrue);
    });

    test('fault cooldown is 6 hours', () async {
      final center = makeCenter();
      VehicleNotification fault() => make(
            type: VehicleNotificationType.newFault,
            severity: NotificationSeverity.medium,
            dedupeKey: 'fault:new:P0301',
          );
      expect(await center.post(fault()), isTrue);
      now = now.add(const Duration(hours: 5, minutes: 59));
      expect(await center.post(fault()), isFalse);
      now = now.add(const Duration(minutes: 2));
      expect(await center.post(fault()), isTrue);
    });

    test('per-type cooldown table', () {
      expect(NotificationCenter.cooldownFor(VehicleNotificationType.newFault),
          const Duration(hours: 6));
      expect(
          NotificationCenter.cooldownFor(
              VehicleNotificationType.chargingSystemSuspected),
          const Duration(minutes: 30));
      expect(
          NotificationCenter.cooldownFor(
              VehicleNotificationType.maintenanceOverdue),
          const Duration(hours: 24));
      expect(
          NotificationCenter.cooldownFor(
              VehicleNotificationType.deviceDisconnected),
          const Duration(minutes: 10));
      expect(
          NotificationCenter.cooldownFor(
              VehicleNotificationType.baselineDeviation),
          const Duration(hours: 24));
    });

    test('deleting a notification does not reset its cooldown', () async {
      final center = makeCenter();
      final first = make();
      await center.post(first);
      await center.delete(first.id);
      expect(center.notifications, isEmpty);
      expect(await center.post(make()), isFalse);
    });

    test('the same id is never posted twice', () async {
      final center = makeCenter();
      expect(await center.post(make(id: 'x', dedupeKey: 'a')), isTrue);
      expect(await center.post(make(id: 'x', dedupeKey: 'b')), isFalse);
    });
  });

  group('rate limit', () {
    test('at most 5 non-critical per vehicle per rolling 10 minutes', () async {
      final center = makeCenter();
      for (var i = 0; i < 5; i++) {
        expect(await center.post(make(dedupeKey: 'k$i')), isTrue);
        now = now.add(const Duration(minutes: 1));
      }
      expect(await center.post(make(dedupeKey: 'k5')), isFalse);
      // مركبة أخرى غير متأثرة.
      expect(await center.post(make(vehicleId: 'v2', dedupeKey: 'k5')), isTrue);
      // النافذة متحركة: بعد خروج أول نشر (t+10) يتاح مكان واحد.
      now = DateTime.utc(2026, 12, 1, 9, 10);
      expect(await center.post(make(dedupeKey: 'k6')), isTrue);
      expect(await center.post(make(dedupeKey: 'k7')), isFalse);
    });

    test('critical bypasses the rate limit but not dedupe', () async {
      final center = makeCenter();
      for (var i = 0; i < 5; i++) {
        await center.post(make(dedupeKey: 'k$i'));
      }
      expect(await center.post(make(dedupeKey: 'k5')), isFalse);
      VehicleNotification critical() => make(
            type: VehicleNotificationType.criticalFault,
            severity: NotificationSeverity.critical,
            dedupeKey: 'fault:critical:P0420',
          );
      expect(await center.post(critical()), isTrue);
      expect(await center.post(critical()), isFalse);
    });

    test('a rate-limited candidate can post once the window frees up',
        () async {
      final center = makeCenter();
      for (var i = 0; i < 5; i++) {
        await center.post(make(dedupeKey: 'k$i'));
      }
      expect(await center.post(make(dedupeKey: 'late')), isFalse);
      now = now.add(const Duration(minutes: 10));
      // لم يُسجَّل في سجل منع التكرار لأنه لم يُنشر.
      expect(await center.post(make(dedupeKey: 'late')), isTrue);
    });
  });

  group('preferences', () {
    test('disabled types are suppressed and re-enabling restores', () async {
      final center = makeCenter();
      await center.load();
      expect(center.isEnabled(VehicleNotificationType.highCoolantTemp), isTrue);
      await center.setEnabled(VehicleNotificationType.highCoolantTemp, false);
      expect(center.enabled[VehicleNotificationType.highCoolantTemp], isFalse);
      expect(center.enabled, hasLength(VehicleNotificationType.values.length));
      expect(await center.post(make()), isFalse);
      await center.setEnabled(VehicleNotificationType.highCoolantTemp, true);
      expect(await center.post(make()), isTrue);
    });
  });

  group('read state & management', () {
    test('unread counts, markRead, markAllRead scoped by vehicle', () async {
      final center = makeCenter();
      await center.post(make(id: 'a', vehicleId: 'v1', dedupeKey: 'a'));
      await center.post(make(id: 'b', vehicleId: 'v2', dedupeKey: 'b'));
      await center.post(make(
        id: 'c',
        vehicleId: null,
        type: VehicleNotificationType.deviceDisconnected,
        severity: NotificationSeverity.low,
        dedupeKey: 'device:disconnected',
      ));
      expect(center.unreadCount, 3);
      // تنبيهات مستوى الجهاز تظهر لكل مركبة.
      expect(center.unreadFor('v1'), 2);
      expect(center.forVehicle('v2').map((n) => n.id).toSet(), {'b', 'c'});

      await center.markRead('a');
      expect(center.unreadFor('v1'), 1);

      await center.markAllRead(vehicleId: 'v1');
      expect(center.unreadFor('v1'), 0);
      expect(center.unreadCount, 1); // b لم يتأثر
      await center.markAllRead();
      expect(center.unreadCount, 0);
    });

    test('newest first, clearAll by vehicle, history cap', () async {
      final center = makeCenter(historyCap: 3);
      for (var i = 0; i < 4; i++) {
        await center.post(make(
            id: 'n$i', dedupeKey: 'k$i', vehicleId: i.isEven ? 'v1' : 'v2'));
        now = now.add(const Duration(minutes: 3));
      }
      expect(
          center.notifications.map((n) => n.id).toList(), ['n3', 'n2', 'n1']);
      await center.clearAll(vehicleId: 'v2');
      expect(center.notifications.map((n) => n.id).toList(), ['n2']);
      await center.clearAll();
      expect(center.notifications, isEmpty);
    });

    test('postAll returns the number actually posted', () async {
      final center = makeCenter();
      final count = await center.postAll([
        make(dedupeKey: 'x'),
        make(dedupeKey: 'x'),
        make(dedupeKey: 'y'),
      ]);
      expect(count, 2);
    });
  });

  group('backend ingest', () {
    test('parses tolerant payloads, forces backend origin, dedupes by id',
        () async {
      final center = makeCenter();
      final payload = <Map<String, dynamic>>[
        {
          'id': 'srv-1',
          'vehicle_id': 'v1',
          'type': 'health_score_dropped',
          'severity': 'high',
          'title': 'انخفاض الدرجة',
          'message': 'من 82 إلى 64',
          'created_at': '2026-12-01T08:00:00Z',
          'origin': 'local',
          'link': {'kind': 'healthScore', 'ref': 'v1'},
        },
        {'type': 'baselineDeviation', 'vehicleId': 'v1'},
        {'type': 'not_a_type', 'id': 'srv-x'},
        {'id': 'srv-3'},
      ];
      expect(await center.ingestBackend(payload), 2);
      final first = center.notifications.firstWhere((n) => n.id == 'srv-1');
      expect(first.origin, NotificationOrigin.backend);
      expect(first.type, VehicleNotificationType.healthScoreDropped);
      expect(first.severity, NotificationSeverity.high);
      expect(first.body, 'من 82 إلى 64');
      expect(first.link?.kind, NotificationLinkKind.healthScore);
      expect(first.read, isFalse);

      final minimal = center.notifications.firstWhere(
          (n) => n.type == VehicleNotificationType.baselineDeviation);
      expect(minimal.title, VehicleNotificationType.baselineDeviation.label);
      expect(minimal.severity,
          VehicleNotificationType.baselineDeviation.defaultSeverity);

      // إعادة المزامنة بنفس الحمولة لا تضيف شيئاً (حتى بلا معرّف صريح).
      expect(await center.ingestBackend(payload), 0);
    });

    test('a deleted backend notification does not come back', () async {
      final center = makeCenter();
      final payload = <Map<String, dynamic>>[
        {
          'id': 'srv-9',
          'vehicleId': 'v1',
          'type': 'baselineDeviation',
          'createdAt': '2026-12-01T07:00:00Z',
        },
      ];
      expect(await center.ingestBackend(payload), 1);
      await center.delete('srv-9');
      expect(await center.ingestBackend(payload), 0);
    });

    test('disabled types are skipped on ingest', () async {
      final center = makeCenter();
      await center.setEnabled(
          VehicleNotificationType.healthScoreDropped, false);
      expect(
        await center.ingestBackend([
          {
            'id': 'srv-2',
            'type': 'healthScoreDropped',
            'createdAt': '2026-12-01T07:00:00Z',
          },
        ]),
        0,
      );
    });
  });

  group('persistence', () {
    test('round-trip: items, read state, preferences and dedupe ledger',
        () async {
      final a = makeCenter();
      await a.post(make(
        id: 'p1',
        dedupeKey: 'sensor:coolant_high',
        link: const NotificationLink(
            kind: NotificationLinkKind.sensor, ref: 'coolant_c'),
      ));
      now = now.add(const Duration(minutes: 1));
      await a.post(make(
        id: 'p2',
        type: VehicleNotificationType.newFault,
        severity: NotificationSeverity.medium,
        dedupeKey: 'fault:new:P0301',
      ));
      await a.markRead('p1');
      await a.setEnabled(VehicleNotificationType.maintenanceUpcoming, false);
      a.dispose();

      final b = makeCenter();
      await b.load();
      expect(b.loadIssue, isNull);
      expect(b.notifications.map((n) => n.id).toList(), ['p2', 'p1']);
      final p1 = b.notifications.last;
      expect(p1.read, isTrue);
      expect(
          p1.link,
          const NotificationLink(
              kind: NotificationLinkKind.sensor, ref: 'coolant_c'));
      expect(p1.createdAt, DateTime.utc(2026, 12, 1, 9));
      expect(b.isEnabled(VehicleNotificationType.maintenanceUpcoming), isFalse);
      expect(b.unreadCount, 1);
      // سجل منع التكرار محفوظ عبر إعادة التشغيل.
      expect(
          await b.post(make(
              dedupeKey: 'fault:new:P0301',
              type: VehicleNotificationType.newFault)),
          isFalse);
    });

    test('corrupt JSON is backed up, reported, and not silently wiped',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        NotificationCenter.itemsKey: '[{"id": "broken",',
        NotificationCenter.preferencesKey: 'nope',
      });
      final center = makeCenter();
      await center.load();
      expect(center.notifications, isEmpty);
      expect(center.loadIssue, isNotNull);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(
            NotificationCenter.backupKeyFor(NotificationCenter.itemsKey)),
        '[{"id": "broken",',
      );
      expect(
        prefs.getString(
            NotificationCenter.backupKeyFor(NotificationCenter.preferencesKey)),
        'nope',
      );

      // الكتابة اللاحقة لا تمس النسخة الاحتياطية.
      await center.post(make());
      expect(
        prefs.getString(
            NotificationCenter.backupKeyFor(NotificationCenter.itemsKey)),
        '[{"id": "broken",',
      );
      final saved = jsonDecode(prefs.getString(NotificationCenter.itemsKey)!);
      expect(saved, hasLength(1));

      center.clearLoadIssue();
      expect(center.loadIssue, isNull);
    });

    test('individually corrupt items are skipped and the raw list backed up',
        () async {
      final good = make(id: 'ok').toJson();
      final raw = jsonEncode([
        good,
        {'type': 'nope'},
        42,
      ]);
      SharedPreferences.setMockInitialValues(<String, Object>{
        NotificationCenter.itemsKey: raw,
      });
      final center = makeCenter();
      await center.load();
      expect(center.notifications.map((n) => n.id), ['ok']);
      expect(center.loadIssue, isNotNull);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(
            NotificationCenter.backupKeyFor(NotificationCenter.itemsKey)),
        raw,
      );
    });

    test('valid JSON of the wrong shape is backed up, not overwritten silently',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        NotificationCenter.itemsKey: '{"items": []}',
      });
      final center = makeCenter();
      await center.load();
      expect(center.loadIssue, isNotNull);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(
            NotificationCenter.backupKeyFor(NotificationCenter.itemsKey)),
        '{"items": []}',
      );
    });

    test('unavailable storage: works in memory, never throws, never writes',
        () async {
      final center = NotificationCenter(
        clock: () => now,
        preferencesLoader: () async => throw StateError('no platform'),
      );
      await center.load();
      expect(center.isLoaded, isTrue);
      expect(center.loadIssue, isNotNull);
      expect(await center.post(make()), isTrue);
      expect(await center.post(make()), isFalse);
      await center.markAllRead();
      expect(center.unreadCount, 0);
    });
  });
}
