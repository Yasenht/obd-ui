import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// سبب رفض ملف نموذج قبل أن يصل إلى محرّك العرض.
class GlbFormatException implements Exception {
  const GlbFormatException(this.reason);
  final String reason;

  @override
  String toString() => 'GlbFormatException: $reason';
}

/// يفحص GLB قبل عرضه: البنية، والحدود، وعدم وجود روابط خارجية.
///
/// ملف منزّل غير موثوق حتى لو طابق البصمة: ملف ضخم الهندسة قد يوقف الهاتف،
/// ورابط خارجي داخله قد يسرّب طلباً إلى جهة أخرى.
abstract final class GlbValidator {
  static const int maxBytes = 24 * 1024 * 1024;
  static const int maxJsonBytes = 4 * 1024 * 1024;
  static const int maxTriangles = 400000;
  static const int maxVertices = 400000;
  static const int maxNodes = 4000;
  static const int maxMeshes = 2000;
  static const int maxMaterials = 200;
  static const int maxTextures = 32;
  static const int maxTextureSize = 4096;

  /// ما يستطيع المحرّك المضمّن قراءته.
  static const Set<String> supportedExtensions = {
    'KHR_mesh_quantization',
    'KHR_materials_clearcoat',
    'KHR_materials_ior',
    'KHR_materials_iridescence',
    'KHR_materials_sheen',
    'KHR_materials_specular',
    'KHR_materials_transmission',
    'KHR_materials_volume',
    'KHR_materials_unlit',
    'KHR_materials_emissive_strength',
    'KHR_materials_anisotropy',
    'KHR_texture_transform',
    'KHR_lights_punctual',
    'EXT_meshopt_compression',
    'EXT_texture_webp',
  };

  static void validate(Uint8List bytes) {
    Never fail(String reason) => throw GlbFormatException(reason);
    if (bytes.length > maxBytes) fail('الملف أكبر من الحد المسموح');
    if (bytes.length < 28) fail('الملف ناقص');
    final data = ByteData.sublistView(bytes);
    if (data.getUint32(0, Endian.little) != 0x46546C67) fail('ليس ملف GLB');
    if (data.getUint32(4, Endian.little) != 2) fail('إصدار glTF غير مدعوم');
    if (data.getUint32(8, Endian.little) != bytes.length) {
      fail('الطول المعلن لا يطابق الملف');
    }
    final jsonLength = data.getUint32(12, Endian.little);
    if (data.getUint32(16, Endian.little) != 0x4E4F534A) fail('وصف مفقود');
    if (jsonLength > maxJsonBytes || 20 + jsonLength > bytes.length) {
      fail('وصف الملف تالف');
    }
    var binaryLength = 0;
    final binary = 20 + jsonLength;
    if (binary + 8 <= bytes.length) {
      binaryLength = data.getUint32(binary, Endian.little);
      if (data.getUint32(binary + 4, Endian.little) != 0x004E4942 ||
          binary + 8 + binaryLength > bytes.length) {
        fail('بيانات الهندسة تالفة');
      }
    }

    final Object? json;
    try {
      json = jsonDecode(
          utf8.decode(Uint8List.sublistView(bytes, 20, 20 + jsonLength)));
    } on FormatException {
      fail('وصف الملف غير مقروء');
    }
    if (json is! Map<String, dynamic>) fail('وصف الملف غير مقروء');

    List<Map<String, dynamic>> list(String key, int max) {
      final value = json is Map ? json[key] : null;
      if (value == null) return const [];
      if (value is! List || value.length > max) fail('$key خارج الحدود');
      return [
        for (final item in value)
          item is Map<String, dynamic> ? item : fail('$key تالف'),
      ];
    }

    final asset = json['asset'];
    if (asset is! Map || '${asset['version']}' != '2.0') {
      fail('إصدار glTF غير مدعوم');
    }
    for (final extension
        in json['extensionsRequired'] as List<dynamic>? ?? const []) {
      if (!supportedExtensions.contains(extension)) {
        fail('امتداد غير مدعوم: $extension');
      }
    }

    // لا ملفات ولا روابط خارجية: كل شيء داخل GLB نفسه.
    final buffers = list('buffers', 8);
    for (final buffer in buffers) {
      if (buffer.containsKey('uri')) fail('رابط خارجي غير مسموح');
      final length = buffer['byteLength'];
      if (length is! int || length < 0) fail('بيانات الهندسة تالفة');
    }
    if (buffers.isNotEmpty &&
        (buffers.first['byteLength'] as int) > binaryLength + 3) {
      fail('بيانات الهندسة ناقصة');
    }
    final images = list('images', maxTextures);
    for (final image in images) {
      if (image.containsKey('uri')) fail('رابط خارجي غير مسموح');
    }
    list('textures', maxTextures * 4);
    list('nodes', maxNodes);
    list('materials', maxMaterials);

    final views = list('bufferViews', 20000);
    for (final view in views) {
      final offset = view['byteOffset'] ?? 0, length = view['byteLength'];
      if (offset is! int || length is! int || offset < 0 || length < 0) {
        fail('فهرس الهندسة تالف');
      }
      if (view['buffer'] == 0 &&
          !(view['extensions'] as Map? ?? const {})
              .containsKey('EXT_meshopt_compression') &&
          offset + length > binaryLength) {
        fail('فهرس الهندسة خارج الملف');
      }
    }
    final accessors = list('accessors', 20000);
    int count(Object? index) {
      if (index is! int || index < 0 || index >= accessors.length) {
        fail('مرجع هندسة غير صالح');
      }
      final value = accessors[index]['count'];
      return value is int && value >= 0 ? value : fail('عدد رؤوس غير صالح');
    }

    var triangles = 0, vertices = 0;
    for (final mesh in list('meshes', maxMeshes)) {
      for (final primitive
          in mesh['primitives'] as List<dynamic>? ?? const []) {
        if (primitive is! Map) fail('شبكة تالفة');
        final attributes = primitive['attributes'];
        if (attributes is! Map) fail('شبكة تالفة');
        final own = count(attributes['POSITION']);
        vertices += own;
        triangles += (primitive['indices'] == null
                ? own
                : count(primitive['indices'])) ~/
            3;
        if (triangles > maxTriangles || vertices > maxVertices) {
          fail('تفاصيل النموذج أكثر مما يحتمله الهاتف');
        }
      }
    }
    if (triangles == 0) fail('النموذج فارغ');

    // أبعاد الصور من ترويساتها، قبل أن يفكّها المعالج الرسومي.
    for (final image in images) {
      final index = image['bufferView'];
      if (index is! int || index < 0 || index >= views.length) {
        fail('صورة تالفة');
      }
      final start = binary + 8 + ((views[index]['byteOffset'] ?? 0) as int);
      final size = _imageSize(bytes, start, views[index]['byteLength'] as int);
      if (size != null && size > maxTextureSize) fail('صورة أكبر من الحد');
    }
  }

  /// أكبر بُعد لصورة PNG أو JPEG، null لصيغة أخرى.
  static int? _imageSize(Uint8List bytes, int start, int length) {
    final end = math.min(bytes.length, start + length);
    if (end - start < 24) return null;
    final data = ByteData.sublistView(bytes);
    if (data.getUint32(start) == 0x89504E47) {
      return math.max(data.getUint32(start + 16), data.getUint32(start + 20));
    }
    if (data.getUint16(start) != 0xFFD8) return null;
    var i = start + 2;
    while (i + 9 < end) {
      if (bytes[i] != 0xFF) return null;
      final marker = bytes[i + 1];
      if (marker >= 0xC0 &&
          marker <= 0xCF &&
          marker != 0xC4 &&
          marker != 0xC8 &&
          marker != 0xCC) {
        return math.max(data.getUint16(i + 5), data.getUint16(i + 7));
      }
      i += 2 + data.getUint16(i + 2);
    }
    return null;
  }
}
