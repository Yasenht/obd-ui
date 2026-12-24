/// تخزين نقاط مسار كل رحلة في ملف خاص بالتطبيق (إلحاق فقط).
///
/// ملف لكل رحلة داخل مجلد مركبتها: النقاط تُلحق أثناء الرحلة، فلا تضيع عند
/// إغلاق مفاجئ، ولا يُعاد كتابة ملف كبير مع كل دفعة ولا تُحمَّل الرحلة كلها
/// في الذاكرة. سطر أخير ناقص (انقطاع أثناء الكتابة) يُتجاهل وحده.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/trip_location.dart';
import 'data_cipher.dart';

abstract class TripRouteStorage {
  Future<void> append(
      String vehicleId, String tripId, List<TripLocationPoint> points);
  Future<List<TripLocationPoint>> read(String vehicleId, String tripId);
  Future<void> delete(String vehicleId, String tripId);

  /// حذف كل مسارات مركبة (نهائي).
  Future<void> deleteVehicle(String vehicleId);

  /// حذف مسارات لم تعد رحلاتها محفوظة.
  Future<void> retainOnly(String vehicleId, Set<String> tripIds);
}

/// معرّف رحلة آمن كاسم ملف (بلا مسارات).
bool isSafeTripId(String id) => RegExp(r'^[A-Za-z0-9_\-]{1,120}$').hasMatch(id);

List<TripLocationPoint> decodeTripRoute(String content) {
  final points = <TripLocationPoint>[];
  for (final line in const LineSplitter().convert(content)) {
    if (line.isEmpty) continue;
    Object? raw;
    try {
      raw = jsonDecode(line);
    } on FormatException {
      continue;
    }
    final point = TripLocationPoint.fromRow(raw);
    // الترتيب الزمني شرط: ما يعود إلى الخلف يُتجاهل (تكرار أو تلف).
    if (point == null ||
        (points.isNotEmpty && !point.at.isAfter(points.last.at))) {
      continue;
    }
    points.add(point);
  }
  return points;
}

String encodeTripRoute(List<TripLocationPoint> points) =>
    points.map((point) => '${jsonEncode(point.toRow())}\n').join();

class FileTripRouteStorage implements TripRouteStorage {
  FileTripRouteStorage({
    Future<Directory> Function()? baseDirectory,
    Future<DataCipher?> Function()? cipher,
  })  : _baseDirectory = baseDirectory ?? getApplicationSupportDirectory,
        _loadCipher = cipher ?? (() async => null);

  final Future<Directory> Function() _baseDirectory;

  /// كل دفعة نقاط سطر مشفّر مستقل، فيبقى الإلحاق ممكناً والتلف محصوراً.
  final Future<DataCipher?> Function() _loadCipher;
  Future<void> _queue = Future<void>.value();

  Future<Directory> _vehicleDirectory(String vehicleId) async {
    final name = base64Url.encode(utf8.encode(vehicleId)).replaceAll('=', '');
    return Directory('${(await _baseDirectory()).path}/trip_routes/$name');
  }

  Future<File> _file(String vehicleId, String tripId) async {
    if (!isSafeTripId(tripId)) {
      throw ArgumentError.value(tripId, 'tripId', 'unsafe trip id');
    }
    return File('${(await _vehicleDirectory(vehicleId)).path}/$tripId.jsonl');
  }

  /// موضع الملف في التشفير: لا يُقرأ محتوى رحلة باسم رحلة أخرى.
  static String _place(File file) =>
      'route/${file.uri.pathSegments.reversed.take(2).join('/')}';

  static Future<String> _decode(
      String content, DataCipher? cipher, String place) async {
    if (cipher == null) return content;
    final plain = StringBuffer();
    final lines = const LineSplitter().convert(content);
    for (final text in await cipher.decryptLines(lines, place)) {
      if (text != null) plain.writeln(text);
    }
    return plain.toString();
  }

  /// يشفّر المسارات المحفوظة نصاً صريحاً. الملف الجديد يُكتب كاملاً ثم يحل محل
  /// القديم، فلا يضيع مسار إن انقطع العمل.
  /// true: فُحصت كلها، ولا يلزم فحصها مرة أخرى.
  Future<bool> protectExisting() => _serialize(() async {
        final cipher = await _loadCipher();
        if (cipher == null || cipher.locked) return false;
        final root = Directory('${(await _baseDirectory()).path}/trip_routes');
        if (!await root.exists()) return true;
        for (final file in await root.list(recursive: true).toList()) {
          if (file is! File) continue;
          if (file.path.endsWith('.tmp')) {
            await file.delete();
            continue;
          }
          if (!file.path.endsWith('.jsonl')) continue;
          final content =
              utf8.decode(await file.readAsBytes(), allowMalformed: true);
          final lines = const LineSplitter().convert(content);
          if (lines.every((l) => l.isEmpty || DataCipher.isEncrypted(l))) {
            continue;
          }
          final place = _place(file);
          final points = decodeTripRoute(await _decode(content, cipher, place));
          final temp = File('${file.path}.tmp');
          await temp.writeAsString(
              points.isEmpty
                  ? ''
                  : '${cipher.encrypt(encodeTripRoute(points), place)}\n',
              flush: true);
          await temp.rename(file.path);
        }
        return true;
      });

  Future<T> _serialize<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then((_) {}, onError: (Object _) {});
    return run;
  }

  @override
  Future<void> append(
          String vehicleId, String tripId, List<TripLocationPoint> points) =>
      _serialize(() async {
        if (points.isEmpty) return;
        final file = await _file(vehicleId, tripId);
        final cipher = await _loadCipher();
        final text = encodeTripRoute(points);
        // مفتاح غير متاح: خطأ يُبقي الدفعة في الذاكرة، لا نص صريح.
        final line =
            cipher == null ? text : '${cipher.encrypt(text, _place(file))}\n';
        await file.parent.create(recursive: true);
        await file.writeAsString(line, mode: FileMode.append, flush: true);
      });

  @override
  Future<List<TripLocationPoint>> read(String vehicleId, String tripId) =>
      _serialize(() async {
        final file = await _file(vehicleId, tripId);
        if (!await file.exists()) return const <TripLocationPoint>[];
        return decodeTripRoute(await _decode(
            utf8.decode(await file.readAsBytes(), allowMalformed: true),
            await _loadCipher(),
            _place(file)));
      });

  @override
  Future<void> delete(String vehicleId, String tripId) => _serialize(() async {
        final file = await _file(vehicleId, tripId);
        if (await file.exists()) await file.delete();
      });

  @override
  Future<void> deleteVehicle(String vehicleId) => _serialize(() async {
        final dir = await _vehicleDirectory(vehicleId);
        if (await dir.exists()) await dir.delete(recursive: true);
      });

  @override
  Future<void> retainOnly(String vehicleId, Set<String> tripIds) =>
      _serialize(() async {
        final dir = await _vehicleDirectory(vehicleId);
        if (!await dir.exists()) return;
        await for (final entry in dir.list()) {
          final name = entry.uri.pathSegments.last;
          if (entry is! File || !name.endsWith('.jsonl')) continue;
          if (!tripIds.contains(name.substring(0, name.length - 6))) {
            await entry.delete();
          }
        }
      });
}

/// في الذاكرة (للاختبارات).
class MemoryTripRouteStorage implements TripRouteStorage {
  final Map<String, String> files = <String, String>{};

  static String _key(String vehicleId, String tripId) => '$vehicleId/$tripId';

  @override
  Future<void> append(
      String vehicleId, String tripId, List<TripLocationPoint> points) async {
    final key = _key(vehicleId, tripId);
    files[key] = '${files[key] ?? ''}${encodeTripRoute(points)}';
  }

  @override
  Future<List<TripLocationPoint>> read(String vehicleId, String tripId) async =>
      decodeTripRoute(files[_key(vehicleId, tripId)] ?? '');

  @override
  Future<void> delete(String vehicleId, String tripId) async =>
      files.remove(_key(vehicleId, tripId));

  @override
  Future<void> deleteVehicle(String vehicleId) async =>
      files.removeWhere((key, _) => key.startsWith('$vehicleId/'));

  @override
  Future<void> retainOnly(String vehicleId, Set<String> tripIds) async =>
      files.removeWhere((key, _) =>
          key.startsWith('$vehicleId/') &&
          !tripIds.contains(key.substring(vehicleId.length + 1)));
}
