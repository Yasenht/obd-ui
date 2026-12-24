/// تخزين ملفات صور المركبات المخصصة في مجلد خاص بالتطبيق.
///
/// المجلد داخل `Application Support` (خاص بالتطبيق، لا يظهر في معرض الصور
/// ولا تقرؤه تطبيقات أخرى). أسماء الملفات تُشتق داخلياً ولا تُقبل من أي
/// مصدر خارجي.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

abstract class VehicleImageFileStore {
  Future<Uint8List?> read(String fileName);
  Future<void> write(String fileName, Uint8List bytes);
  Future<void> delete(String fileName);
}

/// اسم ملف آمن: أحرف وأرقام و`_-.` فقط، بلا مسارات.
bool isSafeImageFileName(String name) =>
    RegExp(r'^[A-Za-z0-9_\-]{1,120}\.jpg$').hasMatch(name);

class AppSupportImageFileStore implements VehicleImageFileStore {
  AppSupportImageFileStore({Future<Directory> Function()? baseDirectory})
      : _baseDirectory = baseDirectory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _baseDirectory;

  Directory? _dir;

  Future<Directory> _directory() async {
    final cached = _dir;
    if (cached != null) return cached;
    final base = await _baseDirectory();
    final dir = Directory('${base.path}/vehicle_images');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return _dir = dir;
  }

  Future<File> _file(String fileName) async {
    if (!isSafeImageFileName(fileName)) {
      throw ArgumentError.value(fileName, 'fileName', 'unsafe file name');
    }
    return File('${(await _directory()).path}/$fileName');
  }

  @override
  Future<Uint8List?> read(String fileName) async {
    final file = await _file(fileName);
    if (!file.existsSync()) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> write(String fileName, Uint8List bytes) async {
    final file = await _file(fileName);
    // كتابة ذرية تقريباً: ملف مؤقت ثم إعادة تسمية.
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<void> delete(String fileName) async {
    final file = await _file(fileName);
    if (file.existsSync()) await file.delete();
  }
}

/// تخزين في الذاكرة (للاختبارات والمنصات بلا نظام ملفات).
class MemoryImageFileStore implements VehicleImageFileStore {
  final Map<String, Uint8List> files = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String fileName) async => files[fileName];

  @override
  Future<void> write(String fileName, Uint8List bytes) async {
    if (!isSafeImageFileName(fileName)) {
      throw ArgumentError.value(fileName, 'fileName', 'unsafe file name');
    }
    files[fileName] = bytes;
  }

  @override
  Future<void> delete(String fileName) async => files.remove(fileName);
}
