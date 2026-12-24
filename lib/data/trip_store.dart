import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/trip.dart';
import 'account_storage.dart';

/// نتيجة تحميل سجل الرحلات لمركبة.
class TripLoadResult {
  const TripLoadResult({
    required this.trips,
    this.skippedEntries = 0,
    this.backedUp = false,
  });

  /// الأحدث أولاً.
  final List<TripSummary> trips;

  /// عدد السجلات التالفة التي تُخطّيت (محفوظة في مفتاح النسخة الاحتياطية).
  final int skippedEntries;

  /// `true` إن نُسخت بيانات تالفة إلى مفتاح النسخة الاحتياطية.
  final bool backedUp;

  String? get warning {
    if (skippedEntries == 0 && !backedUp) return null;
    return 'تعذّرت قراءة سجلات رحلات تالفة (العدد: $skippedEntries) — '
        'حُفظت نسخة احتياطية منها ولم تُحذف.';
  }
}

/// نتيجة قراءة لقطة رحلة جارية محفوظة.
class TripSnapshotLoad {
  const TripSnapshotLoad({this.snapshot, this.corrupted = false});
  final Map<String, dynamic>? snapshot;

  /// `true` إن كانت اللقطة تالفة (نُقلت إلى مفتاح النسخة الاحتياطية).
  final bool corrupted;
}

/// تخزين ملخصات الرحلات محلياً عبر [SharedPreferences].
///
/// - مفاتيح مُصدَّرة (`trip_log_v1`) ومجزّأة حسب هوية المركبة (مثل
///   `vehicle:<id>`) بعد ترميزها Base64Url.
/// - ملخصات فقط (لا لقطات خام)، بحد أقصى [maxTripsPerVehicle] رحلة لكل
///   مركبة، الأحدث أولاً.
/// - تحمّل JSON التالف: تُتخطّى السجلات التالفة وتُحفظ نصوصها الخام في
///   مفتاح نسخة احتياطية — لا يُمسح شيء بصمت.
/// - لقطة الرحلة الجارية تُحفظ دورياً للاستعادة بعد الإغلاق المفاجئ.
class TripStore {
  TripStore({
    Future<SharedPreferences> Function()? preferencesLoader,
    this.maxTripsPerVehicle = defaultMaxTrips,
    this.maxBackupItems = 20,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferencesLoader;
  Future<SharedPreferences>? _prefs;
  Future<SharedPreferences> get _preferences => _prefs ??= _preferencesLoader();

  static const int defaultMaxTrips = 200;
  final int maxTripsPerVehicle;
  final int maxBackupItems;

  static const String prefix = 'trip_log_v1';
  static const String autoRecordKey = '$prefix.auto_record';
  static const String inProgressIndexKey = '$prefix.in_progress_index';

  Future<void> _queue = Future<void>.value();

  static String vehicleKey(String vehicleId, String suffix) {
    final encoded =
        base64Url.encode(utf8.encode(vehicleId)).replaceAll('=', '');
    return '$prefix.vehicle.$encoded.$suffix';
  }

  static String tripsKey(String vehicleId) => vehicleKey(vehicleId, 'trips');
  static String tripsBackupKey(String vehicleId) =>
      vehicleKey(vehicleId, 'trips.backup');
  static String inProgressKey(String vehicleId) =>
      vehicleKey(vehicleId, 'in_progress');
  static String inProgressBackupKey(String vehicleId) =>
      vehicleKey(vehicleId, 'in_progress.backup');

  /// يُسلسل كل العمليات (قراءة-تعديل-كتابة) لتجنّب فقدان التحديثات.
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

  // ------------------------------------------------------------------
  // ملخصات الرحلات
  // ------------------------------------------------------------------

  Future<TripLoadResult> loadTrips(String vehicleId) =>
      _serialize(() => _readTrips(vehicleId));

  /// يضيف الرحلة أو يستبدل رحلة بالمعرّف نفسه، ثم يرتّب ويقصّ إلى الحد.
  Future<void> saveTrip(TripSummary trip) => _serialize(() async {
        final current = await _readTrips(trip.vehicleId);
        final trips = <TripSummary>[
          trip,
          ...current.trips.where((item) => item.id != trip.id),
        ];
        await _writeTrips(trip.vehicleId, trips);
      });

  Future<bool> deleteTrip(String vehicleId, String tripId) =>
      _serialize(() async {
        final current = await _readTrips(vehicleId);
        final remaining =
            current.trips.where((item) => item.id != tripId).toList();
        if (remaining.length == current.trips.length) return false;
        await _writeTrips(vehicleId, remaining);
        return true;
      });

  Future<TripLoadResult> _readTrips(String vehicleId) async {
    final prefs = await _preferences;
    final key = tripsKey(vehicleId);
    final raw = await prefs.loadString(key);
    if (raw == null || raw.isEmpty) {
      return const TripLoadResult(trips: <TripSummary>[]);
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      decoded = null;
    }
    if (decoded is! List) {
      // الحمولة كلها تالفة: نسخة احتياطية ثم إزالة الأصل كي لا يُكتب فوقه
      // دون حفظه (النسخة الاحتياطية تبقى).
      await _appendBackup(prefs, tripsBackupKey(vehicleId), <String>[raw]);
      await prefs.remove(key);
      return const TripLoadResult(
          trips: <TripSummary>[], skippedEntries: 1, backedUp: true);
    }
    final trips = <TripSummary>[];
    final bad = <String>[];
    for (final entry in decoded) {
      final trip = TripSummary.fromJson(entry);
      if (trip == null || trip.vehicleId != vehicleId) {
        bad.add(_encodeLoose(entry));
      } else {
        trips.add(trip);
      }
    }
    if (bad.isNotEmpty) {
      await _appendBackup(prefs, tripsBackupKey(vehicleId), bad);
      // إعادة كتابة السجلات السليمة فقط بعد حفظ التالفة احتياطياً.
      await _writeTripsWith(prefs, vehicleId, trips);
    }
    _sortNewestFirst(trips);
    return TripLoadResult(
      trips: List<TripSummary>.unmodifiable(trips),
      skippedEntries: bad.length,
      backedUp: bad.isNotEmpty,
    );
  }

  Future<void> _writeTrips(String vehicleId, List<TripSummary> trips) async {
    await _writeTripsWith(await _preferences, vehicleId, trips);
  }

  Future<void> _writeTripsWith(
    SharedPreferences prefs,
    String vehicleId,
    List<TripSummary> trips,
  ) async {
    final sorted = List<TripSummary>.of(trips);
    _sortNewestFirst(sorted);
    final capped = sorted.take(maxTripsPerVehicle).toList();
    await prefs.setString(
      tripsKey(vehicleId),
      jsonEncode(capped.map((trip) => trip.toJson()).toList()),
    );
  }

  static void _sortNewestFirst(List<TripSummary> trips) {
    trips.sort((a, b) => b.startedAt.compareTo(a.startedAt));
  }

  // ------------------------------------------------------------------
  // لقطة الرحلة الجارية (استعادة بعد الإغلاق المفاجئ)
  // ------------------------------------------------------------------

  Future<void> saveInProgress(
    String vehicleId,
    Map<String, dynamic> snapshot,
  ) =>
      _serialize(() async {
        final prefs = await _preferences;
        await prefs.setString(inProgressKey(vehicleId), jsonEncode(snapshot));
        final index = _readIndex(prefs);
        if (!index.contains(vehicleId)) {
          index.add(vehicleId);
          await prefs.setString(inProgressIndexKey, jsonEncode(index));
        }
      });

  Future<TripSnapshotLoad> loadInProgress(String vehicleId) =>
      _serialize(() async {
        final prefs = await _preferences;
        final raw = await prefs.loadString(inProgressKey(vehicleId));
        if (raw == null || raw.isEmpty) return const TripSnapshotLoad();
        Object? decoded;
        try {
          decoded = jsonDecode(raw);
        } on FormatException {
          decoded = null;
        }
        if (decoded is Map) {
          return TripSnapshotLoad(snapshot: Map<String, dynamic>.from(decoded));
        }
        await _quarantine(prefs, vehicleId, raw);
        return const TripSnapshotLoad(corrupted: true);
      });

  /// ينقل لقطة لا يمكن استعادتها إلى النسخة الاحتياطية ويزيلها من الفهرس.
  Future<void> quarantineInProgress(String vehicleId) => _serialize(() async {
        final prefs = await _preferences;
        final raw = prefs.getString(inProgressKey(vehicleId));
        if (raw == null) {
          await _removeFromIndex(prefs, vehicleId);
          return;
        }
        await _quarantine(prefs, vehicleId, raw);
      });

  Future<void> clearInProgress(String vehicleId) => _serialize(() async {
        final prefs = await _preferences;
        await prefs.remove(inProgressKey(vehicleId));
        await _removeFromIndex(prefs, vehicleId);
      });

  /// المركبات التي لديها لقطة رحلة جارية محفوظة (من جلسة سابقة).
  Future<List<String>> inProgressVehicleIds() => _serialize(() async {
        final prefs = await _preferences;
        final index = _readIndex(prefs);
        return List<String>.unmodifiable(index);
      });

  Future<void> _quarantine(
    SharedPreferences prefs,
    String vehicleId,
    String raw,
  ) async {
    await _appendBackup(prefs, inProgressBackupKey(vehicleId), <String>[raw]);
    await prefs.remove(inProgressKey(vehicleId));
    await _removeFromIndex(prefs, vehicleId);
  }

  List<String> _readIndex(SharedPreferences prefs) {
    final raw = prefs.getString(inProgressIndexKey);
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().where((s) => s.isNotEmpty).toList();
      }
    } on FormatException {
      // فهرس تالف: يُعاد بناؤه تدريجياً من عمليات الحفظ اللاحقة.
    }
    return <String>[];
  }

  Future<void> _removeFromIndex(
      SharedPreferences prefs, String vehicleId) async {
    final index = _readIndex(prefs);
    if (index.remove(vehicleId)) {
      await prefs.setString(inProgressIndexKey, jsonEncode(index));
    }
  }

  // ------------------------------------------------------------------
  // الإعدادات
  // ------------------------------------------------------------------

  /// `null` إن لم يُحفظ تفضيل بعد.
  Future<bool?> loadAutoRecord() => _serialize(() async {
        final prefs = await _preferences;
        final value = prefs.get(autoRecordKey);
        return value is bool ? value : null;
      });

  Future<void> saveAutoRecord(bool value) => _serialize(() async {
        final prefs = await _preferences;
        await prefs.setBool(autoRecordKey, value);
      });

  // ------------------------------------------------------------------

  Future<void> _appendBackup(
    SharedPreferences prefs,
    String key,
    List<String> items,
  ) async {
    final existing = <String>[];
    final raw = prefs.getString(key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) existing.addAll(decoded.whereType<String>());
      } on FormatException {
        existing.add(raw);
      }
    }
    var changed = false;
    for (final item in items) {
      if (existing.contains(item)) continue;
      existing.add(item);
      changed = true;
    }
    if (!changed) return;
    final capped = existing.length > maxBackupItems
        ? existing.sublist(existing.length - maxBackupItems)
        : existing;
    await prefs.setString(key, jsonEncode(capped));
  }

  static String _encodeLoose(Object? entry) {
    try {
      return jsonEncode(entry);
    } catch (_) {
      return '$entry';
    }
  }
}
