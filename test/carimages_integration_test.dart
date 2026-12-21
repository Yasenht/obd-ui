// نماذج المزوّد الخارجي (CarImagesAPI عبر خادمنا) بلا واجهة: قراءة السجل،
// المطابقة الصادقة، الأخطاء، الروابط الموقَّعة، وحدود الحفظ على الهاتف.
//
// لا يتصل أي اختبار بالإنترنت ولا بـCarImagesAPI: الخادم والمضيف مزيّفان.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/garage_controller.dart';
import 'package:drive_scope/data/garage_model_library.dart';
import 'package:drive_scope/models/garage_model.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/services/garage_model_matcher.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _golf = GarageVehicleQuery(
  make: 'Volkswagen',
  model: 'Golf',
  year: 1999,
  generationId: 'volkswagen/golf/mk4',
  bodyType: VehicleBodyType.hatchback,
);

/// GLB صالح بمثلث واحد.
Uint8List _glb() {
  final binary = Uint8List(44);
  var text = jsonEncode({
    'asset': {'version': '2.0'},
    'meshes': [
      {
        'primitives': [
          {
            'attributes': {'POSITION': 0},
            'indices': 1,
          },
        ],
      },
    ],
    'accessors': [
      {'bufferView': 0, 'componentType': 5126, 'count': 3, 'type': 'VEC3'},
      {'bufferView': 1, 'componentType': 5123, 'count': 3, 'type': 'SCALAR'},
    ],
    'bufferViews': [
      {'buffer': 0, 'byteOffset': 0, 'byteLength': 36},
      {'buffer': 0, 'byteOffset': 36, 'byteLength': 6},
    ],
    'buffers': [
      {'byteLength': 44},
    ],
  });
  while (utf8.encode(text).length % 4 != 0) {
    text += ' ';
  }
  final body = utf8.encode(text);
  final head = ByteData(20)
    ..setUint32(0, 0x46546C67, Endian.little)
    ..setUint32(4, 2, Endian.little)
    ..setUint32(8, 28 + body.length + binary.length, Endian.little)
    ..setUint32(12, body.length, Endian.little)
    ..setUint32(16, 0x4E4F534A, Endian.little);
  final tail = ByteData(8)
    ..setUint32(0, binary.length, Endian.little)
    ..setUint32(4, 0x004E4942, Endian.little);
  return (BytesBuilder()
        ..add(head.buffer.asUint8List())
        ..add(body)
        ..add(tail.buffer.asUint8List())
        ..add(binary))
      .toBytes();
}

/// سجل كما يرسله خادمنا لنموذج من CarImagesAPI
/// (CARIMAGES_API_BACKEND_REQUIREMENTS.md §5).
Map<String, Object?> _record({
  Uint8List? bytes,
  String id = 'carimages-volkswagen-golf-mk4',
  bool placeholder = false,
  bool watermarked = true,
  DateTime? urlExpiresAt,
  DateTime? cacheUntil,
  Map<String, Object?>? provider,
}) {
  final data = bytes ?? _glb();
  return {
    'id': id,
    'version': '2026-12-20',
    'format': 'glb',
    'url': 'https://cdn.example.test/golf-mk4.glb',
    'sizeBytes': data.length,
    'sha256': '${sha256.convert(data)}',
    'lengthMetres': 4.15,
    'coverage': {
      'kind': 'vehicle',
      'make': 'Volkswagen',
      'model': 'Golf',
      'generationId': 'volkswagen/golf/mk4',
      'yearFrom': 1997,
      'yearTo': 2006,
      'bodyType': 'hatchback',
    },
    'source': 'CarImagesAPI',
    'license': {'name': 'CarImagesAPI subscription'},
    'verification': 'approved',
    'publication': 'published',
    'provider': provider ??
        {
          'id': 'carimagesapi',
          'generation': 'MK4/A4/1J',
          'watermarked': watermarked,
          'placeholder': placeholder,
          'generatedFromImage': true,
          'urlExpiresAt': urlExpiresAt?.toUtc().toIso8601String(),
          'cacheUntil': cacheUntil?.toUtc().toIso8601String(),
          'previewUrl': 'https://cdn.example.test/golf-mk4.webp',
          'previewUrls': {
            'silver': 'https://cdn.example.test/golf-mk4-silver.webp',
            'gold': 'https://cdn.example.test/golf-mk4-gold.webp',
            'red': 'http://cdn.example.test/insecure.webp',
          },
        },
  };
}

http.Response _catalog(List<Object?> models) => http.Response(
    jsonEncode({
      'status': true,
      'data': {'models': models},
    }),
    200,
    headers: {'content-type': 'application/json'});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now().toUtc();

  group('سجل المزوّد', () {
    test('يُقرأ كاملاً، وروابط الصور غير الآمنة أو بلون مجهول تُترك', () {
      final model = GarageModelInfo.fromJson(_record(
          urlExpiresAt: now.add(const Duration(minutes: 5)),
          cacheUntil: now.add(const Duration(days: 30))))!;
      final provider = model.provider!;
      expect(provider.id, 'carimagesapi');
      expect(provider.watermarked, isTrue);
      expect(provider.fromPhoto, isTrue);
      expect(model.rigid, isTrue);
      expect(model.lengthMetres, 4.15);
      expect(provider.previews.keys, ['silver'],
          reason: 'gold ليس من ألوان المزوّد، والأحمر بلا HTTPS');
      expect(provider.urlExpired(now), isFalse);
      expect(provider.cacheAllowed(now), isTrue);
      expect(model.record, isNotNull);
    });

    test('وصف مزوّد غير صالح يرفض النموذج كله', () {
      expect(GarageModelInfo.fromJson(_record(provider: {'id': 'Bad Id!'})),
          isNull);
    });

    test('طول غير معقول يُتجاهل', () {
      final raw = _record()..['lengthMetres'] = 0.9;
      expect(GarageModelInfo.fromJson(raw)!.lengthMetres, isNull);
    });
  });

  group('المطابقة الصادقة', () {
    test('شكل مولَّد من صورة لا يُسمّى «تطابقاً تاماً» أبداً', () {
      final match = GarageModelMatcher([GarageModelInfo.fromJson(_record())!])
          .match(_golf);
      expect(match.kind, GarageMatchKind.generation);
      expect(match.differences, contains(GarageDifference.generatedFromPhoto));
    });

    test('النموذج البديل العام للمزوّد لا يُعرض على أنه سيارة المستخدم', () {
      final match = GarageModelMatcher(
          [GarageModelInfo.fromJson(_record(placeholder: true))!]).match(_golf);
      expect(match.model, isNull);
      expect(match.kind, GarageMatchKind.unavailable);
    });

    test('جيل آخر من المزوّد = تقريبي يحتاج موافقة', () {
      final match = GarageModelMatcher([GarageModelInfo.fromJson(_record())!])
          .match(const GarageVehicleQuery(
              make: 'Volkswagen',
              model: 'Golf',
              year: 2021,
              generationId: 'volkswagen/golf/mk8',
              bodyType: VehicleBodyType.hatchback));
      expect(match.kind, GarageMatchKind.approximate);
      expect(match.needsApproval, isTrue);
      expect(
          match.differences,
          containsAll([
            GarageDifference.generationDiffers,
            GarageDifference.yearOutside
          ]));
    });

    test('اسم شركة مختلف لا يطابق مطابقة غامضة', () {
      final match = GarageModelMatcher([GarageModelInfo.fromJson(_record())!])
          .match(const GarageVehicleQuery(
              make: 'VW',
              model: 'Golf',
              year: 1999,
              bodyType: VehicleBodyType.hatchback));
      expect(match.model?.provider, isNull);
    });
  });

  group('ألوان الصور', () {
    test('أقرب لون، أو لا شيء حين لا يقرب أي لون', () {
      expect(GarageProviderPaint.nearest(const Color(0xFFC0C4C8)), 'silver');
      expect(GarageProviderPaint.nearest(const Color(0xFF0A0A0C)), 'black');
      expect(GarageProviderPaint.nearest(const Color(0xFF5A5E63)), 'grey');
      expect(GarageProviderPaint.nearest(const Color(0xFFF7F7F5)), 'white');
      expect(GarageProviderPaint.nearest(const Color(0xFFB0121B)), 'red');
      expect(GarageProviderPaint.nearest(const Color(0xFF1F4FA8)), 'blue');
      expect(GarageProviderPaint.nearest(const Color(0xFF2E7D32)), isNull,
          reason: 'أخضر: تبقى الصورة بلونها الأصلي');
    });
  });

  group('الطول الحقيقي', () {
    test('لكل نوع هيكل طول معقول، والافتراضي سيدان', () {
      for (final type in VehicleBodyType.values) {
        expect(GarageController.typicalLength(type), inInclusiveRange(3.5, 12));
      }
      expect(GarageController.typicalLength(null), 4.75);
    });
  });

  group('الإعدادات', () {
    test('اختيار مجسّم القيادة يُحفظ ويُقرأ، والقديم يبقى صالحاً', () {
      const settings = GarageMotionSettings(
          drivingModel: GarageDrivingModel.animated,
          camera: GarageDriveCamera.low);
      final back = GarageMotionSettings.fromJson(
          jsonDecode(jsonEncode(settings.toJson())));
      expect(back, settings);
      expect(GarageMotionSettings.fromJson({'camera': 'side'}).drivingModel,
          GarageDrivingModel.matched);
    });
  });

  group('الفهرس والتنزيل', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('carimages_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    (GarageModelLibrary, List<Uri>) library({
      required Future<http.Response> Function(http.Request) catalog,
      Future<http.StreamedResponse> Function(http.BaseRequest)? files,
    }) {
      final calls = <Uri>[];
      return (
        GarageModelLibrary(
          cache: GarageModelCache(directory: () async => dir),
          remote: GarageModelRemote(
            api: HealthBackendApi(
                baseUrl: 'https://api.example.test',
                client: MockClient(catalog)),
            allowedHosts: {'api.example.test', 'cdn.example.test'},
            clientFactory: () => MockClient.streaming((request, _) {
              calls.add(request.url);
              return files!(request);
            }),
          ),
        ),
        calls,
      );
    }

    http.StreamedResponse ok(Uint8List bytes) =>
        http.StreamedResponse(Stream.value(bytes), 200);

    test('حد الطلبات في الفهرس يُذكر بصدق، والمضمّن يبقى متاحاً', () async {
      final (lib, _) = library(
          catalog: (_) async => http.Response(
              jsonEncode({'status': false, 'messages': []}), 429,
              headers: {'content-type': 'application/json'}));
      final match = await lib.match(_golf);
      expect(match.catalogIssue, GarageCatalogIssue.rateLimited);
      expect(match.model?.bundled, isTrue);
      expect(match.kind, GarageMatchKind.approximate);
    });

    test('رابط موقَّع منتهٍ لا يُطلب، ويُبلَّغ «منتهٍ»', () async {
      final (lib, calls) = library(
          catalog: (_) async => _catalog(const []),
          files: (_) async => ok(_glb()));
      final model = GarageModelInfo.fromJson(
          _record(urlExpiresAt: now.subtract(const Duration(seconds: 1))))!;
      await expectLater(
          lib.load(model).result,
          throwsA(isA<GarageModelException>().having(
              (e) => e.failure, 'failure', GarageModelFailure.expired)));
      expect(calls, isEmpty);
    });

    for (final (status, failure) in const [
      (401, GarageModelFailure.unauthorized),
      (403, GarageModelFailure.expired),
      (410, GarageModelFailure.expired),
      (429, GarageModelFailure.rateLimited),
      (502, GarageModelFailure.server),
    ]) {
      test('رد المضيف $status = ${failure.name}', () async {
        final (lib, _) = library(
            catalog: (_) async => _catalog(const []),
            files: (_) async =>
                http.StreamedResponse(const Stream.empty(), status));
        final model = GarageModelInfo.fromJson(_record())!;
        await expectLater(
            lib.load(model).result,
            throwsA(isA<GarageModelException>()
                .having((e) => e.failure, 'failure', failure)));
      });
    }

    test('بلا إذن حفظ: يُعرض ولا يبقى على الهاتف', () async {
      final bytes = _glb();
      final (lib, calls) = library(
          catalog: (_) async => _catalog(const []),
          files: (_) async => ok(bytes));
      final model = GarageModelInfo.fromJson(_record(bytes: bytes))!;
      expect(await lib.load(model).result, bytes);
      expect(await lib.load(model).result, bytes);
      expect(calls, hasLength(2), reason: 'لا نسخة محفوظة');
      expect(
          dir.listSync(recursive: true).whereType<File>().where(
              (f) => f.path.endsWith('.glb') || f.path.endsWith('.json')),
          isEmpty);
    });

    test('بإذن حفظ: يعمل بلا إنترنت حتى ينتهي الإذن، ثم يُحذف', () async {
      final bytes = _glb();
      var online = true;
      final record =
          _record(bytes: bytes, cacheUntil: now.add(const Duration(days: 30)));
      final (lib, calls) = library(
        catalog: (_) async => online
            ? _catalog([record])
            : throw const SocketException('offline'),
        files: (_) async =>
            online ? ok(bytes) : throw const SocketException('offline'),
      );
      final first = await lib.match(_golf);
      expect(first.model?.provider?.id, 'carimagesapi');
      expect(await lib.load(first.model!).result, bytes);

      online = false;
      final offline = await lib.match(_golf);
      expect(offline.catalogIssue, GarageCatalogIssue.offline);
      expect(offline.model?.id, record['id'],
          reason: 'النسخة المسموح حفظها تُعرض بلا إنترنت');
      expect(await lib.load(offline.model!).result, bytes);
      expect(calls, hasLength(1));

      // الخادم قصّر الإذن (انتهى الاشتراك مثلاً): تُحذف عند أول قراءة.
      final revoked = GarageModelInfo.fromJson(_record(
          bytes: bytes, cacheUntil: now.subtract(const Duration(minutes: 1))))!;
      await expectLater(
          lib.load(revoked).result, throwsA(isA<GarageModelException>()));
      expect(
          dir.listSync(recursive: true).whereType<File>().where(
              (f) => f.path.endsWith('.glb') || f.path.endsWith('.json')),
          isEmpty);
    });

    test('نموذج الحركة البديل هو نموذج نوع الهيكل المضمّن', () async {
      final (lib, _) = library(catalog: (_) async => _catalog(const []));
      final model = await lib.animatedFor(VehicleBodyType.hatchback);
      expect(model?.bundled, isTrue);
      expect(model?.coverage.generic, isTrue);
    });
  });

  group('ربط التطبيق بالخادم', () {
    test('رابط نسبي يُكمَّل بمضيف الخادم، والمرفوض يُذكر سببه', () async {
      final good = _record()..['url'] = '/api/garage/files/golf/model.glb';
      final noSha = _record(id: 'no-sha')..remove('sha256');
      final elsewhere = _record(id: 'elsewhere')
        ..['url'] = 'https://files.other.test/x.glb';
      final remote = GarageModelRemote(
        api: HealthBackendApi(
            baseUrl: 'https://backend-obd.onrender.com/api',
            client:
                MockClient((_) async => _catalog([good, noSha, elsewhere]))),
      );
      final models = await remote.candidates(_golf);
      expect(models.single.url.toString(),
          'https://backend-obd.onrender.com/api/garage/files/golf/model.glb');
      final report = remote.lastReport!;
      expect(report.returned, 3);
      expect(report.fromProvider, 1);
      expect(report.rejected, [
        ('no-sha', 'sha256 missing or not 64 hex characters'),
        ('elsewhere', 'file host files.other.test not allowed'),
      ]);
    });

    test('سبب الرفض يطابق قرار القارئ نفسه', () {
      final cases = <Map<String, Object?>>[
        _record(),
        _record()..remove('coverage'),
        _record()..['format'] = 'gltf',
        _record()..['license'] = {},
        _record()..['url'] = 'http://insecure.test/x.glb',
        _record(provider: {'id': 'Bad Id'}),
      ];
      for (final raw in cases) {
        expect(GarageModelInfo.problem(raw) == null,
            GarageModelInfo.fromJson(raw) != null,
            reason: '$raw');
      }
    });

    test('الفهرس والملفات عبر عميل الجلسة نفسه، ولا يُغلق', () async {
      final bytes = _glb();
      final record = _record(bytes: bytes)
        ..['url'] =
            'https://backend-obd.onrender.com/api/garage/files/golf/model.glb';
      final seen = <String>[];
      var closed = false;
      final client = MockClient((request) async {
        seen.add(request.url.path);
        if (request.url.path.contains('/garage/models')) {
          // شكل بديل: قائمة مباشرة بدل data.models.
          return http.Response(
              jsonEncode({
                'status': true,
                'data': [record],
              }),
              200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response.bytes(bytes, 200);
      });
      final app =
          AppController(apiClient: _Closing(client, () => closed = true));
      final remote = app.garageLibrary.remote;
      expect(remote, isNotNull, reason: 'الفهرس مفعّل افتراضياً');
      final match = await app.garageLibrary.match(_golf);
      expect(match.model?.provider?.id, 'carimagesapi');
      expect(await app.garageLibrary.load(match.model!).result, bytes);
      expect(seen, [
        '/api/garage/models/',
        '/api/garage/files/golf/model.glb',
      ]);
      expect(closed, isFalse, reason: 'عميل الحساب مشترك: التنزيل لا يغلقه');
      app.dispose();
    });
  });
}

class _Closing extends http.BaseClient {
  _Closing(this._inner, this._onClose);
  final http.Client _inner;
  final void Function() _onClose;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request);
  @override
  void close() => _onClose();
}
