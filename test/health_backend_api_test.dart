import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/models/odometer.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const String vehicleId = 'vehicle:veh_42';
const String encodedPrefix =
    'https://api.example.test/api/health/vehicles/vehicle%3Aveh_42';

http.Response jsonResponse(Object? body, int status,
    {Map<String, String> headers = const <String, String>{}}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: <String, String>{
      'content-type': 'application/json; charset=utf-8',
      ...headers,
    },
  );
}

Map<String, dynamic> ok(Object? data) =>
    <String, dynamic>{'status': true, 'data': data};

void main() {
  late List<Duration> sleeps;

  HealthBackendApi api(
    MockClient client, {
    String? token,
    Duration timeout = const Duration(seconds: 5),
    int maxRetries = 2,
  }) {
    return HealthBackendApi(
      client: client,
      baseUrl: 'https://api.example.test/api/',
      bearerToken: token,
      timeout: timeout,
      analysisTimeout: timeout,
      maxRetries: maxRetries,
      sleep: (duration) async => sleeps.add(duration),
    );
  }

  setUp(() => sleeps = <Duration>[]);

  test('يقرأ الغلاف ويرمّز هوية المركبة ويرسل رمز المصادقة', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return jsonResponse(
        ok(<String, dynamic>{
          'overall_score': '72',
          'status': 'attention',
          'confidence': 0.6,
          'insufficient_data': false,
        }),
        200,
      );
    });

    final score = await api(client, token: ' abc ').getHealthScore(vehicleId);

    expect(captured.method, 'GET');
    expect(captured.url.toString(), '$encodedPrefix/health-score');
    expect(captured.headers['Authorization'], 'Bearer abc');
    expect(captured.headers['Accept'], 'application/json');
    expect(captured.headers.containsKey('Idempotency-Key'), isFalse);
    expect(score, isNotNull);
    expect(score!.overallScore, 72);
    expect(score.insufficientData, isFalse);
    expect(score.hasScore, isTrue);
  });

  test('data: null يعيد null بدل درجة مختلقة', () async {
    final client = MockClient((_) async => jsonResponse(ok(null), 200));
    expect(await api(client).getHealthScore(vehicleId), isNull);
  });

  test('404 يتحول إلى endpointUnavailable دون إعادة محاولة', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('Cannot GET /api/health/...', 404);
    });

    await expectLater(
      api(client).getBaseline(vehicleId),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.endpointUnavailable)
          .having((e) => e.statusCode, 'status', 404)
          .having((e) => e.retryable, 'retryable', isFalse)
          .having((e) => e.isEndpointUnavailable, 'flag', isTrue)),
    );
    expect(calls, 1);
    expect(sleeps, isEmpty);
  });

  test('405 و501 أيضاً endpointUnavailable', () async {
    for (final status in <int>[405, 501]) {
      final client = MockClient((_) async => jsonResponse(
          <String, dynamic>{'status': false, 'messages': <Object>[]}, status));
      await expectLater(
        api(client).getMaintenancePlan(vehicleId),
        throwsA(isA<HealthApiException>().having(
            (e) => e.kind, 'kind', HealthApiErrorKind.endpointUnavailable)),
      );
    }
    expect(sleeps, isEmpty);
  });

  test('يعيد المحاولة بعد 503 ثم ينجح مع مفتاح التكرار نفسه', () async {
    final keys = <String?>[];
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      keys.add(request.headers['Idempotency-Key']);
      if (calls == 1) {
        return jsonResponse(<String, dynamic>{
          'status': false,
          'messages': <Object>[
            <String, dynamic>{'message': 'unavailable'}
          ],
        }, 503);
      }
      return jsonResponse(ok(<String, dynamic>{'tripId': 'trip-1'}), 201);
    });

    final result = await api(client).submitTrip(vehicleId, <String, dynamic>{
      'trip_id': 'trip-1',
      'vehicle_id': vehicleId,
    });

    expect(result, <String, dynamic>{'tripId': 'trip-1'});
    expect(calls, 2);
    expect(keys, <String?>['trip-1', 'trip-1']);
    expect(sleeps, <Duration>[const Duration(seconds: 1)]);
  });

  test('يستنفد المحاولات بتأخير أُسّي ثم يرمي خطأ server', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('oops', 502);
    });

    await expectLater(
      api(client).listTrips(vehicleId),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.server)
          .having((e) => e.retryable, 'retryable', isTrue)),
    );
    expect(calls, 3);
    expect(sleeps,
        <Duration>[const Duration(seconds: 1), const Duration(seconds: 2)]);
  });

  test('لا يعيد المحاولة عند 400 ويعرض رسالة الخادم', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return jsonResponse(<String, dynamic>{
        'status': false,
        'messages': <Object>[
          <String, dynamic>{
            'message': 'duration_s must be >= 0',
            'code': 'INVALID_FIELD'
          }
        ],
      }, 400);
    });

    await expectLater(
      api(client).submitTrip(
          vehicleId, <String, dynamic>{'trip_id': 'trip-2'}),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.validation)
          .having((e) => e.message, 'message', 'duration_s must be >= 0')
          .having((e) => e.code, 'code', 'INVALID_FIELD')),
    );
    expect(calls, 1);
    expect(sleeps, isEmpty);
  });

  test('POST بلا مفتاح تكرار لا يُعاد عند 503', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('busy', 503);
    });

    await expectLater(
      api(client).submitLiveRecording(
          vehicleId, <String, dynamic>{'samples': <Object>[]}),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.server)),
    );
    expect(calls, 1);
    expect(sleeps, isEmpty);
  });

  test('429 يحترم Retry-After ضمن الحد الأقصى', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      if (calls == 1) {
        return jsonResponse(<String, dynamic>{'status': false}, 429,
            headers: const <String, String>{'retry-after': '5'});
      }
      if (calls == 2) {
        return jsonResponse(<String, dynamic>{'status': false}, 429,
            headers: const <String, String>{'retry-after': '600'});
      }
      return jsonResponse(ok(<Object>[]), 200);
    });

    final list = await api(client).getNotifications(vehicleId);
    expect(list, isEmpty);
    expect(sleeps, <Duration>[
      const Duration(seconds: 5),
      HealthBackendApi.maxRetryAfter,
    ]);
  });

  test('مفتاح التكرار لخط الأساس = collectionId، وغائب في PUT الخطة',
      () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return jsonResponse(ok(<String, dynamic>{'accepted': true}), 200);
    });
    final client2 = api(client);

    await client2.submitBaselineCollection(vehicleId, <String, dynamic>{
      'schemaVersion': 1,
      'collectionId': 'col-7',
      'vehicleId': vehicleId,
      'aggregates': <Object>[],
    });
    await client2.putMaintenancePlan(vehicleId, <String, dynamic>{
      'schema': 'maintenance_plan.v1',
      'vehicleId': vehicleId,
      'items': <Object>[],
    });

    expect(requests[0].method, 'POST');
    expect(requests[0].url.toString(), '$encodedPrefix/baseline/collections');
    expect(requests[0].headers['Idempotency-Key'], 'col-7');
    expect(requests[0].headers['Content-Type'],
        'application/json; charset=utf-8');
    expect(jsonDecode(requests[0].body)['collectionId'], 'col-7');
    expect(requests[1].method, 'PUT');
    expect(requests[1].url.toString(), '$encodedPrefix/maintenance-plan');
    expect(requests[1].headers.containsKey('Idempotency-Key'), isFalse);
  });

  test('خط الأساس بلا collectionId أو بمركبة مختلفة يُرفض محلياً', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return jsonResponse(ok(null), 200);
    });
    await expectLater(
      api(client).submitBaselineCollection(
          vehicleId, <String, dynamic>{'vehicleId': vehicleId}),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.validation)),
    );
    await expectLater(
      api(client).submitBaselineCollection(vehicleId,
          <String, dynamic>{'collectionId': 'c', 'vehicleId': 'vehicle:x'}),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.validation)),
    );
    expect(calls, 0);
  });

  test('هوية غير مسجلة على الخادم تُرفض دون طلب شبكة', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return jsonResponse(ok(null), 200);
    });
    await expectLater(
      api(client).getHealthScore('vin:1HGCM82633A004352'),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.validation)),
    );
    expect(calls, 0);
  });

  test('الطلبات المتطابقة الجارية تتشارك طلب HTTP واحداً', () async {
    var calls = 0;
    final gate = Completer<void>();
    final client = MockClient((_) async {
      calls++;
      await gate.future;
      return jsonResponse(
          ok(<String, dynamic>{'overallScore': 80, 'status': 'good'}), 200);
    });
    final shared = api(client);

    final first = shared.getHealthScore(vehicleId);
    final second = shared.getHealthScore(vehicleId);
    final other = shared.getHealthScoreHistory(vehicleId);
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    final results = await Future.wait(<Future<Object?>>[first, second]);
    await other.catchError((_) => const <HealthScorePoint>[]);

    expect(calls, 2); // score مرة واحدة + history
    expect((results[0] as RemoteHealthScore).overallScore, 80);
    expect(identical(results[0], results[1]), isFalse);
    expect((results[1] as RemoteHealthScore).overallScore, 80);

    // بعد الاكتمال يُرسل طلب جديد فعلاً.
    await shared.getHealthScore(vehicleId);
    expect(calls, 3);
  });

  test('POST بمفتاح التكرار نفسه أثناء التنفيذ يتشارك Future واحداً',
      () async {
    var calls = 0;
    final gate = Completer<void>();
    final client = MockClient((_) async {
      calls++;
      await gate.future;
      return jsonResponse(
          ok(<String, dynamic>{'analysisId': 'an-1', 'status': 'pending'}),
          202);
    });
    final shared = api(client);
    final payload = <String, dynamic>{'requestId': 'req-1', 'sessions': []};

    final a = shared.submitMultiSessionAnalysis(
        vehicleId: vehicleId, payload: payload, requestId: 'req-1');
    final b = shared.submitMultiSessionAnalysis(
        vehicleId: vehicleId, payload: payload, requestId: 'req-1');
    gate.complete();
    final results = await Future.wait(<Future<MultiSessionAnalysisResult>>[a, b]);

    expect(calls, 1);
    expect(results.every((r) => r.analysisId == 'an-1' && r.isPending), isTrue);
  });

  test('المهلة تتحول إلى timeout وتُعاد لطلبات GET', () async {
    var calls = 0;
    final client = MockClient((_) {
      calls++;
      return Completer<http.Response>().future; // لا يكتمل أبداً.
    });

    await expectLater(
      api(client, timeout: const Duration(milliseconds: 20), maxRetries: 1)
          .getMaintenancePlan(vehicleId),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.timeout)
          .having((e) => e.retryable, 'retryable', isTrue)),
    );
    expect(calls, 2);
    expect(sleeps, <Duration>[const Duration(seconds: 1)]);
  });

  test('خطأ الشبكة يتحول إلى network', () async {
    final client = MockClient((request) async {
      throw http.ClientException('Connection refused', request.url);
    });
    await expectLater(
      api(client, maxRetries: 0).getBaseline(vehicleId),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.network)),
    );
  });

  test('2xx بلا status=true أو بلا data يُرفض كاستجابة غير صالحة', () async {
    final noEnvelope =
        MockClient((_) async => jsonResponse(<String, dynamic>{'x': 1}, 200));
    await expectLater(
      api(noEnvelope).getBaseline(vehicleId),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.invalidResponse)),
    );

    final noData = MockClient(
        (_) async => jsonResponse(<String, dynamic>{'status': true}, 200));
    await expectLater(
      api(noData).getBaseline(vehicleId),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.invalidResponse)),
    );

    final rejected = MockClient((_) async => jsonResponse(<String, dynamic>{
          'status': false,
          'messages': <Object>[
            <String, dynamic>{'message': 'rejected'}
          ],
        }, 200));
    await expectLater(
      api(rejected).getBaseline(vehicleId),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.validation)
          .having((e) => e.message, 'message', 'rejected')),
    );
  });

  test('401 و403 تتحول إلى unauthorized', () async {
    for (final status in <int>[401, 403]) {
      final client = MockClient(
          (_) async => jsonResponse(<String, dynamic>{'status': false}, status));
      await expectLater(
        api(client).getBaseline(vehicleId),
        throwsA(isA<HealthApiException>()
            .having((e) => e.kind, 'kind', HealthApiErrorKind.unauthorized)),
      );
    }
  });

  test('يفك القوائم من results مع totalCount أو كمصفوفة عارية', () async {
    late Uri url;
    final client = MockClient((request) async {
      url = request.url;
      return jsonResponse(
        ok(<String, dynamic>{
          'results': <Object>[
            <String, dynamic>{'trip_id': 't1'},
            'junk',
            <String, dynamic>{'trip_id': 't2'},
          ],
          'totalCount': 5,
        }),
        200,
      );
    });

    final page = await api(client).listTrips(vehicleId, limit: 2, offset: 2);
    expect(url.path, '/api/health/vehicles/vehicle%3Aveh_42/trips');
    expect(url.queryParameters, <String, String>{'limit': '2', 'offset': '2'});
    expect(page.items.map((e) => e['trip_id']), <String>['t1', 't2']);
    expect(page.totalCount, 5);
    expect(page.hasMore, isTrue);

    final bare = MockClient((_) async => jsonResponse(
        ok(<Object>[
          <String, dynamic>{'type': 'healthScoreDropped', 'id': 'n1'}
        ]),
        200));
    final notifications = await api(bare)
        .getNotifications(vehicleId, since: DateTime.utc(2026, 11, 1));
    expect(notifications.single['id'], 'n1');
  });

  test('قائمة غير صالحة ترمي invalidResponse', () async {
    final client = MockClient(
        (_) async => jsonResponse(ok(<String, dynamic>{'foo': 1}), 200));
    await expectLater(
      api(client).listAnalyses(vehicleId),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.invalidResponse)),
    );
  });

  test('سجل الدرجة يتجاهل النقاط الناقصة ويرتبها زمنياً', () async {
    final client = MockClient((_) async => jsonResponse(
        ok(<Object>[
          <String, dynamic>{'at': '2026-11-20T00:00:00Z', 'score': 70},
          <String, dynamic>{'at': '2026-11-10T00:00:00Z', 'score': '75'},
          <String, dynamic>{'at': '2026-11-15T00:00:00Z'},
        ]),
        200));
    final history = await api(client).getHealthScoreHistory(vehicleId);
    expect(history.map((p) => p.score), <double>[75, 70]);
  });

  test('تعليم الإشعار مقروءاً يرسل PATCH {read:true} ويقبل 204', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response('', 204);
    });
    await api(client).markNotificationRead(vehicleId, 'n/1');
    expect(captured.method, 'PATCH');
    expect(captured.url.toString(), '$encodedPrefix/notifications/n%2F1');
    expect(jsonDecode(captured.body), <String, dynamic>{'read': true});
  });

  test('بيانات التقرير ترسل scanIds مفصولة بفاصلة', () async {
    late Uri url;
    final client = MockClient((request) async {
      url = request.url;
      return jsonResponse(ok(<String, dynamic>{'scans': <Object>[]}), 200);
    });
    await api(client)
        .getReportData(vehicleId, scanIds: <String>['a', ' b ', 'a', '']);
    expect(url.queryParameters['scanIds'], 'a,b');
  });

  test('العداد يرسل toJson بمفتاح تكرار ثابت', () async {
    final keys = <String?>[];
    late Map<String, dynamic> body;
    final client = MockClient((request) async {
      keys.add(request.headers['Idempotency-Key']);
      body = jsonDecode(request.body) as Map<String, dynamic>;
      return jsonResponse(ok(null), 201);
    });
    final reading = OdometerReading(
      km: 120500,
      source: OdometerSource.manual,
      recordedAt: DateTime.utc(2026, 11, 30, 8),
    );
    final shared = api(client);
    await shared.submitOdometer(vehicleId, reading);
    await shared.submitOdometer(vehicleId, reading);
    expect(body['km'], 120500);
    expect(body['source'], 'manual');
    expect(keys.toSet().length, 1);
    expect(keys.first,
        HealthBackendApi.odometerIdempotencyKey(vehicleId, reading));
  });

  test('التحليل متعدد الجلسات: requestId في الحمولة يجب أن يطابق المفتاح',
      () async {
    final client = MockClient((_) async => jsonResponse(ok(null), 200));
    await expectLater(
      api(client).submitMultiSessionAnalysis(
        vehicleId: vehicleId,
        payload: <String, dynamic>{'requestId': 'other'},
        requestId: 'req-1',
      ),
      throwsA(isA<HealthApiException>()
          .having((e) => e.kind, 'kind', HealthApiErrorKind.validation)),
    );
  });

  test('نتيجة تحليل مكتملة تُقرأ من الاستجابة', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return jsonResponse(
        ok(<String, dynamic>{
          'analysisId': 'an-9',
          'status': 'completed',
          'summary': 'ملخص',
          'overallConfidence': 0.7,
          'rootCauses': <Object>[
            <String, dynamic>{'cause': 'تسريب هواء', 'likelihood': 'likely'}
          ],
        }),
        200,
      );
    });
    final result = await api(client).submitMultiSessionAnalysis(
      vehicleId: vehicleId,
      payload: <String, dynamic>{'vehicleId': vehicleId, 'sessions': []},
      requestId: 'req-9',
    );
    expect(captured.url.toString(), '$encodedPrefix/analysis/multi-session');
    expect(captured.headers['Idempotency-Key'], 'req-9');
    expect(jsonDecode(captured.body)['requestId'], 'req-9');
    expect(result.isCompleted, isTrue);
    expect(result.isPartial, isTrue); // أقسام ناقصة.
    expect(result.rootCauses.single.likelihood, CauseLikelihood.likely);
  });
}
