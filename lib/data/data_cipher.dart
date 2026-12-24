/// تشفير بيانات الحساب المحفوظة على الهاتف (AES-256-GCM).
///
/// المفتاح عشوائي لكل تثبيت، ومكانه Keychain/Keystore فقط. نسخة احتياطية من
/// ملفات التطبيق بلا هذا المفتاح لا تُقرأ.
library;

import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DataCipher {
  DataCipher(List<int> key) : _key = SecretKeyData(key);

  /// المخزن الآمن موجود لكنه لا يجيب الآن: لا قراءة لما شُفّر، ولا كتابة نص
  /// صريح، ولا استبدال لبيانات قد تُقرأ في المحاولة التالية.
  DataCipher.locked() : _key = null;

  static const String _mark = 'enc1:';
  static final DartAesGcm _aes = AesGcm.with256bits().toSync();

  final SecretKeyData? _key;

  /// آخر ما فُكّ لكل موضع: القراءات متكررة ومتزامنة.
  final Map<String, (String, String)> _open = {};

  bool get locked => _key == null;

  static bool isEncrypted(String value) => value.startsWith(_mark);

  /// من هذا الطول فصاعداً يُشفَّر النص ويُفكّ في isolate: الخوارزمية هنا بلغة
  /// Dart ومتزامنة، ومئات الكيلوبايت منها تجمّد الواجهة.
  static const int largeText = 16 * 1024;

  /// نصوص كبيرة لم يكتمل حفظها بعد.
  final PendingTexts pending = PendingTexts();

  /// [place]: موضع القيمة. نقلها إلى موضع آخر يجعلها غير مقروءة.
  String encrypt(String plain, String place, {bool remember = false}) {
    final key = _key;
    if (key == null) throw StateError('data key unavailable');
    final value = _seal((key.bytes, plain, place));
    if (remember) _open[place] = (value, plain);
    return value;
  }

  /// مثل [encrypt]، خارج خيط الواجهة إن كان النص كبيراً.
  Future<String> encryptAsync(String plain, String place) async {
    final key = _key;
    if (key == null) throw StateError('data key unavailable');
    if (plain.length < largeText) return encrypt(plain, place);
    try {
      return await compute(_seal, (key.bytes, plain, place));
    } on Exception catch (error) {
      debugPrint('DataCipher: background failed (${error.runtimeType})');
      return encrypt(plain, place);
    }
  }

  /// null إن تلفت أو شُفّرت بمفتاح آخر. النص القديم غير المشفّر يعود كما هو.
  String? decrypt(String value, String place, {bool remember = false}) {
    if (!isEncrypted(value)) return value;
    final key = _key;
    if (key == null) return null;
    final known = _open[place];
    if (known != null && known.$1 == value) return known.$2;
    final plain = _unseal((key.bytes, value, place));
    if (remember && plain != null) _open[place] = (value, plain);
    return plain;
  }

  /// يفكّ نصاً كبيراً خارج خيط الواجهة، فتجده [decrypt] جاهزاً بعدها.
  Future<void> prepare(String value, String place) async {
    final key = _key;
    if (key == null || value.length < largeText || !isEncrypted(value)) return;
    if (_open[place]?.$1 == value) return;
    try {
      final plain = await compute(_unseal, (key.bytes, value, place));
      if (plain != null) remember(place, value, plain);
    } on Exception catch (error) {
      debugPrint('DataCipher: background failed (${error.runtimeType})');
    }
  }

  /// يفكّ أسطر ملف واحد، خارج خيط الواجهة إن كان كبيراً. السطر التالف null.
  Future<List<String?>> decryptLines(List<String> lines, String place) async {
    final key = _key;
    final size = lines.fold(0, (sum, line) => sum + line.length);
    if (key == null || size < largeText) {
      return [for (final line in lines) decrypt(line, place)];
    }
    return compute(_unsealLines, (key.bytes, lines, place));
  }

  static List<String?> _unsealLines((List<int>, List<String>, String) job) => [
        for (final line in job.$2)
          isEncrypted(line) ? _unseal((job.$1, line, job.$3)) : line,
      ];

  void remember(String place, String value, String plain) =>
      _open[place] = (value, plain);

  void forget(String place) => _open.remove(place);

  static String _seal((List<int>, String, String) job) {
    final (key, plain, place) = job;
    final box = _aes.encryptSync(utf8.encode(plain),
        secretKeyData: SecretKeyData(key),
        nonce: _aes.newNonce(),
        aad: utf8.encode(place));
    return '$_mark${base64Encode(box.concatenation())}';
  }

  static String? _unseal((List<int>, String, String) job) {
    final (key, value, place) = job;
    try {
      final box = SecretBox.fromConcatenation(
          base64Decode(value.substring(_mark.length)),
          nonceLength: 12,
          macLength: 16);
      return utf8.decode(_aes.decryptSync(box,
          secretKeyData: SecretKeyData(key), aad: utf8.encode(place)));
    } on SecretBoxAuthenticationError {
      return null;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }
}

/// كتابات تنتظر التشفير في isolate. القراءة خلالها ترى القيمة الجديدة، وكتابة
/// أو حذف أحدث لا تستبدله كتابة أقدم تأخرت.
class PendingTexts {
  final Map<String, ({int turn, String plain, bool isList})> _waiting = {};

  /// آخر دور كُتب أو حُذف فعلاً لكل موضع.
  final Map<String, int> _settled = {};
  int _turn = 0;

  Iterable<String> get places => _waiting.keys;

  ({int turn, String plain, bool isList})? operator [](String place) =>
      _waiting[place];

  int start(String place, String plain, {required bool isList}) {
    _waiting[place] = (turn: ++_turn, plain: plain, isList: isList);
    return _turn;
  }

  /// هل ما زال لهذه الكتابة أن تُحفظ؟
  bool finish(String place, int turn) {
    if (_waiting[place]?.turn == turn) _waiting.remove(place);
    if ((_settled[place] ?? 0) > turn) return false;
    _settled[place] = turn;
    return true;
  }

  /// كتابة أو حذف فوري يلغي كل ما سبقه لهذا الموضع.
  void settle(String place) {
    _waiting.remove(place);
    _settled[place] = ++_turn;
  }
}

/// يحضر مفتاح التشفير من المخزن الآمن، ويصنعه في أول مرة.
class DataKeyStore {
  DataKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              // مساحة مستقلة لا تُمحى مع أول خطأ: محوها يضيّع البيانات.
              aOptions: AndroidOptions(
                  resetOnError: false, storageNamespace: 'drive_scope_data'),
              iOptions: IOSOptions(
                  accessibility:
                      KeychainAccessibility.first_unlock_this_device),
            );

  static const String _name = 'data_key_v1';

  /// عدد مرات تشغيل متتالية لم يجب فيها المخزن.
  static const String failuresKey = 'data_key_failures_v1';

  /// بعدها يُعدّ المفتاح تالفاً نهائياً ويُصنع غيره، وإلا توقف الحفظ للأبد.
  static const int maxFailures = 3;

  final FlutterSecureStorage _storage;
  Future<DataCipher?>? _loading;
  DataCipher? _ready;
  bool _counted = false;

  /// null: لا مخزن آمن على هذه المنصة أصلاً.
  Future<DataCipher?> cipher() async {
    if (_ready case final ready?) return ready;
    final cipher = await (_loading ??= _load());
    // المقفل لا يُحفظ: يُعاد السؤال في المرة التالية.
    if (cipher?.locked ?? false) {
      _loading = null;
    } else {
      _ready = cipher;
    }
    return cipher;
  }

  Future<DataCipher?> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final saved = await _storage.read(key: _name);
      final cipher = saved == null ? await _create() : _parse(saved);
      if (prefs.containsKey(failuresKey)) await prefs.remove(failuresKey);
      return cipher ?? await _create();
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      debugPrint('DataKeyStore: unavailable (${error.code})');
      if (_counted) return DataCipher.locked();
      _counted = true;
      final failures = (prefs.getInt(failuresKey) ?? 0) + 1;
      await prefs.setInt(failuresKey, failures);
      if (failures < maxFailures) return DataCipher.locked();
      try {
        await _storage.delete(key: _name);
        final cipher = await _create();
        await prefs.remove(failuresKey);
        return cipher;
      } on PlatformException {
        return DataCipher.locked();
      }
    }
  }

  static DataCipher? _parse(String saved) {
    try {
      final bytes = base64Decode(saved);
      return bytes.length == 32 ? DataCipher(bytes) : null;
    } on FormatException {
      return null;
    }
  }

  Future<DataCipher> _create() async {
    final key = SecretKeyData.random(length: 32).bytes;
    final text = base64Encode(key);
    await _storage.write(key: _name, value: text);
    // لا تُشفَّر البيانات بمفتاح لم يُحفظ فعلاً.
    if (await _storage.read(key: _name) != text) {
      throw PlatformException(code: 'data-key-not-saved');
    }
    return DataCipher(key);
  }
}
