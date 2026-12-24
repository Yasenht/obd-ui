/// حفظ الجلسة في مخزن النظام الآمن: Keychain على iOS، وKeystore على Android.
///
/// لا تُحفظ كلمة المرور أبداً، ولا تُكتب الرموز في SharedPreferences.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account.dart';
import 'account_storage.dart';

@immutable
class StoredSession {
  const StoredSession({
    required this.tokens,
    required this.account,
    required this.confirmedAt,
  });

  final AuthTokens tokens;
  final UserAccount account;

  /// آخر مرة أكد فيها الخادم أن الحساب نشط.
  final DateTime confirmedAt;

  String encode() => jsonEncode({
        'v': 1,
        'access': tokens.access,
        'refresh': tokens.refresh,
        'accessExpiresAt': tokens.accessExpiresAt.toIso8601String(),
        'account': account.toJson(),
        'confirmedAt': confirmedAt.toIso8601String(),
      });

  static StoredSession? decode(String? raw) {
    if (raw == null) return null;
    try {
      final json = mapOrNull(jsonDecode(raw));
      final access = textOrNull(json?['access']);
      final refresh = textOrNull(json?['refresh']);
      final expires = utcOrNull(json?['accessExpiresAt']);
      final confirmed = utcOrNull(json?['confirmedAt']);
      final account = UserAccount.fromJson(json?['account']);
      if (access == null ||
          refresh == null ||
          expires == null ||
          confirmed == null ||
          account == null) {
        return null;
      }
      return StoredSession(
        tokens: AuthTokens(
            access: access, refresh: refresh, accessExpiresAt: expires),
        account: account,
        confirmedAt: confirmed,
      );
    } on FormatException {
      return null;
    }
  }
}

abstract interface class SessionStore {
  Future<StoredSession?> read();
  Future<void> write(StoredSession session);
  Future<void> clear();
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              // لا نسخ احتياطي ولا نقل إلى جهاز آخر، ومتاح بعد أول فتح للقفل
              // حتى تعمل المزامنة في الخلفية.
              iOptions: IOSOptions(
                  accessibility:
                      KeychainAccessibility.first_unlock_this_device),
            );

  static const String _key = 'session_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<StoredSession?> read() async {
    try {
      // Keychain يبقى بعد حذف التطبيق: تثبيت جديد يبدأ بلا جلسة قديمة.
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(AccountStorage.installKey) != true) {
        await _storage.delete(key: _key);
        await prefs.setBool(AccountStorage.installKey, true);
        return null;
      }
      return StoredSession.decode(await _storage.read(key: _key));
    } on PlatformException catch (error) {
      // مفتاح النظام تغيّر أو تلف: تسجيل دخول جديد، لا توقف التطبيق.
      debugPrint('SessionStore: read failed (${error.code})');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> write(StoredSession session) =>
      _storage.write(key: _key, value: session.encode());

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } on PlatformException catch (error) {
      debugPrint('SessionStore: clear failed (${error.code})');
    } on MissingPluginException {
      // لا مخزن على هذه المنصة: لا جلسة محفوظة أصلاً.
    }
  }
}
