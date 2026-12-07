/// معالجة صورة المركبة المخصصة — Dart خالص (حزمة `image`)، تعمل في
/// isolate منفصل عبر [processVehicleImageAsync] حتى لا تجمّد الواجهة.
///
/// الخطوات: تحقق من النوع والحجم والأبعاد (قبل فك الترميز الكامل لتجنب
/// "قنابل فك الضغط") ← تطبيق اتجاه EXIF ← تدوير بأرباع ← قص ← تصغير ←
/// ترميز JPEG بميزانية حجم. **تُحذف بيانات EXIF كلها** (قد تحوي موقع GPS
/// وطراز الهاتف) — لا يُخزَّن ولا يُرفع منها شيء.
library;

import 'dart:math' as math;

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// خطأ تحقق برسالة عربية جاهزة للعرض.
class VehicleImageException implements Exception {
  const VehicleImageException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum VehicleImageFormat { jpeg, png, webp, heic, gif, unknown }

/// كشف النوع من التوقيع الفعلي للبايتات (لا من الامتداد).
VehicleImageFormat sniffImageFormat(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return VehicleImageFormat.jpeg;
  }
  if (b.length >= 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47 &&
      b[4] == 0x0D &&
      b[5] == 0x0A &&
      b[6] == 0x1A &&
      b[7] == 0x0A) {
    return VehicleImageFormat.png;
  }
  String ascii(int from, int to) =>
      String.fromCharCodes(b.sublist(from, math.min(to, b.length)));
  if (b.length >= 12 && ascii(0, 4) == 'RIFF' && ascii(8, 12) == 'WEBP') {
    return VehicleImageFormat.webp;
  }
  if (b.length >= 6 && ascii(0, 3) == 'GIF') return VehicleImageFormat.gif;
  if (b.length >= 12 && ascii(4, 8) == 'ftyp') {
    final brand = ascii(8, 12);
    if (const <String>{'heic', 'heix', 'hevc', 'mif1', 'msf1', 'avif'}
        .contains(brand)) {
      return VehicleImageFormat.heic;
    }
  }
  return VehicleImageFormat.unknown;
}

class VehicleImageLimits {
  const VehicleImageLimits._();

  /// أكبر ملف مُدخل يُقبل (قبل المعالجة).
  static const int maxInputBytes = 20 * 1024 * 1024;

  /// أكبر عدد بكسلات يُفك ترميزه (حماية الذاكرة).
  static const int maxInputPixels = 40 * 1000 * 1000;

  /// أصغر أبعاد مقبولة للصورة الأصلية.
  static const int minWidth = 320;
  static const int minHeight = 180;

  /// أبعاد الناتج (نسبة 16:9 كبطاقة المركبة) وحد حجمه.
  static const double aspectRatio = 16 / 9;
  static const int outputWidth = 1280;
  static const int outputHeight = 720;
  static const int maxOutputBytes = 600 * 1024;
}

/// مستطيل القص بنسب 0..1 من الصورة **بعد** التدوير.
class NormalizedCrop {
  const NormalizedCrop(this.left, this.top, this.width, this.height);

  static const NormalizedCrop full = NormalizedCrop(0, 0, 1, 1);

  final double left;
  final double top;
  final double width;
  final double height;

  bool get valid =>
      left.isFinite &&
      top.isFinite &&
      width.isFinite &&
      height.isFinite &&
      width > 0 &&
      height > 0;
}

class VehicleImageRequest {
  const VehicleImageRequest({
    required this.bytes,
    this.crop,
    this.quarterTurns = 0,
  });

  final Uint8List bytes;

  /// null = قص مركزي تلقائي بنسبة 16:9.
  final NormalizedCrop? crop;
  final int quarterTurns;
}

class ProcessedVehicleImage {
  const ProcessedVehicleImage({
    required this.jpeg,
    required this.width,
    required this.height,
    required this.sha256,
  });

  final Uint8List jpeg;
  final int width;
  final int height;
  final String sha256;
}

/// معلومات سريعة عن الصورة دون فكها كاملة.
({int width, int height, VehicleImageFormat format}) inspectVehicleImage(
    Uint8List bytes) {
  if (bytes.isEmpty) {
    throw const VehicleImageException('الملف المختار فارغ.');
  }
  if (bytes.length > VehicleImageLimits.maxInputBytes) {
    throw const VehicleImageException(
        'حجم الصورة كبير جداً (الحد 20 ميغابايت).');
  }
  final format = sniffImageFormat(bytes);
  switch (format) {
    case VehicleImageFormat.jpeg:
    case VehicleImageFormat.png:
    case VehicleImageFormat.webp:
      break;
    case VehicleImageFormat.heic:
      throw const VehicleImageException(
          'صيغة HEIC/HEIF غير مدعومة. اختر صورة JPEG أو PNG أو WebP، أو '
          'فعّل "الأكثر توافقاً" في إعدادات الكاميرا.');
    case VehicleImageFormat.gif:
      throw const VehicleImageException(
          'صور GIF غير مدعومة. اختر صورة JPEG أو PNG أو WebP.');
    case VehicleImageFormat.unknown:
      throw const VehicleImageException(
          'الملف ليس صورة مدعومة (JPEG أو PNG أو WebP).');
  }
  final decoder = img.findDecoderForData(bytes);
  final info = decoder?.startDecode(bytes);
  if (info == null || info.width <= 0 || info.height <= 0) {
    throw const VehicleImageException('تعذرت قراءة الصورة؛ قد تكون تالفة.');
  }
  if (info.width * info.height > VehicleImageLimits.maxInputPixels) {
    throw const VehicleImageException('أبعاد الصورة كبيرة جداً.');
  }
  if (math.max(info.width, info.height) < VehicleImageLimits.minWidth ||
      math.min(info.width, info.height) < VehicleImageLimits.minHeight) {
    throw const VehicleImageException(
        'دقة الصورة منخفضة جداً (الحد الأدنى 320×180 بكسل).');
  }
  return (width: info.width, height: info.height, format: format);
}

/// القص المركزي الافتراضي بنسبة 16:9 لصورة بأبعاد [w]×[h].
NormalizedCrop centerCropFor(int w, int h) {
  const target = VehicleImageLimits.aspectRatio;
  final ratio = w / h;
  if (ratio > target) {
    final width = target / ratio;
    return NormalizedCrop((1 - width) / 2, 0, width, 1);
  }
  final height = ratio / target;
  return NormalizedCrop(0, (1 - height) / 2, 1, height);
}

/// المعالجة الكاملة (متزامنة) — استخدم [processVehicleImageAsync] في
/// الواجهة.
ProcessedVehicleImage processVehicleImage(VehicleImageRequest request) {
  inspectVehicleImage(request.bytes);
  var image = img.decodeImage(request.bytes);
  if (image == null) {
    throw const VehicleImageException('تعذرت قراءة الصورة؛ قد تكون تالفة.');
  }
  image = img.bakeOrientation(image);
  final turns = request.quarterTurns % 4;
  if (turns != 0) image = img.copyRotate(image, angle: 90 * turns);

  final crop = request.crop ?? centerCropFor(image.width, image.height);
  if (!crop.valid) {
    throw const VehicleImageException('منطقة القص غير صالحة.');
  }
  final left = (crop.left.clamp(0.0, 1.0) * image.width).round();
  final top = (crop.top.clamp(0.0, 1.0) * image.height).round();
  final width = math.min(
      (crop.width.clamp(0.0, 1.0) * image.width).round(), image.width - left);
  final height = math.min(
      (crop.height.clamp(0.0, 1.0) * image.height).round(), image.height - top);
  if (width < 64 || height < 36) {
    throw const VehicleImageException('منطقة القص صغيرة جداً.');
  }
  image = img.copyCrop(image, x: left, y: top, width: width, height: height);

  if (image.width > VehicleImageLimits.outputWidth ||
      image.height > VehicleImageLimits.outputHeight) {
    final scale = math.min(VehicleImageLimits.outputWidth / image.width,
        VehicleImageLimits.outputHeight / image.height);
    image = img.copyResize(
      image,
      width: math.max(1, (image.width * scale).round()),
      height: math.max(1, (image.height * scale).round()),
      interpolation: img.Interpolation.average,
    );
  }
  // خصوصية: لا موقع GPS ولا بيانات جهاز في الملف المحفوظ/المرفوع.
  image.exif = img.ExifData();
  image.iccProfile = null;

  Uint8List jpeg = img.encodeJpg(image, quality: 85);
  for (var quality = 75;
      jpeg.length > VehicleImageLimits.maxOutputBytes && quality >= 55;
      quality -= 10) {
    jpeg = img.encodeJpg(image, quality: quality);
  }
  if (jpeg.length > VehicleImageLimits.maxOutputBytes) {
    throw const VehicleImageException(
        'تعذر ضغط الصورة إلى الحجم المسموح؛ جرّب صورة أخرى.');
  }
  return ProcessedVehicleImage(
    jpeg: jpeg,
    width: image.width,
    height: image.height,
    sha256: crypto.sha256.convert(jpeg).toString(),
  );
}

/// صورة مُطبَّعة للعرض في شاشة القص: الاتجاه مطبَّق، بلا EXIF، وأطول بعد
/// ≤ 2048 بكسل. تُستخدم البايتات نفسها للعرض وللقص حتى يطابق الناتج ما
/// يراه المستخدم تماماً (مهما كان اتجاه EXIF في الأصل).
class NormalizedVehicleImage {
  const NormalizedVehicleImage(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width;
  final int height;
}

NormalizedVehicleImage normalizeVehicleImage(Uint8List bytes) {
  inspectVehicleImage(bytes);
  var image = img.decodeImage(bytes);
  if (image == null) {
    throw const VehicleImageException('تعذرت قراءة الصورة؛ قد تكون تالفة.');
  }
  image = img.bakeOrientation(image);
  const maxSide = 2048;
  final longest = math.max(image.width, image.height);
  if (longest > maxSide) {
    final scale = maxSide / longest;
    image = img.copyResize(
      image,
      width: math.max(1, (image.width * scale).round()),
      height: math.max(1, (image.height * scale).round()),
      interpolation: img.Interpolation.average,
    );
  }
  image.exif = img.ExifData();
  image.iccProfile = null;
  return NormalizedVehicleImage(
      img.encodeJpg(image, quality: 92), image.width, image.height);
}

Future<NormalizedVehicleImage> normalizeVehicleImageAsync(Uint8List bytes) =>
    compute(normalizeVehicleImage, bytes);

Future<ProcessedVehicleImage> processVehicleImageAsync(
        VehicleImageRequest request) =>
    compute(processVehicleImage, request);

/// تحقق من صورة نُزّلت من الخادم قبل حفظها (النوع والأبعاد والبصمة).
void validateDownloadedImage(Uint8List bytes, {String? expectedSha256}) {
  inspectVehicleImage(bytes);
  if (expectedSha256 != null &&
      crypto.sha256.convert(bytes).toString() != expectedSha256) {
    throw const VehicleImageException(
        'الصورة المنزّلة لا تطابق بصمتها المعلنة.');
  }
}

String sha256Of(Uint8List bytes) => crypto.sha256.convert(bytes).toString();
