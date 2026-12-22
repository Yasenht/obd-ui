/// تخزين كل حساب معزول عن غيره على الهاتف نفسه.
///
/// كل خدمات التطبيق تحفظ في [SharedPreferences] ومجلد التطبيق. بدل تغييرها
/// كلها، يُحقن لها [AccountStorage]: نفس المفاتيح، لكن تحت بادئة الحساب. بلا
/// حساب تبقى المفاتيح كما كانت تماماً، فلا يتغير شيء لمن لا يسجّل الدخول.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AccountStorage {
  const AccountStorage(this.accountId, {this.baseDirectory});

  /// بيانات الهاتف بلا حساب.
  const AccountStorage.device({this.baseDirectory}) : accountId = null;

  final String? accountId;

  /// للاختبارات.
  final Future<Directory> Function()? baseDirectory;

  static const String _root = 'acct/';

  /// خاصة بالهاتف لا بالحساب: مظهر التطبيق، ومخابئ عامة بلا بيانات شخصية،
  /// وآخر جهاز OBD اتصل به الهاتف.
  static const Set<String> deviceKeys = {
    'app_theme_mode_v1',
    'app_theme_colors_v1',
    'ui_reduce_motion_v1',
    'ui_haptics_v1',
    'vehicle_catalog_recent_v1',
    'vehicle_logo_index_v1',
    'ble_last_device_v1',
    installKey,
  };

  /// علامة تثبيت: Keychain يبقى بعد حذف التطبيق، وهذه لا تبقى.
  static const String installKey = 'app_install_v1';

  static const List<String> _deviceKeyPrefixes = [
    'vehicle_image_lookup_v1:',
    'vin_decode_nhtsa_v1:',
  ];

  /// مجلدات البيانات الشخصية داخل مجلد التطبيق.
  static const List<String> _directories = ['trip_routes', 'vehicle_images'];

  static bool isDeviceKey(String key) =>
      deviceKeys.contains(key) || _deviceKeyPrefixes.any(key.startsWith);

  /// بصمة المعرّف: لا يظهر معرّف الحساب في أسماء المفاتيح والملفات.
  static String _digest(String id) =>
      sha256.convert(utf8.encode(id)).toString().substring(0, 24);

  String get prefix => accountId == null ? '' : '$_root${_digest(accountId!)}/';

  Future<SharedPreferences> prefs() async {
    final all = await SharedPreferences.getInstance();
    return accountId == null ? all : ScopedPreferences(all, prefix);
  }

  Future<Directory> directory() async {
    final base = await (baseDirectory ?? getApplicationSupportDirectory)();
    return accountId == null
        ? base
        : Directory('${base.path}/accounts/${_digest(accountId!)}');
  }

  /// حسابات مُحيت: عملية بدأت قبل المحو وتأخرت لا تكتب بياناتها من جديد.
  static final Set<String> _erased = {};

  /// قبل فتح الحساب: يُسمح بالكتابة من جديد إن دخل حساب مُحي سابقاً.
  void open() => _erased.remove(prefix);

  /// يمسح كل بيانات هذا الحساب من الهاتف بعد حذفه. بيانات الحسابات الأخرى
  /// وبيانات الهاتف العامة لا تُمس.
  Future<void> erase() async {
    if (accountId == null) return;
    _erased.add(prefix);
    try {
      await (await prefs()).clear();
      final files = await directory();
      if (await files.exists()) await files.delete(recursive: true);
    } on Exception catch (error) {
      debugPrint('AccountStorage: erase incomplete (${error.runtimeType})');
    }
  }

  // ---- بيانات سُجّلت قبل وجود الحساب ----

  static const String _decidedKey = 'device_data_decided_v1';

  /// مفاتيح البيانات المسجّلة بلا حساب.
  static Iterable<String> _unclaimed(SharedPreferences all) =>
      all.getKeys().where((key) => !key.startsWith(_root) && !isDeviceKey(key));

  /// هل يُسأل هذا الحساب عن بيانات الهاتف؟ مرة واحدة، وإن وُجدت مركبة فعلاً.
  Future<bool> shouldOfferDeviceData() async {
    if (accountId == null) return false;
    final all = await SharedPreferences.getInstance();
    return all.getBool('$prefix$_decidedKey') != true &&
        all.containsKey('selected_vehicle_v1');
  }

  Future<void> declineDeviceData() async =>
      (await prefs()).setBool(_decidedKey, true);

  /// ينقل بيانات الهاتف إلى هذا الحساب بعد موافقة صريحة. ما لم يُنسخ بنجاح لا
  /// يُحذف أصله، وما هو موجود في الحساب لا يُستبدل.
  Future<void> claimDeviceData() async {
    if (accountId == null) return;
    final all = await SharedPreferences.getInstance();
    final mine = await prefs();
    for (final key in _unclaimed(all).toList()) {
      if (!mine.containsKey(key) && !await _copy(mine, key, all.get(key))) {
        continue;
      }
      await all.remove(key);
    }
    final from = await (baseDirectory ?? getApplicationSupportDirectory)();
    final to = await directory();
    for (final name in _directories) {
      final source = Directory('${from.path}/$name');
      final target = Directory('${to.path}/$name');
      if (!await source.exists() || await target.exists()) continue;
      await target.parent.create(recursive: true);
      await source.rename(target.path);
    }
    await mine.setBool(_decidedKey, true);
  }

  static Future<bool> _copy(
          SharedPreferences to, String key, Object? value) async =>
      switch (value) {
        final String v => await to.setString(key, v),
        final bool v => await to.setBool(key, v),
        final int v => await to.setInt(key, v),
        final double v => await to.setDouble(key, v),
        final List<String> v => await to.setStringList(key, v),
        _ => false,
      };
}

/// [SharedPreferences] يرى مفاتيح حساب واحد فقط، ومفاتيح الهاتف العامة.
@visibleForTesting
class ScopedPreferences implements SharedPreferences {
  ScopedPreferences(this._all, this._prefix);

  final SharedPreferences _all;
  final String _prefix;

  String _key(String key) =>
      AccountStorage.isDeviceKey(key) ? key : '$_prefix$key';

  /// كتابة لحساب مُحي تُهمل. مفاتيح الهاتف العامة لا تتأثر.
  Future<bool> _write(
          String key, Future<bool> Function(String scoped) write) async =>
      AccountStorage._erased.contains(_prefix) &&
              !AccountStorage.isDeviceKey(key)
          ? false
          : await write(_key(key));

  @override
  Set<String> getKeys() => {
        for (final key in _all.getKeys())
          if (key.startsWith(_prefix))
            key.substring(_prefix.length)
          else if (AccountStorage.isDeviceKey(key))
            key,
      };

  @override
  Object? get(String key) => _all.get(_key(key));
  @override
  bool? getBool(String key) => _all.getBool(_key(key));
  @override
  int? getInt(String key) => _all.getInt(_key(key));
  @override
  double? getDouble(String key) => _all.getDouble(_key(key));
  @override
  String? getString(String key) => _all.getString(_key(key));
  @override
  List<String>? getStringList(String key) => _all.getStringList(_key(key));
  @override
  bool containsKey(String key) => _all.containsKey(_key(key));
  @override
  Future<bool> setBool(String key, bool value) =>
      _write(key, (k) => _all.setBool(k, value));
  @override
  Future<bool> setInt(String key, int value) =>
      _write(key, (k) => _all.setInt(k, value));
  @override
  Future<bool> setDouble(String key, double value) =>
      _write(key, (k) => _all.setDouble(k, value));
  @override
  Future<bool> setString(String key, String value) =>
      _write(key, (k) => _all.setString(k, value));
  @override
  Future<bool> setStringList(String key, List<String> value) =>
      _write(key, (k) => _all.setStringList(k, value));
  @override
  Future<bool> remove(String key) => _all.remove(_key(key));

  /// مفاتيح هذا الحساب فقط، لا التطبيق كله.
  @override
  Future<bool> clear() async {
    for (final key in _all.getKeys().toList()) {
      if (key.startsWith(_prefix)) await _all.remove(key);
    }
    return true;
  }

  @override
  Future<void> reload() => _all.reload();
  @override
  Future<bool> commit() async => true;
}
