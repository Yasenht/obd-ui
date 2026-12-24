// «عرض سياراتي»: الفحص خطوة خطوة على فهرس الخادم فقط، ولكل سبب فشل
// عبارته. لا اتصال بالإنترنت: الخادم ومضيف الملفات والعارض مزيّفة.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/controllers/garage_catalog_probe.dart';
import 'package:drive_scope/data/garage_model_library.dart';
import 'package:drive_scope/models.dart';
import 'package:drive_scope/models/garage_model.dart';
import 'package:drive_scope/models/vehicle_catalog_data.dart';
import 'package:drive_scope/screens/my_cars_viewer_screen.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/vehicle_catalog.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/theme/app_colors.dart';
import 'package:drive_scope/widgets/virtual_garage/garage_engine.dart';
import 'package:drive_scope/widgets/virtual_garage/garage_probe_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

final Uint8List _file = _glb();

Map<String, Object?> _record({
  Uint8List? bytes,
  String id = 'carimages-volkswagen-golf-mk4',
  String url = 'https://cdn.example.test/golf-mk4.glb',
  String make = 'Volkswagen',
  bool placeholder = false,
  DateTime? urlExpiresAt,
  DateTime? cacheUntil,
}) {
  final data = bytes ?? _file;
  return {
    'id': id,
    'version': '2026-12-21',
    'format': 'glb',
    'url': url,
    'sizeBytes': data.length,
    'sha256': '${sha256.convert(data)}',
    'coverage': {
      'kind': 'vehicle',
      'make': make,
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
    'provider': {
      'id': 'carimagesapi',
      'watermarked': true,
      'placeholder': placeholder,
      'urlExpiresAt': urlExpiresAt?.toUtc().toIso8601String(),
      'cacheUntil': cacheUntil?.toUtc().toIso8601String(),
    },
  };
}

http.Response _json(Object? body, int status) => http.Response(
    jsonEncode(body), status,
    headers: {'content-type': 'application/json'});

http.Response _catalog(List<Object?> models) => _json({
      'status': true,
      'data': {'models': models},
    }, 200);

class _Engine extends GarageEngine {
  _Engine({this.supported = true, this.readable = true, this.answers = true});

  final bool supported;
  final bool readable;

  /// false = لا يرد أبداً (مهلة العارض).
  final bool answers;
  final List<String> sent = [];
  Map<String, Object?>? fit;
  bool _ready = false;
  bool _failed = false;
  bool disposed = false;

  @override
  GarageEngineStatus get status =>
      supported ? GarageEngineStatus.ready : GarageEngineStatus.unsupported;
  @override
  GarageCapabilities get capabilities => GarageCapabilities.none;
  @override
  bool get modelReady => _ready;
  @override
  bool get modelFailed => _failed;
  @override
  String? get modelError => _failed ? 'THREE.GLTFLoader: bad accessor' : null;
  @override
  set onHotspot(ValueChanged<String>? value) {}
  @override
  Widget buildView(BuildContext context) =>
      const ColoredBox(key: ValueKey('engine'), color: Colors.black);
  @override
  Future<void> loadModel(Uint8List bytes,
      {Map<String, List<String>> materialMapping = const {},
      Map<String, Object?>? fit}) async {
    this.fit = fit;
    if (!supported || !answers) return;
    _ready = readable;
    _failed = !readable;
    notifyListeners();
  }

  @override
  void send(String command, [Map<String, Object?> data = const {}]) =>
      sent.add(command);
  @override
  void setActive(bool active) {}
  @override
  Future<Map<String, Object?>?> stats() async => const {};
  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now().toUtc();
  late Directory dir;
  late List<Uri> fileCalls;
  late _Engine engine;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('my_cars_');
    fileCalls = [];
    engine = _Engine();
  });
  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  GarageModelLibrary library({
    Future<http.Response> Function(http.Request)? catalog,
    Future<http.StreamedResponse> Function(http.BaseRequest)? files,
  }) =>
      GarageModelLibrary(
        cache: GarageModelCache(directory: () async => dir),
        remote: GarageModelRemote(
          api: HealthBackendApi(
              baseUrl: 'https://api.example.test',
              maxRetries: 0,
              sleep: (_) async {},
              client: MockClient(
                  catalog ?? (_) async => _catalog([_record()]))),
          allowedHosts: {'api.example.test', 'cdn.example.test'},
          clientFactory: () => MockClient.streaming((request, _) {
            fileCalls.add(request.url);
            return files?.call(request) ??
                Future.value(http.StreamedResponse(Stream.value(_file), 200));
          }),
        ),
      );

  GarageCatalogProbe probe(GarageModelLibrary library,
          {bool? signedIn, _Engine? with_}) =>
      GarageCatalogProbe(
        library: library,
        signedIn: () => signedIn,
        engineFactory: () => with_ ?? engine,
        displayTimeout: const Duration(milliseconds: 300),
      );

  Future<GarageCatalogProbe> run(
    GarageVehicleQuery? query, {
    Future<http.Response> Function(http.Request)? catalog,
    Future<http.StreamedResponse> Function(http.BaseRequest)? files,
    bool? signedIn,
    _Engine? with_,
  }) async {
    final p = probe(library(catalog: catalog, files: files),
        signedIn: signedIn, with_: with_);
    await p.run(query);
    return p;
  }

  GarageProbeStep stepOf(GarageCatalogProbe p, GarageProbeStage stage) =>
      p.steps.firstWhere((s) => s.stage == stage);

  void expectFailure(GarageCatalogProbe p, GarageProbeStage stage,
      GarageProbeIssue issue) {
    final failed = p.failure;
    expect(failed?.stage, stage, reason: 'stopped at ${failed?.stage}');
    expect(failed?.issue, issue);
    // ما بعد الخطوة الفاشلة لم يُنفَّذ، ولا يُدّعى نجاحه.
    for (final step in p.steps.where((s) => s.stage.index > stage.index)) {
      expect(step.state, GarageProbeState.skipped);
    }
    expect(p.shown, isFalse);
    expect(p.running, isFalse);
  }

  group('النجاح', () {
    test('كل الخطوات تنجح، والمجسّم يُضبط كملف مزوّد', () async {
      final p = await run(_golf);
      expect(p.failure, isNull);
      expect(p.shown, isTrue);
      expect([for (final s in p.steps) s.state],
          everyElement(GarageProbeState.passed));
      expect(engine.fit, {'length': 4.2, 'normalize': true});
      expect(engine.sent, containsAll(['config', 'enable']));
      expect(stepOf(p, GarageProbeStage.catalog).facts, contains('records=1'));
      expect(stepOf(p, GarageProbeStage.display).facts,
          containsAll(['provider=carimagesapi', 'watermarked']));
      p.dispose();
      expect(engine.disposed, isTrue);
    });

    test('الأحدث فقط: لا نسخة مخزّنة، الملف يُطلب من الخادم كل مرة',
        () async {
      final lib = library(
          catalog: (_) async => _catalog([
                _record(cacheUntil: now.add(const Duration(days: 30))),
              ]));
      final first = probe(lib);
      await first.run(_golf);
      first.dispose();
      engine = _Engine();
      final second = probe(lib);
      await second.run(_golf);
      expect(second.shown, isTrue);
      expect(fileCalls, hasLength(2),
          reason: 'النسخة المحفوظة على الهاتف لا تُستخدم في هذه النافذة');
      second.dispose();
    });

    test('النماذج المضمّنة لا تدخل: فهرس فارغ = فشل لا شكل بديل', () async {
      final p = await run(_golf, catalog: (_) async => _catalog([]));
      expectFailure(p, GarageProbeStage.catalog, GarageProbeIssue.emptyCatalog);
      expect(p.engine, isNull);
    });
  });

  group('التجهيز', () {
    test('الاتصال مطفأ', () async {
      final p = probe(GarageModelLibrary(
          cache: GarageModelCache(directory: () async => dir)));
      await p.run(_golf);
      expectFailure(p, GarageProbeStage.setup, GarageProbeIssue.apiDisabled);
    });

    test('بلا تسجيل دخول', () async {
      final p = await run(_golf, signedIn: false);
      expectFailure(p, GarageProbeStage.setup, GarageProbeIssue.signedOut);
    });

    test('بلا سيارة، وبلا موديل', () async {
      expectFailure(await run(null), GarageProbeStage.setup,
          GarageProbeIssue.noVehicle);
      expectFailure(
          await run(const GarageVehicleQuery(make: 'Volkswagen')),
          GarageProbeStage.setup,
          GarageProbeIssue.missingMakeModel);
    });
  });

  group('الفهرس', () {
    final cases = <(int, GarageProbeIssue)>[
      (401, GarageProbeIssue.unauthorized),
      (403, GarageProbeIssue.forbidden),
      (404, GarageProbeIssue.routeMissing),
      (429, GarageProbeIssue.rateLimited),
      (500, GarageProbeIssue.serverError),
      (502, GarageProbeIssue.serverError),
      (418, GarageProbeIssue.unexpectedStatus),
    ];
    for (final (status, issue) in cases) {
      test('HTTP $status → ${issue.name}', () async {
        final p = await run(_golf,
            catalog: (_) async => _json({
                  'status': false,
                  'messages': [
                    {'code': 'X_$status', 'message': 'reason $status'}
                  ],
                }, status));
        expectFailure(p, GarageProbeStage.catalog, issue);
        expect(p.failure!.detail, contains('HTTP $status'));
      });
    }

    test('لا اتصال', () async {
      final p = await run(_golf,
          catalog: (_) async => throw const SocketException('no route'));
      expectFailure(p, GarageProbeStage.catalog, GarageProbeIssue.offline);
    });

    test('شكل رد غير مفهوم يذكر مفاتيحه', () async {
      final p = await run(_golf,
          catalog: (_) async => _json({
                'status': true,
                'data': {'vehicles': []},
              }, 200));
      expectFailure(p, GarageProbeStage.catalog, GarageProbeIssue.badReply);
      expect(p.failure!.detail, contains('vehicles'));
    });
  });

  group('السجلات والمطابقة', () {
    test('كل السجلات مرفوضة، ولكل سجل سببه', () async {
      final noSha = _record(id: 'no-sha')..remove('sha256');
      final elsewhere =
          _record(id: 'elsewhere', url: 'https://other.example.test/a.glb');
      final p =
          await run(_golf, catalog: (_) async => _catalog([noSha, elsewhere]));
      expectFailure(p, GarageProbeStage.records, GarageProbeIssue.allRejected);
      expect(p.records.map((r) => r.id), ['no-sha', 'elsewhere']);
      expect(p.records[0].problem, GarageRecordProblem.sha256);
      expect(p.records[1].host, 'other.example.test');
      expect(p.failure!.detail, contains('sha256 missing'));
    });

    test('سجل مرفوض وآخر مقبول: ملاحظة لا فشل', () async {
      final p = await run(_golf,
          catalog: (_) async => _catalog([
                _record(),
                _record(id: 'bad')..['format'] = 'usdz',
              ]));
      expect(stepOf(p, GarageProbeStage.records).state,
          GarageProbeState.warning);
      expect(p.records.last.problem, GarageRecordProblem.format);
      expect(p.shown, isTrue);
    });

    test('سجل لشركة بكتابة أخرى (VW) لا يطابق، والتفصيل يقارن', () async {
      final p =
          await run(_golf, catalog: (_) async => _catalog([_record(make: 'VW')]));
      expectFailure(p, GarageProbeStage.match, GarageProbeIssue.noMatch);
      expect(p.failure!.detail, contains('covers VW Golf'));
      expect(fileCalls, isEmpty);
    });

    test('البديل العام وحده', () async {
      final p = await run(_golf,
          catalog: (_) async => _catalog([_record(placeholder: true)]));
      expectFailure(
          p, GarageProbeStage.match, GarageProbeIssue.placeholderOnly);
    });

    test('جيل آخر: يُعرض مع ملاحظة «تقريبي»', () async {
      final p = await run(const GarageVehicleQuery(
          make: 'Volkswagen',
          model: 'Golf',
          year: 2021,
          generationId: 'volkswagen/golf/mk8',
          bodyType: VehicleBodyType.hatchback));
      expect(p.failure, isNull);
      final match = stepOf(p, GarageProbeStage.match);
      expect(match.state, GarageProbeState.warning);
      expect(match.issue, GarageProbeIssue.approximate);
      expect(stepOf(p, GarageProbeStage.display).state,
          GarageProbeState.warning);
      expect(p.shown, isTrue);
    });
  });

  group('الملف', () {
    Future<http.StreamedResponse> status(int code) async =>
        http.StreamedResponse(const Stream.empty(), code);

    final cases = <(int, GarageProbeIssue)>[
      (401, GarageProbeIssue.fileUnauthorized),
      (403, GarageProbeIssue.fileForbidden),
      (410, GarageProbeIssue.linkExpired),
      (429, GarageProbeIssue.fileRateLimited),
      (500, GarageProbeIssue.fileStatus),
      (302, GarageProbeIssue.fileStatus),
    ];
    for (final (code, issue) in cases) {
      test('HTTP $code → ${issue.name}', () async {
        final p = await run(_golf, files: (_) => status(code));
        expectFailure(p, GarageProbeStage.download, issue);
        expect(p.failure!.detail, 'HTTP $code');
      });
    }

    test('رابط موقَّع منتهٍ: لا طلب أصلاً', () async {
      final p = await run(_golf,
          catalog: (_) async => _catalog([
                _record(urlExpiresAt: now.subtract(const Duration(minutes: 1)))
              ]));
      expectFailure(p, GarageProbeStage.download, GarageProbeIssue.linkExpired);
      expect(fileCalls, isEmpty);
    });

    test('بصمة مختلفة', () async {
      final other = Uint8List.fromList(_file)..[_file.length - 1] = 7;
      final p = await run(_golf,
          files: (_) async => http.StreamedResponse(Stream.value(other), 200));
      expectFailure(p, GarageProbeStage.download, GarageProbeIssue.fileChecksum);
    });

    test('حجم أصغر من السجل يذكر ما وصل', () async {
      final short = Uint8List.sublistView(_file, 0, _file.length - 4);
      final p = await run(_golf,
          files: (_) async => http.StreamedResponse(Stream.value(short), 200));
      expectFailure(p, GarageProbeStage.download, GarageProbeIssue.fileSize);
      expect(p.failure!.detail, contains('received=${short.length}'));
    });

    test('ليس GLB (البصمة صحيحة)', () async {
      final text = Uint8List.fromList(utf8.encode('<html>not a model</html>'));
      final p = await run(_golf,
          catalog: (_) async => _catalog([_record(bytes: text)]),
          files: (_) async => http.StreamedResponse(Stream.value(text), 200));
      expectFailure(p, GarageProbeStage.download, GarageProbeIssue.fileNotGlb);
    });

    test('انقطاع أثناء التنزيل', () async {
      final p = await run(_golf,
          files: (_) async => http.StreamedResponse(
              Stream<List<int>>.error(const SocketException('reset')), 200));
      expectFailure(p, GarageProbeStage.download, GarageProbeIssue.fileOffline);
    });
  });

  group('العرض', () {
    test('بلا WebGL', () async {
      final p = await run(_golf, with_: _Engine(supported: false));
      expectFailure(
          p, GarageProbeStage.display, GarageProbeIssue.engineUnsupported);
    });

    test('العارض لم يقرأ الملف، ويُنقل سببه', () async {
      final p = await run(_golf, with_: _Engine(readable: false));
      expectFailure(p, GarageProbeStage.display, GarageProbeIssue.engineRejected);
      expect(p.failure!.detail, contains('GLTFLoader'));
    });

    test('العارض لم يرد', () async {
      final p = await run(_golf, with_: _Engine(answers: false));
      expectFailure(p, GarageProbeStage.display, GarageProbeIssue.engineTimeout);
    });
  });

  test('لكل سبب عنوان وشرح وحل بالعربية والإنجليزية', () {
    for (final en in [false, true]) {
      final s = GarageProbeStrings.forLanguage(en: en);
      for (final issue in GarageProbeIssue.values) {
        expect(s.issueTitle(issue), isNotEmpty);
        expect(s.issueExplain(issue).length, greaterThan(20));
        expect(s.issueFix(issue).length, greaterThan(10));
        expect(s.owner(GarageProbeStrings.ownerOf(issue)), isNotEmpty);
      }
      for (final problem in GarageRecordProblem.values) {
        expect(s.recordProblem(problem), isNotEmpty);
      }
    }
  });

  group('الشاشة', () {
    late _App app;

    Future<void> pump(WidgetTester tester, {_Engine? with_}) async {
      tester.view
        ..physicalSize = const Size(400, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AppScope(
        controller: app,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light(AppThemeColors.original),
          home: MyCarsViewerScreen(engineFactory: () => with_ ?? engine),
        ),
      ));
      await tester.pump();
    }

    Future<void> check(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('my-cars-run')));
      await tester.pump();
      for (var i = 0; i < 200 && app.probing(tester); i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pump();
    }

    setUp(() => SharedPreferences.setMockInitialValues({}));
    tearDown(() => app.dispose());

    testWidgets('النجاح: السيارة في العارض، والخطوات كلها ناجحة',
        (tester) async {
      app = _App(library(), _vehicle('Volkswagen', 'Golf'));
      await pump(tester);
      expect(find.byKey(const ValueKey('my-car:golf')), findsOneWidget);
      await check(tester);
      expect(find.byKey(const ValueKey('engine')), findsOneWidget);
      expect(find.byKey(const ValueKey('my-cars-outcome')), findsOneWidget);
      expect(find.text('ظهرت السيارة من الخادم.'), findsOneWidget);
      expect(find.text('فشل'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('الفشل: السبب والشرح والحل ومن يصلحه، والتقرير ينسخ',
        (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      app = _App(
          library(
              catalog: (_) async => _json({
                    'status': false,
                    'messages': [
                      {'code': 'NOT_FOUND'}
                    ]
                  }, 404)),
          _vehicle('Volkswagen', 'Golf'));
      await pump(tester);
      await check(tester);
      expect(find.text('لم تظهر السيارة. السبب في الخطوات أدناه.'),
          findsOneWidget);
      final issue = find.byKey(const ValueKey('my-cars-issue:routeMissing'));
      await tester.scrollUntilVisible(issue, 200,
          scrollable: find.byType(Scrollable).first);
      expect(issue, findsOneWidget);
      expect(find.textContaining('GET /api/garage/models/'), findsWidgets);
      expect(find.textContaining('على فريق الخادم'), findsOneWidget);
      expect(find.byKey(const ValueKey('engine')), findsNothing);
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('my-cars-copy')), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.byKey(const ValueKey('my-cars-copy')));
      await tester.pump();
      expect(copied, contains('[catalog]'));
      expect(copied, contains('routeMissing'));
      expect(copied, contains('HTTP 404'));
      expect(copied, isNot(contains('Bearer')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('بلا سيارة: رسالة، والفحص يشرح السبب', (tester) async {
      app = _App(library(), null);
      await pump(tester);
      expect(find.byKey(const ValueKey('my-cars-empty')), findsOneWidget);
      await check(tester);
      final issue = find.byKey(const ValueKey('my-cars-issue:noVehicle'));
      await tester.scrollUntilVisible(issue, 200,
          scrollable: find.byType(Scrollable).first);
      expect(issue, findsOneWidget);
    });

    testWidgets('320 نقطة ونص مكبّر: بلا تجاوز', (tester) async {
      app = _App(
          library(catalog: (_) async => _catalog([_record(make: 'VW')])),
          _vehicle('Volkswagen', 'Golf'));
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AppScope(
        controller: app,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.dark(AppThemeColors.original),
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.4)),
              child: child!),
          home: MyCarsViewerScreen(engineFactory: () => engine),
        ),
      ));
      await tester.pump();
      await check(tester);
      final issue = find.byKey(const ValueKey('my-cars-issue:noMatch'));
      await tester.scrollUntilVisible(issue, 200,
          scrollable: find.byType(Scrollable).first);
      expect(issue, findsOneWidget);
      expect(find.textContaining('covers VW Golf'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

VehicleDetailsRecord _vehicle(String make, String model) => VehicleDetailsRecord(
      id: model.toLowerCase(),
      name: '$make $model',
      vin: 'WVWZZZ1JZXW000001',
      vinSource: 'manual',
      createdAt: DateTime(2026),
      make: make,
      model: model,
      year: 1999,
    );

class _App extends AppController {
  _App(GarageModelLibrary library, this.current)
      : super(garageLibrary: library, vehicleCatalog: VehicleCatalog());

  final VehicleDetailsRecord? current;

  @override
  VehicleDetailsRecord? get vehicleDetails => current;

  bool probing(WidgetTester tester) =>
      find.text('جارٍ الفحص…').evaluate().isNotEmpty;
}
