import '../models/trip_location.dart';

enum GnssStatus {
  /// لم يُسأل الجهاز بعد.
  unknown,

  /// الجهاز يقول إنه بلا GNSS.
  unsupported,

  /// لا موقع بعد (بلا إشارة، أو الوحدة لم تبدأ).
  noFix,
  fix,
}

/// يقرأ موقع GNSS من جهاز Freematics عبر أوامر BLE الموجودة في الفيرموير
/// (`LAT` و`LNG` و`SAT` و`SPD` و`ALT` و`CRS`) — لا تعديل على الفيرموير.
///
/// الفيرموير يرد بآخر موقع عرفه ولا يذكر عمره، لذا يقرر
/// `TripRouteTrackingService` حداثته من تغيّره.
class FreematicsGNSSService {
  FreematicsGNSSService({
    required Future<String> Function(String command) send,
    DateTime Function()? clock,
    this.retryAfter = const Duration(seconds: 15),
    this.maxReadTime = const Duration(milliseconds: 1500),
  })  : _send = send,
        _clock = clock ?? DateTime.now;

  final Future<String> Function(String command) _send;
  final DateTime Function() _clock;

  /// الانتظار بعد رد «بلا موقع» قبل السؤال مجدداً.
  final Duration retryAfter;

  /// خط الطول والعرض أمران منفصلان: إن تباعدا قد يخصّان موقعين مختلفين.
  final Duration maxReadTime;

  static const List<String> _extras = <String>['SAT', 'SPD', 'ALT', 'CRS'];

  GnssStatus _status = GnssStatus.unknown;
  DateTime? _retryAt;
  int _reads = 0;
  int? _satellites;

  GnssStatus get status => _status;

  /// يُستدعى عند اتصال جديد (جهاز أو فيرموير مختلف).
  void reset({bool supported = true}) {
    _status = supported ? GnssStatus.unknown : GnssStatus.unsupported;
    _retryAt = null;
    _satellites = null;
    _reads = 0;
  }

  /// موقع واحد، أو null إن لم يتوفر الآن. لا يرمي: فشل الموقع لا يوقف الرحلة.
  Future<TripLocationPoint?> read() async {
    if (_status == GnssStatus.unsupported) return null;
    final now = _clock();
    final retryAt = _retryAt;
    if (retryAt != null && now.isBefore(retryAt)) return null;
    try {
      final started = _clock();
      final latitude = _number(await _send('LAT'));
      if (latitude == null) return _noFix();
      final longitude = _number(await _send('LNG'));
      if (longitude == null) return _noFix();
      final at = _clock();
      if (at.difference(started) > maxReadTime) return null;
      // أمر إضافي واحد بالتناوب: لا يزاحم قراءات المركبة.
      final extra = _extras[_reads++ % _extras.length];
      double? value;
      try {
        value = _number(await _send(extra));
      } catch (_) {
        value = null;
      }
      if (extra == 'SAT') _satellites = value?.toInt();
      final point = TripLocationPoint(
        at: at.toUtc(),
        latitude: latitude,
        longitude: longitude,
        satellites: _satellites,
        speedKph: extra == 'SPD' ? value : null,
        altitudeM: extra == 'ALT' ? value : null,
        headingDeg: extra == 'CRS' ? value?.toInt() : null,
      );
      if (!point.isValid) return _noFix();
      _retryAt = null;
      _status = GnssStatus.fix;
      return point;
    } catch (_) {
      // مهلة أو انشغال أو انقطاع: لا موقع الآن، دون استنتاج عن الوحدة.
      return null;
    }
  }

  TripLocationPoint? _noFix() {
    _status = GnssStatus.noFix;
    _retryAt = _clock().add(retryAfter);
    return null;
  }

  /// رقم صرف؛ «ERROR» و«N/A» وأي نص آخر = لا قيمة.
  static double? _number(String response) {
    final value = double.tryParse(response.trim());
    return value != null && value.isFinite ? value : null;
  }
}
