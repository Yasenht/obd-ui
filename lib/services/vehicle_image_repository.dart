/// صور المركبات: المخصصة (يختارها المستخدم) لها الأولوية على الافتراضية
/// (من خدمة الصور الخارجية)، والافتراضية لا تُستبدل ولا تُحذف أبداً.
///
/// - كل صورة مخصصة مرتبطة بمفتاح مركبة واحد (`vehicle:<id>`).
/// - تحديث بيانات الخدمة الخارجية لا يمس الصورة المخصصة.
/// - الحفظ محلي أولاً (يبقى بعد إعادة التشغيل)، ثم المزامنة مع الخادم عبر
///   صندوق الإرسال المؤجل ([onSyncNeeded]) بإعادة محاولة تلقائية.
/// - ذاكرة مؤقتة صغيرة للبايتات + ملف على القرص + ذاكرة نتائج البحث عن
///   الصورة الافتراضية المشتركة بين كل البطاقات (طلب شبكة واحد لكل طراز).
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/vehicle_image_store.dart';
import '../models/vehicle_image.dart';
import 'health_backend_api.dart';
import 'vehicle_image_processing.dart';
import 'vehicle_image_service.dart';

/// عمليات الخادم المطلوبة (قابلة للاستبدال في الاختبارات).
abstract interface class VehicleImageRemote {
  Future<RemoteVehicleImage?> fetch(String vehicleKey);
  Future<RemoteVehicleImage> upload(
      String vehicleKey, Uint8List jpeg, String sha256);
  Future<void> remove(String vehicleKey);
  Future<Uint8List> download(Uri url);
}

class HealthApiVehicleImageRemote implements VehicleImageRemote {
  HealthApiVehicleImageRemote(this.api);
  final HealthBackendApi api;

  @override
  Future<RemoteVehicleImage?> fetch(String vehicleKey) =>
      api.getVehicleImage(vehicleKey);
  @override
  Future<RemoteVehicleImage> upload(
          String vehicleKey, Uint8List jpeg, String sha256) =>
      api.uploadVehicleImage(vehicleKey, jpeg, sha256: sha256);
  @override
  Future<void> remove(String vehicleKey) => api.deleteVehicleImage(vehicleKey);
  @override
  Future<Uint8List> download(Uri url) => api.downloadVehicleImage(url);
}

/// عملية مزامنة مطلوبة (تُخزَّن في صندوق الإرسال).
class VehicleImageSyncRequest {
  const VehicleImageSyncRequest(this.vehicleKey, this.op, {this.sha256});

  final String vehicleKey;

  /// `upload` أو `delete`.
  final String op;
  final String? sha256;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'vehicleId': vehicleKey,
        'op': op,
        if (sha256 != null) 'sha256': sha256,
      };

  static VehicleImageSyncRequest? fromJson(Map<String, dynamic> raw) {
    final key = raw['vehicleId'];
    final op = raw['op'];
    if (key is! String || (op != 'upload' && op != 'delete')) return null;
    return VehicleImageSyncRequest(key, op as String,
        sha256: raw['sha256'] as String?);
  }
}

class VehicleImageRepository extends ChangeNotifier {
  VehicleImageRepository({
    required VehicleImageFileStore files,
    VehicleImageService? defaultImages,
    this.remote,
    this.onSyncNeeded,
    Future<SharedPreferences> Function()? preferencesLoader,
    DateTime Function()? clock,
    this.refreshInterval = const Duration(hours: 6),
    this.bytesCacheSize = 6,
  })  : _files = files,
        defaultImages = defaultImages ?? VehicleImageService(),
        _ownsDefaultImages = defaultImages == null,
        _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  static const String metaKey = 'vehicle_images_v1.meta';
  static const String pendingDeletesKey = 'vehicle_images_v1.pending_deletes';

  final VehicleImageFileStore _files;

  /// خدمة الصورة الافتراضية — نسخة واحدة مشتركة (ذاكرة بحث مشتركة).
  final VehicleImageService defaultImages;
  final bool _ownsDefaultImages;
  final VehicleImageRemote? remote;

  /// يُستدعى لطلب مزامنة (يضيفها المتحكم إلى صندوق الإرسال المؤجل).
  final void Function(VehicleImageSyncRequest request)? onSyncNeeded;
  final Future<SharedPreferences> Function() _preferencesLoader;
  final DateTime Function() _clock;
  final Duration refreshInterval;
  final int bytesCacheSize;

  SharedPreferences? _prefs;
  Future<void>? _loading;
  bool _storageReady = false;
  bool _disposed = false;
  final Map<String, CustomVehicleImageMeta> _meta =
      <String, CustomVehicleImageMeta>{};
  final Set<String> _pendingDeletes = <String>{};
  final LinkedHashMap<String, Uint8List> _bytes =
      LinkedHashMap<String, Uint8List>();
  final Map<String, DateTime> _lastRemoteCheck = <String, DateTime>{};
  final Set<String> _busy = <String>{};

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = _prefs ??= await _preferencesLoader();
      final raw = prefs.getString(metaKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final value in decoded.values) {
            final meta = CustomVehicleImageMeta.fromJson(value);
            if (meta != null) _meta[meta.vehicleKey] = meta;
          }
        }
      }
      _pendingDeletes.addAll(prefs.getStringList(pendingDeletesKey) ?? []);
      _storageReady = true;
    } catch (error) {
      debugPrint('VehicleImageRepository: storage unavailable: $error');
    }
    _notify();
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (!_storageReady || prefs == null) return;
    try {
      await prefs.setString(
          metaKey,
          jsonEncode(<String, dynamic>{
            for (final entry in _meta.entries) entry.key: entry.value.toJson(),
          }));
      await prefs.setStringList(pendingDeletesKey, _pendingDeletes.toList());
    } catch (error) {
      debugPrint('VehicleImageRepository: persist failed: $error');
    }
  }

  CustomVehicleImageMeta? customMeta(String vehicleKey) => _meta[vehicleKey];
  bool hasCustom(String vehicleKey) => _meta.containsKey(vehicleKey);
  bool isBusy(String vehicleKey) => _busy.contains(vehicleKey);

  /// بايتات الصورة المخصصة (من الذاكرة ثم القرص) أو null.
  Future<Uint8List?> customBytes(String vehicleKey) async {
    await load();
    final meta = _meta[vehicleKey];
    if (meta == null) return null;
    final cached = _bytes.remove(meta.fileName);
    if (cached != null) {
      _bytes[meta.fileName] = cached; // الأحدث استخداماً في النهاية
      return cached;
    }
    try {
      final bytes = await _files.read(meta.fileName);
      if (bytes == null) return null;
      _remember(meta.fileName, bytes);
      return bytes;
    } catch (error) {
      debugPrint('VehicleImageRepository: read failed: $error');
      return null;
    }
  }

  /// النسخة المخزنة في الذاكرة فقط (متزامنة — لتجنب وميض الواجهة).
  Uint8List? cachedCustomBytes(String vehicleKey) {
    final meta = _meta[vehicleKey];
    return meta == null ? null : _bytes[meta.fileName];
  }

  void _remember(String fileName, Uint8List bytes) {
    _bytes.remove(fileName);
    _bytes[fileName] = bytes;
    while (_bytes.length > bytesCacheSize) {
      _bytes.remove(_bytes.keys.first);
    }
  }

  static String _fileNameFor(String vehicleKey, String sha) {
    final id = vehicleKey
        .replaceFirst('vehicle:', '')
        .replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
    final short = id.length > 80 ? id.substring(0, 80) : id;
    return 'v_${short}_${sha.substring(0, 12)}.jpg';
  }

  static void _requireVehicleKey(String vehicleKey) {
    if (!vehicleKey.startsWith('vehicle:') ||
        vehicleKey.length <= 'vehicle:'.length) {
      throw const VehicleImageException('الصورة المخصصة تتطلب مركبة مسجّلة.');
    }
  }

  /// حفظ صورة مُعالجة كصورة مخصصة لمركبة (تستبدل المخصصة السابقة فقط).
  Future<CustomVehicleImageMeta> saveCustom(
      String vehicleKey, ProcessedVehicleImage image,
      {VehicleImageSyncState syncState =
          VehicleImageSyncState.pendingUpload}) async {
    _requireVehicleKey(vehicleKey);
    await load();
    final previous = _meta[vehicleKey];
    final fileName = _fileNameFor(vehicleKey, image.sha256);
    // الجديد أولاً ثم البيانات الوصفية ثم حذف القديم: لا لحظة بلا صورة.
    await _files.write(fileName, image.jpeg);
    final meta = CustomVehicleImageMeta(
      vehicleKey: vehicleKey,
      fileName: fileName,
      sha256: image.sha256,
      width: image.width,
      height: image.height,
      sizeBytes: image.jpeg.length,
      updatedAt: _clock().toUtc(),
      syncState: syncState,
    );
    _meta[vehicleKey] = meta;
    _pendingDeletes.remove(vehicleKey);
    _remember(fileName, image.jpeg);
    await _persist();
    if (previous != null && previous.fileName != fileName) {
      _bytes.remove(previous.fileName);
      unawaited(_files.delete(previous.fileName).catchError((Object _) {}));
    }
    _notify();
    if (syncState == VehicleImageSyncState.pendingUpload) {
      onSyncNeeded?.call(
          VehicleImageSyncRequest(vehicleKey, 'upload', sha256: image.sha256));
    }
    return meta;
  }

  /// حُذفت المركبة نهائياً: تُمحى صورتها من الهاتف بلا طلب إلى الخادم.
  Future<void> forget(String vehicleKey) async {
    await load();
    final meta = _meta.remove(vehicleKey);
    final pending = _pendingDeletes.remove(vehicleKey);
    if (meta == null && !pending) return;
    if (meta != null) {
      _bytes.remove(meta.fileName);
      await _files.delete(meta.fileName).catchError((Object _) {});
    }
    await _persist();
    _notify();
  }

  /// استعادة الصورة الافتراضية: حذف المخصصة محلياً وطلب حذفها من الخادم.
  Future<void> restoreDefault(String vehicleKey) async {
    _requireVehicleKey(vehicleKey);
    await load();
    final meta = _meta.remove(vehicleKey);
    if (meta != null) {
      _bytes.remove(meta.fileName);
      unawaited(_files.delete(meta.fileName).catchError((Object _) {}));
    }
    // لا حاجة لحذف بعيد إن لم تُرفع الصورة أصلاً ولم يُعرف لها نسخة.
    final mayExistRemotely = meta == null ||
        meta.syncState == VehicleImageSyncState.synced ||
        meta.remoteVersion != null ||
        meta.syncState == VehicleImageSyncState.pendingUpload;
    if (mayExistRemotely) _pendingDeletes.add(vehicleKey);
    await _persist();
    _notify();
    if (mayExistRemotely) {
      onSyncNeeded?.call(VehicleImageSyncRequest(vehicleKey, 'delete'));
    }
  }

  /// تنفيذ عملية مزامنة من صندوق الإرسال. يرمي عند الفشل ليعيد الصندوق
  /// المحاولة؛ "الواجهة غير منشورة" تُعلَّم "محلية فقط" ثم يُعاد الرمي.
  Future<void> performSync(VehicleImageSyncRequest request) async {
    final api = remote;
    if (api == null) return;
    await load();
    final key = request.vehicleKey;
    if (request.op == 'delete') {
      if (!_pendingDeletes.contains(key) || _meta.containsKey(key)) return;
      await api.remove(key);
      _pendingDeletes.remove(key);
      await _persist();
      _notify();
      return;
    }
    final meta = _meta[key];
    // استُبدلت الصورة أو حُذفت منذ الطلب: الطلب الأحدث هو المرجع.
    if (meta == null || meta.sha256 != request.sha256) return;
    final bytes = await customBytes(key);
    if (bytes == null) return;
    try {
      final saved = await api.upload(key, bytes, meta.sha256);
      _update(
          key,
          (m) => m.sha256 == meta.sha256
              ? m.copyWith(
                  syncState: VehicleImageSyncState.synced,
                  remoteVersion: saved.version,
                  clearError: true)
              : m);
    } on HealthApiException catch (error) {
      _update(
          key,
          (m) => m.copyWith(
                syncState: error.isEndpointUnavailable
                    ? VehicleImageSyncState.localOnly
                    : error.kind == HealthApiErrorKind.validation
                        ? VehicleImageSyncState.failed
                        : VehicleImageSyncState.pendingUpload,
                syncError: error.message,
              ));
      rethrow;
    }
  }

  void _update(String key,
      CustomVehicleImageMeta Function(CustomVehicleImageMeta meta) change) {
    final meta = _meta[key];
    if (meta == null) return;
    _meta[key] = change(meta);
    unawaited(_persist());
    _notify();
  }

  /// جلب صورة مخصصة حُفظت من جهاز آخر (بحد أقصى مرة كل [refreshInterval]
  /// لكل مركبة). لا يلمس صورة محلية تنتظر الرفع أو حذفاً معلّقاً.
  Future<void> refreshFromServer(String vehicleKey,
      {bool force = false}) async {
    final api = remote;
    if (api == null || !vehicleKey.startsWith('vehicle:')) return;
    await load();
    final now = _clock().toUtc();
    final last = _lastRemoteCheck[vehicleKey];
    if (!force && last != null && now.difference(last) < refreshInterval) {
      return;
    }
    _lastRemoteCheck[vehicleKey] = now;
    final local = _meta[vehicleKey];
    if (_pendingDeletes.contains(vehicleKey) ||
        (local != null && local.syncState != VehicleImageSyncState.synced)) {
      return;
    }
    if (!_busy.add(vehicleKey)) return;
    try {
      final info = await api.fetch(vehicleKey);
      if (info == null || !info.hasCustom) {
        // استُعيدت الافتراضية من جهاز آخر: تُحذف النسخة المتزامنة محلياً.
        if (local != null && local.syncState == VehicleImageSyncState.synced) {
          _meta.remove(vehicleKey);
          _bytes.remove(local.fileName);
          unawaited(_files.delete(local.fileName).catchError((Object _) {}));
          await _persist();
          _notify();
        }
        return;
      }
      if (local != null && info.sha256 != null && local.sha256 == info.sha256) {
        return;
      }
      final bytes = await api.download(info.customImageUrl!);
      validateDownloadedImage(bytes, expectedSha256: info.sha256);
      final inspected = inspectVehicleImage(bytes);
      await saveCustom(
        vehicleKey,
        ProcessedVehicleImage(
          jpeg: bytes,
          width: inspected.width,
          height: inspected.height,
          sha256: sha256Of(bytes),
        ),
        syncState: VehicleImageSyncState.synced,
      );
    } on HealthApiException catch (error) {
      if (!error.isEndpointUnavailable) {
        debugPrint('VehicleImageRepository: refresh failed: ${error.message}');
      }
    } on VehicleImageException catch (error) {
      debugPrint('VehicleImageRepository: rejected remote image: $error');
    } catch (error) {
      debugPrint('VehicleImageRepository: refresh failed: $error');
    } finally {
      _busy.remove(vehicleKey);
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_ownsDefaultImages) defaultImages.dispose();
    super.dispose();
  }
}
