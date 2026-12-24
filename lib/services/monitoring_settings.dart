/// تفضيلات المراقبة المحفوظة + حدود الخادم + آخر لقطة أعطال لكل مركبة.
///
/// على نمط `NotificationCenter`: مفاتيح ذات إصدار، لا كتابة قبل قراءة
/// ناجحة، وأي JSON تالف يُحفظ خاماً في مفتاح احتياطي بدل مسحه بصمت.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/monitoring.dart';
import '../models/sensor_anomaly.dart';
import 'dtc_change_detector.dart';
import 'local_alert_rules.dart' show AlertThresholds;

class MonitoringSettings extends ChangeNotifier {
  MonitoringSettings({
    Future<SharedPreferences> Function()? preferencesLoader,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const String prefix = 'vehicle_monitoring_v1';
  static const String preferencesKey = '$prefix.preferences';
  static const String serverThresholdsKey = '$prefix.server_thresholds';
  static const String snapshotPrefix = '$prefix.dtc_snapshot.';
  static const String knownVehiclesKey = '$prefix.known_vehicles';
  static const String aiReferenceKey = '$prefix.ai_reference';

  final Future<SharedPreferences> Function() _preferencesLoader;
  SharedPreferences? _prefs;
  Future<void>? _loading;
  bool _loaded = false;
  bool _storageReady = false;
  bool _disposed = false;

  MonitoringPreferences _preferences = const MonitoringPreferences();
  final Map<String, Map<String, dynamic>> _serverThresholds =
      <String, Map<String, dynamic>>{};
  final Map<String, DtcSnapshot> _snapshots = <String, DtcSnapshot>{};

  /// مقترحات الذكاء الاصطناعي لكل مركبة (من الخادم): حدود + نطاقات مرجعية.
  final Map<String, Map<String, dynamic>> _aiReference =
      <String, Map<String, dynamic>>{};

  /// أسماء المركبات المعروفة (`vehicle:<id>` → الاسم) لتصفية الإشعارات.
  final Map<String, String> _knownVehicles = <String, String>{};

  bool get isLoaded => _loaded;
  MonitoringPreferences get preferences => _preferences;
  Map<String, String> get knownVehicles =>
      Map<String, String>.unmodifiable(_knownVehicles);

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = _prefs ??= await _preferencesLoader();
      _preferences = MonitoringPreferences.fromJson(
          _decode(prefs, preferencesKey, Map) ?? const <String, dynamic>{});
      final server = _decode(prefs, serverThresholdsKey, Map);
      if (server is Map) {
        for (final entry in server.entries) {
          if (entry.value is Map) {
            _serverThresholds['${entry.key}'] =
                Map<String, dynamic>.from(entry.value as Map);
          }
        }
      }
      final ai = _decode(prefs, aiReferenceKey, Map);
      if (ai is Map) {
        for (final entry in ai.entries) {
          if (entry.value is Map) {
            _aiReference['${entry.key}'] =
                Map<String, dynamic>.from(entry.value as Map);
          }
        }
      }
      final known = _decode(prefs, knownVehiclesKey, Map);
      if (known is Map) {
        for (final entry in known.entries) {
          if (entry.value is String) {
            _knownVehicles['${entry.key}'] = entry.value as String;
          }
        }
      }
      _storageReady = true;
    } catch (error) {
      debugPrint('MonitoringSettings: storage unavailable: $error');
    }
    _loaded = true;
    _notify();
  }

  Object? _decode(SharedPreferences prefs, String key, Type expected) {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (expected == Map && decoded is Map) return decoded;
    } catch (_) {}
    // لا نمسح بصمت: نسخة احتياطية قبل أي كتابة لاحقة.
    unawaited(prefs.setString('$key.corrupt_backup', raw));
    return null;
  }

  Future<void> _write(String key, Object value) async {
    final prefs = _prefs;
    if (!_storageReady || prefs == null) return;
    try {
      await prefs.setString(key, jsonEncode(value));
    } catch (error) {
      debugPrint('MonitoringSettings: persist failed: $error');
    }
  }

  // ------------------------------------------------------------ preferences

  /// يُطبَّق فوراً (متزامناً) إن اكتمل التحميل — فلا تتأخر المراقبة عن
  /// قرار المستخدم بدورة أحداث.
  Future<void> update(MonitoringPreferences next) async {
    if (!_loaded) await load();
    if (_disposed) return;
    _preferences = next;
    _notify();
    await _write(preferencesKey, next.toJson());
  }

  /// الحدود الفعّالة لمركبة ومصدرها.
  (AlertThresholds, ThresholdSource) thresholdsFor(String? vehicleKey) {
    if (vehicleKey == null) {
      return (const AlertThresholds(), ThresholdSource.defaults);
    }
    final ai = _aiReference[vehicleKey]?['thresholds'];
    return MonitoringPreferences.effectiveThresholds(
      _preferences.vehicleThresholds[vehicleKey],
      _serverThresholds[vehicleKey],
      ai: ai is Map ? Map<String, dynamic>.from(ai) : null,
    );
  }

  /// النطاقات المرجعية المقترحة بالذكاء الاصطناعي لمركبة (قد تكون فارغة).
  List<SensorReferenceRange> aiReferenceRanges(String vehicleKey) {
    final ranges = _aiReference[vehicleKey]?['ranges'];
    if (ranges is! List) return const <SensorReferenceRange>[];
    return <SensorReferenceRange>[
      for (final raw in ranges)
        if (SensorReferenceRange.fromJson(raw, forceSource: 'ai')
            case final range?)
          range,
    ];
  }

  /// وقت آخر اقتراح محفوظ (لتحديده بمرة كل 30 يوماً).
  DateTime? aiReferenceFetchedAt(String vehicleKey) =>
      DateTime.tryParse('${_aiReference[vehicleKey]?['fetchedAt']}');

  /// حفظ اقتراح الذكاء الاصطناعي كما أعاده الخادم (بعد التحقق من بنيته).
  Future<void> setAiReference(
      String vehicleKey, Map<String, dynamic> suggestion) async {
    await load();
    if (_disposed) return;
    final thresholds = suggestion['thresholds'];
    final ranges = suggestion['ranges'];
    _aiReference[vehicleKey] = <String, dynamic>{
      if (thresholds is Map)
        'thresholds': Map<String, dynamic>.from(thresholds),
      if (ranges is List)
        'ranges': <Map<String, dynamic>>[
          for (final raw in ranges)
            if (SensorReferenceRange.fromJson(raw, forceSource: 'ai')
                case final range?)
              range.toJson(),
        ],
      if (suggestion['model'] is String) 'model': suggestion['model'],
      'fetchedAt': DateTime.now().toUtc().toIso8601String(),
    };
    _notify();
    await _write(aiReferenceKey, _aiReference);
  }

  Map<String, dynamic>? userThresholds(String vehicleKey) =>
      _preferences.vehicleThresholds[vehicleKey];

  /// حفظ حدود يضبطها المستخدم لمركبة (null = إعادة للافتراضي/الخادم).
  Future<void> setUserThresholds(
      String vehicleKey, AlertThresholds? thresholds) async {
    final next =
        Map<String, Map<String, dynamic>>.of(_preferences.vehicleThresholds);
    if (thresholds == null) {
      next.remove(vehicleKey);
    } else {
      next[vehicleKey] = thresholds.toJson();
    }
    await update(_preferences.copyWith(vehicleThresholds: next));
  }

  /// حدود خاصة بالمركبة وصلت من الخادم (مواصفات الشركة المصنّعة مثلاً).
  Future<void> setServerThresholds(
      String vehicleKey, Map<String, dynamic>? thresholds) async {
    await load();
    if (_disposed) return;
    if (thresholds == null || thresholds.isEmpty) {
      if (_serverThresholds.remove(vehicleKey) == null) return;
    } else {
      _serverThresholds[vehicleKey] = Map<String, dynamic>.from(thresholds);
    }
    _notify();
    await _write(serverThresholdsKey, _serverThresholds);
  }

  Future<void> rememberVehicle(String vehicleKey, String name) async {
    await load();
    final label = name.trim();
    if (_disposed || label.isEmpty || _knownVehicles[vehicleKey] == label) {
      return;
    }
    _knownVehicles[vehicleKey] = label;
    _notify();
    await _write(knownVehiclesKey, _knownVehicles);
  }

  /// حُذفت المركبة نهائياً.
  Future<void> forgetVehicle(String vehicleKey) async {
    await load();
    if (_disposed) return;
    final named = _knownVehicles.remove(vehicleKey) != null;
    final limited = _serverThresholds.remove(vehicleKey) != null;
    if (!named && !limited) return;
    _notify();
    await _write(knownVehiclesKey, _knownVehicles);
    await _write(serverThresholdsKey, _serverThresholds);
  }

  // ------------------------------------------------------------ snapshots

  /// آخر لقطة أعطال محفوظة لمركبة (تمنع تكرار السجل بعد إعادة التشغيل).
  Future<DtcSnapshot?> snapshotFor(String vehicleKey) async {
    final cached = _snapshots[vehicleKey];
    if (cached != null) return cached;
    await load();
    final prefs = _prefs;
    if (prefs == null) return null;
    final raw = prefs.getString('$snapshotPrefix$vehicleKey');
    if (raw == null) return null;
    try {
      final parsed = DtcSnapshot.fromJson(jsonDecode(raw));
      if (parsed != null) _snapshots[vehicleKey] = parsed;
      return parsed;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSnapshot(String vehicleKey, DtcSnapshot snapshot) async {
    _snapshots[vehicleKey] = snapshot;
    await load();
    await _write('$snapshotPrefix$vehicleKey', snapshot.toJson());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
