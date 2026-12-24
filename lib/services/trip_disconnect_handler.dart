import 'dart:async';

/// يميّز الانقطاع العابر من فقد التواصل المؤكد أثناء رحلة.
///
/// كل قراءة من المركبة تستدعي [seen]؛ إن مرّت [grace] بلا أي قراءة (بلوتوث
/// منقطع، أو ECU صامتة والمفتاح مطفأ) يُستدعى [onConfirmed] مرة واحدة. مؤقّت
/// واحد لكل رحلة، بلا استطلاع.
class TripDisconnectHandler {
  TripDisconnectHandler({
    required this.grace,
    required this.onConfirmed,
    this.isExcused,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration grace;
  final void Function() onConfirmed;

  /// صمت متوقع (فحص شامل أو أمر يدوي يحجب القراءات): لا يُعد انقطاعاً.
  final bool Function()? isExcused;
  final DateTime Function() _clock;

  Timer? _timer;
  DateTime? _lastSeen;

  void seen() {
    _lastSeen = _clock();
    _timer ??= Timer(grace, _check);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _lastSeen = null;
  }

  /// مرّ وقت الانقطاع المؤكد قبل [now]؟ (النظام قد يعلّق المؤقتات في الخلفية).
  bool confirmedBefore(DateTime now) {
    final last = _lastSeen;
    return last != null && now.difference(last) >= grace;
  }

  void _check() {
    _timer = null;
    final last = _lastSeen;
    if (last == null) return;
    if (isExcused?.call() ?? false) {
      seen();
      return;
    }
    final silent = _clock().difference(last);
    if (silent < grace) {
      _timer = Timer(grace - silent, _check);
      return;
    }
    _lastSeen = null;
    onConfirmed();
  }
}
