// متحكم المساعد الذكي مقابل خادم محاكى (MockClient). الردود هنا للاختبار
// فقط ومُعلَّمة كمحاكاة — لا تثبت أن الخادم الحقيقي يعمل.
import 'dart:async';
import 'dart:convert';

import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/vehicle_assistant_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _base = 'https://api.example.test/api';
const _v1 = 'vehicle:veh-1';
const _v2 = 'vehicle:veh-2';

typedef _Handler = FutureOr<http.StreamedResponse> Function(
    http.BaseRequest request, String body);

/// خادم محاكى: يسجّل كل طلب ويجيب حسب [handler].
class _Server {
  _Server(this.handler);
  _Handler handler;
  final requests = <http.BaseRequest>[];
  final bodies = <String>[];

  http.Client get client => MockClient.streaming((request, stream) async {
        final body = utf8.decode(await stream.toBytes());
        requests.add(request);
        bodies.add(body);
        return handler(request, body);
      });

  List<String> get calls =>
      [for (final r in requests) '${r.method} ${_short(r.url.path)}'];

  static String _short(String path) => path
      .replaceFirst('/api/health/vehicles/vehicle%3Aveh-1/assistant', '')
      .replaceFirst('/api/health/vehicles/vehicle%3Aveh-2/assistant', '~v2');
}

http.StreamedResponse _json(Object? data, {int status = 200}) =>
    http.StreamedResponse(
      Stream<List<int>>.value(
          utf8.encode(jsonEncode({'status': true, 'data': data}))),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

http.StreamedResponse _status(int status) =>
    http.StreamedResponse(const Stream<List<int>>.empty(), status);

http.StreamedResponse _sse(Stream<List<int>> body) =>
    http.StreamedResponse(body, 200,
        headers: {'content-type': 'text/event-stream'});

List<int> _event(String name, Object data) =>
    utf8.encode('event: $name\ndata: ${jsonEncode(data)}\n\n');

Map<String, dynamic> _conversation(
        {String id = 'c-1', String vehicleId = _v1}) =>
    {
      'id': id,
      'vehicleId': vehicleId,
      'title': 'سؤال',
      'updatedAt': '2026-12-03T10:00:00Z',
    };

Map<String, dynamic> _msg(String id,
        {String role = 'assistant',
        String vehicleId = _v1,
        String conversationId = 'c-1',
        String content = 'الإجابة النهائية',
        String status = 'completed',
        Map<String, dynamic> extra = const {}}) =>
    {
      'id': id,
      'role': role,
      'vehicleId': vehicleId,
      'conversationId': conversationId,
      'content': content,
      'status': status,
      'createdAt': '2026-12-03T10:00:00Z',
      ...extra,
    };

VehicleAssistantController _controller(_Server server,
    {DateTime Function()? clock, Future<void> Function(Duration)? sleep}) {
  var n = 0;
  final api = HealthBackendApi(
      client: server.client, baseUrl: _base, sleep: (_) async {});
  return VehicleAssistantController(
    api: api,
    clock: clock,
    sleep: sleep ?? (_) async {},
    idFactory: () => '${++n}',
  )..setVehicle(_v1, label: 'سيارة 1');
}

bool _is(http.BaseRequest r, String method, String suffix) =>
    r.method == method && r.url.path.endsWith(suffix);

/// خادم "سعيد": ينشئ المحادثة ويبث رداً كاملاً.
_Handler _happy({String answer = 'الإجابة النهائية'}) => (request, body) {
      if (_is(request, 'POST', '/assistant/conversations')) {
        return _json(_conversation(), status: 201);
      }
      if (_is(request, 'POST', '/messages/stream')) {
        final id = (jsonDecode(body) as Map)['requestId'];
        return _sse(Stream<List<int>>.fromIterable([
          _event('ack', {
            'requestId': id,
            'conversationId': 'c-1',
            'userMessageId': 'm-1',
            'assistantMessageId': 'm-2',
          }),
          _event('delta', {'requestId': id, 'seq': 1, 'text': 'الإجابة '}),
          _event('delta', {'requestId': id, 'seq': 2, 'text': 'النهائية'}),
          _event('message',
              {'requestId': id, 'message': _msg('m-2', content: answer)}),
          _event('done', {'requestId': id}),
        ]));
      }
      if (_is(request, 'GET', '/suggestions')) return _status(404);
      return _status(404);
    };

void main() {
  group('sending and streaming', () {
    test(
        'creates the conversation, streams, and keeps one copy of each message',
        () async {
      final server = _Server(_happy());
      final c = _controller(server);
      final phases = <AssistantRequestPhase?>{};
      c.addListener(() => phases.add(c.phase));
      final ok = await c.send('لماذا زاد استهلاك الوقود؟', language: 'ar');
      expect(ok, isTrue);
      expect(server.calls, [
        'POST /conversations',
        'POST /conversations/c-1/messages/stream',
      ]);
      expect(server.requests.first.headers['Idempotency-Key'], 'conv-req-1');
      expect(server.requests.last.headers['Idempotency-Key'], 'req-1');
      expect(c.messages.map((m) => '${m.role.name}:${m.id}:${m.status.name}'), [
        'user:m-1:completed',
        'assistant:m-2:completed',
      ]);
      expect(c.messages.last.content, 'الإجابة النهائية');
      expect(c.activeConversation!.id, 'c-1');
      expect(c.conversations.single.id, 'c-1');
      expect(c.sending, isFalse);
      expect(
          phases,
          containsAll([
            AssistantRequestPhase.creatingConversation,
            AssistantRequestPhase.generating,
          ]));
    });

    test('duplicated chunks are ignored and partial text is shown in order',
        () async {
      final body = StreamController<List<int>>();
      final server = _Server((request, _) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        return _sse(body.stream);
      });
      final c = _controller(server);
      final sending = c.send('سؤال', language: 'ar');
      await pumpEventQueue();
      body.add(
          _event('ack', {'requestId': 'req-1', 'assistantMessageId': 'm-2'}));
      body.add(_event('delta', {'requestId': 'req-1', 'seq': 1, 'text': 'أ'}));
      body.add(_event('delta', {'requestId': 'req-1', 'seq': 1, 'text': 'أ'}));
      body.add(_event('delta', {'requestId': 'req-1', 'seq': 2, 'text': 'ب'}));
      await pumpEventQueue();
      expect(c.messages.last.content, 'أب');
      expect(c.messages.last.status, AssistantMessageStatus.streaming);
      expect(c.sending, isTrue);
      body.add(
          _event('message', {'requestId': 'req-1', 'message': _msg('m-2')}));
      body.add(_event('done', {'requestId': 'req-1'}));
      await body.close();
      expect(await sending, isTrue);
      expect(c.messages.where((m) => m.isAssistant).length, 1);
    });

    test('missing stream endpoint → plain JSON with the same request id',
        () async {
      final server = _Server((request, body) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        if (_is(request, 'POST', '/messages/stream')) return _status(404);
        final id = (jsonDecode(body) as Map)['requestId'];
        return _json({
          'requestId': id,
          'status': 'completed',
          'userMessage': _msg('u-$id', role: 'user', content: 'سؤال'),
          'assistantMessage': _msg('a-$id'),
        });
      });
      final c = _controller(server);
      expect(await c.send('سؤال', language: 'ar'), isTrue);
      expect(c.streamingUnsupported, isTrue);
      expect(server.requests[1].headers['Idempotency-Key'],
          server.requests[2].headers['Idempotency-Key']);
      expect(await c.send('سؤال آخر', language: 'ar'), isTrue);
      expect(server.calls, [
        'POST /conversations',
        'POST /conversations/c-1/messages/stream',
        'POST /conversations/c-1/messages',
        'POST /conversations/c-1/messages', // لا محاولة بث ثانية
      ]);
      expect(c.messages.length, 4);
    });

    test('interrupted stream is recovered without duplicate messages',
        () async {
      final server = _Server((request, body) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        if (_is(request, 'POST', '/messages/stream')) {
          return _sse(Stream<List<int>>.fromIterable([
            _event('ack', {
              'requestId': 'req-1',
              'userMessageId': 'm-1',
              'assistantMessageId': 'm-2',
            }),
            _event('delta', {'requestId': 'req-1', 'seq': 1, 'text': 'جزء'}),
          ]));
        }
        return _json({
          'requestId': 'req-1',
          'status': 'completed',
          'userMessage': _msg('m-1', role: 'user', content: 'سؤال'),
          'assistantMessage': _msg('m-2'),
        });
      });
      final c = _controller(server);
      expect(await c.send('سؤال', language: 'ar'), isTrue);
      expect(server.calls.last, 'POST /conversations/c-1/messages');
      expect(server.requests.last.headers['Idempotency-Key'], 'req-1');
      expect(c.messages.map((m) => m.id), ['m-1', 'm-2']);
      expect(c.messages.last.content, 'الإجابة النهائية');
    });

    test('202 pending is polled until the answer is ready', () async {
      var polls = 0;
      final server = _Server((request, body) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        if (_is(request, 'POST', '/messages/stream')) return _status(501);
        if (_is(request, 'POST', '/messages')) {
          return _json({'requestId': 'req-1', 'status': 'processing'},
              status: 202);
        }
        polls++;
        return _json(polls < 2
            ? {
                'requestId': 'req-1',
                'status': 'processing',
                'stage': 'retrieving_context'
              }
            : {
                'requestId': 'req-1',
                'status': 'completed',
                'assistantMessage': _msg('m-2'),
              });
      });
      final c = _controller(server);
      expect(await c.send('سؤال', language: 'ar'), isTrue);
      expect(polls, 2);
      expect(server.calls.where((call) => call == 'GET /requests/req-1').length,
          2);
      expect(c.messages.last.id, 'm-2');
    });

    test('poll timeout leaves a failed answer that can be retried', () async {
      var now = DateTime.utc(2026, 12, 3, 10);
      final server = _Server((request, body) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        if (_is(request, 'POST', '/messages/stream')) return _status(404);
        if (_is(request, 'POST', '/messages')) {
          return _json({'requestId': 'req-1', 'status': 'processing'},
              status: 202);
        }
        return _json({'requestId': 'req-1', 'status': 'processing'});
      });
      final c = _controller(server,
          clock: () => now, sleep: (d) async => now = now.add(d));
      expect(await c.send('سؤال', language: 'ar'), isFalse);
      expect(c.sendIssue!.kind, AssistantIssueKind.timeout);
      expect(c.messages.last.status, AssistantMessageStatus.failed);
      expect(c.canRetry('req-1'), isTrue);
      expect(c.lastFailedRequestId, 'req-1');
    });

    test('cancel stops the stream, keeps partial text, notifies the server',
        () async {
      final body = StreamController<List<int>>();
      final server = _Server((request, _) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        if (_is(request, 'POST', '/cancel')) {
          return _json({'requestId': 'req-1', 'status': 'cancelled'});
        }
        return _sse(body.stream);
      });
      final c = _controller(server);
      final sending = c.send('سؤال', language: 'ar');
      await pumpEventQueue();
      body.add(_event('ack', {
        'requestId': 'req-1',
        'userMessageId': 'm-1',
        'assistantMessageId': 'm-2'
      }));
      body.add(
          _event('delta', {'requestId': 'req-1', 'seq': 1, 'text': 'نص جزئي'}));
      await pumpEventQueue();
      await c.cancel();
      expect(await sending, isFalse);
      expect(server.calls, contains('POST /requests/req-1/cancel'));
      expect(c.messages.last.status, AssistantMessageStatus.cancelled);
      expect(c.messages.last.content, 'نص جزئي');
      expect(c.sending, isFalse);
      // أحداث تصل بعد الإلغاء لا تغيّر شيئاً.
      body.add(
          _event('message', {'requestId': 'req-1', 'message': _msg('m-2')}));
      await pumpEventQueue();
      expect(c.messages.last.status, AssistantMessageStatus.cancelled);
      await body.close();
    });

    test(
        'a failure before the server received it can be retried with the same id',
        () async {
      var offline = true;
      final server = _Server((request, body) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        if (offline) throw http.ClientException('no network');
        if (_is(request, 'POST', '/messages/stream')) {
          return _sse(Stream<List<int>>.fromIterable([
            _event('message', {
              'requestId': 'req-1',
              'userMessage': _msg('m-1', role: 'user', content: 'سؤال'),
              'message': _msg('m-2'),
            }),
            _event('done', {'requestId': 'req-1'}),
          ]));
        }
        return _status(500);
      });
      final c = _controller(server);
      expect(await c.send('سؤال', language: 'ar'), isFalse);
      expect(c.sendIssue!.kind, AssistantIssueKind.offline);
      expect(c.messages.single.status, AssistantMessageStatus.failed);
      expect(c.canRetry('req-1'), isTrue);

      offline = false;
      expect(await c.retry('req-1'), isTrue);
      final keys = server.requests
          .where((r) => r.url.path.contains('/messages'))
          .map((r) => r.headers['Idempotency-Key'])
          .toSet();
      expect(keys, {'req-1'});
      expect(c.messages.map((m) => m.id), ['m-1', 'm-2']);
    });

    test('a reply that belongs to another vehicle is never shown', () async {
      final server = _Server((request, body) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        if (_is(request, 'POST', '/messages/stream')) return _status(404);
        return _json({
          'requestId': 'req-1',
          'status': 'completed',
          'assistantMessage': _msg('m-x', vehicleId: _v2),
        });
      });
      final c = _controller(server);
      expect(await c.send('سؤال', language: 'ar'), isFalse);
      expect(c.sendIssue!.kind, AssistantIssueKind.invalidResponse);
      expect(c.messages.any((m) => m.id == 'm-x'), isFalse);
    });
  });

  group('vehicle isolation', () {
    test('switching vehicle mid-stream drops late events and all state',
        () async {
      final body = StreamController<List<int>>();
      final server = _Server((request, _) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        return _sse(body.stream);
      });
      final c = _controller(server);
      c.addAttachment(const AssistantAttachment(
          type: AssistantAttachmentType.dtc,
          id: 'P0300',
          vehicleId: _v1,
          label: 'P0300'));
      unawaited(c.send('سؤال', language: 'ar'));
      await pumpEventQueue();
      body.add(
          _event('ack', {'requestId': 'req-1', 'assistantMessageId': 'm-2'}));
      await pumpEventQueue();
      expect(c.messages, isNotEmpty);

      c.setVehicle(_v2, label: 'سيارة 2');
      body.add(
          _event('message', {'requestId': 'req-1', 'message': _msg('m-2')}));
      body.add(_event('done', {'requestId': 'req-1'}));
      await pumpEventQueue();
      expect(c.vehicleId, _v2);
      expect(c.messages, isEmpty);
      expect(c.conversations, isEmpty);
      expect(c.activeConversation, isNull);
      expect(c.attachments, isEmpty);
      expect(c.sending, isFalse);
      await body.close();
    });

    test('attachments of another vehicle are refused; live snapshot replaced',
        () {
      final c = _controller(_Server(_happy()));
      expect(
        c.addAttachment(const AssistantAttachment(
            type: AssistantAttachmentType.diagnosticSession,
            id: 'scan-9',
            vehicleId: _v2,
            label: 'other')),
        isNotNull,
      );
      expect(c.attachments, isEmpty);
      AssistantAttachment live(String id) => AssistantAttachment(
            type: AssistantAttachmentType.liveSnapshot,
            id: id,
            vehicleId: _v1,
            label: id,
          );
      c.addAttachment(live('live-1'));
      c.addAttachment(live('live-2'));
      expect(c.attachments.map((a) => a.id), ['live-2']);
      for (var i = 0; i < 25; i++) {
        c.addAttachment(AssistantAttachment(
            type: AssistantAttachmentType.dtc,
            id: 'P03${i.toString().padLeft(2, '0')}',
            vehicleId: _v1,
            label: 'x'));
      }
      expect(c.attachments.length, VehicleAssistantController.maxAttachments);
      expect(c.attachmentIssue, isNotNull);
      c.setVehicle(null);
      expect(c.addAttachment(live('live-3')), isNotNull);
    });

    test('without a vehicle nothing is sent', () async {
      final server = _Server(_happy());
      final c = _controller(server)..setVehicle(null);
      expect(await c.send('سؤال', language: 'ar'), isFalse);
      expect(c.sendIssue!.kind, AssistantIssueKind.vehicleNotSelected);
      expect(server.requests, isEmpty);
    });
  });

  group('conversation management', () {
    test(
        'open, regenerate (replaces the answer) and failed regenerate restores',
        () async {
      var regenerateFails = false;
      final server = _Server((request, body) {
        if (_is(request, 'GET', '/conversations/c-1')) {
          return _json(_conversation());
        }
        if (_is(request, 'GET', '/conversations/c-1/messages')) {
          return _json({
            'results': [
              _msg('m-2'),
              _msg('m-1', role: 'user', content: 'سؤال'),
            ],
            'totalCount': 2,
          });
        }
        if (_is(request, 'POST', '/regenerate/stream')) {
          if (regenerateFails) return _status(500);
          return _sse(Stream<List<int>>.fromIterable([
            _event('message', {
              'requestId': 'regen-1',
              'message': _msg('m-3', content: 'إجابة جديدة')
            }),
            _event('done', {'requestId': 'regen-1'}),
          ]));
        }
        if (_is(request, 'POST', '/regenerate')) return _status(500);
        return _status(404);
      });
      final c = _controller(server);
      await c.openConversation('c-1');
      expect(c.messages.map((m) => m.id), ['m-1', 'm-2']); // الأقدم أولاً
      expect(await c.regenerate('m-2', language: 'ar'), isTrue);
      expect(c.messages.map((m) => m.id), ['m-1', 'm-3']);

      regenerateFails = true;
      expect(await c.regenerate('m-3', language: 'ar'), isFalse);
      expect(c.messages.map((m) => m.id), ['m-1', 'm-3']); // الرد السابق باقٍ
      expect(c.sendIssue!.kind, AssistantIssueKind.server);
      expect(c.lastFailedRequestId, 'regen-2');
    });

    test('missing conversation shows the not-found state', () async {
      final server = _Server((request, _) => http.StreamedResponse(
            Stream<List<int>>.value(utf8.encode(jsonEncode({
              'status': false,
              'messages': [
                {'code': 'NOT_FOUND', 'message': 'المحادثة غير موجودة'}
              ]
            }))),
            404,
          ));
      final c = _controller(server);
      await c.openConversation('gone');
      expect(c.conversationNotFound, isTrue);
      expect(c.activeConversation, isNull);
    });

    test('search falls back to loaded conversations when the server rejects q',
        () async {
      final server = _Server((request, _) {
        if (request.url.queryParameters.containsKey('q')) return _status(400);
        return _json({
          'results': [
            {..._conversation(id: 'c-1'), 'title': 'استهلاك الوقود'},
            {..._conversation(id: 'c-2'), 'title': 'البطارية'},
          ]
        });
      });
      final c = _controller(server);
      await c.loadConversations(query: 'البطارية');
      expect(c.searchLocalOnly, isTrue);
      expect(c.conversations.map((x) => x.id), ['c-2']);
      c.setSearchQuery('');
      expect(c.conversations.length, 2);
    });

    test('rename and delete update the list; delete of the open one resets it',
        () async {
      final server = _Server((request, body) {
        if (request.method == 'PATCH') {
          return _json({..._conversation(), 'title': 'جديد'});
        }
        if (request.method == 'DELETE') return _json(null);
        if (_is(request, 'GET', '/conversations/c-1')) {
          return _json(_conversation());
        }
        if (_is(request, 'GET', '/messages')) return _json({'results': []});
        return _json({
          'results': [_conversation()]
        });
      });
      final c = _controller(server);
      await c.loadConversations();
      await c.openConversation('c-1');
      expect(await c.renameConversation('c-1', 'جديد'), isTrue);
      expect(c.conversations.single.title, 'جديد');
      expect(c.activeConversation!.title, 'جديد');
      expect(await c.deleteConversation('c-1'), isTrue);
      expect(c.conversations, isEmpty);
      expect(c.activeConversation, isNull);
    });
  });

  group('feedback and suggestions', () {
    test('feedback is optimistic and reverted on failure', () async {
      var fail = false;
      final server = _Server((request, body) {
        if (_is(request, 'GET', '/conversations/c-1')) {
          return _json(_conversation());
        }
        if (_is(request, 'GET', '/messages')) {
          return _json({
            'results': [_msg('m-2')]
          });
        }
        if (_is(request, 'POST', '/feedback')) {
          return fail ? _status(422) : _json(null);
        }
        return _status(404);
      });
      final c = _controller(server);
      await c.openConversation('c-1');
      expect(
          await c.submitFeedback('m-2', AssistantFeedbackType.helpful), isTrue);
      expect(c.messages.single.feedback, AssistantFeedbackType.helpful);
      fail = true;
      expect(
          await c.submitFeedback('m-2', AssistantFeedbackType.incorrect,
              comment: 'خطأ'),
          isFalse);
      expect(c.messages.single.feedback, AssistantFeedbackType.helpful);
      expect(c.actionIssue, isNotNull);
    });

    test('server suggestions replace local ones; 404 keeps the local list',
        () async {
      const local = [
        AssistantSuggestion(
            text: 'ما الذي قد يكون سبب العطل P0300؟',
            origin: AssistantSuggestionOrigin.localData),
      ];
      var available = false;
      final server = _Server((request, _) =>
          available ? _json(['لماذا انخفضت درجة صحة مركبتي؟']) : _status(404));
      final c = _controller(server);
      await c.loadSuggestions(language: 'ar', local: local);
      expect(c.suggestions, local);
      expect(c.suggestionsFromServer, isFalse);
      expect(c.suggestionsIssue!.kind, AssistantIssueKind.backendUnavailable);
      available = true;
      await c.loadSuggestions(language: 'ar', local: local);
      expect(c.suggestionsFromServer, isTrue);
      expect(c.suggestions.single.origin, AssistantSuggestionOrigin.server);
    });
  });

  // AI_DIAGNOSTICS_FRONTEND_CHANGES.md §6 و§10 (5، 6).
  group('responseMode', () {
    test('"اشرح بالتفصيل" sends detailed; regenerate never sends a mode',
        () async {
      final regenerateBodies = <Map<String, dynamic>>[];
      final happy = _happy();
      final server = _Server((request, body) {
        if (request.url.path.contains('/regenerate')) {
          regenerateBodies.add(jsonDecode(body) as Map<String, dynamic>);
          final id = (jsonDecode(body) as Map)['requestId'];
          return _sse(Stream<List<int>>.fromIterable([
            _event('message',
                {'requestId': id, 'message': _msg('m-3', content: 'مفصّل')}),
            _event('done', {'requestId': id}),
          ]));
        }
        return happy(request, body);
      });
      final c = _controller(server);
      expect(await c.send('اشرح بالتفصيل سبب العطل P0171', language: 'ar'),
          isTrue);
      final sent = [
        for (var i = 0; i < server.requests.length; i++)
          if (server.requests[i].url.path.endsWith('/messages/stream'))
            jsonDecode(server.bodies[i]) as Map<String, dynamic>
      ];
      expect(sent.single['responseMode'], 'detailed');

      expect(await c.regenerate('m-2', language: 'ar'), isTrue);
      expect(regenerateBodies.single.containsKey('responseMode'), isFalse,
          reason: 'الخادم يستخدم وضع السؤال الأصلي');
      // الرد المُعاد توليده يلي السؤال نفسه، فيُعرض مفصّلاً كذلك.
      expect(c.messages.map((m) => m.id), ['m-1', 'm-3']);
      expect(c.messages.first.content, contains('بالتفصيل'));
    });

    test('a retry after a network error resends the identical body', () async {
      var offline = true;
      final firstBody = <String, String>{};
      final server = _Server((request, body) {
        if (_is(request, 'POST', '/assistant/conversations')) {
          return _json(_conversation());
        }
        if (!request.url.path.contains('/messages')) return _status(404);
        // الخادم يقارن الجسم لكل Idempotency-Key مكرر (409 عند الاختلاف).
        final key = request.headers['Idempotency-Key']!;
        final seen = firstBody.putIfAbsent(key, () => body);
        if (seen != body) {
          return http.StreamedResponse(
              Stream<List<int>>.value(utf8.encode(jsonEncode({
                'status': false,
                'messages': [
                  {'code': 'IDEMPOTENCY_KEY_REUSED', 'message': 'conflict'}
                ]
              }))),
              409,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }
        if (offline) throw http.ClientException('no network');
        return _sse(Stream<List<int>>.fromIterable([
          _event('message', {
            'requestId': 'req-1',
            'userMessage': _msg('m-1', role: 'user', content: 'سؤال'),
            'message': _msg('m-2'),
          }),
          _event('done', {'requestId': 'req-1'}),
        ]));
      });
      final c = _controller(server);
      expect(await c.send('سؤال', language: 'ar'), isFalse);
      offline = false;
      expect(await c.retry('req-1'), isTrue);
      final bodies = [
        for (var i = 0; i < server.requests.length; i++)
          if (server.requests[i].url.path.contains('/messages')) server.bodies[i]
      ];
      expect(bodies.length, greaterThan(1));
      expect(bodies.toSet(), hasLength(1), reason: 'الجسم نفسه حرفياً');
      expect(jsonDecode(bodies.first)['responseMode'], 'concise',
          reason: 'الوضع يُرسل صراحة دائماً');
      expect(c.messages.map((m) => m.id), ['m-1', 'm-2']);
    });
  });
}
