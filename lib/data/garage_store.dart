/// إعدادات المرآب الافتراضي لكل مركبة، على هذا الهاتف فقط.
///
/// لا واجهة خادم لها بعد (3D_VIRTUAL_GARAGE_BACKEND_REQUIREMENTS.md §9).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/garage_model.dart';

/// جودة العرض: تلقائية، أو ثابتة، أو الرسّام المدمج الخفيف بلا WebGL.
enum GarageQuality { auto, high, medium, low, basic }

class GarageStore extends ChangeNotifier {
  GarageStore({Future<SharedPreferences> Function()? preferences})
      : _preferences = preferences ?? SharedPreferences.getInstance;

  static const String storageKey = 'virtual_garage_v1';
  static const int maxVehicles = 200;

  final Future<SharedPreferences> Function() _preferences;
  final Map<String, GarageVehicleSettings> _vehicles = {};
  GarageQuality _quality = GarageQuality.auto;
  Future<void>? _loading;

  GarageQuality get quality => _quality;

  GarageMotionSettings _motion = const GarageMotionSettings();
  GarageMotionSettings get motion => _motion;

  static String _key(String vehicleId) {
    final id = vehicleId.trim();
    return id.startsWith('vehicle:') ? id.substring(8) : id;
  }

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final raw = (await _preferences()).get(storageKey);
    if (raw is String) {
      try {
        final json = jsonDecode(raw);
        if (json is Map) {
          _quality = GarageQuality.values
                  .where((value) => value.name == json['quality'])
                  .firstOrNull ??
              GarageQuality.auto;
          _motion = GarageMotionSettings.fromJson(json['motion']);
          final vehicles = json['vehicles'];
          if (vehicles is Map) {
            for (final MapEntry(:key, :value) in vehicles.entries) {
              final settings = GarageVehicleSettings.fromJson(value);
              if (settings != null) _vehicles['$key'] = settings;
            }
          }
        }
      } on FormatException {
        // قيمة تالفة: إعدادات أصلية، ولا يتوقف الإقلاع.
      }
    }
    notifyListeners();
  }

  GarageVehicleSettings settingsFor(String vehicleId) =>
      _vehicles[_key(vehicleId)] ?? GarageVehicleSettings.empty;

  Future<void> update(String vehicleId,
      GarageVehicleSettings Function(GarageVehicleSettings) change) async {
    await load();
    final key = _key(vehicleId);
    if (key.isEmpty) return;
    final next = change(settingsFor(key));
    _vehicles.remove(key);
    _vehicles[key] = next;
    while (_vehicles.length > maxVehicles) {
      _vehicles.remove(_vehicles.keys.first);
    }
    await _persist();
  }

  /// حُذفت المركبة نهائياً.
  Future<void> remove(String vehicleId) async {
    await load();
    if (_vehicles.remove(_key(vehicleId)) != null) await _persist();
  }

  Future<void> setQuality(GarageQuality value) async {
    await load();
    if (value == _quality) return;
    _quality = value;
    await _persist();
  }

  Future<void> setMotion(GarageMotionSettings value) async {
    await load();
    if (value == _motion) return;
    _motion = value;
    await _persist();
  }

  Future<void> _persist() async {
    notifyListeners();
    await (await _preferences()).setString(
      storageKey,
      jsonEncode({
        'schema': 1,
        'quality': _quality.name,
        'motion': _motion.toJson(),
        'vehicles': {
          for (final MapEntry(:key, :value) in _vehicles.entries)
            key: value.toJson(),
        },
      }),
    );
  }
}
