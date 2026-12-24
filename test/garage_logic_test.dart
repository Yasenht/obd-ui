// المرآب الافتراضي بلا واجهة: المكتبة، المطابقة، فحص الملفات، التنزيل،
// التخزين، والخريطة الصحية.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/data/garage_model_library.dart';
import 'package:drive_scope/data/garage_store.dart';
import 'package:drive_scope/models/garage_model.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/garage_health_map.dart';
import 'package:drive_scope/services/garage_model_matcher.dart';
import 'package:drive_scope/services/glb_validator.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _json({
  String id = 'camry-xv70',
  String version = '1',
  Map<String, dynamic>? coverage,
  String verification = 'approved',
  String publication = 'published',
  String url = 'https://cdn.example.test/camry.glb',
  Uint8List? bytes,
}) =>
    {
      'id': id,
      'version': version,
      'format': 'glb',
      'url': url,
      'sizeBytes': bytes?.length ?? 10,
      'sha256': bytes == null ? 'a' * 64 : '${sha256.convert(bytes)}',
      'coverage': coverage ??
          {
            'kind': 'vehicle',
            'make': 'Toyota',
            'model': 'Camry',
            'generationId': 'toyota/camry/xv70',
            'yearFrom': 2018,
            'yearTo': 2024,
            'bodyType': 'sedan',
            'trims': ['XSE', 'SE'],
            'markets': ['na'],
          },
      'source': 'Licensed vendor',
      'license': {'name': 'Commercial', 'attribution': 'Model by Vendor'},
      'verification': verification,
      'publication': publication,
    };

GarageModelInfo _model([Map<String, dynamic>? json]) =>
    GarageModelInfo.fromJson(json ?? _json())!;

const _camry = GarageVehicleQuery(
  make: 'Toyota',
  model: 'Camry',
  year: 2023,
  generationId: 'toyota/camry/xv70',
  trim: 'XSE',
  bodyType: VehicleBodyType.sedan,
  market: 'na',
);

/// GLB صغير صالح بمثلث واحد، مع تعديل اختياري للوصف.
Uint8List _glb([void Function(Map<String, dynamic> json)? change]) {
  final binary = Uint8List(44);
  final json = <String, dynamic>{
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
    'buffers': <Map<String, Object>>[
      {'byteLength': 44},
    ],
  };
  change?.call(json);
  var text = jsonEncode(json);
  while (utf8.encode(text).length % 4 != 0) {
    text += ' ';
  }
  final body = utf8.encode(text);
  final data = ByteData(20)
    ..setUint32(0, 0x46546C67, Endian.little)
    ..setUint32(4, 2, Endian.little)
    ..setUint32(8, 28 + body.length + binary.length, Endian.little)
    ..setUint32(12, body.length, Endian.little)
    ..setUint32(16, 0x4E4F534A, Endian.little);
  final tail = ByteData(8)
    ..setUint32(0, binary.length, Endian.little)
    ..setUint32(4, 0x004E4942, Endian.little);
  return (BytesBuilder()
        ..add(data.buffer.asUint8List())
        ..add(body)
        ..add(tail.buffer.asUint8List())
        ..add(binary))
      .toBytes();
}

class _App extends AppController {
  List<DtcRecord> records = const [];
  DateTime? scannedAt;
  @override
  List<DtcRecord> get healthDtcRecords => records;
  @override
  DateTime? get lastScanCompletedAt => scannedAt;
}

DtcRecord _record(String code,
        {bool active = true,
        DtcState status = DtcState.stored,
        DateTime? gone}) =>
    DtcRecord(
      code: code,
      status: status,
      firstSeenAt: DateTime(2026, 11),
      lastSeenAt: DateTime(2026, 12, 10),
      occurrenceCount: 1,
      scanCount: 1,
      activeInLatestScan: active,
      source: ObservationOrigin.values.first,
      lastNotReportedAt: gone,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('المكتبة المضمّنة', () {
    test('نموذج معتمد ومرخّص لكل نوع هيكل، وملفه مطابق لبصمته', () async {
      final models = await GarageModelLibrary().bundled();
      expect(models.map((m) => m.coverage.bodyType).toSet(),
          VehicleBodyType.values.toSet());
      for (final model in models) {
        expect(model.coverage.generic, isTrue);
        expect(model.verification, GarageVerification.approved);
        final bytes = File(model.asset!).readAsBytesSync();
        expect(bytes.length, model.sizeBytes, reason: model.id);
        expect('${sha256.convert(bytes)}', model.sha256, reason: model.id);
        GlbValidator.validate(bytes);
      }
    });

    test('أجزاء كل نموذج بأسمائها القياسية', () async {
      Map<String, dynamic> read(String path) {
        final bytes = File(path).readAsBytesSync();
        final length = ByteData.sublistView(bytes).getUint32(12, Endian.little);
        return jsonDecode(utf8.decode(bytes.sublist(20, 20 + length)))
            as Map<String, dynamic>;
      }

      final models = await GarageModelLibrary().bundled();
      for (final model in models) {
        final json = read(model.asset!);
        final nodes = {for (final n in json['nodes'] as List) n['name']};
        final materials = {
          for (final m in json['materials'] as List) m['name'],
        };
        expect(
            nodes,
            containsAll([
              'body', 'interior', 'steering_wheel', 'camera_driver', //
              'wheel_front_left', 'wheel_rear_right', 'rim_design_3',
              for (final system in GarageSystem.values)
                'hotspot_${system.hotspot}',
            ]),
            reason: model.id);
        expect(
            materials,
            containsAll([
              'paint', 'glass', 'rim', 'headlight', 'taillight', //
              'turn_left', 'turn_right', 'seat', 'interior',
            ]),
            reason: model.id);
        for (final a in json['animations'] as List? ?? const []) {
          expect(nodes, contains('${a['name']}'.replaceAll('_open', '')));
        }
      }
      Iterable<Object?> opens(String body) => [
            for (final a
                in read('assets/virtual_garage/models/$body.glb')['animations']
                    as List)
              a['name']
          ];
      expect(
          opens('modern_sedan'),
          containsAll(
              ['door_front_left_open', 'door_rear_right_open', 'hood_open']));
      expect(opens('modern_coupe'),
          containsAll(['door_front_left_open', 'hood_open', 'trunk_open']));
    });

    test('النماذج المرخّصة تذكر أصحابها، في بياناتها وفي صفحة المصادر',
        () async {
      final credits =
          File('assets/virtual_garage/ATTRIBUTION.md').readAsStringSync();
      final models = await GarageModelLibrary().bundled();
      for (final model in models) {
        expect(model.attribution, contains('CC BY 4.0'), reason: model.id);
      }
      for (final author in const [
        'denniswoo1993', 'Eric Chadwick', 'oakar258', 'mk2design', //
        'Poly Haven',
      ]) {
        expect(credits, contains(author));
      }
    });

    test('كل مكان يجد صوره وإضاءته، وأسماؤها من المجلد المسموح', () {
      final json = jsonDecode(
          File('assets/virtual_garage/environments.json').readAsStringSync());
      final allowed = RegExp(r'^places/[a-z0-9_]+\.(webp|hdr)$');
      var photos = 0;
      for (final e in [
        ...json['environments'] as List,
        ...json['driving'] as List,
      ]) {
        final place = e['place'] as Map;
        final files = [
          place['light'],
          if (place['picture'] != null) ...[
            place['picture'],
            'places/${e['id']}_thumb.webp',
          ],
          for (final ground in [e['ground'], e['road']])
            if (ground?['texture'] != null)
              for (final kind in const ['diff', 'nor'])
                'places/${ground['texture']}_$kind.webp',
        ];
        for (final file in files.cast<String>()) {
          expect(allowed.hasMatch(file), isTrue, reason: file);
          expect(File('assets/virtual_garage/$file').existsSync(), isTrue,
              reason: file);
        }
        if (place['picture'] != null) photos++;
        expect((e['sun']['direction'] as List)[1], greaterThan(0),
            reason: '${e['id']}: الضوء فوق الأرض');
      }
      expect(photos, 11);
    });

    test('المحرّك صفحة مغلقة: سياسة تمنع الشبكة، وبصمة السكربت صحيحة', () {
      final page = File('assets/virtual_garage/engine.html').readAsStringSync();
      final policy = RegExp('Content-Security-Policy" content="([^"]+)"')
          .firstMatch(page)!;
      expect(policy.group(1), contains("default-src 'none'"));
      expect(policy.group(1), isNot(contains('http')));
      final script = page.substring(
          page.indexOf('<script>') + 8, page.lastIndexOf('</script>'));
      expect(policy.group(1),
          contains(base64Encode(sha256.convert(utf8.encode(script)).bytes)));
      expect(
          RegExp(r'<(script|link|img|iframe)[^>]+(src|href)=').hasMatch(page),
          isFalse);
    });

    test('ستة مشاهد قيادة، لكل منها طريق وضباب', () {
      final json = jsonDecode(
          File('assets/virtual_garage/environments.json').readAsStringSync());
      final roads = json['driving'] as List;
      expect([
        for (final e in roads) e['id'],
      ], [
        'drive_coast', 'drive_highway', 'drive_night_city', //
        'drive_desert', 'drive_mountain', 'drive_minimal',
      ]);
      for (final e in roads) {
        expect(e['road']['lanes'], greaterThan(1));
        expect(e['fog']['far'], lessThan(160),
            reason: 'نهاية الطريق (160 م) يخفيها الضباب');
      }
    });

    test('تسع بيئات بمعرّفات فريدة', () {
      final json = jsonDecode(
          File('assets/virtual_garage/environments.json').readAsStringSync());
      final ids = [for (final e in json['environments'] as List) e['id']];
      expect(ids, hasLength(9));
      expect(ids.toSet(), hasLength(9));
      expect(ids, contains('black_studio'));
    });
  });

  group('المطابقة', () {
    final generic = _model(_json(id: 'g', coverage: {
      'kind': 'bodyType',
      'bodyType': 'sedan',
    }));
    GarageMatch match(GarageVehicleQuery q, [List<GarageModelInfo>? models]) =>
        GarageModelMatcher(models ?? [generic, _model()]).match(q);

    test('تام فقط حين يتحقق كل شيء', () {
      final result = match(_camry);
      expect(result.kind, GarageMatchKind.exact);
      expect(result.differences, isEmpty);
      expect(result.needsApproval, isFalse);
    });

    test('فئة غير معروفة أو مختلفة أو سوق آخر: جيل لا تام', () {
      for (final (query, difference) in const [
        (
          GarageVehicleQuery(
              make: 'toyota',
              model: 'CAMRY',
              year: 2023,
              generationId: 'toyota/camry/xv70',
              bodyType: VehicleBodyType.sedan),
          GarageDifference.trimUnknown
        ),
        (
          GarageVehicleQuery(
              make: 'Toyota',
              model: 'Camry',
              year: 2023,
              generationId: 'toyota/camry/xv70',
              trim: 'LE',
              bodyType: VehicleBodyType.sedan),
          GarageDifference.trimDiffers
        ),
        (
          GarageVehicleQuery(
              make: 'Toyota',
              model: 'Camry',
              year: 2023,
              generationId: 'toyota/camry/xv70',
              trim: 'SE',
              bodyType: VehicleBodyType.sedan,
              market: 'gcc'),
          GarageDifference.marketDiffers
        ),
      ]) {
        final result = match(query);
        expect(result.kind, GarageMatchKind.generation);
        expect(result.differences, contains(difference));
      }
    });

    test('السنة وحدها لا تحسم الجيل', () {
      // سنة ضمن المدى لكن الجيل المسجّل مختلف (طرح متداخل).
      final result = match(const GarageVehicleQuery(
          make: 'Toyota',
          model: 'Camry',
          year: 2018,
          generationId: 'toyota/camry/xv50',
          bodyType: VehicleBodyType.sedan));
      expect(result.kind, GarageMatchKind.approximate);
      expect(result.differences, contains(GarageDifference.generationDiffers));
      expect(result.needsApproval, isTrue);
    });

    test('لا نموذج للموديل: شكل عام تقريبي معلن الفروق', () {
      final result = match(const GarageVehicleQuery(
          make: 'Kia', model: 'Optima', bodyType: VehicleBodyType.sedan));
      expect(result.kind, GarageMatchKind.approximate);
      expect(result.model!.id, 'g');
      expect(result.differences, [GarageDifference.genericShape]);
      expect(match(const GarageVehicleQuery()).differences,
          contains(GarageDifference.bodyTypeUnknown));
    });

    test('قيد المراجعة لا يُعرض، والمرفوض يُتجاهل، ولا شيء = غير متاح', () {
      final review = match(_camry, [generic, _model(_json(verification: 'x'))]);
      expect(review.kind, GarageMatchKind.underReview);
      expect(review.model!.id, 'g');
      expect(match(_camry, [_model(_json(verification: 'rejected'))]).kind,
          GarageMatchKind.unavailable);
      expect(match(_camry, [_model(_json(publication: 'draft'))]).kind,
          GarageMatchKind.underReview);
    });

    test('يبقى سريعاً مع آلاف النماذج', () {
      final matcher = GarageModelMatcher([
        for (var i = 0; i < 5000; i++)
          _model(_json(id: 'm$i', coverage: {
            'kind': 'vehicle',
            'make': 'Make${i % 200}',
            'model': 'Model$i',
          })),
        _model(),
      ]);
      final watch = Stopwatch()..start();
      for (var i = 0; i < 1000; i++) {
        expect(matcher.match(_camry).kind, GarageMatchKind.exact);
      }
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });

    test('سجل ناقص أو غير آمن لا يدخل المكتبة', () {
      for (final change in <Map<String, Object?>>[
        {'url': 'http://cdn.example.test/a.glb'},
        {'id': '../../etc/passwd'},
        {'version': 'a/b'},
        {'sha256': 'xyz'},
        {'license': null},
        {'format': 'obj'},
        {'sizeBytes': 0},
        {'coverage': null},
      ]) {
        expect(GarageModelInfo.fromJson({..._json(), ...change}), isNull,
            reason: '$change');
      }
      // مصدر بعيد لا يستطيع الإشارة إلى ملف داخل التطبيق.
      expect(
          GarageModelInfo.fromJson({..._json(), 'asset': 'assets/x.glb'})!
              .asset,
          isNull);
    });
  });

  group('فحص الملفات', () {
    test('ملف سليم يُقبل', () => GlbValidator.validate(_glb()));

    test('ملفات تالفة أو خطرة تُرفض', () {
      final cases = <String, Uint8List>{
        'فارغ': Uint8List(0),
        'ليس GLB': Uint8List(64),
        'مقطوع': Uint8List.sublistView(_glb(), 0, 60),
        'رابط خارجي في buffer': _glb((j) => (j['buffers'] as List)
            .add({'uri': 'https://x.test/a.bin', 'byteLength': 4})),
        'رابط خارجي في صورة': _glb((j) => j['images'] = [
              {'uri': 'https://x.test/a.png'}
            ]),
        'امتداد غير مدعوم': _glb(
            (j) => j['extensionsRequired'] = ['KHR_draco_mesh_compression']),
        'هندسة ضخمة': _glb((j) => (j['accessors'] as List)[1]['count'] =
            GlbValidator.maxTriangles * 3 + 3),
        'فهرس خارج الملف':
            _glb((j) => (j['bufferViews'] as List)[0]['byteLength'] = 9999),
        'مرجع مفقود': _glb((j) => ((j['meshes'] as List)[0]['primitives']
            as List)[0]['indices'] = 99),
        'بلا هندسة': _glb((j) => j['meshes'] = <Object>[]),
        'إصدار قديم': _glb((j) => j['asset'] = {'version': '1.0'}),
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        expect(() => GlbValidator.validate(value),
            throwsA(isA<GlbFormatException>()),
            reason: key);
      }
    });
  });

  group('التنزيل والتخزين المؤقت', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('garage_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    (GarageModelLibrary, List<Uri>) library(
        Future<http.StreamedResponse> Function(http.BaseRequest) handler,
        {int maxBytes = 1 << 30}) {
      final calls = <Uri>[];
      return (
        GarageModelLibrary(
          cache:
              GarageModelCache(directory: () async => dir, maxBytes: maxBytes),
          remote: GarageModelRemote(
            api: HealthBackendApi(
                baseUrl: 'https://api.example.test',
                client: MockClient((_) async => http.Response('{}', 404))),
            allowedHosts: {'cdn.example.test'},
            clientFactory: () => MockClient.streaming((request, _) {
              calls.add(request.url);
              return handler(request);
            }),
          ),
        ),
        calls,
      );
    }

    http.StreamedResponse ok(Uint8List bytes) => http.StreamedResponse(
        Stream.fromIterable([
          for (var i = 0; i < bytes.length; i += 64)
            bytes.sublist(i, (i + 64).clamp(0, bytes.length)),
        ]),
        200);

    test('ينزّل بتقدم حقيقي، ثم يعمل بلا إنترنت', () async {
      final bytes = _glb();
      var online = true;
      final (lib, calls) = library((_) async =>
          online ? ok(bytes) : throw const SocketException('offline'));
      final model = _model(_json(bytes: bytes));
      final progress = <double>[];
      expect(await lib.load(model, onProgress: progress.add).result, bytes);
      expect(progress.last, 1);
      expect(progress, orderedEquals([...progress]..sort()));
      online = false;
      expect(await lib.load(model).result, bytes);
      expect(calls, hasLength(1));
    });

    test('طلبان متزامنان = تنزيل واحد، وإلغاء أحدهما لا يقطع الآخر', () async {
      final bytes = _glb();
      final gate = Completer<void>();
      final (lib, calls) = library((_) async {
        await gate.future;
        return ok(bytes);
      });
      final model = _model(_json(bytes: bytes));
      final first = lib.load(model), second = lib.load(model);
      await pumpEventQueue();
      first.cancel();
      gate.complete();
      expect(await second.result, bytes);
      expect(calls, hasLength(1));
    });

    test('الإلغاء الكامل يوقف التنزيل ولا يحفظ شيئاً', () async {
      final bytes = _glb();
      final gate = Completer<void>();
      final (lib, _) = library((_) async {
        await gate.future;
        return ok(bytes);
      });
      final request = lib.load(_model(_json(bytes: bytes)));
      await pumpEventQueue();
      final result = expectLater(
          request.result,
          throwsA(isA<GarageModelException>().having(
              (e) => e.failure, 'failure', GarageModelFailure.cancelled)));
      request.cancel();
      gate.complete();
      await result;
      expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
    });

    test('كل فشل بسببه الصحيح، ولا يُخزَّن ملف غير سليم', () async {
      final bytes = _glb(), other = Uint8List.fromList([..._glb()]..[70] ^= 1);
      final broken = _glb((j) => j['meshes'] = <Object>[]);
      for (final (handler, model, failure) in [
        (
          (http.BaseRequest _) async => throw const SocketException('offline'),
          _json(bytes: bytes),
          GarageModelFailure.offline
        ),
        (
          (http.BaseRequest _) async =>
              http.StreamedResponse(const Stream.empty(), 503),
          _json(bytes: bytes),
          GarageModelFailure.server
        ),
        (
          (http.BaseRequest _) async =>
              http.StreamedResponse(const Stream.empty(), 302),
          _json(bytes: bytes),
          GarageModelFailure.server
        ),
        (
          (http.BaseRequest _) async => ok(other),
          _json(bytes: bytes),
          GarageModelFailure.corrupted
        ),
        (
          (http.BaseRequest _) async => ok(broken),
          _json(bytes: broken),
          GarageModelFailure.corrupted
        ),
        (
          (http.BaseRequest _) async => ok(bytes),
          _json(bytes: bytes, url: 'https://evil.example.test/a.glb'),
          GarageModelFailure.server
        ),
      ]) {
        final (lib, _) = library(handler);
        await expectLater(
            lib.load(_model(model)).result,
            throwsA(isA<GarageModelException>()
                .having((e) => e.failure, 'failure', failure)));
      }
      expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
    });

    test('الحد الأقصى للحجم، وحذف الإصدار القديم، والملف التالف يُعاد تنزيله',
        () async {
      final bytes = _glb();
      final (lib, calls) =
          library((_) async => ok(bytes), maxBytes: bytes.length * 2);
      Iterable<String> files() => dir
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last);
      await lib.load(_model(_json(id: 'a', bytes: bytes))).result;
      await lib.load(_model(_json(id: 'a', version: '2', bytes: bytes))).result;
      expect(files(), ['a@2.glb']);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await lib.load(_model(_json(id: 'b', bytes: bytes))).result;
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await lib.load(_model(_json(id: 'c', bytes: bytes))).result;
      expect(files(), unorderedEquals(['b@1.glb', 'c@1.glb']));

      final file = dir
          .listSync(recursive: true)
          .whereType<File>()
          .firstWhere((f) => f.path.endsWith('c@1.glb'));
      file.writeAsBytesSync([1, 2, 3]);
      final before = calls.length;
      expect(
          await lib.load(_model(_json(id: 'c', bytes: bytes))).result, bytes);
      expect(calls, hasLength(before + 1));
    });

    test('فشل فهرس الخادم لا يمنع النموذج المضمّن', () async {
      final (lib, _) = library((_) async => ok(_glb()));
      final match = await lib.match(_camry);
      expect(match.kind, GarageMatchKind.approximate);
      expect(match.model!.bundled, isTrue);
    });
  });

  test('طلب الخادم لا يحمل VIN ولا معرّف المركبة', () async {
    final requests = <http.Request>[];
    final api = HealthBackendApi(
      baseUrl: 'https://api.example.test',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(
            jsonEncode({
              'status': true,
              'data': {'models': <Object>[]},
            }),
            200,
            headers: {'content-type': 'application/json'});
      }),
    );
    await api.fetchGarageModels(_camry);
    expect(
        requests.single.url.queryParameters.keys,
        unorderedEquals([
          'make',
          'model',
          'year',
          'generationId',
          'trim',
          'bodyType',
          'market'
        ]));
    expect(GarageModelRemote.enabled, isTrue,
        reason:
            'الخادم ينشر /api/garage/models منذ 2026-12-20: مفعّلة افتراضياً');
  });

  group('الحفظ', () {
    test('لكل مركبة مظهرها، ويبقى بعد إعادة التشغيل', () async {
      SharedPreferences.setMockInitialValues({});
      final store = GarageStore();
      const look = GarageLook(
          paint: Color(0xFF112233),
          paintFinish: GaragePaintFinish.matte,
          rimDesign: 2,
          wheelInches: 20,
          seatMaterial: GarageSeatMaterial.suede);
      await store.update(
          'vehicle:a',
          (s) => s.copyWith(
              look: look, environmentId: 'desert', accepted: {'generic-suv'}));
      await store.update(
          'b', (s) => s.copyWith(look: const GarageLook(rimDesign: 3)));
      await store.setQuality(GarageQuality.low);

      final again = GarageStore();
      await again.load();
      expect(again.settingsFor('a').look, look);
      expect(again.settingsFor('a').environmentId, 'desert');
      expect(again.settingsFor('a').accepted, {'generic-suv'});
      expect(again.settingsFor('b').look.rimDesign, 3);
      expect(again.settingsFor('c').look, GarageLook.original);
      expect(again.quality, GarageQuality.low);
    });

    test('قيم تالفة تعود إلى الأصلي حقلاً حقلاً', () async {
      for (final raw in <Object>['x', '[]', '{"vehicles":[]}', 7]) {
        SharedPreferences.setMockInitialValues({GarageStore.storageKey: raw});
        final store = GarageStore();
        await store.load();
        expect(store.settingsFor('a').look, GarageLook.original);
      }
      final look = GarageLook.fromJson({
        'paint': 'zz',
        'paintFinish': 'lava',
        'rimDesign': 99,
        'wheelInches': 4,
        'glassOpacity': 'dark',
      })!;
      expect(look.paint, isNull);
      expect(look.paintFinish, GaragePaintFinish.gloss);
      expect(look.rimDesign, 9);
      expect(look.wheelInches, GarageLook.minWheelInches);
      expect(look.glassOpacity, GarageLook.defaultGlassOpacity);
    });
  });

  group('الخريطة الصحية', () {
    final now = DateTime(2026, 12, 16);
    late _App app;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      app = _App();
    });
    tearDown(() => app.dispose());
    GarageSystemHealth of(GarageSystem system) =>
        GarageHealthMap.of(app, now: now).firstWhere((h) => h.system == system);

    test('الأكواد في مكانها', () {
      expect(garageSystemForDtc('P0301'), GarageSystem.engine);
      expect(garageSystemForDtc('P0217'), GarageSystem.cooling);
      expect(garageSystemForDtc('P0562'), GarageSystem.battery);
      expect(garageSystemForDtc('P0087'), GarageSystem.fuel);
      expect(garageSystemForDtc('P0420'), GarageSystem.exhaust);
      expect(garageSystemForDtc('P0741'), GarageSystem.transmission);
      expect(garageSystemForDtc('C0035'), GarageSystem.brakes);
      expect(garageSystemForDtc('U0100'), isNull);
    });

    test('بلا فحص: لا نظام «سليم»', () {
      for (final item in GarageHealthMap.of(app, now: now)) {
        expect(item.state, GarageSystemState.unavailable);
      }
    });

    test('بعد فحص عادي: الفرامل وناقل الحركة لم يُفحصا، ولا يُدّعى غير ذلك',
        () {
      app.scannedAt = now.subtract(const Duration(days: 1));
      expect(of(GarageSystem.engine).state, GarageSystemState.clear);
      expect(of(GarageSystem.brakes).state, GarageSystemState.unavailable);
      expect(
          of(GarageSystem.transmission).state, GarageSystemState.unavailable);
    });

    test('فحص قديم يُعلن قديماً', () {
      app.scannedAt = now.subtract(const Duration(days: 40));
      expect(of(GarageSystem.engine).state, GarageSystemState.outdated);
    });

    test('حالي ومعلّق واختفى مؤخراً وسابق', () {
      app
        ..scannedAt = now
        ..records = [
          _record('P0301'),
          _record('P0420', status: DtcState.pending),
          _record('P0171',
              active: false, gone: now.subtract(const Duration(days: 3))),
          _record('P0217',
              active: false, gone: now.subtract(const Duration(days: 90))),
        ];
      expect(of(GarageSystem.engine).state, GarageSystemState.fault);
      expect(of(GarageSystem.exhaust).state, GarageSystemState.pending);
      final fuel = of(GarageSystem.fuel);
      expect(fuel.state, GarageSystemState.clear);
      expect(fuel.faults.single.phase, GarageFaultPhase.resolved);
      expect(of(GarageSystem.cooling).faults.single.phase,
          GarageFaultPhase.historical);
    });
  });
}
