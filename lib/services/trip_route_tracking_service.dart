import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/trip_route_storage.dart';
import '../models/trip_location.dart';
import 'freematics_gnss_service.dart';

/// يقرر أي المواقع تُسجَّل (منطق صِرف).
///
/// - إحداثيات غير صالحة أو بوقت لا يتقدم: تُرفض.
/// - أول نقطة تُعتمد فقط بعد أن يتغيّر الموقع: الفيرموير يعيد آخر موقع عرفه
///   حتى بعد فقد الإشارة، فقيمة لا تتغير قد تكون قديمة.
/// - قفزة غير ممكنة تُرفض، إلا إن أيّدتها قراءتان بعدها (عاد الموقع الصحيح).
class TripRouteFilter {
  TripRouteFilter([this._last]);

  TripLocationPoint? _last;
  TripLocationPoint? _candidate;
  TripLocationPoint? _suspect;
  int _suspectCount = 0;

  TripLocationPoint? get last => _last;

  static bool _plausible(TripLocationPoint a, TripLocationPoint b) =>
      a.impliedKphTo(b) <= TripRoutePolicy.maxSpeedKph;

  /// النقاط التي تُسجَّل بعد قراءة [point] (غالباً صفر أو واحدة).
  List<TripLocationPoint> add(TripLocationPoint point) {
    if (!point.isValid) return const <TripLocationPoint>[];
    final last = _last;
    if (last == null) return _first(point);
    if (!point.at.isAfter(last.at)) return const <TripLocationPoint>[];
    if (!_plausible(last, point)) {
      final suspect = _suspect;
      _suspectCount = suspect != null &&
              point.at.isAfter(suspect.at) &&
              _plausible(suspect, point)
          ? _suspectCount + 1
          : 1;
      _suspect = point;
      if (_suspectCount < 3) return const <TripLocationPoint>[];
    } else if (last.distanceTo(point) < TripRoutePolicy.minDistanceM) {
      _suspect = null;
      _suspectCount = 0;
      return const <TripLocationPoint>[];
    }
    return _accept(<TripLocationPoint>[point]);
  }

  List<TripLocationPoint> _first(TripLocationPoint point) {
    final candidate = _candidate;
    if (candidate == null) {
      _candidate = point;
      return const <TripLocationPoint>[];
    }
    if (candidate.sameCoordinates(point)) return const <TripLocationPoint>[];
    if (!point.at.isAfter(candidate.at) || !_plausible(candidate, point)) {
      _candidate = point;
      return const <TripLocationPoint>[];
    }
    return _accept(<TripLocationPoint>[
      candidate,
      if (candidate.distanceTo(point) >= TripRoutePolicy.minDistanceM) point,
    ]);
  }

  List<TripLocationPoint> _accept(List<TripLocationPoint> points) {
    _last = points.last;
    _candidate = null;
    _suspect = null;
    _suspectCount = 0;
    return points;
  }
}

/// تسجيل مسار الرحلة الجارية من GNSS الجهاز.
///
/// لا مؤقّت ولا اشتراك بلوتوث هنا: [poll] تُستدعى من دورة القراءة الحية
/// الموجودة أثناء رحلة فقط. الإحداثيات تبقى في
/// ملف على الجهاز: لا تُرسل ولا تُكتب في السجلات.
class TripRouteTrackingService extends ChangeNotifier {
  TripRouteTrackingService({
    required this.gnss,
    this.alwaysOn = false,
    TripRouteStorage? storage,
    Future<SharedPreferences> Function()? preferencesLoader,
    DateTime Function()? clock,
  })  : storage = storage ?? FileTripRouteStorage(),
        _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  static const String consentKey = 'trip_route_v1.consent';
  static const int _maxBuffered = 500;

  final FreematicsGNSSService gnss;

  /// المسار يُسجَّل مع كل رحلة تلقائياً، دون مفتاح أو سؤال.
  final bool alwaysOn;
  final TripRouteStorage storage;
  final Future<SharedPreferences> Function() _preferencesLoader;
  final DateTime Function() _clock;

  bool? _consent;
  bool _loaded = false;
  bool _polling = false;
  bool _disposed = false;
  String? _vehicleId;
  String? _tripId;
  TripRouteFilter _filter = TripRouteFilter();
  final List<TripLocationPoint> _buffer = <TripLocationPoint>[];
  int _recorded = 0;
  DateTime? _lastPollAt;
  DateTime? _lastFlushAt;

  /// موافقة المستخدم: null = لم يُسأل بعد.
  bool? get consent => _consent;
  bool get enabled => alwaysOn || _consent == true;
  bool get loaded => _loaded;

  /// نقاط الرحلة الجارية حتى الآن.
  int get recordedPoints => _recorded;
  String? get activeTripId => _tripId;

  /// آخر نقطة مقبولة في الرحلة الجارية.
  TripLocationPoint? get last => _filter.last;

  Future<void> load() async {
    try {
      final value = (await _preferencesLoader()).get(consentKey);
      _consent = value is bool ? value : null;
    } catch (error) {
      debugPrint('TripRouteTrackingService: consent not loaded ($error)');
    }
    _loaded = true;
    _notify();
  }

  /// موافقة المستخدم أو سحبها. السحب يوقف التسجيل فوراً ولا يحذف السابق.
  Future<void> setEnabled(bool value) async {
    _consent = value;
    if (!value) await flush();
    _notify();
    try {
      await (await _preferencesLoader()).setBool(consentKey, value);
    } catch (error) {
      debugPrint('TripRouteTrackingService: consent not saved ($error)');
    }
  }

  /// قراءة موقع واحدة للرحلة الجارية (إن حان وقتها).
  Future<void> poll({required String vehicleId, required String tripId}) async {
    if (!enabled || _polling || _disposed) return;
    if (_tripId != tripId) await _begin(vehicleId, tripId);
    final now = _clock();
    final last = _lastPollAt;
    if (last != null &&
        now.difference(last).abs() < TripRoutePolicy.sampleInterval) {
      return;
    }
    _lastPollAt = now;
    _polling = true;
    try {
      final before = gnss.status;
      final point = await gnss.read();
      // انتهت الرحلة أو سُحبت الموافقة أثناء القراءة: الموقع لا يُنسب.
      if (!enabled || _tripId != tripId || _disposed) return;
      final accepted =
          point == null ? const <TripLocationPoint>[] : _filter.add(point);
      _buffer.addAll(accepted);
      _recorded += accepted.length;
      if (_buffer.length >= TripRoutePolicy.flushPoints ||
          (_buffer.isNotEmpty &&
              now.difference(_lastFlushAt ?? now) >=
                  TripRoutePolicy.flushEvery)) {
        await flush();
      }
      if (accepted.isNotEmpty || before != gnss.status) _notify();
    } finally {
      _polling = false;
    }
  }

  Future<void> _begin(String vehicleId, String tripId) async {
    await flush();
    _vehicleId = vehicleId;
    _tripId = tripId;
    _filter = TripRouteFilter();
    _buffer.clear();
    _recorded = 0;
    _lastPollAt = null;
    _lastFlushAt = _clock();
  }

  /// يحفظ ما جُمع (دفعات، ومغادرة التطبيق، ونهاية الرحلة).
  Future<void> flush() async {
    final vehicleId = _vehicleId;
    final tripId = _tripId;
    if (vehicleId == null || tripId == null || _buffer.isEmpty) return;
    final batch = List<TripLocationPoint>.of(_buffer);
    _buffer.clear();
    _lastFlushAt = _clock();
    try {
      await storage.append(vehicleId, tripId, batch);
    } catch (error) {
      // تبقى للمحاولة التالية (بحد أقصى يحمي الذاكرة).
      _buffer.insertAll(0, batch);
      if (_buffer.length > _maxBuffered) {
        _buffer.removeRange(0, _buffer.length - _maxBuffered);
      }
      debugPrint('TripRouteTrackingService: route not saved');
    }
  }

  /// نهاية رحلة (أو استعادة رحلة انقطعت): ملخص مسارها من الملف المحفوظ.
  /// null = لم يُسجَّل لها مسار.
  Future<TripRouteInfo?> finish(
    String vehicleId,
    String tripId, {
    DateTime? endedAt,
  }) async {
    if (_tripId == tripId) {
      await flush();
      _tripId = null;
      _vehicleId = null;
      _buffer.clear();
      _recorded = 0;
      _notify();
    }
    final route = await loadRoute(vehicleId, tripId, endedAt: endedAt);
    return route.isEmpty
        ? null
        : TripRouteInfo(
            pointCount: route.points.length, gapCount: route.gapCount);
  }

  /// مسار رحلة محفوظ. ما بعد [endedAt] (انتظار توقف المحرك) ليس منها.
  Future<TripRoute> loadRoute(
    String vehicleId,
    String tripId, {
    DateTime? endedAt,
  }) async {
    try {
      final points = await storage.read(vehicleId, tripId);
      return TripRoute(<TripLocationPoint>[
        for (final point in points)
          if (endedAt == null || !point.at.isAfter(endedAt)) point,
      ]);
    } catch (_) {
      return TripRoute(const <TripLocationPoint>[]);
    }
  }

  Future<void> deleteRoute(String vehicleId, String tripId) =>
      _quietly(() => storage.delete(vehicleId, tripId));

  /// حذف كل المسارات المسجّلة لمركبة (لا يحذف رحلاتها).
  Future<void> deleteAll(String vehicleId) async {
    _buffer.clear();
    await _quietly(() => storage.deleteVehicle(vehicleId));
    _notify();
  }

  Future<void> retainOnly(String vehicleId, Set<String> tripIds) =>
      _quietly(() => storage.retainOnly(vehicleId, <String>{
            ...tripIds,
            if (_tripId case final String id) id,
          }));

  Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      debugPrint('TripRouteTrackingService: route storage unavailable');
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    unawaited(flush());
    _disposed = true;
    super.dispose();
  }
}
