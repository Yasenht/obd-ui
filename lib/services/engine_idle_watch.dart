/// هل المحرك متوقف منذ مدة تكفي لتهدئة المراقبة في الخلفية (DS-38)؟
///
/// لا يُحكم بالتوقف إلا بدليل: دوران وسرعة مقروءان وكلاهما صفر، أو وحدة تحكم
/// لا ترد. السرعة شرط لأن السيارة الهجينة تسير ومحركها متوقف. ودليل أقدم من
/// [evidenceFor] لا يُعتد به، فتعود المراقبة إلى سرعتها الكاملة.
class EngineIdleWatch {
  static const Duration idleAfter = Duration(minutes: 2);
  static const Duration evidenceFor = Duration(minutes: 1);

  DateTime? _since;
  DateTime? _seen;

  void update(DateTime now,
      {required num? rpm, required num? speed, bool ecuSilent = false}) {
    if ((rpm ?? 0) > 0 || (speed ?? 0) > 0) return reset();
    if (!ecuSilent && (rpm == null || speed == null)) return;
    if (!_recent(now)) _since = now;
    _seen = now;
  }

  bool _recent(DateTime now) =>
      _seen != null && now.difference(_seen!) <= evidenceFor;

  bool isIdle(DateTime now) =>
      _recent(now) && now.difference(_since!) >= idleAfter;

  void reset() => _since = _seen = null;
}
