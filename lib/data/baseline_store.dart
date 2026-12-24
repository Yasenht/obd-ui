import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/baseline.dart';
import '../services/baseline_collector.dart';
import 'account_storage.dart';

/// نتيجة تحميل حالة جامع خط الأساس لمركبة.
class BaselineStoreLoadResult {
  const BaselineStoreLoadResult({
    required this.collector,
    required this.restored,
    this.corrupted = false,
    this.droppedEntries = 0,
  });

  final BaselineCollector collector;

  /// true إن استُعيدت حالة محفوظة (ولو جزئياً).
  final bool restored;

  /// true إن كانت الحالة المحفوظة غير قابلة للقراءة: حُفظت نسختها الخام
  /// في مفتاح احتياطي ([BaselineStore.corruptBackupKey]) وبدأ جمع جديد.
  final bool corrupted;

  /// عدد بنود الإحصاءات التالفة التي تُخطّيت أثناء الاستعادة.
  final int droppedEntries;

  /// رسالة للمستخدم عند وجود تلف، أو null.
  String? get warning {
    if (corrupted) {
      return 'تعذّرت قراءة بيانات جمع خط الأساس المحفوظة لهذه المركبة؛ '
          'حُفظت نسخة منها ولم تُحذف، وبدأ جمع جديد.';
    }
    if (droppedEntries > 0) {
      return 'تُخطّي $droppedEntries بنداً تالفاً من بيانات الجمع المحفوظة.';
    }
    return null;
  }
}

/// آخر نتيجة خط أساس جُلبت من الخادم مع وقت جلبها.
class CachedBaselineComparison {
  const CachedBaselineComparison({
    required this.comparison,
    required this.fetchedAt,
  });

  final BaselineComparison comparison;
  final DateTime fetchedAt;
}

/// تخزين محلي لحالة جمع خط الأساس ونتيجة الخادم الأخيرة لكل مركبة.
///
/// المفاتيح مُصدَّرة ومقسّمة حسب المركبة:
/// `baseline_v1.vehicle.<base64url(vehicleId)>.collector|remote`.
/// القيم التالفة لا تُحذف بصمت: تُنسخ إلى `<key>.corrupt` قبل أي كتابة جديدة.
class BaselineStore {
  BaselineStore({Future<SharedPreferences> Function()? preferencesLoader})
      : _preferencesLoader =
            preferencesLoader ?? SharedPreferences.getInstance;

  static const String prefix = 'baseline_v1';

  final Future<SharedPreferences> Function() _preferencesLoader;
  Future<SharedPreferences>? _prefs;
  Future<void> _queue = Future<void>.value();

  Future<SharedPreferences> get _preferences =>
      _prefs ??= _preferencesLoader();

  static String _vehicleKey(String vehicleId, String suffix) {
    final encoded =
        base64Url.encode(utf8.encode(vehicleId)).replaceAll('=', '');
    return '$prefix.vehicle.$encoded.$suffix';
  }

  static String collectorKey(String vehicleId) =>
      _vehicleKey(vehicleId, 'collector');
  static String remoteKey(String vehicleId) => _vehicleKey(vehicleId, 'remote');
  static String corruptBackupKey(String key) => '$key.corrupt';

  Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<void> _quarantine(SharedPreferences prefs, String key, String raw) =>
      prefs.setString(corruptBackupKey(key), raw);

  Future<BaselineStoreLoadResult> loadCollector(
    String vehicleId, {
    BaselineCollectorConfig config = const BaselineCollectorConfig(),
    DateTime? now,
  }) {
    return _serialize(() async {
      final prefs = await _preferences;
      final key = collectorKey(vehicleId);
      final raw = await prefs.loadString(key);
      BaselineCollector fresh() => BaselineCollector(
            vehicleId: vehicleId,
            config: config,
            windowStartedAt: now ?? DateTime.now(),
          );
      if (raw == null || raw.isEmpty) {
        return BaselineStoreLoadResult(collector: fresh(), restored: false);
      }
      BaselineCollectorRestore? restore;
      try {
        restore = BaselineCollector.fromJson(
          jsonDecode(raw),
          vehicleId: vehicleId,
          config: config,
        );
      } catch (_) {
        restore = null;
      }
      if (restore == null) {
        await _quarantine(prefs, key, raw);
        return BaselineStoreLoadResult(
          collector: fresh(),
          restored: false,
          corrupted: true,
        );
      }
      if (restore.droppedEntries > 0) {
        // نسخة احتياطية قبل أن يُعاد حفظ الحالة دون البنود التالفة.
        await _quarantine(prefs, key, raw);
      }
      return BaselineStoreLoadResult(
        collector: restore.collector,
        restored: true,
        droppedEntries: restore.droppedEntries,
      );
    });
  }

  Future<void> saveCollector(BaselineCollector collector) {
    final encoded = jsonEncode(collector.toJson());
    return _serialize(() async {
      await (await _preferences)
          .setString(collectorKey(collector.vehicleId), encoded);
    });
  }

  Future<CachedBaselineComparison?> loadRemote(String vehicleId) {
    return _serialize(() async {
      final prefs = await _preferences;
      final key = remoteKey(vehicleId);
      final raw = await prefs.loadString(key);
      if (raw == null || raw.isEmpty) return null;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final fetchedAt = DateTime.tryParse('${decoded['fetchedAt']}');
          final comparison = BaselineComparison.fromJson(decoded['comparison']);
          if (fetchedAt != null && comparison != null) {
            return CachedBaselineComparison(
              comparison: comparison,
              fetchedAt: fetchedAt.toUtc(),
            );
          }
        }
      } catch (_) {
        // يُعامل كتالف أدناه.
      }
      await _quarantine(prefs, key, raw);
      return null;
    });
  }

  Future<void> saveRemote(
    String vehicleId,
    BaselineComparison comparison,
    DateTime fetchedAt,
  ) {
    final encoded = jsonEncode(<String, dynamic>{
      'schemaVersion': kBaselineSchemaVersion,
      'fetchedAt': fetchedAt.toUtc().toIso8601String(),
      'comparison': comparison.toJson(),
    });
    return _serialize(() async {
      await (await _preferences).setString(remoteKey(vehicleId), encoded);
    });
  }
}
