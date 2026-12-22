import 'dart:async';

/// قاعدة تشتيت السائق (DS-34): متى تُعدّ السيارة متحركة لغرض إيقاف الكتابة
/// وتبسيط العرض، ومتى أكّد المستخدم أنه راكب.
///
/// - يبدأ القفل مع أول سرعة حديثة فوق حد الحركة.
/// - ينتهي بعد [release] من التوقف، فلا تتبدل الشاشة مع كل وقفة في الزحام.
/// - بلا قراءة سرعة حديثة ينتهي وحده: لا قفل بناءً على بيانات قديمة.
class DriveLock {
  DriveLock({required this.onChanged, required this.staleAfter});

  static const Duration release = Duration(seconds: 5);

  final void Function() onChanged;

  /// عمر آخر سرعة متحركة قبل أن تُعدّ غير معروفة.
  final Duration staleAfter;

  Timer? _timer;
  bool _releasing = false;
  bool _moving = false;
  bool get moving => _moving;

  bool _passenger = false;
  String? _vehicleId;
  String? _tripId;

  void onSpeed({required bool moving}) {
    if (moving) {
      _releasing = false;
      _schedule(staleAfter);
      if (_moving) return;
      _moving = true;
      onChanged();
    } else if (_moving && !_releasing) {
      _releasing = true;
      _schedule(release);
    }
  }

  void _schedule(Duration after) {
    _timer?.cancel();
    _timer = Timer(after, () {
      _releasing = false;
      _moving = false;
      onChanged();
    });
  }

  /// تأكيد الراكب لا ينتقل إلى مركبة أخرى.
  bool isPassenger(String? vehicleId) => _passenger && vehicleId == _vehicleId;

  void setPassenger(bool value, {String? vehicleId, String? tripId}) {
    if (value == isPassenger(vehicleId)) return;
    _passenger = value;
    _vehicleId = vehicleId;
    _tripId = tripId;
    onChanged();
  }

  /// معرّف الرحلة الجارية (null = لا رحلة). انتهاء الرحلة ينهي تأكيد الراكب.
  void onTrip(String? tripId) {
    if (!_passenger || tripId == _tripId) return;
    final ended = _tripId != null;
    _tripId = tripId;
    if (!ended) return;
    _passenger = false;
    onChanged();
  }

  /// انقطع الاتصال بلا رحلة جارية: لا شيء آخر يحدد نهاية التأكيد.
  void onDisconnected(String? tripId) {
    if (tripId != null) return onTrip(tripId);
    if (!_passenger) return;
    _passenger = false;
    onChanged();
  }

  void dispose() {
    _timer?.cancel();
    _moving = false;
  }
}
