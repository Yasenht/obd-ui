/// صورة المركبة المخصصة: البيانات الوصفية المحلية وما يعيده الخادم.
///
/// الصورة الافتراضية (من خدمة الصور الخارجية) لا تُخزَّن هنا ولا تُستبدل:
/// المخصصة لها الأولوية في العرض فقط، واستعادة الافتراضية = حذف المخصصة.
library;

/// حالة مزامنة الصورة المخصصة مع الخادم.
enum VehicleImageSyncState {
  /// محفوظة على الخادم (أو لا يلزم شيء).
  synced,

  /// تنتظر الرفع (صندوق الإرسال يعيد المحاولة).
  pendingUpload,

  /// تنتظر حذفها من الخادم (استعادة الافتراضية).
  pendingDelete,

  /// الخادم لا يدعم صور المركبات بعد — محفوظة على هذا الجهاز فقط.
  localOnly,

  /// رفض الخادم الصورة (تحقق) — محفوظة محلياً مع سبب الفشل.
  failed,
}

extension VehicleImageSyncStateX on VehicleImageSyncState {
  String get label {
    switch (this) {
      case VehicleImageSyncState.synced:
        return 'متزامنة مع حسابك';
      case VehicleImageSyncState.pendingUpload:
        return 'بانتظار الرفع';
      case VehicleImageSyncState.pendingDelete:
        return 'بانتظار المزامنة';
      case VehicleImageSyncState.localOnly:
        return 'محفوظة على هذا الجهاز فقط';
      case VehicleImageSyncState.failed:
        return 'تعذر الرفع';
    }
  }
}

/// بيانات صورة مخصصة محفوظة محلياً لمركبة واحدة.
class CustomVehicleImageMeta {
  const CustomVehicleImageMeta({
    required this.vehicleKey,
    required this.fileName,
    required this.sha256,
    required this.width,
    required this.height,
    required this.sizeBytes,
    required this.updatedAt,
    this.syncState = VehicleImageSyncState.pendingUpload,
    this.remoteVersion,
    this.syncError,
  });

  /// `vehicle:<id>` — لكل مركبة صورتها، لا تختلط بين مركبتين.
  final String vehicleKey;
  final String fileName;
  final String sha256;
  final int width;
  final int height;
  final int sizeBytes;
  final DateTime updatedAt;
  final VehicleImageSyncState syncState;
  final String? remoteVersion;
  final String? syncError;

  CustomVehicleImageMeta copyWith({
    VehicleImageSyncState? syncState,
    String? remoteVersion,
    String? syncError,
    bool clearError = false,
  }) {
    return CustomVehicleImageMeta(
      vehicleKey: vehicleKey,
      fileName: fileName,
      sha256: sha256,
      width: width,
      height: height,
      sizeBytes: sizeBytes,
      updatedAt: updatedAt,
      syncState: syncState ?? this.syncState,
      remoteVersion: remoteVersion ?? this.remoteVersion,
      syncError: clearError ? null : (syncError ?? this.syncError),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'vehicleKey': vehicleKey,
        'fileName': fileName,
        'sha256': sha256,
        'width': width,
        'height': height,
        'sizeBytes': sizeBytes,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'syncState': syncState.name,
        if (remoteVersion != null) 'remoteVersion': remoteVersion,
        if (syncError != null) 'syncError': syncError,
      };

  static CustomVehicleImageMeta? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['vehicleKey'];
    final file = raw['fileName'];
    final sha = raw['sha256'];
    final updated = DateTime.tryParse('${raw['updatedAt']}');
    final width = raw['width'];
    final height = raw['height'];
    final size = raw['sizeBytes'];
    if (key is! String ||
        !key.startsWith('vehicle:') ||
        file is! String ||
        file.contains('/') ||
        file.contains('..') ||
        sha is! String ||
        updated == null ||
        width is! int ||
        height is! int ||
        size is! int) {
      return null;
    }
    final state = VehicleImageSyncState.values
            .where((value) => value.name == raw['syncState'])
            .firstOrNull ??
        VehicleImageSyncState.pendingUpload;
    return CustomVehicleImageMeta(
      vehicleKey: key,
      fileName: file,
      sha256: sha,
      width: width,
      height: height,
      sizeBytes: size,
      updatedAt: updated.toUtc(),
      syncState: state,
      remoteVersion: raw['remoteVersion'] as String?,
      syncError: raw['syncError'] as String?,
    );
  }
}

/// ما يعيده الخادم عن صورة المركبة (`GET health/vehicles/{v}/image`).
class RemoteVehicleImage {
  const RemoteVehicleImage({
    required this.vehicleId,
    required this.source,
    this.customImageUrl,
    this.version,
    this.sha256,
    this.contentType,
    this.sizeBytes,
    this.width,
    this.height,
    this.updatedAt,
    this.urlExpiresAt,
  });

  final String vehicleId;

  /// `custom` أو `default`.
  final String source;
  final Uri? customImageUrl;
  final String? version;
  final String? sha256;
  final String? contentType;
  final int? sizeBytes;
  final int? width;
  final int? height;
  final DateTime? updatedAt;
  final DateTime? urlExpiresAt;

  bool get hasCustom => source == 'custom' && customImageUrl != null;

  /// يتحقق من البنية ويرفض أي رابط غير HTTPS (لا تحميل عبر قناة غير آمنة).
  static RemoteVehicleImage? fromJson(Object? raw, {required String vehicle}) {
    if (raw is! Map) return null;
    final id = '${raw['vehicleId'] ?? raw['vehicle_id'] ?? ''}';
    if (id != vehicle) return null;
    final source = '${raw['source'] ?? 'default'}';
    if (source != 'custom' && source != 'default') return null;
    final urlRaw = raw['customImageUrl'] ?? raw['custom_image_url'];
    final url = urlRaw is String ? Uri.tryParse(urlRaw) : null;
    if (url != null && url.scheme != 'https') return null;
    int? asInt(Object? v) => v is int ? v : (v is num ? v.toInt() : null);
    DateTime? asTime(Object? v) =>
        v == null ? null : DateTime.tryParse('$v')?.toUtc();
    return RemoteVehicleImage(
      vehicleId: id,
      source: source,
      customImageUrl: url,
      version: raw['version']?.toString(),
      sha256: raw['sha256']?.toString(),
      contentType: (raw['contentType'] ?? raw['content_type'])?.toString(),
      sizeBytes: asInt(raw['sizeBytes'] ?? raw['size_bytes']),
      width: asInt(raw['width']),
      height: asInt(raw['height']),
      updatedAt: asTime(raw['updatedAt'] ?? raw['updated_at']),
      urlExpiresAt: asTime(raw['urlExpiresAt'] ?? raw['url_expires_at']),
    );
  }
}
