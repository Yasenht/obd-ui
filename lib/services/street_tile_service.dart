import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مربع واحد من خريطة الشوارع.
typedef StreetTileId = ({int z, int x, int y});

/// إعدادات خريطة الشوارع — قابلة للتبديل دون تعديل الكود.
abstract final class StreetMapConfig {
  /// الخدمة (`{z}/{x}/{y}`). فارغ = بلا خريطة شوارع.
  static const String tileUrl = String.fromEnvironment('MAP_TILE_URL',
      defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

  /// شروط OpenStreetMap: هوية ثابتة تسمّي التطبيق (بلا بيانات شخصية).
  static const String userAgent = String.fromEnvironment('MAP_USER_AGENT',
      defaultValue: 'DriveScope/0.1.0');

  /// ذكر المصدر إلزامي وظاهر ما دامت الخريطة ظاهرة.
  static const String attribution = '© OpenStreetMap contributors';
  static const int maxZoom = 19;
}

/// تحميل مربعات خريطة الشوارع المعروضة على الشاشة فقط، وحفظها مؤقتاً.
///
/// طلب المربع يكشف لمزوّد الخريطة المنطقة المعروضة، فلا يُطلب شيء قبل موافقة
/// المستخدم ([enabled]). شروط المزوّد: لا تحميل مسبق ولا تنزيل للاستخدام بلا
/// إنترنت، واحترام مدة الصلاحية، وإعادة التحقق بـ ETag.
class StreetTileService extends ChangeNotifier {
  StreetTileService({
    http.Client? client,
    Future<Directory> Function()? cacheDirectory,
    Future<SharedPreferences> Function()? preferencesLoader,
    DateTime Function()? clock,
    this.urlTemplate = StreetMapConfig.tileUrl,
    this.userAgent = StreetMapConfig.userAgent,
  })  : _client = client ?? http.Client(),
        _cacheDirectory = cacheDirectory ?? getTemporaryDirectory,
        _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  static const String consentKey = 'trip_route_v1.street_map';
  static const Duration minCache = Duration(days: 7);
  static const Duration _retryAfter = Duration(seconds: 30);
  static const Duration _blockedFor = Duration(minutes: 10);
  static const Duration _timeout = Duration(seconds: 15);
  static const int _maxConcurrent = 4;
  static const int _maxInMemory = 96;
  static const int _maxOnDisk = 1500;
  static const int _maxBytes = 1 << 20;

  final http.Client _client;
  final Future<Directory> Function() _cacheDirectory;
  final Future<SharedPreferences> Function() _preferencesLoader;
  final DateTime Function() _clock;
  final String urlTemplate;
  final String userAgent;

  final LinkedHashMap<StreetTileId, Uint8List> _memory =
      LinkedHashMap<StreetTileId, Uint8List>();
  final Map<StreetTileId, DateTime> _failedUntil = <StreetTileId, DateTime>{};
  final Set<StreetTileId> _loading = <StreetTileId>{};
  List<StreetTileId> _wanted = const <StreetTileId>[];
  DateTime? _blockedUntil;
  Future<Directory?>? _dir;
  bool? _consent;
  bool _failing = false;
  bool _disposed = false;

  bool get available => urlTemplate.isNotEmpty;

  /// موافقة المستخدم: null = لم يُسأل بعد.
  bool? get consent => _consent;
  bool get enabled => available && _consent == true;

  /// آخر محاولة تحميل فشلت (بلا إنترنت، أو الخدمة رفضت).
  bool get failing => _failing;

  /// تحميل جارٍ الآن (قراءة من القرص أو طلب).
  @visibleForTesting
  bool get loading => _loading.isNotEmpty;

  Uint8List? tile(StreetTileId id) => _memory[id];

  Future<void> load() async {
    try {
      final value = (await _preferencesLoader()).get(consentKey);
      _consent = value is bool ? value : null;
    } catch (error) {
      debugPrint('StreetTileService: consent not loaded ($error)');
    }
    _notify();
  }

  Future<void> setEnabled(bool value) async {
    _consent = value;
    if (!value) _wanted = const <StreetTileId>[];
    _notify();
    try {
      await (await _preferencesLoader()).setBool(consentKey, value);
    } catch (error) {
      debugPrint('StreetTileService: consent not saved ($error)');
    }
  }

  /// المربعات الظاهرة الآن (الأهم أولاً). ما لم يعد ظاهراً لا يُطلب.
  void want(List<StreetTileId> visible) {
    if (!enabled || _disposed) return;
    _wanted = visible;
    _pump();
  }

  void _pump() {
    if (_disposed || !enabled) return;
    final now = _clock();
    final blocked = _blockedUntil;
    if (blocked != null && now.isBefore(blocked)) return;
    for (final id in _wanted) {
      if (_loading.length >= _maxConcurrent) return;
      if (_memory.containsKey(id) || _loading.contains(id)) continue;
      final failed = _failedUntil[id];
      if (failed != null && now.isBefore(failed)) continue;
      _loading.add(id);
      unawaited(_load(id));
    }
  }

  Future<void> _load(StreetTileId id) async {
    Uint8List? bytes;
    try {
      bytes = await _read(id);
      if (bytes != null) {
        _failing = false;
        _failedUntil.remove(id);
        _memory[id] = bytes;
        while (_memory.length > _maxInMemory) {
          _memory.remove(_memory.keys.first);
        }
      }
    } catch (_) {
      bytes = null;
    }
    if (bytes == null) {
      _failing = true;
      _failedUntil[id] = _clock().add(_retryAfter);
    }
    _loading.remove(id);
    _notify();
    _pump();
  }

  Future<Uint8List?> _read(StreetTileId id) async {
    final dir = await (_dir ??= _openCache());
    final name = '${id.z}_${id.x}_${id.y}';
    final file = dir == null ? null : File('${dir.path}/$name.img');
    final meta = dir == null ? null : File('${dir.path}/$name.json');
    Uint8List? cached;
    String? etag;
    if (file != null && await file.exists()) {
      cached = await file.readAsBytes();
      try {
        final info = jsonDecode(await meta!.readAsString()) as Map;
        etag = info['etag'] as String?;
        final expires = DateTime.fromMillisecondsSinceEpoch(
            info['expires'] as int,
            isUtc: true);
        if (_clock().isBefore(expires)) return cached;
      } catch (_) {
        // بلا بيانات صلاحية: يُعاد التحقق من الخدمة.
      }
    }
    final http.Response response;
    try {
      response = await _client.get(
        Uri.parse(urlTemplate
            .replaceFirst('{z}', '${id.z}')
            .replaceFirst('{x}', '${id.x}')
            .replaceFirst('{y}', '${id.y}')),
        headers: <String, String>{
          'User-Agent': userAgent,
          if (cached != null && etag != null) 'If-None-Match': etag,
        },
      ).timeout(_timeout);
    } catch (_) {
      // بلا اتصال: نسخة محفوظة أفضل من فراغ.
      return cached;
    }
    final status = response.statusCode;
    if (status == 304 && cached != null) {
      await _writeMeta(meta, response, etag);
      return cached;
    }
    if (status == 403 || status == 418 || status == 429) {
      // الخدمة رفضت أو طلبت التمهّل: لا إلحاح.
      _blockedUntil = _clock().add(_blockedFor);
      return cached;
    }
    final bytes = response.bodyBytes;
    if (status != 200 || !_isImage(bytes)) return cached;
    if (file != null) {
      try {
        await file.writeAsBytes(bytes);
        await _writeMeta(meta, response, response.headers['etag']);
      } catch (_) {
        // الحفظ المؤقت اختياري (امتلاء التخزين).
      }
    }
    return bytes;
  }

  Future<void> _writeMeta(
      File? meta, http.Response response, String? etag) async {
    if (meta == null) return;
    await meta.writeAsString(jsonEncode(<String, Object?>{
      'expires':
          _clock().add(_lifetime(response.headers)).millisecondsSinceEpoch,
      if (etag != null) 'etag': etag,
    }));
  }

  /// مدة الصلاحية من الخدمة؛ وإلا 7 أيام.
  static Duration _lifetime(Map<String, String> headers) {
    final match = RegExp(r'max-age=(\d+)')
        .firstMatch(headers['cache-control']?.toLowerCase() ?? '');
    final seconds = int.tryParse(match?.group(1) ?? '');
    return seconds == null || seconds <= 0
        ? minCache
        : Duration(seconds: seconds);
  }

  static bool _isImage(Uint8List bytes) {
    if (bytes.length < 8 || bytes.length > _maxBytes) return false;
    final png = bytes[0] == 0x89 && bytes[1] == 0x50;
    final jpeg = bytes[0] == 0xFF && bytes[1] == 0xD8;
    return png || jpeg;
  }

  Future<Directory?> _openCache() async {
    try {
      final dir = Directory('${(await _cacheDirectory()).path}/street_tiles');
      await dir.create(recursive: true);
      final images = <File>[
        await for (final entry in dir.list())
          if (entry is File && entry.path.endsWith('.img')) entry,
      ];
      if (images.length > _maxOnDisk) {
        final dated = <(File, DateTime)>[
          for (final file in images) (file, (await file.stat()).modified),
        ]..sort((a, b) => a.$2.compareTo(b.$2));
        for (final (file, _) in dated.take(images.length - _maxOnDisk)) {
          await file.delete();
          final meta = File('${file.path.substring(0, file.path.length - 4)}'
              '.json');
          if (await meta.exists()) await meta.delete();
        }
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  /// يحذف صور الخريطة المحفوظة (تدل على المناطق التي شوهدت).
  Future<void> clearCache() async {
    _memory.clear();
    _failedUntil.clear();
    try {
      final dir = await (_dir ??= _openCache());
      if (dir != null && await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      debugPrint('StreetTileService: cache not cleared');
    }
    _dir = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    super.dispose();
  }
}
