import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/data/health_record_repository.dart';
import 'package:drive_scope/data/pending_submission_queue.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String vid = 'vehicle:veh_42';

PendingSubmission item(
  String id, {
  String kind = PendingSubmissionKind.trip,
  Map<String, dynamic>? payload,
  DateTime? createdAt,
}) {
  return PendingSubmission(
    id: id,
    kind: kind,
    vehicleId: vid,
    payload: payload ?? <String, dynamic>{'trip_id': id},
    createdAt: createdAt ?? DateTime.utc(2026, 11, 1),
  );
}

HealthApiException apiError(HealthApiErrorKind kind) =>
    HealthApiException('خطأ ${kind.name}', kind: kind);

class _CountingPreferences extends Fake implements SharedPreferences {
  _CountingPreferences(this.inner);
  final SharedPreferences inner;
  int writes = 0;

  @override
  String? getString(String key) => inner.getString(key);
  @override
  Future<bool> setString(String key, String value) {
    writes++;
    return inner.setString(key, value);
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 1, 10);

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  PendingSubmissionQueue queue({int maxItems = 300}) =>
      PendingSubmissionQueue(clock: () => now, maxItems: maxItems);

  test('يحفظ العناصر ويعيد تحميلها بالترتيب نفسه', () async {
    final first = queue();
    await first.enqueue(item('t2', createdAt: DateTime.utc(2026, 11, 2)));
    await first.enqueue(item('t1', createdAt: DateTime.utc(2026, 11, 1)));
    expect(first.items.map((e) => e.id), <String>['t1', 't2']);

    final reloaded = queue();
    await reloaded.load();
    expect(reloaded.loadIssue, isNull);
    expect(reloaded.pendingCount, 2);
    expect(reloaded.items.map((e) => e.id), <String>['t1', 't2']);
    expect(reloaded.items.first.payload, <String, dynamic>{'trip_id': 't1'});
  });

  test('enqueue بالمعرّف نفسه يستبدل الحمولة دون تكرار', () async {
    final q = queue();
    await q.enqueue(item('plan',
        kind: PendingSubmissionKind.maintenancePlan,
        payload: <String, dynamic>{'v': 1}));
    await q.enqueue(item('plan',
        kind: PendingSubmissionKind.maintenancePlan,
        payload: <String, dynamic>{'v': 2},
        createdAt: DateTime.utc(2026, 11, 30)));
    expect(q.pendingCount, 1);
    expect(q.items.single.payload, <String, dynamic>{'v': 2});
    expect(q.items.single.createdAt, DateTime.utc(2026, 11, 1));
  });

  test('flush يرسل بترتيب FIFO ويحذف الناجح', () async {
    final q = queue();
    await q.enqueue(item('a', createdAt: DateTime.utc(2026, 11, 1)));
    await q.enqueue(item('b', createdAt: DateTime.utc(2026, 11, 2)));
    final sent = <String>[];
    final count = await q.flush((s) async => sent.add(s.id), now: now);
    expect(count, 2);
    expect(sent, <String>['a', 'b']);
    expect(q.pendingCount, 0);

    final reloaded = queue();
    await reloaded.load();
    expect(reloaded.pendingCount, 0);
  });

  test('إرسال قائمة طويلة لا يعيد كتابتها بعد كل عنصر، ولا يبقى منها شيء',
      () async {
    final prefs = _CountingPreferences(await SharedPreferences.getInstance());
    final q = PendingSubmissionQueue(
        clock: () => now, preferencesLoader: () async => prefs);
    // إضافات متتالية: كتابة واحدة تكفي ما انتظر منها.
    await Future.wait([for (var i = 0; i < 40; i++) q.enqueue(item('t$i'))]);
    expect(prefs.writes, lessThan(5));
    final reloaded = queue();
    await reloaded.load();
    expect(reloaded.pendingCount, 40);

    prefs.writes = 0;
    expect(await q.flush((_) async {}), 40);
    expect(prefs.writes, lessThan(5));
    final after = queue();
    await after.load();
    expect(after.pendingCount, 0);
  });

  test('نقطة نهاية غير منشورة: يبقى العنصر مع تأجيل 24 ساعة', () async {
    final q = queue();
    await q.enqueue(item('a'));
    final count = await q.flush(
        (_) async => throw apiError(HealthApiErrorKind.endpointUnavailable),
        now: now);
    expect(count, 0);
    expect(q.pendingCount, 1);
    expect(q.failedCount, 0);
    final pending = q.items.single;
    expect(pending.attempts, 1);
    expect(pending.lastErrorKind, 'endpointUnavailable');
    expect(pending.nextAttemptAt, now.add(const Duration(hours: 24)));

    var calls = 0;
    await q.flush((_) async => calls++,
        now: now.add(const Duration(hours: 23)));
    expect(calls, 0);
    await q.flush((_) async => calls++,
        now: now.add(const Duration(hours: 24)));
    expect(calls, 1);
    expect(q.pendingCount, 0);
  });

  test('رفض التحقق ينقل العنصر إلى failed، وretryFailed يعيده', () async {
    final q = queue();
    await q.enqueue(item('a'));
    await q.enqueue(item('b', createdAt: DateTime.utc(2026, 11, 2)));
    final sent = <String>[];
    await q.flush((s) async {
      if (s.id == 'a') throw apiError(HealthApiErrorKind.validation);
      sent.add(s.id);
    }, now: now);

    expect(sent, <String>['b']);
    expect(q.pendingCount, 0);
    expect(q.failed.single.id, 'a');
    expect(q.failed.single.lastError, 'خطأ validation');
    expect(q.failed.single.failedAt, now);

    final reloaded = queue();
    await reloaded.load();
    expect(reloaded.failed.single.id, 'a');

    expect(await reloaded.retryFailed('a'), isTrue);
    expect(reloaded.failedCount, 0);
    expect(reloaded.items.single.attempts, 0);
    expect(reloaded.items.single.lastError, isNull);
    expect(await reloaded.retryFailed('missing'), isFalse);
  });

  test('discard يحذف العنصر نهائياً', () async {
    final q = queue();
    await q.enqueue(item('a'));
    expect(await q.discard('a'), isTrue);
    expect(await q.discard('a'), isFalse);
    expect(q.pendingCount, 0);
  });

  test('خطأ الشبكة يؤجل أُسّياً ويوقف الدورة الحالية', () async {
    final q = queue();
    await q.enqueue(item('a', createdAt: DateTime.utc(2026, 11, 1)));
    await q.enqueue(item('b', createdAt: DateTime.utc(2026, 11, 2)));
    var calls = 0;
    await q.flush((_) async {
      calls++;
      throw apiError(HealthApiErrorKind.network);
    }, now: now);
    expect(calls, 1);
    expect(q.items.first.nextAttemptAt, now.add(const Duration(seconds: 30)));
    expect(q.items.last.attempts, 0);
  });

  test('خطأ الخادم يؤجل ويكمل بقية العناصر', () async {
    final q = queue();
    await q.enqueue(item('a', createdAt: DateTime.utc(2026, 11, 1)));
    await q.enqueue(item('b', createdAt: DateTime.utc(2026, 11, 2)));
    final sent = <String>[];
    await q.flush((s) async {
      if (s.id == 'a') throw apiError(HealthApiErrorKind.server);
      sent.add(s.id);
    }, now: now);
    expect(sent, <String>['b']);
    expect(q.items.single.id, 'a');
    expect(q.items.single.attempts, 1);
  });

  test('التأجيل الأُسّي محدود بـ 6 ساعات', () {
    final q = queue();
    expect(q.backoffFor(1), const Duration(seconds: 30));
    expect(q.backoffFor(2), const Duration(minutes: 1));
    expect(q.backoffFor(5), const Duration(minutes: 8));
    expect(q.backoffFor(12), const Duration(hours: 6));
    expect(q.backoffFor(100), const Duration(hours: 6));
  });

  test('HealthRepositoryException يُصنّف حسب رمز الحالة', () async {
    final q = queue();
    await q.enqueue(item('scan-404', kind: PendingSubmissionKind.scan));
    await q.enqueue(item('scan-422',
        kind: PendingSubmissionKind.scan,
        createdAt: DateTime.utc(2026, 11, 2)));
    await q.flush((s) async {
      throw HealthRepositoryException('x',
          statusCode: s.id == 'scan-404' ? 404 : 422);
    }, now: now);
    expect(q.items.single.id, 'scan-404');
    expect(q.items.single.nextAttemptAt, now.add(const Duration(hours: 24)));
    expect(q.failed.single.id, 'scan-422');
  });

  test('JSON التالف يُحفظ احتياطياً ويُبلَّغ عنه', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      PendingSubmissionQueue.storageKey: '{not json',
    });
    final q = queue();
    await q.load();
    expect(q.loadIssue, isNotNull);
    expect(q.pendingCount, 0);
    final prefs = await SharedPreferences.getInstance();
    expect(
        prefs.getString(PendingSubmissionQueue.backupKeyFor(
            PendingSubmissionQueue.storageKey)),
        '{not json');

    await q.enqueue(item('a'));
    expect(prefs.getString(PendingSubmissionQueue.storageKey), contains('"a"'));
  });

  test('العناصر التالفة تُتجاوز مع حفظ النسخة الخام', () async {
    final raw = jsonEncode(<String, dynamic>{
      'v': PendingSubmissionQueue.schemaVersion,
      'pending': <Object>[
        item('ok').toJson(),
        <String, dynamic>{'id': 'broken'},
      ],
      'failed': <Object>[],
    });
    SharedPreferences.setMockInitialValues(
        <String, Object>{PendingSubmissionQueue.storageKey: raw});
    final q = queue();
    await q.load();
    expect(q.items.single.id, 'ok');
    expect(q.loadIssue, contains('1'));
    final prefs = await SharedPreferences.getInstance();
    expect(
        prefs.getString(PendingSubmissionQueue.backupKeyFor(
            PendingSubmissionQueue.storageKey)),
        raw);
  });

  test('تجاوز الحد يقص أقدم العناصر غير الفاشلة مع تحذير', () async {
    final q = queue(maxItems: 3);
    await q.enqueue(item('f', createdAt: DateTime.utc(2026, 10, 1)));
    await q.flush((_) async => throw apiError(HealthApiErrorKind.validation),
        now: now);
    expect(q.failedCount, 1);

    await q.enqueue(item('a', createdAt: DateTime.utc(2026, 11, 1)));
    await q.enqueue(item('b', createdAt: DateTime.utc(2026, 11, 2)));
    expect(q.warning, isNull);
    await q.enqueue(item('c', createdAt: DateTime.utc(2026, 11, 3)));

    expect(q.items.map((e) => e.id), <String>['b', 'c']);
    expect(q.failed.single.id, 'f');
    expect(q.warning, isNotNull);
    expect(q.warning, contains('1'));
    q.clearWarning();
    expect(q.warning, isNull);
  });

  test('استبدال الحمولة أثناء الإرسال يُبقي الحمولة الجديدة', () async {
    final q = queue();
    await q.enqueue(item('plan', payload: <String, dynamic>{'v': 1}));
    final gate = Completer<void>();
    final sentPayloads = <Object?>[];
    final flushing = q.flush((s) async {
      sentPayloads.add(s.payload['v']);
      await gate.future;
    }, now: now);
    await Future<void>.delayed(Duration.zero);
    expect(q.flushing, isTrue);
    await q.enqueue(item('plan', payload: <String, dynamic>{'v': 2}));
    gate.complete();
    expect(await flushing, 1);

    expect(sentPayloads, <Object?>[1]);
    expect(q.items.single.payload, <String, dynamic>{'v': 2});
    await q.flush((s) async => sentPayloads.add(s.payload['v']), now: now);
    expect(sentPayloads, <Object?>[1, 2]);
    expect(q.pendingCount, 0);
  });

  test('استدعاء flush متزامن يتشارك الدورة الجارية', () async {
    final q = queue();
    await q.enqueue(item('a'));
    var calls = 0;
    final gate = Completer<void>();
    final first = q.flush((_) async {
      calls++;
      await gate.future;
    }, now: now);
    final second = q.flush((_) async => calls++, now: now);
    gate.complete();
    expect(await first, 1);
    expect(await second, 1);
    expect(calls, 1);
  });
}
