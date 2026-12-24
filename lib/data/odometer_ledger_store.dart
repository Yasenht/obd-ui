import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/odometer_ledger.dart';

/// تخزين [OdometerLedger] لكل مركبة في مفتاح واحد: الرحلات المطبّقة وسجل
/// التحديثات يُحفظان معاً أو لا يُحفظان.
class OdometerLedgerStore {
  OdometerLedgerStore({Future<SharedPreferences> Function()? preferencesLoader})
      : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferencesLoader;

  static const String keyPrefix = 'odometer_sync.v1.ledger';
  static String keyFor(String vehicleId) => '$keyPrefix.$vehicleId';
  static String backupKeyFor(String vehicleId) =>
      '${keyFor(vehicleId)}.corrupt_backup';

  /// سجل فارغ إن لم يُحفظ شيء. البيانات التالفة تُنسخ احتياطياً ولا تُمسح
  /// بصمت؛ ويُعاد بناء السجل من الرحلات المحفوظة والقراءة المرجعية.
  Future<OdometerLedger> load(String vehicleId) async {
    final prefs = await _preferencesLoader();
    final raw = prefs.getString(keyFor(vehicleId));
    if (raw == null || raw.isEmpty) return OdometerLedger();
    OdometerLedger? ledger;
    try {
      ledger = OdometerLedger.fromJson(jsonDecode(raw));
    } on FormatException {
      ledger = null;
    }
    if (ledger == null) {
      await prefs.setString(backupKeyFor(vehicleId), raw);
      return OdometerLedger();
    }
    return ledger;
  }

  Future<void> save(String vehicleId, OdometerLedger ledger) async {
    final prefs = await _preferencesLoader();
    final ok =
        await prefs.setString(keyFor(vehicleId), jsonEncode(ledger.toJson()));
    if (!ok) throw StateError('odometer ledger was not saved');
  }
}
