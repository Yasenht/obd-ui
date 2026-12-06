import 'dart:convert';
import 'dart:typed_data';

import 'package:drive_scope/data/vehicle_image_store.dart';
import 'package:drive_scope/models/vehicle_image.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/vehicle_image_processing.dart';
import 'package:drive_scope/services/vehicle_image_repository.dart';
import 'package:drive_scope/services/vehicle_image_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _jpeg(int w, int h, {bool withExif = false}) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(30, 120, 200));
  img.fillRect(image,
      x1: w ~/ 4, y1: h ~/ 4, x2: w ~/ 2, y2: h ~/ 2,
      color: img.ColorRgb8(240, 240, 20));
  if (withExif) {
    image.exif.imageIfd['Make'] = img.IfdValueAscii('SecretPhone');
    image.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('N');
  }
  return img.encodeJpg(image, quality: 90);
}

class _FakeRemote implements VehicleImageRemote {
  final Map<String, (Uint8List, String)> stored = {};
  final List<String> calls = [];
  HealthApiException? failUpload;
  RemoteVehicleImage? fetchResult;
  Uint8List? downloadBytes;

  @override
  Future<RemoteVehicleImage?> fetch(String vehicleKey) async {
    calls.add('fetch $vehicleKey');
    return fetchResult;
  }

  @override
  Future<RemoteVehicleImage> upload(
      String vehicleKey, Uint8List jpeg, String sha256) async {
    calls.add('upload $vehicleKey');
    final failure = failUpload;
    if (failure != null) throw failure;
    stored[vehicleKey] = (jpeg, sha256);
    return RemoteVehicleImage(
        vehicleId: vehicleKey, source: 'custom', version: 'v1', sha256: sha256);
  }

  @override
  Future<void> remove(String vehicleKey) async {
    calls.add('remove $vehicleKey');
    stored.remove(vehicleKey);
  }

  @override
  Future<Uint8List> download(Uri url) async {
    calls.add('download $url');
    return downloadBytes!;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('processing & validation', () {
    test('sniffs real formats and rejects HEIC/GIF/garbage', () {
      expect(sniffImageFormat(_jpeg(400, 300)), VehicleImageFormat.jpeg);
      final png = img.encodePng(img.Image(width: 400, height: 300));
      expect(sniffImageFormat(png), VehicleImageFormat.png);
      final heic = Uint8List.fromList(
          [0, 0, 0, 24, ...ascii.encode('ftypheic'), 0, 0, 0, 0]);
      expect(() => inspectVehicleImage(heic),
          throwsA(isA<VehicleImageException>()));
      expect(() => inspectVehicleImage(Uint8List.fromList(ascii.encode('GIF89a'))),
          throwsA(isA<VehicleImageException>()));
      expect(() => inspectVehicleImage(Uint8List(0)),
          throwsA(isA<VehicleImageException>()));
      expect(() => inspectVehicleImage(_jpeg(200, 100)),
          throwsA(isA<VehicleImageException>()),
          reason: 'below 320×180');
    });

    test('crops to 16:9, resizes, strips EXIF and fits the size budget', () {
      final result = processVehicleImage(
          VehicleImageRequest(bytes: _jpeg(3000, 2000, withExif: true)));
      expect(result.width, lessThanOrEqualTo(1280));
      expect(result.height, lessThanOrEqualTo(720));
      expect(result.width / result.height, closeTo(16 / 9, 0.02));
      expect(result.jpeg.length,
          lessThanOrEqualTo(VehicleImageLimits.maxOutputBytes));
      expect(result.sha256, sha256Of(result.jpeg));
      final decoded = img.decodeJpg(result.jpeg)!;
      expect(decoded.exif.imageIfd['Make'], isNull);
      expect(decoded.exif.gpsIfd.isEmpty, isTrue);
    });

    test('explicit crop and rotation are applied', () {
      final rotated = processVehicleImage(VehicleImageRequest(
        bytes: _jpeg(1600, 900),
        crop: const NormalizedCrop(0, 0, 1, 0.5),
        quarterTurns: 1,
      ));
      // بعد التدوير 900×1600؛ قص النصف العلوي = 900×800.
      expect(rotated.width / rotated.height, closeTo(900 / 800, 0.02));
      expect(
          () => processVehicleImage(VehicleImageRequest(
              bytes: _jpeg(1600, 900),
              crop: const NormalizedCrop(0, 0, 0.01, 0.01))),
          throwsA(isA<VehicleImageException>()));
    });

    test('normalization bakes orientation and removes metadata', () {
      final normalized = normalizeVehicleImage(_jpeg(2400, 1200, withExif: true));
      expect(normalized.width, 2048);
      expect(normalized.height, 1024);
      expect(img.decodeJpg(normalized.bytes)!.exif.imageIfd['Make'], isNull);
    });

    test('downloaded images must match their declared hash', () {
      final bytes = _jpeg(640, 360);
      validateDownloadedImage(bytes, expectedSha256: sha256Of(bytes));
      expect(
          () => validateDownloadedImage(bytes, expectedSha256: 'deadbeef'),
          throwsA(isA<VehicleImageException>()));
    });
  });

  group('repository', () {
    VehicleImageRepository repo(MemoryImageFileStore files, _FakeRemote remote,
            List<VehicleImageSyncRequest> sync) =>
        VehicleImageRepository(
          files: files,
          remote: remote,
          onSyncNeeded: sync.add,
          defaultImages: VehicleImageService(
              client: MockClient((_) async => http.Response('{}', 200))),
        );

    test('custom image is per vehicle, persists, and asks to sync', () async {
      final files = MemoryImageFileStore();
      final remote = _FakeRemote();
      final sync = <VehicleImageSyncRequest>[];
      final r = repo(files, remote, sync);
      final image = processVehicleImage(VehicleImageRequest(bytes: _jpeg(800, 450)));
      await r.saveCustom('vehicle:1', image);
      expect(r.hasCustom('vehicle:1'), isTrue);
      expect(r.hasCustom('vehicle:2'), isFalse);
      expect(sync.single.op, 'upload');
      expect(sync.single.sha256, image.sha256);
      r.dispose();

      // إعادة تشغيل التطبيق: المخصصة باقية.
      final again = repo(files, remote, <VehicleImageSyncRequest>[]);
      await again.load();
      expect(again.customMeta('vehicle:1')!.sha256, image.sha256);
      expect(await again.customBytes('vehicle:1'), image.jpeg);
      again.dispose();
    });

    test('replacing keeps exactly one file; restore asks to delete', () async {
      final files = MemoryImageFileStore();
      final sync = <VehicleImageSyncRequest>[];
      final r = repo(files, _FakeRemote(), sync);
      await r.saveCustom('vehicle:1',
          processVehicleImage(VehicleImageRequest(bytes: _jpeg(800, 450))));
      await r.saveCustom('vehicle:1',
          processVehicleImage(VehicleImageRequest(bytes: _jpeg(900, 500))));
      await Future<void>.delayed(Duration.zero);
      expect(files.files, hasLength(1));
      await r.restoreDefault('vehicle:1');
      await Future<void>.delayed(Duration.zero);
      expect(r.hasCustom('vehicle:1'), isFalse);
      expect(files.files, isEmpty);
      expect(sync.last.op, 'delete');
      r.dispose();
    });

    test('sync: upload marks synced; unavailable endpoint → local only',
        () async {
      final remote = _FakeRemote();
      final r = repo(MemoryImageFileStore(), remote, []);
      final image = processVehicleImage(VehicleImageRequest(bytes: _jpeg(800, 450)));
      await r.saveCustom('vehicle:1', image);
      await r.performSync(
          VehicleImageSyncRequest('vehicle:1', 'upload', sha256: image.sha256));
      expect(r.customMeta('vehicle:1')!.syncState, VehicleImageSyncState.synced);
      expect(remote.stored['vehicle:1']!.$2, image.sha256);

      final other = processVehicleImage(VehicleImageRequest(bytes: _jpeg(900, 500)));
      await r.saveCustom('vehicle:2', other);
      remote.failUpload = const HealthApiException('n/a',
          kind: HealthApiErrorKind.endpointUnavailable, statusCode: 404);
      await expectLater(
          r.performSync(VehicleImageSyncRequest('vehicle:2', 'upload',
              sha256: other.sha256)),
          throwsA(isA<HealthApiException>()));
      expect(r.customMeta('vehicle:2')!.syncState,
          VehicleImageSyncState.localOnly);
      r.dispose();
    });

    test('a superseded upload request is a no-op', () async {
      final remote = _FakeRemote();
      final r = repo(MemoryImageFileStore(), remote, []);
      await r.saveCustom('vehicle:1',
          processVehicleImage(VehicleImageRequest(bytes: _jpeg(800, 450))));
      await r.performSync(
          const VehicleImageSyncRequest('vehicle:1', 'upload', sha256: 'old'));
      expect(remote.calls, isEmpty);
      r.dispose();
    });

    test('refresh downloads another device\'s image, validated', () async {
      final remote = _FakeRemote();
      final bytes = processVehicleImage(VehicleImageRequest(bytes: _jpeg(800, 450))).jpeg;
      remote.fetchResult = RemoteVehicleImage(
        vehicleId: 'vehicle:1',
        source: 'custom',
        customImageUrl: Uri.parse('https://cdn.example/v1.jpg'),
        sha256: sha256Of(bytes),
      );
      remote.downloadBytes = bytes;
      final r = repo(MemoryImageFileStore(), remote, []);
      await r.refreshFromServer('vehicle:1');
      expect(r.customMeta('vehicle:1')!.syncState, VehicleImageSyncState.synced);
      // مهلة إعادة التحقق: لا طلب شبكة ثانٍ فوراً.
      await r.refreshFromServer('vehicle:1');
      expect(remote.calls.where((c) => c.startsWith('fetch')), hasLength(1));
      r.dispose();

      final tampered = _FakeRemote()
        ..fetchResult = RemoteVehicleImage(
          vehicleId: 'vehicle:3',
          source: 'custom',
          customImageUrl: Uri.parse('https://cdn.example/x.jpg'),
          sha256: 'not-the-hash',
        )
        ..downloadBytes = bytes;
      final r2 = repo(MemoryImageFileStore(), tampered, []);
      await r2.refreshFromServer('vehicle:3');
      expect(r2.hasCustom('vehicle:3'), isFalse);
      r2.dispose();
    });

    test('requires a registered vehicle key', () async {
      final r = repo(MemoryImageFileStore(), _FakeRemote(), []);
      expect(
          () => r.saveCustom('adapter:x',
              processVehicleImage(VehicleImageRequest(bytes: _jpeg(800, 450)))),
          throwsA(isA<VehicleImageException>()));
      r.dispose();
    });

    test('unsafe file names are refused by the store', () async {
      expect(isSafeImageFileName('v_1_abc.jpg'), isTrue);
      expect(isSafeImageFileName('../etc.jpg'), isFalse);
      expect(() => MemoryImageFileStore().write('a/b.jpg', Uint8List(1)),
          throwsArgumentError);
      expect(
          CustomVehicleImageMeta.fromJson({
            'vehicleKey': 'vehicle:1',
            'fileName': '../x.jpg',
            'sha256': 'a',
            'updatedAt': '2026-01-01T00:00:00Z',
            'width': 1,
            'height': 1,
            'sizeBytes': 1,
          }),
          isNull);
    });
  });

  group('remote image model', () {
    test('rejects plain http and foreign vehicles', () {
      expect(
          RemoteVehicleImage.fromJson({
            'vehicleId': 'vehicle:1',
            'source': 'custom',
            'customImageUrl': 'http://insecure/x.jpg',
          }, vehicle: 'vehicle:1'),
          isNull);
      expect(
          RemoteVehicleImage.fromJson(
              {'vehicleId': 'vehicle:2', 'source': 'default'},
              vehicle: 'vehicle:1'),
          isNull);
      expect(
          RemoteVehicleImage.fromJson(
                  {'vehicleId': 'vehicle:1', 'source': 'default'},
                  vehicle: 'vehicle:1')!
              .hasCustom,
          isFalse);
    });
  });

  group('backend endpoints', () {
    Map<String, dynamic> ok(Object? data) => {'status': true, 'data': data};

    test('image upload is multipart with sha and idempotency key', () async {
      late http.BaseRequest seen;
      String? body;
      final api = HealthBackendApi(
        baseUrl: 'https://api.example/api',
        bearerToken: 'tok',
        client: MockClient((request) async {
          seen = request;
          body = utf8.decode(request.bodyBytes, allowMalformed: true);
          final sha = RegExp(r'name="sha256"\r\n\r\n([0-9a-f]+)')
              .firstMatch(body!)!
              .group(1);
          return http.Response(
              jsonEncode(ok({
                'vehicleId': 'vehicle:1',
                'source': 'custom',
                'sha256': sha,
                'version': '3'
              })),
              200);
        }),
      );
      final image = processVehicleImage(VehicleImageRequest(bytes: _jpeg(800, 450)));
      final saved =
          await api.uploadVehicleImage('vehicle:1', image.jpeg, sha256: image.sha256);
      expect(saved.version, '3');
      expect(seen.method, 'PUT');
      expect(seen.url.path, '/api/health/vehicles/vehicle%3A1/image');
      expect(seen.headers['Idempotency-Key'],
          'vehicle-image:vehicle:1:${image.sha256}');
      expect(seen.headers['Authorization'], 'Bearer tok');
      expect(seen.headers['content-type'], startsWith('multipart/form-data'));
      expect(body, contains('content-type: image/jpeg'));
      api.close();
    });

    test('upload refuses a server that confirms a different image', () async {
      final api = HealthBackendApi(
        baseUrl: 'https://api.example/api',
        client: MockClient((_) async => http.Response(
            jsonEncode(ok({
              'vehicleId': 'vehicle:1',
              'source': 'custom',
              'sha256': 'other'
            })),
            200)),
      );
      final image = processVehicleImage(VehicleImageRequest(bytes: _jpeg(800, 450)));
      await expectLater(
          api.uploadVehicleImage('vehicle:1', image.jpeg, sha256: image.sha256),
          throwsA(isA<HealthApiException>()));
      api.close();
    });

    test('missing image is null; download never leaks the token', () async {
      final seen = <http.BaseRequest>[];
      final api = HealthBackendApi(
        baseUrl: 'https://api.example/api',
        bearerToken: 'tok',
        client: MockClient((request) async {
          seen.add(request);
          if (request.url.path.endsWith('/image')) {
            return http.Response(
                jsonEncode({
                  'status': false,
                  'messages': [
                    {'code': 'NOT_FOUND', 'message': 'لا صورة'}
                  ]
                }),
                404,
                headers: {'content-type': 'application/json; charset=utf-8'});
          }
          return http.Response.bytes(_jpeg(400, 300), 200,
              headers: {'content-type': 'image/jpeg'});
        }),
      );
      expect(await api.getVehicleImage('vehicle:1'), isNull);
      await api.downloadVehicleImage(Uri.parse('https://cdn.other/x.jpg'));
      expect(seen.last.headers.containsKey('Authorization'), isFalse);
      await api.downloadVehicleImage(Uri.parse('https://api.example/x.jpg'));
      expect(seen.last.headers['Authorization'], 'Bearer tok');
      await expectLater(
          api.downloadVehicleImage(Uri.parse('http://api.example/x.jpg')),
          throwsA(isA<HealthApiException>()));
      api.close();
    });

    test('notification endpoints: idempotent create and bulk state', () async {
      final seen = <http.Request>[];
      final api = HealthBackendApi(
        baseUrl: 'https://api.example/api',
        client: MockClient((request) async {
          seen.add(request);
          return http.Response(jsonEncode(ok({})), 200);
        }),
      );
      await api.submitNotification(
          'vehicle:1', {'id': 'n1', 'vehicleId': 'vehicle:1', 'type': 'lowFuel'});
      expect(seen.last.method, 'POST');
      expect(seen.last.headers['Idempotency-Key'], 'notification:n1');
      await expectLater(
          api.submitNotification('vehicle:1', {'id': 'n2', 'vehicleId': 'vehicle:9'}),
          throwsA(isA<HealthApiException>()));

      await api.updateNotificationStates('vehicle:1', [
        for (var i = 0; i < 250; i++) {'id': 'n$i', 'read': true},
        {'id': ''},
      ]);
      final patches = seen.where((r) => r.method == 'PATCH').toList();
      expect(patches, hasLength(2));
      expect((jsonDecode(patches.first.body)['updates'] as List), hasLength(200));
      expect((jsonDecode(patches.last.body)['updates'] as List), hasLength(50));

      await api.putAlertThresholds(
          'vehicle:1', {'vehicleId': 'vehicle:1', 'userThresholds': null});
      expect(seen.last.url.path, endsWith('/alert-thresholds'));
      api.close();
    });
  });
}
