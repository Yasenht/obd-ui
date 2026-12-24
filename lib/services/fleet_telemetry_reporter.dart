/// يرسل لقطة مختصرة من السيارة إلى الأسطول عبر الخادم.
///
/// البلوتوث يصل إلى هاتف السائق فقط، فالمتابعة عن بعد تمر من هنا. لا مؤقت ولا
/// أوامر OBD: يستهلك ما قرأته دورة البيانات الحية أصلاً، ولا ينتظره أحد.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/fleet.dart';
import 'health_backend_api.dart';

@immutable
class FleetSample {
  const FleetSample({
    required this.vehicleId,
    required this.at,
    this.speedKmh,
    this.fuelPercent,
    this.batteryVoltage,
    this.coolantC,
    this.activeFaults,
    this.location,
  });

  final String vehicleId;
  final DateTime at;
  final double? speedKmh;
  final double? fuelPercent;
  final double? batteryVoltage;
  final double? coolantC;
  final int? activeFaults;
  final FleetLocation? location;

  FleetMotion get motion => speedKmh == null
      ? FleetMotion.unknown
      : speedKmh! >= 3
          ? FleetMotion.moving
          : FleetMotion.stationary;
}

class FleetTelemetryReporter extends ChangeNotifier {
  FleetTelemetryReporter({
    required Future<void> Function(
            String fleetId, String vehicleId, Map<String, dynamic> sample)
        send,
    required Future<SharedPreferences> Function() preferences,
    DateTime Function()? clock,
  })  : _send = send,
        _preferences = preferences,
        _now = clock ?? DateTime.now;

  static const String locationKey = 'fleet_share_location_v1';

  /// المتحركة كل 15 ثانية، والواقفة كل دقيقتين. تغيّر الحركة أو عدد الأعطال
  /// يُرسل فوراً.
  static const Duration movingInterval = Duration(seconds: 15);
  static const Duration parkedInterval = Duration(minutes: 2);

  /// أقل فاصل بين إرسالين مهما تغيّر.
  static const Duration minInterval = Duration(seconds: 5);

  /// الخادم لا يستقبل بعد: لا إلحاح.
  static const Duration unavailablePause = Duration(hours: 6);

  final Future<void> Function(String, String, Map<String, dynamic>) _send;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _now;

  bool? _shareLocation;
  bool _busy = false;
  DateTime? _sentAt;
  DateTime? _pausedUntil;
  (String, FleetMotion, int?)? _sentState;

  /// موافقة السائق على مشاركة الموقع. null = لم يُسأل بعد، ولا يُرسل موقع.
  bool? get shareLocation => _shareLocation;

  /// آخر لقطة وصلت إلى الخادم.
  DateTime? get lastSentAt => _sentAt;

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() async {
    try {
      final value = (await _preferences()).get(locationKey);
      // إجابة وصلت أثناء القراءة أحدث من المحفوظ.
      _shareLocation ??= value is bool ? value : null;
      _notify();
    } on Object catch (error) {
      // موافقة غير معروفة = لا موقع.
      debugPrint('FleetTelemetryReporter: consent not loaded ($error)');
    }
  }

  Future<void> setShareLocation(bool value) async {
    _shareLocation = value;
    _notify();
    try {
      await (await _preferences()).setBool(locationKey, value);
    } on Object catch (error) {
      debugPrint('FleetTelemetryReporter: consent not saved ($error)');
    }
  }

  bool _due(FleetSample sample, DateTime now) {
    final until = _pausedUntil;
    if (until != null && now.isBefore(until)) return false;
    final last = _sentAt;
    if (last == null) return true;
    final age = now.difference(last);
    if (age < minInterval) return false;
    if (_sentState != (sample.vehicleId, sample.motion, sample.activeFaults)) {
      return true;
    }
    return age >=
        (sample.motion == FleetMotion.moving ? movingInterval : parkedInterval);
  }

  /// تُستدعى بعد كل دورة قراءة. لا ترمي خطأ ولا تؤخر القراءة التالية.
  Future<void> offer(String fleetId, FleetSample sample) async {
    final now = _now();
    if (_busy || !_due(sample, now)) return;
    _busy = true;
    try {
      final at = sample.at.toUtc();
      final location = _shareLocation == true ? sample.location : null;
      await _send(fleetId, sample.vehicleId, {
        'sampleId': '${sample.vehicleId}:${at.millisecondsSinceEpoch}',
        'at': at.toIso8601String(),
        'motion': sample.motion.name,
        // إيقاف المشاركة يصل إلى الخادم، فيحذف آخر موقع.
        'locationSharing': _shareLocation == true,
        if (sample.speedKmh != null) 'speedKmh': sample.speedKmh,
        if (sample.fuelPercent != null) 'fuelPercent': sample.fuelPercent,
        if (sample.batteryVoltage != null)
          'batteryVoltage': sample.batteryVoltage,
        if (sample.coolantC != null) 'coolantC': sample.coolantC,
        if (sample.activeFaults != null) 'activeFaults': sample.activeFaults,
        if (location != null)
          'location': {
            'lat': location.latitude,
            'lng': location.longitude,
            'at': location.at.toUtc().toIso8601String(),
            if (location.heading != null) 'heading': location.heading,
          },
      });
      _sentAt = now;
      _sentState = (sample.vehicleId, sample.motion, sample.activeFaults);
      _notify();
    } on HealthApiException catch (error) {
      // لا طابور: اللقطة التالية أحدث، والرحلات تُحفظ في صندوق الإرسال.
      _pausedUntil = now.add(error.isEndpointUnavailable
          ? unavailablePause
          : error.retryAfter ?? const Duration(seconds: 30));
    } finally {
      _busy = false;
    }
  }
}
