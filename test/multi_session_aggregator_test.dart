import 'dart:convert';

import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/services/multi_session_aggregator.dart';
import 'package:flutter_test/flutter_test.dart';

const String vid = 'vehicle:veh_42';

DiagnosticScanSession session(
  String id,
  DateTime at, {
  String vehicleId = vid,
  ScanMode mode = ScanMode.comprehensive,
  ScanStatus status = ScanStatus.completed,
  List<String> stored = const <String>[],
  List<String> pending = const <String>[],
  List<String> permanent = const <String>[],
  double? odometerKm,
  Map<String, dynamic>? details,
  Map<String, dynamic>? dtcAnalysis,
}) {
  return DiagnosticScanSession(
    id: id,
    vehicleId: vehicleId,
    mode: mode,
    startedAt: at,
    completedAt: at.add(const Duration(minutes: 2)),
    status: status,
    readOnly: true,
    vin: '1HGCM82633A004352',
    dtcCodes: stored,
    pendingCodes: pending,
    permanentCodes: permanent,
    odometerKm: odometerKm,
    odometerSource: odometerKm == null ? null : 'ecu',
    firmwareVersion: 'telelogger 5.1.0',
    milOn: stored.isNotEmpty,
    readinessIncomplete: const <String>['catalyst'],
    details: details,
    dtcAnalysis: dtcAnalysis,
    rawRecords: <DiagnosticRawRecord>[
      DiagnosticRawRecord(
        id: 'raw-$id',
        command: '03',
        rawResponse: '43 01 71',
        recordedAt: at,
      ),
    ],
  );
}

void main() {
  final t1 = DateTime.utc(2026, 10, 1, 8);
  final t2 = DateTime.utc(2026, 10, 15, 8);
  final t3 = DateTime.utc(2026, 11, 1, 8);
  final t4 = DateTime.utc(2026, 11, 20, 8);

  test('يرتب الجلسات زمنياً ويضمّن الحقول والتفاصيل المطلوبة', () {
    final payload = buildMultiSessionPayload(
      requestId: 'req-1',
      vehicle: <String, dynamic>{'vehicleId': vid, 'make': 'Toyota'},
      sessions: <DiagnosticScanSession>[
        session('s2', t2, stored: <String>['P0171'], odometerKm: 101500),
        session(
          's1',
          t1,
          stored: <String>['p0171'],
          pending: <String>['P0300'],
          odometerKm: 100000,
          details: <String, dynamic>{
            'completeness': 'partial',
            'dtcs': <Object>[
              <String, dynamic>{
                'code': 'P0171',
                'state': 'stored',
                'sourceMode': '03',
                'ecuId': '7E8',
              },
              <String, dynamic>{
                'code': 'C0035',
                'state': 'confirmed',
                'sourceMode': 'UDS19',
                'ecuId': '7B0',
              },
            ],
            'freezeFrames': <Object>[
              <String, dynamic>{
                'frame': 0,
                'ecuId': '7E8',
                'values': <Object>[]
              }
            ],
            'systems': <Object>[
              <String, dynamic>{'system': 'abs', 'state': 'unsupported'}
            ],
            'liveSnapshot': <String, dynamic>{'coolant_c': 92, 'bad': 'x'},
            'distanceSinceClearKm': 350,
          },
          dtcAnalysis: <String, dynamic>{
            'faults': <Object>[
              <String, dynamic>{
                'code': 'P0171',
                'title': 'خليط فقير',
                'severity': 'medium',
                'description': 'نص طويل لا يُرسل',
                'possibleCauses': <String>['تسريب'],
              },
              <String, dynamic>{
                'code': 'P0300',
                'success': false,
                'error': 'x'
              },
            ],
          },
        ),
      ],
    );

    expect(payload['schema'], kMultiSessionPayloadSchema);
    expect(payload['requestId'], 'req-1');
    expect(payload['vehicleId'], vid);
    expect(payload['language'], 'ar');
    final sessions = payload['sessions'] as List;
    expect(sessions.map((s) => s['id']), <String>['s1', 's2']);

    final first = sessions.first as Map<String, dynamic>;
    expect(first['startedAt'], '2026-10-01T08:00:00.000Z');
    expect(first['mode'], 'comprehensive');
    expect(first['status'], 'completed');
    expect(first['completeness'], 'partial');
    expect(first['odometerKm'], 100000);
    expect(first['odometerSource'], 'ecu');
    expect(first['firmwareVersion'], 'telelogger 5.1.0');
    expect(first['milOn'], isTrue);
    expect(first['dtcCodes'], <String>['P0171']);
    expect(first['pendingCodes'], <String>['P0300']);
    expect(first['permanentCodes'], isEmpty);
    expect(first['ecuDtcs'], hasLength(2));
    expect(first['freezeFrames'], hasLength(1));
    expect(first['systems'], hasLength(1));
    expect(first['readinessIncomplete'], <String>['catalyst']);
    expect(first['liveSnapshot'], <String, num>{'coolant_c': 92});
    expect(first['sinceClear'], <String, dynamic>{'distanceKm': 350});
    expect(first['dtcAnalysisSummary'], <Map<String, dynamic>>[
      <String, dynamic>{
        'code': 'P0171',
        'title': 'خليط فقير',
        'severity': 'medium'
      },
    ]);
    // لا ردود خام ولا VIN على مستوى الجلسة ولا نص التحليل الكامل.
    final encoded = jsonEncode(payload);
    expect(encoded, isNot(contains('rawRecords')));
    expect(encoded, isNot(contains('43 01 71')));
    expect(encoded, isNot(contains('1HGCM82633A004352')));
    expect(encoded, isNot(contains('نص طويل لا يُرسل')));

    final selection = payload['selection'] as Map<String, dynamic>;
    expect(selection['sessionCount'], 2);
    expect(selection['odometerSpanKm'], 1500);
    expect(selection['firstSessionAt'], '2026-10-01T08:00:00.000Z');

    final timeline = payload['timeline'] as List;
    final p0171 = timeline.firstWhere((e) => e['code'] == 'P0171') as Map;
    expect(p0171['firstSeenSessionId'], 's1');
    expect(p0171['lastSeenSessionId'], 's2');
    expect(p0171['sessionsPresent'], 2);
    expect(p0171['ecus'], <String>['7E8']);
    expect(p0171['title'], 'خليط فقير');
    expect(p0171['presentInLatestObservedSession'], isTrue);
    final c0035 = timeline.firstWhere((e) => e['code'] == 'C0035') as Map;
    expect(c0035['states'], <String>['confirmed']);
    expect(c0035['presentInLatestObservedSession'], isFalse);
  });

  test('يحسب العودة ضمن الاختيار ولا يعدّ جلسة البيانات الحية غياباً', () {
    final payload = buildMultiSessionPayload(
      requestId: 'req-2',
      vehicle: const <String, dynamic>{},
      sessions: <DiagnosticScanSession>[
        session('a', t1, stored: <String>['P0420']),
        session('b', t2, mode: ScanMode.liveSnapshot),
        session('c', t3, stored: <String>['P0420']),
        session('d', t4),
        session('e', t4.add(const Duration(days: 1)),
            stored: <String>['P0420']),
      ],
    );
    final entry = (payload['timeline'] as List).single as Map;
    expect(entry['code'], 'P0420');
    expect(entry['sessionsPresent'], 3);
    expect(entry['sessionsObserved'], 4);
    expect(entry['reappearancesWithinSelection'], 1);
    expect((entry['presence'] as List).map((p) => p['sessionId']),
        <String>['a', 'c', 'd', 'e']);
    final live =
        (payload['sessions'] as List).firstWhere((s) => s['id'] == 'b') as Map;
    expect(live['codesObserved'], isFalse);
  });

  test('يضمّن الصيانة ضمن النافذة ودورة حياة الأكواد ذات الصلة فقط', () {
    final repair = MaintenanceRecord(
      id: 'm1',
      vehicleId: vid,
      type: MaintenanceType.repair,
      title: 'تغيير حساس O2',
      performedAt: DateTime.utc(2026, 10, 20),
      createdAt: DateTime.utc(2026, 10, 20),
      dtcCodesBefore: const <String>['p0420'],
      notes: 'ملاحظة خاصة',
      workshop: 'ورشة',
    );
    final outside = MaintenanceRecord(
      id: 'm0',
      vehicleId: vid,
      type: MaintenanceType.maintenance,
      title: 'زيت',
      performedAt: DateTime.utc(2026, 9, 1),
      createdAt: DateTime.utc(2026, 9, 1),
    );
    DtcRecord record(String code, {int reappearance = 0}) => DtcRecord(
          code: code,
          status: DtcState.stored,
          firstSeenAt: t1,
          lastSeenAt: t3,
          occurrenceCount: 2,
          scanCount: 3,
          activeInLatestScan: true,
          source: ObservationOrigin.ecu,
          reappearanceCount: reappearance,
          returnedAfterClear: true,
          firstSeenOdometerKm: 100000,
          description: 'لا يُرسل',
        );

    final payload = buildMultiSessionPayload(
      requestId: 'req-3',
      vehicle: const <String, dynamic>{},
      sessions: <DiagnosticScanSession>[
        session('a', t1, stored: <String>['P0420']),
        session('c', t3, stored: <String>['P0420']),
      ],
      maintenance: <MaintenanceRecord>[repair, outside],
      dtcHistory: <DtcRecord>[
        record('P0420', reappearance: 1),
        record('P0101')
      ],
    );

    final maintenance = payload['maintenance'] as List;
    expect(maintenance.map((m) => m['id']), <String>['m1']);
    expect(maintenance.single['dtcCodesBefore'], <String>['P0420']);
    expect(jsonEncode(maintenance), isNot(contains('ملاحظة خاصة')));

    final entry = (payload['timeline'] as List).single as Map;
    expect(entry['observedBeforeAndAfterMaintenanceIds'], <String>['m1']);

    final lifecycle = payload['dtcLifecycle'] as List;
    expect(lifecycle.map((e) => e['code']), <String>['P0420']);
    expect(lifecycle.single['reappearanceCount'], 1);
    expect(lifecycle.single['returnedAfterClear'], isTrue);
    expect(lifecycle.single['firstSeenOdometerKm'], 100000);
    expect(lifecycle.single.containsKey('description'), isFalse);
  });

  test('يأخذ العداد من details عند غيابه من الجلسة', () {
    final payload = buildMultiSessionPayload(
      requestId: 'req-4',
      vehicle: const <String, dynamic>{},
      sessions: <DiagnosticScanSession>[
        session('a', t1, details: <String, dynamic>{
          'odometer': <String, dynamic>{
            'km': 5000,
            'source': 'ecu',
            'recordedAt': '2026-10-01T08:00:00Z'
          },
        }),
        session('b', t2),
      ],
    );
    final first = (payload['sessions'] as List).first as Map;
    expect(first['odometerKm'], 5000);
    expect(first['odometerSource'], 'ecu');
    expect((payload['selection'] as Map)['odometerSpanKm'], isNull);
  });

  group('التحقق', () {
    test('يرفض أقل من جلستين ناجحتين', () {
      expect(
        () => buildMultiSessionPayload(
          requestId: 'r',
          vehicle: const <String, dynamic>{},
          sessions: <DiagnosticScanSession>[
            session('a', t1),
            session('b', t2, status: ScanStatus.failed),
          ],
        ),
        throwsA(isA<ArgumentError>().having(
            (e) => e.message, 'message', contains('جلستي فحص ناجحتين'))),
      );
    });

    test('يرفض أكثر من 20 جلسة', () {
      expect(
        () => buildMultiSessionPayload(
          requestId: 'r',
          vehicle: const <String, dynamic>{},
          sessions: <DiagnosticScanSession>[
            for (var i = 0; i < 21; i++)
              session('s$i', t1.add(Duration(days: i))),
          ],
        ),
        throwsA(isA<ArgumentError>()
            .having((e) => e.message, 'message', contains('20'))),
      );
    });

    test('يرفض جلسات لمركبات مختلفة أو مركبة غير مطابقة', () {
      expect(
        () => buildMultiSessionPayload(
          requestId: 'r',
          vehicle: const <String, dynamic>{},
          sessions: <DiagnosticScanSession>[
            session('a', t1),
            session('b', t2, vehicleId: 'vehicle:other'),
          ],
        ),
        throwsA(isA<ArgumentError>()
            .having((e) => e.message, 'message', contains('المركبة نفسها'))),
      );
      expect(
        () => buildMultiSessionPayload(
          requestId: 'r',
          vehicle: const <String, dynamic>{'vehicleId': 'vehicle:other'},
          sessions: <DiagnosticScanSession>[session('a', t1), session('b', t2)],
        ),
        throwsArgumentError,
      );
    });

    test('يرفض المعرّفات المكررة وغياب requestId', () {
      expect(
        () => buildMultiSessionPayload(
          requestId: 'r',
          vehicle: const <String, dynamic>{},
          sessions: <DiagnosticScanSession>[session('a', t1), session('a', t2)],
        ),
        throwsArgumentError,
      );
      expect(
        () => buildMultiSessionPayload(
          requestId: ' ',
          vehicle: const <String, dynamic>{},
          sessions: <DiagnosticScanSession>[session('a', t1), session('b', t2)],
        ),
        throwsArgumentError,
      );
    });
  });

  test('الحمولة قابلة للترميز JSON', () {
    final payload = buildMultiSessionPayload(
      requestId: 'req-5',
      vehicle: const <String, dynamic>{'vin': '1HGCM82633A004352'},
      sessions: <DiagnosticScanSession>[session('a', t1), session('b', t2)],
    );
    expect(() => jsonEncode(payload), returnsNormally);
  });
}
