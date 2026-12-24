/// تخزين مواصفات المركبات المسجّلة محلياً (الجيل، المحرك، الوقود...).
///
/// خادم إدارة المركبات الحالي يحفظ الاسم وVIN والماركة والموديل والسنة فقط،
/// فتُحفظ المواصفات الموسّعة هنا أولاً (تبقى بعد إعادة التشغيل) ثم تُرسل عبر
/// صندوق الإرسال المؤجل إلى `PUT /api/vehicles/:id/specs/` متى توفّر
/// (انظر VEHICLE_CATALOG_BACKEND_REQUIREMENTS.md).
///
/// المفتاح معرّف المركبة لدى الخادم بلا بادئة `vehicle:`. لا تُمسح بيانات
/// تالفة بصمت: الإدخال غير المقروء يُتجاهل ويبقى غيره.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/vehicle_specs.dart';

class VehicleSpecStore extends ChangeNotifier {
  VehicleSpecStore({Future<SharedPreferences> Function()? preferences})
      : _preferences = preferences ?? SharedPreferences.getInstance;

  static const String storageKey = 'vehicle_specs_v1';
  static const int maxVehicles = 200;

  final Future<SharedPreferences> Function() _preferences;
  final Map<String, VehicleSpecs> _specs = <String, VehicleSpecs>{};
  Future<void>? _loading;
  bool _loaded = false;

  bool get isLoaded => _loaded;

  static String _key(String vehicleId) {
    final id = vehicleId.trim();
    return id.startsWith('vehicle:') ? id.substring(8) : id;
  }

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await _preferences();
      final raw = prefs.getString(storageKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            final specs = VehicleSpecs.fromJson(value);
            if (key is String && specs != null) _specs[key] = specs;
          });
        }
      }
    } catch (error) {
      debugPrint('VehicleSpecStore: تعذر قراءة المواصفات: $error');
    }
    _loaded = true;
    notifyListeners();
  }

  /// مواصفات مركبة (null إن لم تُحفظ لها مواصفات).
  VehicleSpecs? specsFor(String? vehicleId) {
    if (vehicleId == null || vehicleId.trim().isEmpty) return null;
    return _specs[_key(vehicleId)];
  }

  /// حفظ/استبدال مواصفات مركبة. يعيد false إن فشلت الكتابة الدائمة (تبقى
  /// القيمة في الذاكرة لهذه الجلسة).
  Future<bool> save(String vehicleId, VehicleSpecs specs) async {
    final key = _key(vehicleId);
    if (key.isEmpty) return false;
    await load();
    _specs.remove(key);
    _specs[key] = specs;
    while (_specs.length > maxVehicles) {
      _specs.remove(_specs.keys.first);
    }
    notifyListeners();
    return _persist();
  }

  /// حُذفت المركبة نهائياً.
  Future<void> remove(String vehicleId) async {
    await load();
    if (_specs.remove(_key(vehicleId)) == null) return;
    notifyListeners();
    await _persist();
  }

  Future<bool> _persist() async {
    try {
      final prefs = await _preferences();
      await prefs.setString(
        storageKey,
        jsonEncode(<String, dynamic>{
          for (final entry in _specs.entries) entry.key: entry.value.toJson(),
        }),
      );
      return true;
    } catch (error) {
      debugPrint('VehicleSpecStore: تعذر حفظ المواصفات: $error');
      return false;
    }
  }
}
