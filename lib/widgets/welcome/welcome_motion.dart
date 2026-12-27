import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// موضع جزء من السيارة في الفيلم (0..1 من صورة ارتفاعها [WelcomeFilm.fullHeight]).
typedef PartTrack = List<Offset2>;
typedef Offset2 = (double, double);

/// مواصفات فيلم الترحيب (design_proposals/02_welcome/v2/source).
///
/// كل إطار أربع خانات متساوية: المصابيح مطفأة، ثم مضاءة، ثم خطوط الهيكل، ثم
/// الأجزاء الميكانيكية. الخانتان الأخيرتان رماديتان وتُلوّنان وقت العرض.
abstract final class WelcomeFilm {
  static const String video = 'assets/welcome/film.mp4';
  static const String still = 'assets/welcome/still.webp';
  static const String parts = 'assets/welcome/parts.json';
  static const String shader = 'shaders/welcome_film.frag';

  /// مقاس الخانة، وارتفاع الصورة قبل قص أسفلها الذي يغطيه التظليل.
  static const double panelWidth = 540;
  static const double panelHeight = 960;
  static const double fullHeight = 1170;

  static const int shots = 4;
  static const double shotSeconds = 165 / 30;
  static const double seconds = shotSeconds * shots;

  /// لحظة الصورة الثابتة [still]: السيارة من الأعلى.
  static const double stillSecond = 429 / 30;
}

double _mix(double a, double b, double t) => a + (b - a) * t;
double _clamp(double v, [double a = 0, double b = 1]) =>
    math.min(b, math.max(a, v));
double _smooth(double t) => t * t * (3 - 2 * t);

/// كل ما يتحرك في شاشة الترحيب: السحب، والنابض، والمصابيح، وخط الكشف، والفتح.
///
/// تُقدَّم بـ[advance] من مؤقّت واحد. مع تقليل الحركة ([still]) لا مؤقّت: كل
/// تغيير يُطبَّق فوراً، ويبقى السحب يعمل لأنه حركة المستخدم نفسه.
class WelcomeMotion extends ChangeNotifier {
  WelcomeMotion({bool still = false}) : _still = still;

  /// من هذا الجزء من المسافة يفتح الإفلات الشاشة.
  static const double openAt = .72;

  /// أو من هنا بدفعة أسرع من [flickSpeed] (نقطة/ثانية).
  static const double flickAt = .28;
  static const double flickSpeed = 650;

  bool _still;
  bool get still => _still;
  set still(bool value) {
    if (_still == value) return;
    _still = value;
    if (value && _target != null) _arrive();
    notifyListeners();
  }

  VoidCallback? onOpened;

  double _travel = 1;

  /// المسافة التي تقطعها السيارة. تتغيّر مع عرض الشاشة.
  set travel(double value) => _travel = math.max(1, value);

  double _x = 0;
  double _speed = 0;
  double? _target;
  double _stiffness = 230;
  double _damping = 25;
  double _grabbed = 0;
  bool _dragging = false;
  bool _touched = false;
  bool _finishing = false;
  double? _opening;
  double _idle = 1.6;
  double _hold = 0;
  double _lamps = 0;

  /// وقت الحركات الدورية (الأسهم).
  double clock = 0;

  /// بلا فيديو (صورة ثابتة) يعبر الخط على إيقاع [clock].
  bool _playing = false;

  /// موضع الفيلم بالثواني.
  double filmSecond = WelcomeFilm.stillSecond;

  /// ميل السيارة مع الإصبع: زاوية (راديان) وإزاحة رأسية.
  double tilt = 0;
  double sway = 0;
  bool braking = false;

  /// كم قطعت السيارة نحو اليسار (نقطة).
  double get offset => _x;
  double get progress => _clamp(_x / _travel);
  bool get finishing => _finishing;

  double get _flash => _clamp((_opening ?? 0) / .24);

  /// شدة مصابيح السيارة الكبيرة.
  double get lamps => math.max(_lamps, _flash);

  /// ظهور ما بداخل السيارة: يختفي عند الفتح.
  double get inside => 1 - _flash;

  /// خروج السيارة الصغيرة من الشاشة (0..1).
  double get exit {
    final t = _clamp((_opening ?? 0) / .46);
    return t * t * t;
  }

  /// انتشار الضوء (0..1).
  double get bloom {
    final t = _clamp(((_opening ?? 0) - .25) / .56);
    return t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  }

  int get shot => (filmSecond ~/ WelcomeFilm.shotSeconds) % WelcomeFilm.shots;
  double get shotProgress =>
      (filmSecond % WelcomeFilm.shotSeconds) / WelcomeFilm.shotSeconds;

  /// موضع خط الكشف (0..1 من العرض). دون لمس يعبر مرة في كل لقطة، وتحت الإصبع
  /// يبقى فوق مقدمة السيارة الصغيرة ([nose]) ويسبقها قليلاً.
  double line(double nose) {
    final beat = _playing
        ? shotProgress
        : clock % WelcomeFilm.shotSeconds / WelcomeFilm.shotSeconds;
    final sweep = _still ? .3 : _mix(1.04, -.62, _clamp((beat - .12) / .8));
    final p = progress;
    final driven = _mix(1.02, nose, _clamp(p / .22)) - .09 * _smooth(p);
    return _mix(sweep, driven, _hold);
  }

  /// طول ما يبقى مكشوفاً خلف الخط (بعرض الشاشة): كله أثناء السحب.
  double get tail => _still ? 9 : _mix(.5, 9, _hold);

  /// ما بقي بين [filmSecond] وموضع المشغّل.
  double _drift = 0;

  /// موضع المشغّل يصل عشر مرات في الثانية ومتأخراً قليلاً. الفرق الصغير يُهمل،
  /// والمتوسط يُعوَّض بالتدريج في [advance]: قفزة هنا تظهر تقطيعاً في الخط.
  void syncFilm(double seconds) {
    var gap = (seconds - filmSecond) % WelcomeFilm.seconds;
    if (gap > WelcomeFilm.seconds / 2) gap -= WelcomeFilm.seconds;
    if (gap.abs() > .5) {
      filmSecond = seconds % WelcomeFilm.seconds;
      _drift = 0;
    } else {
      _drift = gap.abs() < .12 ? 0 : gap;
    }
  }

  void advance(double seconds, {required bool filmPlaying}) {
    if (_still) return;
    final dt = _clamp(seconds, 0, .032);
    clock += seconds;
    _playing = filmPlaying;
    if (filmPlaying) {
      final pull = _clamp(_drift * .6, -.1, .1) * seconds;
      _drift -= pull;
      filmSecond = (filmSecond + seconds + pull) % WelcomeFilm.seconds;
    }
    if (_target case final target?) {
      for (var i = 0; i < 4; i++) {
        _speed += (-_stiffness * (_x - target) - _damping * _speed) * dt / 4;
        _x += _speed * dt / 4;
      }
      final settle = math.exp(-dt * 13.4);
      tilt *= settle;
      sway *= settle;
      braking = _speed < -30;
      if ((_x - target).abs() < .4 && _speed.abs() < 8) _arrive();
    } else if (!_touched && !_finishing) {
      // حتى أول لمسة تتقدّم قليلاً وتعود، فيُفهم أنها تُسحب.
      _idle -= dt;
      if (_idle <= 0) {
        _idle = 3.4;
        _spring(0, speed: 150, stiffness: 120, damping: 13);
      }
    }
    _hold += ((progress > .01 || _finishing ? 1 : 0) - _hold) *
        (1 - math.exp(-dt * 13.4));
    _lamps += (_smooth(progress) - _lamps) * (1 - math.exp(-dt * 21));
    if (_opening case final t?) {
      _opening = t + dt;
      if (t < .82 && t + dt >= .82) onOpened?.call();
    }
    notifyListeners();
  }

  void _spring(double target,
      {double speed = 0, double stiffness = 230, double damping = 25}) {
    _target = target;
    _speed = speed;
    _stiffness = stiffness;
    _damping = damping;
    if (_still) _arrive();
  }

  void _arrive() {
    _x = _target!;
    _target = null;
    _speed = tilt = sway = 0;
    braking = false;
    if (_still) _settleStill();
    if (_finishing && _opening == null) {
      _opening = 0;
      if (_still) onOpened?.call();
    }
    notifyListeners();
  }

  void _settleStill() {
    _hold = progress > .01 ? 1 : 0;
    _lamps = _smooth(progress);
  }

  void grab() {
    if (_finishing) return;
    _dragging = _touched = true;
    _target = null;
    _speed = 0;
    _grabbed = _x;
  }

  /// [left]: المسافة نحو اليسار منذ [grab]، و[down] رأسياً.
  void drag(double left, double down) {
    if (!_dragging) return;
    var next = _grabbed + left;
    // خارج الطريق تقاوم السيارة بدل أن تتوقف فجأة.
    if (next < 0) next *= .2;
    if (next > _travel) next = _travel + (next - _travel) * .12;
    if (_still) {
      _x = next;
      _settleStill();
    } else {
      final lean = _clamp(down * .1, -4, 4);
      tilt += (-(lean - sway) * 3 * math.pi / 180 - tilt) * .3;
      sway += (lean - sway) * .3;
      if ((next - _x).abs() > 1.5) braking = next < _x;
      _x = next;
    }
    notifyListeners();
  }

  /// يعيد true إن فتح الإفلات الشاشة. [speed] موجبة نحو اليسار.
  bool release(double speed) {
    if (!_dragging) return false;
    _dragging = false;
    if (progress > openAt || (progress > flickAt && speed > flickSpeed)) {
      open(speed: speed);
      return true;
    }
    _spring(0, speed: _clamp(speed, -2600, 2600));
    return false;
  }

  void open({double speed = 0}) {
    if (_finishing) return;
    _touched = _finishing = true;
    _dragging = false;
    _spring(_travel,
        speed: _clamp(speed, 0, 2600), stiffness: 320, damping: 36);
  }

  /// دفعة صغيرة تعود: جواب اللمسة التي ليست سحباً.
  void nudge() {
    if (_finishing) return;
    _touched = true;
    _spring(0, speed: 520, stiffness: 170, damping: 16);
  }
}
