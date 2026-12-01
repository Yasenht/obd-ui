import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/maintenance_plan.dart';
import '../models/odometer.dart';

/// ما يُقرأ من التخزين لمركبة واحدة.
class MaintenancePlanSnapshot {
  const MaintenancePlanSnapshot({
    required this.vehicleId,
    required this.items,
    required this.odometerHistory,
    this.warnings = const <String>[],
  });

  final String vehicleId;
  final List<MaintenancePlanItem> items;

  /// مرتبة زمنياً، الأحدث أخيراً.
  final List<OdometerReading> odometerHistory;

  /// تحذيرات عربية عند وجود بيانات تالفة (مع حفظ نسخة خام احتياطية).
  final List<String> warnings;
}

/// تخزين خطة الصيانة وسجل قراءات العداد لكل مركبة في [SharedPreferences].
///
/// المفاتيح مُصدَّرة بالإصدار ومقسّمة حسب معرّف المركبة
/// (`vehicle:<serverId>`):
/// - `maintenance_center.v1.items.<vehicleId>`
/// - `maintenance_center.v1.odometer.<vehicleId>`
///
/// عند تعذّر فك JSON أو وجود عناصر تالفة: تُتجاهل العناصر التالفة فقط،
/// وتُحفظ القيمة الخام كما هي في مفتاح احتياطي (`<key>.corrupt_backup`)
/// ويُعاد تحذير — لا يُمسح شيء بصمت.
class MaintenancePlanStore {
  MaintenancePlanStore({
    Future<SharedPreferences> Function()? preferencesLoader,
    this.maxOdometerReadings = 200,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferencesLoader;
  Future<SharedPreferences>? _prefs;
  final int maxOdometerReadings;

  Future<SharedPreferences> get _preferences => _prefs ??= _preferencesLoader();

  static const String keyPrefix = 'maintenance_center.v1';

  static String itemsKey(String vehicleId) => '$keyPrefix.items.$vehicleId';
  static String odometerKey(String vehicleId) =>
      '$keyPrefix.odometer.$vehicleId';
  static String backupKey(String key) => '$key.corrupt_backup';

  /// يقرأ الخطة وسجل العداد معاً.
  Future<MaintenancePlanSnapshot> load(String vehicleId) async {
    final items = await loadItems(vehicleId);
    final odometer = await loadOdometerHistory(vehicleId);
    return MaintenancePlanSnapshot(
      vehicleId: vehicleId,
      items: items.items,
      odometerHistory: odometer.readings,
      warnings: [
        if (items.warning != null) items.warning!,
        if (odometer.warning != null) odometer.warning!,
      ],
    );
  }

  Future<({List<MaintenancePlanItem> items, String? warning})> loadItems(
    String vehicleId,
  ) async {
    final result = await _readList<MaintenancePlanItem>(
      itemsKey(vehicleId),
      MaintenancePlanItem.fromJson,
      'بنود خطة الصيانة',
    );
    final seen = <String>{};
    final items = <MaintenancePlanItem>[];
    for (final item in result.values) {
      if (!seen.add(item.id)) continue;
      // المفتاح هو المرجع لهوية المركبة.
      items.add(item.vehicleId == vehicleId
          ? item
          : item.copyWith(vehicleId: vehicleId));
    }
    return (
      items: List<MaintenancePlanItem>.unmodifiable(items),
      warning: result.warning,
    );
  }

  Future<({List<OdometerReading> readings, String? warning})>
      loadOdometerHistory(String vehicleId) async {
    final result = await _readList<OdometerReading>(
      odometerKey(vehicleId),
      OdometerReading.fromJson,
      'سجل قراءات العداد',
    );
    return (
      readings: _normalizeHistory(result.values),
      warning: result.warning
    );
  }

  Future<void> saveItems(
    String vehicleId,
    List<MaintenancePlanItem> items,
  ) async {
    final prefs = await _preferences;
    await prefs.setString(
      itemsKey(vehicleId),
      jsonEncode([for (final item in items) item.toJson()]),
    );
  }

  /// يحفظ سجل العداد مرتباً (الأحدث أخيراً) ومقصوصاً إلى
  /// [maxOdometerReadings]، ويعيد ما حُفظ فعلاً.
  Future<List<OdometerReading>> saveOdometerHistory(
    String vehicleId,
    List<OdometerReading> readings,
  ) async {
    final normalized = _normalizeHistory(readings);
    final prefs = await _preferences;
    await prefs.setString(
      odometerKey(vehicleId),
      jsonEncode([for (final reading in normalized) reading.toJson()]),
    );
    return normalized;
  }

  /// يحذف خطة وسجل عداد مركبة (تبقى النسخ الاحتياطية للبيانات التالفة).
  Future<void> clearVehicle(String vehicleId) async {
    final prefs = await _preferences;
    await prefs.remove(itemsKey(vehicleId));
    await prefs.remove(odometerKey(vehicleId));
  }

  List<OdometerReading> _normalizeHistory(Iterable<OdometerReading> raw) {
    final sorted =
        raw.where((reading) => reading.km.isFinite && reading.km >= 0).toList();
    // ترتيب مستقر حسب الزمن: الأحدث أخيراً.
    final indexed = [
      for (var i = 0; i < sorted.length; i++) (index: i, reading: sorted[i]),
    ]..sort((a, b) {
        final byTime = a.reading.recordedAt.compareTo(b.reading.recordedAt);
        return byTime != 0 ? byTime : a.index.compareTo(b.index);
      });
    final ordered = [for (final entry in indexed) entry.reading];
    final start = ordered.length > maxOdometerReadings
        ? ordered.length - maxOdometerReadings
        : 0;
    return List<OdometerReading>.unmodifiable(ordered.sublist(start));
  }

  Future<({List<T> values, String? warning})> _readList<T>(
    String key,
    T? Function(Object? raw) decode,
    String label,
  ) async {
    final prefs = await _preferences;
    String? raw;
    try {
      raw = prefs.getString(key);
    } catch (_) {
      // القيمة ليست نصاً (نوع آخر محفوظ بالخطأ).
      final other = prefs.get(key);
      await _backup(prefs, key, '$other');
      return (
        values: <T>[],
        warning: 'تعذّرت قراءة $label (نوع بيانات غير متوقع). '
            'حُفظت نسخة احتياطية ولم يُحذف شيء.',
      );
    }
    if (raw == null || raw.trim().isEmpty) {
      return (values: <T>[], warning: null);
    }

    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      await _backup(prefs, key, raw);
      return (
        values: <T>[],
        warning: 'تعذّرت قراءة $label المحفوظة لأنها تالفة. '
            'حُفظت نسخة خام احتياطية ولم تُحذف.',
      );
    }
    if (decoded is! List) {
      await _backup(prefs, key, raw);
      return (
        values: <T>[],
        warning: 'صيغة $label المحفوظة غير متوقعة. '
            'حُفظت نسخة خام احتياطية ولم تُحذف.',
      );
    }

    final values = <T>[];
    var skipped = 0;
    for (final entry in decoded) {
      T? value;
      try {
        value = decode(entry);
      } catch (_) {
        value = null;
      }
      if (value == null) {
        skipped++;
      } else {
        values.add(value);
      }
    }
    if (skipped > 0) {
      await _backup(prefs, key, raw);
      return (
        values: values,
        warning: 'تم تجاهل $skipped من عناصر $label لأنها تالفة. '
            'حُفظت نسخة خام احتياطية من البيانات الأصلية.',
      );
    }
    return (values: values, warning: null);
  }

  /// يحفظ القيمة الخام في مفتاح احتياطي دون الكتابة فوق نسخة احتياطية
  /// مختلفة سابقة (تُحفظ الجديدة بلاحقة زمنية).
  Future<void> _backup(SharedPreferences prefs, String key, String raw) async {
    final base = backupKey(key);
    if (prefs.get(base) == null) {
      await prefs.setString(base, raw);
      return;
    }
    for (final existingKey in prefs.getKeys()) {
      if (existingKey.startsWith(base) && prefs.get(existingKey) == raw) {
        return;
      }
    }
    final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    await prefs.setString('$base.$stamp', raw);
  }
}
