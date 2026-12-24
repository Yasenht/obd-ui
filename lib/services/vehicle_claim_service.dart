/// ربط سيارات سُجّلت قبل وجود الحساب بحساب المستخدم.
///
/// الخادم لا يُظهر للحساب سيارة خُزّنت بلا حساب (404) حتى يُعاد إرسالها بـ
/// `POST vehicles/` مع الرمز. عندها يعيد المعرّف نفسه إن لم يكن لها مالك، أو
/// سيارة جديدة إن كان رقم هيكلها مسجّلاً لحساب آخر.
///
/// لا يُربط إلا ما وافق عليه المستخدم بالاسم: قد يحتفظ الهاتف بسيارة شخص آخر
/// فُتحت من البحث يوماً. ولا يُحذف شيء من الهاتف في أي حالة.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local_health_repository.dart';
import '../models/vehicle_management.dart';
import 'vehicle_management_api.dart';

enum VehicleClaimState {
  /// لم يصل الطلب بعد: يُعاد مع كل مزامنة، وسجلات السيارة تنتظره.
  pending,

  /// صارت للحساب بالمعرّف نفسه.
  linked,

  /// سجّلها الخادم سيارةً جديدة بمعرّف آخر: سجلات الهاتف القديمة لا تُرفع.
  separate,

  /// رفض الخادم البيانات.
  rejected,
}

@immutable
class VehicleClaim {
  const VehicleClaim({
    required this.id,
    required this.vin,
    required this.name,
    this.make,
    this.model,
    this.year,
    this.likelyMine = false,
    this.state = VehicleClaimState.pending,
    this.dismissed = false,
  });

  /// معرّف الخادم بلا بادئة `vehicle:`.
  final String id;
  final String vin;
  final String name;
  final String? make;
  final String? model;
  final int? year;

  /// آخر سيارة مختارة، أو سيارة وُصل بها الجهاز: تُختار مسبقاً في السؤال.
  final bool likelyMine;
  final VehicleClaimState state;

  /// أغلق المستخدم الملاحظة.
  final bool dismissed;

  static VehicleClaim? fromJson(Object? raw, {bool likelyMine = false}) {
    if (raw is! Map) return null;
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value.trim() : null;
    final id = text(raw['id'])?.replaceFirst('vehicle:', '');
    final vin = VehicleVin.normalize(text(raw['vin']) ?? '');
    if (id == null || !VehicleVin.isValid(vin)) return null;
    final year = raw['year'];
    return VehicleClaim(
      id: id,
      vin: vin,
      name: text(raw['name'] ?? raw['displayName']) ?? vin,
      make: text(raw['make']),
      model: text(raw['model']),
      year: year is int ? year : null,
      likelyMine: likelyMine,
      state: VehicleClaimState.values
              .where((state) => state.name == raw['state'])
              .firstOrNull ??
          VehicleClaimState.pending,
      dismissed: raw['dismissed'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'vin': vin,
        'name': name,
        if (make != null) 'make': make,
        if (model != null) 'model': model,
        if (year != null) 'year': year,
        'state': state.name,
        if (dismissed) 'dismissed': true,
      };

  VehicleClaim _with({VehicleClaimState? state, bool? dismissed}) =>
      VehicleClaim(
        id: id,
        vin: vin,
        name: name,
        make: make,
        model: model,
        year: year,
        likelyMine: likelyMine,
        state: state ?? this.state,
        dismissed: dismissed ?? this.dismissed,
      );
}

class VehicleClaimService extends ChangeNotifier {
  VehicleClaimService({
    required Future<SharedPreferences> Function() preferences,
    required Future<String> Function(VehicleClaim claim) register,
  })  : _preferences = preferences,
        _register = register;

  static const String key = 'vehicle_claims_v1';

  final Future<SharedPreferences> Function() _preferences;

  /// يسجّل السيارة ويعيد معرّفها. يرمي [VehicleApiException].
  final Future<String> Function(VehicleClaim claim) _register;

  final Map<String, VehicleClaim> _claims = {};
  Future<void>? _loading;
  Future<Set<String>>? _running;
  bool _disposed = false;

  static String _plain(String vehicleId) =>
      vehicleId.replaceFirst('vehicle:', '').trim();

  VehicleClaim? of(String? vehicleId) =>
      vehicleId == null ? null : _claims[_plain(vehicleId)];

  bool isPending(String vehicleId) =>
      of(vehicleId)?.state == VehicleClaimState.pending;

  /// سيارات الهاتف المعروفة برقم هيكلها، الأرجح ملكيتها أولاً.
  static Future<List<VehicleClaim>> candidates(
      Future<SharedPreferences> Function() preferences) async {
    final found = <String, VehicleClaim>{};
    void add(Object? raw, {required bool likelyMine}) {
      final claim = VehicleClaim.fromJson(raw, likelyMine: likelyMine);
      if (claim != null) found.putIfAbsent(claim.id, () => claim);
    }

    final prefs = await preferences();
    Object? read(String key) {
      try {
        return jsonDecode(prefs.getString(key) ?? 'null');
      } on FormatException {
        return null;
      }
    }

    add(read('selected_vehicle_v1'), likelyMine: true);
    if (read('device_vehicle_map_v1') case final Map<dynamic, dynamic> map) {
      for (final raw in map.values) {
        add(raw, likelyMine: true);
      }
    }
    final profiles =
        await LocalHealthRecordRepository(preferencesLoader: preferences)
            .listProfiles();
    for (final profile in profiles) {
      if (!profile.id.startsWith('vehicle:')) continue;
      add({
        'id': profile.id,
        'vin': profile.vin,
        'name': profile.displayName,
        'make': profile.make,
        'model': profile.model,
        'year': profile.year,
      }, likelyMine: false);
    }
    return found.values.toList();
  }

  Future<void> load() => _loading ??= () async {
        try {
          final raw = (await _preferences()).getString(key);
          final list = raw == null ? null : jsonDecode(raw);
          if (list is! List) return;
          for (final item in list) {
            final claim = VehicleClaim.fromJson(item);
            if (claim != null) _claims.putIfAbsent(claim.id, () => claim);
          }
          _notify();
        } on Object catch (error) {
          debugPrint('VehicleClaimService: not loaded ($error)');
        }
      }();

  Future<void> add(Iterable<VehicleClaim> claims) async {
    await load();
    for (final claim in claims) {
      _claims.putIfAbsent(claim.id, () => claim);
    }
    await _save();
    _notify();
  }

  Future<void> dismiss(String vehicleId) async {
    final claim = of(vehicleId);
    if (claim == null) return;
    _claims[claim.id] = claim._with(dismissed: true);
    _notify();
    await _save();
  }

  /// يربط ما لم يُربط بعد، ويعيد معرّفات ما رُبط الآن (بصيغة `vehicle:<id>`).
  Future<Set<String>> run() =>
      _running ??= _run().whenComplete(() => _running = null);

  Future<Set<String>> _run() async {
    await load();
    final linked = <String>{};
    for (final claim in _claims.values.toList()) {
      if (_disposed) break;
      if (claim.state != VehicleClaimState.pending) continue;
      final VehicleClaimState state;
      try {
        final id = _plain(await _register(claim));
        if (id.isEmpty) continue;
        state = id == claim.id
            ? VehicleClaimState.linked
            : VehicleClaimState.separate;
      } on VehicleApiException catch (error) {
        if (!const {400, 409, 422}.contains(error.statusCode)) {
          // بلا اتصال أو خادم مشغول: تبقى منتظرة، والبقية ستفشل مثلها.
          if (error.statusCode == null) break;
          continue;
        }
        _claims[claim.id] = claim._with(state: VehicleClaimState.rejected);
        continue;
      }
      _claims[claim.id] = claim._with(state: state);
      if (state == VehicleClaimState.linked) linked.add('vehicle:${claim.id}');
      // بعد كل سيارة: إغلاق التطبيق لا يعيد ما تم.
      await _save();
    }
    await _save();
    _notify();
    return linked;
  }

  Future<void> _save() async {
    if (_claims.isEmpty) return;
    try {
      await (await _preferences()).setString(
          key, jsonEncode([for (final c in _claims.values) c.toJson()]));
    } on Object catch (error) {
      debugPrint('VehicleClaimService: not saved ($error)');
    }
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
