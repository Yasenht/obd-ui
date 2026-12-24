/// حالة قراءة حية واحدة في لوحة البيانات الحية: آخر قيمة وتوقيتها،
/// الحد الأدنى/الأعلى/المتوسط منذ بدء الجلسة، وسجل قصير للرسوم.
library;

import '../obd_pid_catalog.dart';

class LivePoint {
  const LivePoint(this.at, this.value);
  final DateTime at;
  final num value;
}

class LiveValue {
  LiveValue({
    required this.key,
    required this.label,
    required this.unit,
    required num value,
    required DateTime at,
    this.category,
    this.pid,
    this.source = 'ecu',
    this.decimals = 1,
  })  : _value = value,
        _at = at,
        _min = value,
        _max = value,
        _sum = value.toDouble(),
        _count = 1 {
    _history.add(LivePoint(at, value));
  }

  /// سجل محدود (≈ 10 دقائق بفترة 2 ث) — ذاكرة ثابتة مهما طالت الجلسة.
  static const int historyLimit = 300;

  final String key;
  final String label;
  final String unit;
  final PidCategory? category;
  final int? pid;

  /// 'ecu' (PID من وحدة التحكم)، 'adapter' (مقاس بجهاز Freematics)، أو
  /// 'calculated' (محسوب من قيم مقاسة).
  final String source;
  final int decimals;

  num _value;
  DateTime _at;
  num _min;
  num _max;
  double _sum;
  int _count;
  final List<LivePoint> _history = <LivePoint>[];

  num get value => _value;
  DateTime get updatedAt => _at;
  num get min => _min;
  num get max => _max;
  double get average => _sum / _count;
  int get count => _count;
  List<LivePoint>? _historyView;

  /// عرض ثابت الهوية للسجل حتى تُحدَّث القراءة: الرسّامون يقارنون الهوية
  /// في shouldRepaint فلا يُعاد الرسم في كل إعادة بناء بلا قراءة جديدة.
  List<LivePoint> get history => _historyView ??= List.unmodifiable(_history);

  List<double>? _chart;

  /// قيم [history] للرسم، بهوية ثابتة مثلها.
  List<double> get chartValues => _chart ??=
      List.unmodifiable(_history.map((point) => point.value.toDouble()));

  void update(num value, DateTime at) {
    _value = value;
    _at = at;
    if (value < _min) _min = value;
    if (value > _max) _max = value;
    _sum += value;
    _count++;
    _history.add(LivePoint(at, value));
    if (_history.length > historyLimit) _history.removeAt(0);
    _historyView = null;
    _chart = null;
  }

  /// قراءة قديمة: لم تُحدَّث خلال [staleAfter] (تُعرض بعلامة "قديمة").
  bool isStaleAt(DateTime now, Duration staleAfter) =>
      now.difference(_at) > staleAfter;

  String format(num v) {
    if (v is int || v == v.roundToDouble() && decimals == 0) {
      return v.round().toString();
    }
    return v.toStringAsFixed(decimals);
  }

  String get formatted => format(_value);
}
