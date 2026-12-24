/// مقارنة فحصين محفوظين لمركبة واحدة: ما اختفى وما بقي وما ظهر.
///
/// اختفاء كود لا يعني إصلاحه: قد يكون رمزه مُسح فقط. لا يُعدّ الاختفاء مؤكداً
/// إلا بعد أن تكمل المركبة اختباراتها الذاتية (الجاهزية)، وهي تعود إلى «غير
/// مكتمل» مع كل مسح. محلي وبلا شبكة.
library;

import '../models/diagnostic_scan.dart';
import '../models/vehicle_health.dart';
import '../obd_protocol.dart';

enum FaultFate {
  /// اختفى، ولم تكمل المركبة اختباراتها بعد.
  waiting,

  /// اختفى، وأكملت المركبة كل اختباراتها.
  confirmed,

  /// اختفى، ولا تشمله الاختبارات الذاتية (ABS، الوسائد، الشبكة).
  notTestable,
  stayed,
  appeared,

  /// لم يُقرأ وضع هذا الكود في أحد الفحصين.
  notComparable,
}

class ComparedFault {
  const ComparedFault(this.code, this.fate);

  final String code;
  final FaultFate fate;
}

/// ما يلزم المقارنة من جلسة محفوظة.
class ScanFaults {
  ScanFaults._({
    required this.states,
    required this.udsOnly,
    required this.readStates,
    required this.udsRead,
    required this.testsComplete,
    required this.testsIncomplete,
    required this.testsReported,
    this.kmSinceClear,
    this.warmUpsSinceClear,
  });

  /// كود → كل الحالات التي ظهر بها.
  final Map<String, Set<DtcState>> states;

  /// أكواد لم تأتِ إلا من قراءة UDS المحسّنة.
  final Set<String> udsOnly;

  /// الحالات التي ردت المركبة عن وضعها في هذا الفحص.
  final Set<DtcState> readStates;
  final bool udsRead;

  final List<String> testsComplete;
  final List<String> testsIncomplete;
  final bool testsReported;
  final num? kmSinceClear;
  final num? warmUpsSinceClear;

  int get testsTotal => testsComplete.length + testsIncomplete.length;

  /// المراقبات المستمرة تُعلن مكتملة فور المسح في مركبات كثيرة، فلا تكفي
  /// وحدها دليلاً على أن المركبة اختبرت نفسها.
  bool get testsPassed =>
      testsReported &&
      testsIncomplete.isEmpty &&
      testsComplete
          .any((name) => !ObdParser.continuousReadinessTests.contains(name));

  factory ScanFaults.fromSession(DiagnosticScanSession session) {
    final details = session.details ?? const <String, dynamic>{};
    final states = <String, Set<DtcState>>{};
    final sources = <String, Set<String>>{};
    void add(String code, DtcState state, String source) {
      final value = code.trim().toUpperCase();
      if (value.isEmpty) return;
      states.putIfAbsent(value, () => <DtcState>{}).add(state);
      sources.putIfAbsent(value, () => <String>{}).add(source);
    }

    // تفاصيل الفحص هي ما قُرئ فعلاً؛ قوائم الجلسة قد تضم ما أُبقي من قراءة
    // سابقة لأن وضعه لم يُقرأ.
    final raw = details['dtcs'];
    if (raw is List) {
      for (final item in raw) {
        final dtc = ScannedDtc.fromJson(item);
        if (dtc != null) add(dtc.code, dtc.state, dtc.sourceMode);
      }
    } else {
      for (final code in session.dtcCodes) {
        add(code, DtcState.stored, '03');
      }
      for (final code in session.pendingCodes) {
        add(code, DtcState.pending, '07');
      }
      for (final code in session.permanentCodes) {
        add(code, DtcState.permanent, '0A');
      }
    }

    return ScanFaults._(
      states: states,
      udsOnly: <String>{
        for (final entry in sources.entries)
          if (entry.value.every((source) => source == 'UDS19')) entry.key,
      },
      readStates: _readStates(session, details),
      udsRead: details['enhancedAttempted'] == true,
      testsReported: details['readinessReported'] == true,
      testsComplete: _names(details['readinessComplete']),
      testsIncomplete: _names(details['readinessIncomplete']),
      kmSinceClear: _number(details['distanceSinceClearKm']),
      warmUpsSinceClear: _number(details['warmUpsSinceClear']),
    );
  }

  static Set<DtcState> _readStates(
    DiagnosticScanSession session,
    Map<String, dynamic> details,
  ) {
    const byStep = <String, DtcState>{
      'dtc_stored': DtcState.stored,
      'dtc_pending': DtcState.pending,
      'dtc_permanent': DtcState.permanent,
    };
    final steps = details['steps'];
    if (steps is List) {
      return <DtcState>{
        for (final step in steps.whereType<Map>())
          if (byStep[step['id']] case final DtcState state)
            // رفض المركبة للوضع رد، لا قراءة فاشلة.
            if (const {'ok', 'empty', 'unsupported'}.contains(step['status']))
              state,
      };
    }
    final unread = details['unread'];
    if (unread is List) {
      return <DtcState>{
        for (final state in byStep.values)
          if (!unread.contains(state.name)) state,
      };
    }
    return <DtcState>{
      DtcState.stored,
      if (session.pendingCodes.isNotEmpty) DtcState.pending,
      if (session.permanentCodes.isNotEmpty) DtcState.permanent,
    };
  }

  static List<String> _names(Object? raw) => raw is List
      ? raw.whereType<String>().toList(growable: false)
      : const <String>[];

  static num? _number(Object? raw) =>
      raw is num && raw.isFinite && raw >= 0 ? raw : null;
}

class ScanComparison {
  const ScanComparison._({
    required this.faults,
    required this.after,
    required this.cleared,
    required this.permanentLeft,
  });

  /// كل كود ظهر في أحد الفحصين، مرتبة أبجدياً.
  final List<ComparedFault> faults;
  final ScanFaults after;

  /// مُسحت الأعطال بين الفحصين حسب عدّادات المركبة نفسها.
  final bool cleared;

  /// كود دائم باقٍ: المركبة نفسها لم تتأكد من زوال العطل بعد.
  final bool permanentLeft;

  List<String> codes(FaultFate fate) => <String>[
        for (final fault in faults)
          if (fault.fate == fate) fault.code,
      ];

  int count(FaultFate fate) => codes(fate).length;

  int get gone =>
      count(FaultFate.waiting) +
      count(FaultFate.confirmed) +
      count(FaultFate.notTestable);

  /// اختفى عطل ولا يمكن الجزم بإصلاحه.
  bool get unconfirmed =>
      count(FaultFate.waiting) + count(FaultFate.notTestable) > 0;

  /// جلسة تصلح طرفاً في المقارنة: نجحت وقُرئت فيها الأعطال المخزّنة.
  static bool usable(DiagnosticScanSession session) =>
      session.status != ScanStatus.failed &&
      session.mode != ScanMode.liveSnapshot &&
      session.mode != ScanMode.freezeFrame &&
      ScanFaults.fromSession(session).readStates.contains(DtcState.stored);

  /// الفحوص الصالحة الأقدم من [after] للمركبة نفسها، الأحدث أولاً.
  static List<DiagnosticScanSession> earlier(
    DiagnosticScanSession after,
    Iterable<DiagnosticScanSession> sessions,
  ) =>
      sessions
          .where((item) =>
              item.id != after.id &&
              item.vehicleId == after.vehicleId &&
              item.startedAt.isBefore(after.startedAt) &&
              usable(item))
          .toList()
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  /// آخر فحص سابق فيه أعطال، وإلا آخر فحص سابق.
  static DiagnosticScanSession? defaultBefore(
    DiagnosticScanSession after,
    Iterable<DiagnosticScanSession> sessions,
  ) {
    final candidates = earlier(after, sessions);
    return candidates
            .where((item) => ScanFaults.fromSession(item).states.isNotEmpty)
            .firstOrNull ??
        candidates.firstOrNull;
  }

  factory ScanComparison.of(
    DiagnosticScanSession beforeSession,
    DiagnosticScanSession afterSession,
  ) {
    final before = ScanFaults.fromSession(beforeSession);
    final after = ScanFaults.fromSession(afterSession);
    final codes = <String>{...before.states.keys, ...after.states.keys}.toList()
      ..sort();
    var permanentLeft = false;

    FaultFate fateOf(String code) {
      final was = before.states[code];
      final now = after.states[code];
      if (was == null) {
        return _couldSee(before, now!, uds: after.udsOnly.contains(code))
            ? FaultFate.appeared
            : FaultFate.notComparable;
      }
      if (now != null) {
        // بقي في السجل الدائم وحده: لم يعد العطل يظهر، والمركبة لم تتأكد.
        if (now.length == 1 && now.first == DtcState.permanent) {
          permanentLeft = true;
          return FaultFate.waiting;
        }
        return FaultFate.stayed;
      }
      if (!_couldSee(after, was, uds: before.udsOnly.contains(code))) {
        return FaultFate.notComparable;
      }
      if (!code.startsWith('P')) return FaultFate.notTestable;
      // العطل المؤكد قد يعود معلّقاً أولاً، فلا تأكيد دون قراءة المعلّقة.
      return after.testsPassed && after.readStates.contains(DtcState.pending)
          ? FaultFate.confirmed
          : FaultFate.waiting;
    }

    bool dropped(num? was, num? now) => was != null && now != null && now < was;

    final faults = [
      for (final code in codes) ComparedFault(code, fateOf(code))
    ];
    return ScanComparison._(
      faults: List.unmodifiable(faults),
      after: after,
      cleared: dropped(before.kmSinceClear, after.kmSinceClear) ||
          dropped(before.warmUpsSinceClear, after.warmUpsSinceClear),
      permanentLeft: permanentLeft,
    );
  }

  /// هل كان [scan] ليرى كوداً بهذه الحالات لو كان موجوداً؟
  static bool _couldSee(
    ScanFaults scan,
    Set<DtcState> states, {
    required bool uds,
  }) {
    if (uds) return scan.udsRead;
    return states.any((state) => switch (state) {
          DtcState.pending ||
          DtcState.permanent =>
            scan.readStates.contains(state),
          _ => scan.readStates.contains(DtcState.stored),
        });
  }
}
