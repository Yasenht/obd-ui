/// كشف تغيّر الأعطال بين فحصين متتاليين.
///
/// يستخدمه الفحص التلقائي الدوري ليقرر هل يُحفظ سجل جديد: لا تُنشأ جلسة
/// فحص جديدة إن بقيت الأكواد وحالاتها كما هي (منع السجلات المكررة).
library;

import '../models/diagnostic_scan.dart';
import '../models/vehicle_health.dart';

/// ترتيب حالات الكود (الأعلى = الأقوى): دائم > مؤكد/مخزّن > معلّق > غيره.
int dtcStateRank(DtcState state) => switch (state) {
      DtcState.permanent => 4,
      DtcState.confirmed => 3,
      DtcState.stored => 3,
      DtcState.pending => 2,
      _ => 1,
    };

/// لقطة الأكواد النشطة في فحص واحد: كود → أقوى حالة ظهر بها.
class DtcSnapshot {
  const DtcSnapshot({required this.states, required this.at});

  final Map<String, DtcState> states;
  final DateTime at;

  Set<String> get codes => states.keys.toSet();
  bool get isEmpty => states.isEmpty;

  /// أقوى حالة لكل كود من قائمة قراءات (قد يتكرر الكود بحالات/وحدات).
  static Map<String, DtcState> strongestStates(Iterable<ScannedDtc> dtcs) {
    final states = <String, DtcState>{};
    for (final item in dtcs) {
      final code = item.code.trim().toUpperCase();
      if (code.isEmpty) continue;
      final current = states[code];
      if (current == null || dtcStateRank(item.state) > dtcStateRank(current)) {
        states[code] = item.state;
      }
    }
    return states;
  }

  factory DtcSnapshot.fromScan(Iterable<ScannedDtc> dtcs, DateTime at) =>
      DtcSnapshot(states: strongestStates(dtcs), at: at.toUtc());

  /// من قوائم الأكواد كما تحفظها جلسة الفحص (المخزّن/المعلّق/الدائم).
  factory DtcSnapshot.fromCodeLists({
    required Iterable<String> stored,
    Iterable<String> pending = const <String>[],
    Iterable<String> permanent = const <String>[],
    required DateTime at,
  }) {
    return DtcSnapshot.fromScan(<ScannedDtc>[
      for (final code in pending)
        ScannedDtc(code: code, state: DtcState.pending, sourceMode: '07'),
      for (final code in stored)
        ScannedDtc(code: code, state: DtcState.stored, sourceMode: '03'),
      for (final code in permanent)
        ScannedDtc(code: code, state: DtcState.permanent, sourceMode: '0A'),
    ], at);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'at': at.toUtc().toIso8601String(),
        'states': <String, String>{
          for (final entry in states.entries) entry.key: entry.value.name,
        },
      };

  static DtcSnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final at = DateTime.tryParse('${raw['at']}');
    final states = raw['states'];
    if (at == null || states is! Map) return null;
    final parsed = <String, DtcState>{};
    for (final entry in states.entries) {
      final state = DtcState.values
          .where((value) => value.name == '${entry.value}')
          .firstOrNull;
      final code = '${entry.key}'.trim().toUpperCase();
      if (state == null || code.isEmpty) return null;
      parsed[code] = state;
    }
    return DtcSnapshot(states: parsed, at: at.toUtc());
  }
}

class DtcStatusChange {
  const DtcStatusChange(this.code, this.from, this.to);

  final String code;
  final DtcState from;
  final DtcState to;

  /// انتقال إلى حالة أقوى (معلّق → مؤكد → دائم).
  bool get escalated => dtcStateRank(to) > dtcStateRank(from);

  @override
  String toString() => '$code: ${from.name}→${to.name}';
}

class DtcChangeSet {
  const DtcChangeSet({
    required this.appeared,
    required this.resolved,
    required this.statusChanges,
  });

  /// أكواد ظهرت في هذا الفحص ولم تكن في السابق.
  final Set<String> appeared;

  /// أكواد كانت في الفحص السابق واختفت الآن.
  final Set<String> resolved;

  /// أكواد باقية تغيّرت حالتها.
  final List<DtcStatusChange> statusChanges;

  bool get hasChanges =>
      appeared.isNotEmpty || resolved.isNotEmpty || statusChanges.isNotEmpty;

  List<DtcStatusChange> get escalations =>
      statusChanges.where((change) => change.escalated).toList();

  static const DtcChangeSet none = DtcChangeSet(
    appeared: <String>{},
    resolved: <String>{},
    statusChanges: <DtcStatusChange>[],
  );

  @override
  String toString() =>
      'DtcChangeSet(+$appeared, -$resolved, ~$statusChanges)';
}

/// لقطة الفحص بعد الإبقاء على ما لم يتأكد زواله.
///
/// غياب كود في فحص واحد ليس دليلاً على زواله: قد لا ترد المركبة على أحد
/// الأوضاع، أو تتأخر وحدة تحكم. يبقى الكود (أو حالته الأقوى) حين:
/// - لم يُقرأ وضع حالته في هذا الفحص ([unread])، أو
/// - قُرئ وغاب أقل من [needed] مرات متتالية ([misses]، تُحدَّث هنا).
/// ظهور كود أو تصاعد حالته لا ينتظر شيئاً.
DtcSnapshot holdUnconfirmed(
  DtcSnapshot? previous,
  DtcSnapshot current, {
  required Set<DtcState> unread,
  required Map<String, int> misses,
  int needed = 2,
}) {
  final states = Map<String, DtcState>.of(current.states);
  misses.removeWhere(
      (code, _) => !(previous?.states.containsKey(code) ?? false));
  for (final MapEntry(key: code, value: before)
      in (previous?.states ?? const <String, DtcState>{}).entries) {
    final now = states[code];
    if (now != null && dtcStateRank(now) >= dtcStateRank(before)) {
      misses.remove(code);
      continue;
    }
    if (!unread.contains(before)) {
      final count = (misses[code] ?? 0) + 1;
      if (count >= needed) {
        misses.remove(code);
        continue;
      }
      misses[code] = count;
    }
    states[code] = before;
  }
  return DtcSnapshot(states: states, at: current.at);
}

/// الفرق بين لقطتين. بلا لقطة سابقة: كل كود حالي "ظاهر".
DtcChangeSet diffDtcSnapshots(DtcSnapshot? previous, DtcSnapshot current) {
  final before = previous?.states ?? const <String, DtcState>{};
  final now = current.states;
  final changes = <DtcStatusChange>[];
  for (final entry in now.entries) {
    final old = before[entry.key];
    if (old != null && dtcStateRank(old) != dtcStateRank(entry.value)) {
      changes.add(DtcStatusChange(entry.key, old, entry.value));
    }
  }
  return DtcChangeSet(
    appeared: now.keys.where((code) => !before.containsKey(code)).toSet(),
    resolved: before.keys.where((code) => !now.containsKey(code)).toSet(),
    statusChanges: changes,
  );
}
