// عقد واجهة المساعد الذكي في HealthBackendApi مقابل خادم محاكى (MockClient).
// كل الردود هنا مُحاكاة للاختبار فقط — ليست دليلاً على أن الخادم الحقيقي يعمل.
import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _base = 'https://api.example.test/api';
const _vehicle = 'vehicle:veh-1';
const _prefix = '/api/health/vehicles/vehicle%3Aveh-1/assistant';

http.Response _ok(Object? data, {int status = 200}) => http.Response.bytes(
      utf8.encode(jsonEncode({'status': true, 'data': data})),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

http.Response _error(int status, String code, String message,
        {Map<String, String> headers = const {}}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode({
        'status': false,
        'messages': [
          {'code': code, 'message': message}
        ]
      })),
      status,
      headers: {'content-type': 'application/json; charset=utf-8', ...headers},
    );

Map<String, dynamic> _message({
  String id = 'm-2',
  String role = 'assistant',
  String vehicleId = _vehicle,
  String conversationId = 'c-1',
  String status = 'completed',
  String content = 'إجابة **مبنية** على سجل P0300.',
  Map<String, dynamic> extra = const {},
}) =>
    {
      'id': id,
      'role': role,
      'vehicleId': vehicleId,
      'conversationId': conversationId,
      'status': status,
      'content': content,
      'createdAt': '2026-12-03T10:00:00Z',
      ...extra,
    };

Map<String, dynamic> _conversation(
        {String id = 'c-1',
        String vehicleId = _vehicle,
        String title = 'استهلاك الوقود'}) =>
    {
      'id': id,
      'vehicleId': vehicleId,
      'title': title,
      'createdAt': '2026-12-03T09:00:00Z',
      'updatedAt': '2026-12-03T10:00:00Z',
      'lastMessagePreview': 'لماذا زاد الاستهلاك؟',
      'messageCount': 2,
    };

AssistantMessageRequest _request({
  List<AssistantAttachment> attachments = const [],
  String requestId = 'req-1',
}) =>
    AssistantMessageRequest(
      vehicleId: _vehicle,
      conversationId: 'c-1',
      requestId: requestId,
      message: 'لماذا زاد استهلاك الوقود؟',
      language: 'ar',
      source: 'vehicle_dashboard',
      attachments: attachments,
    );

HealthBackendApi _api(http.Client client, {String? token}) => HealthBackendApi(
      client: client,
      baseUrl: _base,
      bearerToken: token,
      sleep: (_) async {},
    );

http.StreamedResponse _sse(List<String> chunks, {int status = 200}) =>
    http.StreamedResponse(
      Stream<List<int>>.fromIterable(chunks.map(utf8.encode)),
      status,
      headers: {'content-type': 'text/event-stream; charset=utf-8'},
    );

String _event(String name, Object data) =>
    'event: $name\ndata: ${jsonEncode(data)}\n\n';

void main() {
  group('conversations', () {
    test('create: vehicle-scoped path, idempotency key, body', () async {
      late http.Request seen;
      final api = _api(MockClient((request) async {
        seen = request;
        return _ok(_conversation(), status: 201);
      }), token: 'tkn');
      final conversation = await api.createAssistantConversation(
        vehicleId: _vehicle,
        requestId: 'conv-req-1',
        language: 'ar',
        title: '  استهلاك الوقود\u0007 ',
        source: 'dtc_details',
      );
      expect(seen.method, 'POST');
      expect(seen.url.path, '$_prefix/conversations');
      expect(seen.headers['Idempotency-Key'], 'conv-req-1');
      expect(seen.headers['Authorization'], 'Bearer tkn');
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(body['vehicleId'], _vehicle);
      expect(body['title'], 'استهلاك الوقود'); // محارف التحكم محذوفة
      expect(body['language'], 'ar');
      expect(body['source'], 'dtc_details');
      expect(conversation.id, 'c-1');
      expect(conversation.messageCount, 2);
    });

    test('list: paging + search query; another vehicle in the list is rejected',
        () async {
      final api = _api(MockClient((request) async {
        expect(request.url.queryParameters['limit'], '20');
        expect(request.url.queryParameters['offset'], '0');
        expect(request.url.queryParameters['q'], 'وقود');
        return _ok({
          'results': [
            _conversation(),
            _conversation(id: 'c-9', vehicleId: 'vehicle:other'),
          ],
          'totalCount': 2,
        });
      }));
      expect(
        () => api.listAssistantConversations(_vehicle, query: 'وقود'),
        throwsA(isA<HealthApiException>()
            .having((e) => e.code, 'code', 'CONTEXT_MISMATCH')
            .having((e) => e.kind, 'kind', HealthApiErrorKind.invalidResponse)),
      );
    });

    test('rename (PATCH), delete (DELETE), get with NOT_FOUND', () async {
      final calls = <String>[];
      final api = _api(MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        if (request.method == 'PATCH') {
          expect(jsonDecode(request.body), {'title': 'عنوان جديد'});
          return _ok(_conversation(title: 'عنوان جديد'));
        }
        if (request.method == 'DELETE') return _ok(null);
        return _error(404, 'NOT_FOUND', 'المحادثة غير موجودة');
      }));
      final renamed =
          await api.renameAssistantConversation(_vehicle, 'c-1', 'عنوان جديد');
      expect(renamed.title, 'عنوان جديد');
      await api.deleteAssistantConversation(_vehicle, 'c-1');
      await expectLater(
        api.getAssistantConversation(_vehicle, 'missing'),
        throwsA(isA<HealthApiException>()
            .having((e) => e.isResourceNotFound, 'notFound', true)),
      );
      expect(calls, [
        'PATCH $_prefix/conversations/c-1',
        'DELETE $_prefix/conversations/c-1',
        'GET $_prefix/conversations/missing',
      ]);
    });

    test('unregistered identities and plain HTTP are refused locally',
        () async {
      final api = _api(MockClient((_) async => fail('no request expected')));
      expect(() => api.listAssistantConversations('vin:1HGCM82633A004352'),
          throwsA(isA<HealthApiException>()));
      final insecure = HealthBackendApi(
          client: MockClient((_) async => fail('no request expected')),
          baseUrl: 'http://api.example.test/api');
      expect(
        () => insecure.listAssistantConversations(_vehicle),
        throwsA(isA<HealthApiException>()
            .having((e) => e.code, 'code', 'HTTPS_REQUIRED')),
      );
    });
  });

  group('messages', () {
    test(
        'request body carries ids, local summaries with sync status, live data',
        () async {
      late Map<String, dynamic> body;
      final api = _api(MockClient((request) async {
        expect(request.url.path, '$_prefix/conversations/c-1/messages');
        expect(request.headers['Idempotency-Key'], 'req-1');
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return _ok({
          'requestId': 'req-1',
          'status': 'completed',
          'userMessage': _message(id: 'm-1', role: 'user', content: 'سؤال'),
          'assistantMessage': _message(),
        });
      }));
      final snapshot = AssistantLiveSnapshot(
        mode: AssistantLiveSnapshotMode.instant,
        capturedAt: DateTime.utc(2026, 12, 3, 10),
        operatingCondition: 'idle',
        readings: [
          AssistantLiveReading(
            parameter: 'rpm',
            label: 'دورات المحرك',
            value: 850,
            unit: 'rpm',
            unitLabel: 'RPM',
            source: 'obd',
            sampledAt: DateTime.utc(2026, 12, 3, 9, 59, 58),
          ),
        ],
      );
      final exchange = await api.sendAssistantMessage(_request(attachments: [
        const AssistantAttachment(
          type: AssistantAttachmentType.diagnosticSession,
          id: 'scan-1',
          vehicleId: _vehicle,
          label: 'جلسة',
          syncStatus: AssistantSyncStatus.synced,
        ),
        AssistantAttachment(
          type: AssistantAttachmentType.maintenanceRecord,
          id: 'mr-1',
          vehicleId: _vehicle,
          label: 'تغيير زيت',
          collectedAt: DateTime.utc(2026, 11, 1),
          syncStatus: AssistantSyncStatus.localOnly,
          inline: const {'title': 'تغيير زيت'},
        ),
        const AssistantAttachment(
          type: AssistantAttachmentType.dtc,
          id: 'P0300',
          vehicleId: _vehicle,
          label: 'P0300',
          sessionId: 'scan-1',
          inline: {'code': 'P0300', 'state': 'confirmed'},
        ),
        AssistantAttachment(
          type: AssistantAttachmentType.liveSnapshot,
          id: 'live-1',
          vehicleId: _vehicle,
          label: 'لقطة',
          snapshot: snapshot,
        ),
      ]));
      expect(exchange.assistantMessage!.id, 'm-2');
      expect(body['vehicleId'], _vehicle);
      expect(body['conversationId'], 'c-1');
      expect(body['requestId'], 'req-1');
      expect(body['language'], 'ar');
      final context = body['context'] as Map<String, dynamic>;
      expect(context['source'], 'vehicle_dashboard');
      expect(context['diagnosticSessionIds'], ['scan-1']);
      expect(context['maintenanceRecordIds'], ['mr-1']);
      expect(context['faultReferences'], [
        {'code': 'P0300', 'sessionId': 'scan-1', 'state': 'confirmed'}
      ]);
      // السجل المتزامن يُرسل بالمعرّف فقط؛ المحلي بملخص + المصدر + الحالة.
      final local = context['localRecords'] as List;
      expect(
          local.map((e) => (e as Map)['id']), containsAll(['mr-1', 'P0300']));
      final record = local.firstWhere((e) => (e as Map)['id'] == 'mr-1') as Map;
      expect(record['syncStatus'], 'local_only');
      expect(record['source'], 'app');
      expect(record['collectedAt'], '2026-11-01T00:00:00.000Z');
      expect(local.any((e) => (e as Map)['id'] == 'scan-1'), isFalse);
      final live = body['liveData'] as Map<String, dynamic>;
      expect(live['available'], isTrue);
      expect(live['operatingCondition'], 'idle');
      expect((live['readings'] as List).single,
          containsPair('sampledAt', '2026-12-03T09:59:58.000Z'));
    });

    test('a request can never carry another vehicle attachment', () {
      expect(
        () => _request(attachments: const [
          AssistantAttachment(
            type: AssistantAttachmentType.dtc,
            id: 'P0171',
            vehicleId: 'vehicle:other',
            label: 'P0171',
          ),
        ]),
        throwsArgumentError,
      );
      expect(
        () => AssistantMessageRequest(
          vehicleId: _vehicle,
          conversationId: 'c-1',
          requestId: 'r',
          message: 'x' * 4001,
          language: 'ar',
        ),
        throwsArgumentError,
      );
    });

    test('202 pending exchange and request status polling contract', () async {
      final api = _api(MockClient((request) async {
        if (request.method == 'POST') {
          return _ok({'requestId': 'req-1', 'status': 'processing'},
              status: 202);
        }
        expect(request.url.path, '$_prefix/requests/req-1');
        return _ok({
          'requestId': 'req-1',
          'status': 'completed',
          'stage': 'generating',
          'assistantMessage': _message(),
        });
      }));
      final exchange = await api.sendAssistantMessage(_request());
      expect(exchange.status, AssistantMessageStatus.pending);
      expect(exchange.assistantMessage, isNull);
      final status = await api.getAssistantRequest(_vehicle, 'req-1');
      expect(status.finished, isTrue);
      expect(status.message!.id, 'm-2');
    });

    test('a reply for another vehicle or conversation is rejected', () async {
      final api = _api(MockClient((request) async => _ok({
            'requestId': 'req-1',
            'status': 'completed',
            'assistantMessage': _message(vehicleId: 'vehicle:other'),
          })));
      await expectLater(
        api.sendAssistantMessage(_request()),
        throwsA(isA<HealthApiException>()
            .having((e) => e.code, 'code', 'CONTEXT_MISMATCH')),
      );
    });

    test('429 with Retry-After is retried (idempotent POST), 401 is not',
        () async {
      var calls = 0;
      final waits = <Duration>[];
      final api = HealthBackendApi(
        client: MockClient((request) async {
          calls++;
          if (calls == 1) {
            return _error(429, 'RATE_LIMITED', 'حد الطلبات',
                headers: {'retry-after': '3'});
          }
          return _ok({
            'requestId': 'req-1',
            'status': 'completed',
            'assistantMessage': _message(),
          });
        }),
        baseUrl: _base,
        sleep: (d) async => waits.add(d),
      );
      final exchange = await api.sendAssistantMessage(_request());
      expect(exchange.assistantMessage, isNotNull);
      expect(calls, 2);
      expect(waits, [const Duration(seconds: 3)]);

      var unauthorizedCalls = 0;
      final denied = _api(MockClient((request) async {
        unauthorizedCalls++;
        return _error(403, 'FORBIDDEN', 'لا تملك هذه المركبة');
      }));
      await expectLater(
        denied.sendAssistantMessage(_request()),
        throwsA(isA<HealthApiException>()
            .having((e) => e.kind, 'kind', HealthApiErrorKind.unauthorized)),
      );
      expect(unauthorizedCalls, 1);
    });

    test('an endpoint that is not deployed is reported as unavailable',
        () async {
      final api = _api(MockClient((_) async => http.Response('', 404)));
      await expectLater(
        api.getAssistantSuggestions(_vehicle, language: 'ar'),
        throwsA(isA<HealthApiException>()
            .having((e) => e.isEndpointUnavailable, 'unavailable', true)),
      );
    });

    test('feedback, suggestions, cancel', () async {
      final bodies = <String, Map<String, dynamic>>{};
      final api = _api(MockClient((request) async {
        if (request.body.isNotEmpty) {
          bodies[request.url.path] =
              jsonDecode(request.body) as Map<String, dynamic>;
        }
        if (request.url.path.endsWith('/feedback')) {
          expect(request.headers['Idempotency-Key'], startsWith('fb-'));
          return _ok(null);
        }
        if (request.url.path.endsWith('/suggestions')) {
          expect(request.url.queryParameters['language'], 'en');
          return _ok({
            'suggestions': [
              'Why is the check engine light on?',
              {
                'text': 'What could cause P0300?',
                'category': 'diagnostic',
                'reason': 'Active fault'
              },
              {'nope': 1},
            ]
          });
        }
        return _ok({'requestId': 'req-1', 'status': 'cancelled'});
      }));
      await api.submitAssistantFeedback(
        vehicleId: _vehicle,
        conversationId: 'c-1',
        messageId: 'm-2',
        type: AssistantFeedbackType.incorrect,
        comment: ' الكود لا يخص مركبتي ',
      );
      expect(bodies['$_prefix/messages/m-2/feedback'], {
        'vehicleId': _vehicle,
        'conversationId': 'c-1',
        'messageId': 'm-2',
        'feedbackType': 'incorrect_information',
        'comment': 'الكود لا يخص مركبتي',
      });
      final suggestions =
          await api.getAssistantSuggestions(_vehicle, language: 'en');
      expect(suggestions.map((s) => s.text), [
        'Why is the check engine light on?',
        'What could cause P0300?',
      ]);
      expect(suggestions[1].category, 'diagnostic');
      final cancelled = await api.cancelAssistantRequest(_vehicle, 'req-1');
      expect(cancelled!.status, AssistantMessageStatus.cancelled);
    });
  });

  group('streaming (SSE)', () {
    test('events arrive in order; heartbeats and multi-line data handled',
        () async {
      late http.BaseRequest seen;
      final api = _api(MockClient.streaming((request, body) async {
        seen = request;
        await body.drain<void>();
        return _sse([
          ': ping\n\n',
          _event('ack', {
            'requestId': 'req-1',
            'conversationId': 'c-1',
            'userMessageId': 'm-1',
            'assistantMessageId': 'm-2',
          }),
          _event(
              'status', {'requestId': 'req-1', 'stage': 'retrieving_context'}),
          'event: delta\ndata: {"seq":1,\ndata: "text":"السبب "}\n\n',
          _event('delta', {'seq': 2, 'text': 'المحتمل'}),
          _event('message', {'requestId': 'req-1', 'message': _message()}),
          _event('done', {'requestId': 'req-1'}),
        ]);
      }));
      final events = await api.streamAssistantMessage(_request()).toList();
      expect(seen.url.path, '$_prefix/conversations/c-1/messages/stream');
      expect(seen.headers['Accept'], 'text/event-stream');
      expect(seen.headers['Idempotency-Key'], 'req-1');
      expect(events.map((e) => e.type), [
        AssistantStreamEventType.ack,
        AssistantStreamEventType.status,
        AssistantStreamEventType.delta,
        AssistantStreamEventType.delta,
        AssistantStreamEventType.message,
        AssistantStreamEventType.done,
      ]);
      expect(events[2].text, 'السبب ');
      expect(events[3].seq, 2);
      expect(events[4].message!.content, contains('P0300'));
    });

    test('a stream that ends without done is reported as incomplete', () async {
      final api = _api(MockClient.streaming((request, body) async {
        await body.drain<void>();
        return _sse([
          _event('ack', {'requestId': 'req-1'}),
          _event('delta', {'seq': 1, 'text': 'جزء'}),
        ]);
      }));
      final events = <AssistantStreamEvent>[];
      Object? error;
      final done = Completer<void>();
      api.streamAssistantMessage(_request()).listen(
            events.add,
            onError: (Object e) => error = e,
            onDone: done.complete,
          );
      await done.future;
      expect(events.length, 2);
      expect(
          error,
          isA<HealthApiException>()
              .having((e) => e.code, 'code', 'STREAM_INCOMPLETE')
              .having((e) => e.retryable, 'retryable', true));
    });

    test('a JSON reply on the stream endpoint becomes equivalent events',
        () async {
      final api = _api(MockClient((request) async => _ok({
            'requestId': 'req-1',
            'status': 'completed',
            'userMessage': _message(id: 'm-1', role: 'user', content: 'سؤال'),
            'assistantMessage': _message(),
          })));
      final events = await api.streamAssistantMessage(_request()).toList();
      expect(events.map((e) => e.type), [
        AssistantStreamEventType.ack,
        AssistantStreamEventType.message,
        AssistantStreamEventType.done,
      ]);
      expect(events.first.userMessageId, 'm-1');
    });

    test('404 on the stream endpoint is endpointUnavailable', () async {
      final api = _api(MockClient((request) async => http.Response('', 404)));
      await expectLater(
        api.streamAssistantMessage(_request()).toList(),
        throwsA(isA<HealthApiException>()
            .having((e) => e.isEndpointUnavailable, 'unavailable', true)),
      );
    });

    test('events of another request are ignored; foreign vehicle aborts',
        () async {
      final api = _api(MockClient.streaming((request, body) async {
        await body.drain<void>();
        return _sse([
          _event('delta', {'requestId': 'req-OTHER', 'seq': 1, 'text': 'x'}),
          _event('message', {
            'requestId': 'req-1',
            'message': _message(vehicleId: 'vehicle:other'),
          }),
        ]);
      }));
      await expectLater(
        api.streamAssistantMessage(_request()).toList(),
        throwsA(isA<HealthApiException>()
            .having((e) => e.code, 'code', 'CONTEXT_MISMATCH')),
      );
    });

    test('cancelling the subscription cancels the HTTP body stream', () async {
      var cancelled = false;
      final source =
          StreamController<List<int>>(onCancel: () => cancelled = true);
      final api = _api(MockClient.streaming((request, body) async {
        await body.drain<void>();
        return http.StreamedResponse(source.stream, 200,
            headers: {'content-type': 'text/event-stream'});
      }));
      final events = <AssistantStreamEvent>[];
      final sub = api.streamAssistantMessage(_request()).listen(events.add);
      await pumpEventQueue();
      source.add(utf8.encode(_event('ack', {'requestId': 'req-1'})));
      await pumpEventQueue();
      expect(events.single.type, AssistantStreamEventType.ack);
      await sub.cancel();
      await pumpEventQueue();
      expect(cancelled, isTrue);
    });

    test('idle stream times out', () async {
      final api = HealthBackendApi(
        client: MockClient.streaming((request, body) async {
          await body.drain<void>();
          final controller = StreamController<List<int>>();
          controller.add(utf8.encode(_event('ack', {'requestId': 'req-1'})));
          return http.StreamedResponse(controller.stream, 200,
              headers: {'content-type': 'text/event-stream'});
        }),
        baseUrl: _base,
        assistantIdleTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        api.streamAssistantMessage(_request()).toList(),
        throwsA(isA<HealthApiException>()
            .having((e) => e.code, 'code', 'STREAM_IDLE_TIMEOUT')),
      );
    });

    test('regenerate stream uses the message path', () async {
      late http.BaseRequest seen;
      final api = _api(MockClient.streaming((request, body) async {
        seen = request;
        final sent = jsonDecode(utf8.decode(await body.toBytes())) as Map;
        expect(sent['conversationId'], 'c-1');
        return _sse([
          _event('message',
              {'requestId': 'regen-1', 'message': _message(id: 'm-3')}),
          _event('done', {'requestId': 'regen-1'}),
        ]);
      }));
      final events = await api
          .streamRegenerateAssistantMessage(
              vehicleId: _vehicle,
              conversationId: 'c-1',
              messageId: 'm-2',
              requestId: 'regen-1',
              language: 'ar')
          .toList();
      expect(seen.url.path, '$_prefix/messages/m-2/regenerate/stream');
      expect(events.first.message!.id, 'm-3');
    });
  });
}
