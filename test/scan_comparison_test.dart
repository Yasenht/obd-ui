import 'dart:async';

import 'package:drive_scope/ble_obd_service.dart';
import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/data/local_health_repository.dart';
import 'package:drive_scope/models/diagnostic_scan.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/obd_protocol.dart';
import 'package:drive_scope/screens/scan_comparison_screen.dart';
import 'package:drive_scope/services/scan_comparison.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBle extends BleObdService {
  final states = StreamController<ObdConnectionStatus>.broadcast();
  @override
  Stream<ObdConnectionStatus> get status => states.stream;
  @override
  Stream<List<DiscoveredObdDevice>> get scanResults => const Stream.empty();
  @override
  Stream<String> get debugLogs => const Stream.empty();
  @override
  Future<void> requestPermissions() async {}
  @override
  Future<bool> reconnectToLastDevice() async => false;
  @override
  Future<String> sendCommand(String command,
          {Duration timeout = const Duration(seconds: 30),
          CommandPriority priority = CommandPriority.normal}) async =>
      'NO DATA';
  @override
  Future<void> dispose() => states.close();
}

class _ScansController extends AppController {
  _ScansController(this.scans) : super(bleService: _FakeBle());
  final List<DiagnosticScanSession> scans;
  @override
  List<DiagnosticScanSession> get healthScans => scans;
}

const _catalyst = 'المحفّز (Catalyst)';
const _evap = 'نظام التبخير (EVAP)';
final _continuous = ObdParser.continuousReadinessTests;

ScannedDtc _d(String code,
        [DtcState state = DtcState.stored, String source = '03']) =>
    ScannedDtc(code: code, state: state, sourceMode: source, ecuId: '7E8');

/// جلسة فحص شامل كما يحفظها التطبيق.
DiagnosticScanSession _scan(
  int day, {
  List<ScannedDtc> dtcs = const [],
  Map<String, String> steps = const {},
  List<String>? complete,
  List<String> incomplete = const [],
  bool reported = true,
  num? km,
  bool uds = false,
  String vehicleId = 'vehicle:veh_1',
  ScanStatus status = ScanStatus.completed,
  DateTime? at,
}) {
  final start = at ?? DateTime.utc(2026, 12, day, 9);
  return DiagnosticScanSession(
    id: 'scan-$day',
    vehicleId: vehicleId,
    mode: ScanMode.comprehensive,
    startedAt: start,
    completedAt: start,
    status: status,
    readOnly: true,
    dtcCodes: [
      for (final d in dtcs)
        if (d.state == DtcState.stored) d.code
    ],
    details: {
      'dtcs': [for (final d in dtcs) d.toJson()],
      'steps': [
        for (final id in ['dtc_stored', 'dtc_pending', 'dtc_permanent'])
          {'id': id, 'status': steps[id] ?? 'ok'},
      ],
      'readinessReported': reported,
      'readinessComplete':
          reported ? complete ?? [..._continuous, _catalyst, _evap] : [],
      'readinessIncomplete': incomplete,
      'distanceSinceClearKm': km,
      'enhancedAttempted': uds,
    },
  );
}

DiagnosticScanSession _quick(int day,
        {List<ScannedDtc> dtcs = const [], List<String>? unread}) =>
    DiagnosticScanSession(
      id: 'scan-$day',
      vehicleId: 'vehicle:veh_1',
      mode: ScanMode.dtcScan,
      startedAt: DateTime.utc(2026, 12, day, 9),
      status: ScanStatus.completed,
      readOnly: true,
      details: {
        'dtcs': [for (final d in dtcs) d.toJson()],
        if (unread != null) 'unread': unread,
      },
    );

FaultFate _fate(DiagnosticScanSession before, DiagnosticScanSession after) =>
    ScanComparison.of(before, after).faults.single.fate;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('مصير العطل', () {
    final broken = _scan(1, dtcs: [_d('P0302')], km: 900);

    test('مسح بلا اكتمال الاختبارات لا يُعدّ إصلاحاً', () {
      final c = ScanComparison.of(
          broken, _scan(2, complete: _continuous, incomplete: [_evap], km: 12));
      expect(c.faults.single.fate, FaultFate.waiting);
      expect(c.cleared, isTrue);
      expect(c.unconfirmed, isTrue);
    });

    test('يتأكد بعد اكتمال كل الاختبارات فقط', () {
      expect(_fate(broken, _scan(2, km: 230)), FaultFate.confirmed);
      expect(_fate(broken, _scan(2, reported: false)), FaultFate.waiting);
      expect(_fate(broken, _scan(2, complete: _continuous)), FaultFate.waiting,
          reason: 'المراقبات المستمرة وحدها لا تكفي');
      expect(_fate(broken, _scan(2, steps: {'dtc_pending': 'failed'})),
          FaultFate.waiting,
          reason: 'قد يكون عاد معلّقاً');
    });

    test('بقي بأي حالة ظهور، ومنها معلّق', () {
      expect(_fate(broken, _scan(2, dtcs: [_d('P0302')])), FaultFate.stayed);
      expect(
          _fate(broken, _scan(2, dtcs: [_d('P0302', DtcState.pending, '07')])),
          FaultFate.stayed);
    });

    test('السجل الدائم وحده ينتظر تأكد السيارة', () {
      final c = ScanComparison.of(
          broken, _scan(2, dtcs: [_d('P0302', DtcState.permanent, '0A')]));
      expect(c.faults.single.fate, FaultFate.waiting);
      expect(c.permanentLeft, isTrue);
    });

    test('ظهر عطل جديد', () {
      expect(
          _fate(_scan(1), _scan(2, dtcs: [_d('P0113')])), FaultFate.appeared);
    });

    test('ما لم يُقرأ في أحد الفحصين لا يُقارن', () {
      final pending = _d('P0171', DtcState.pending, '07');
      const failed = {'dtc_pending': 'failed'};
      expect(_fate(_scan(1, dtcs: [pending]), _scan(2, steps: failed)),
          FaultFate.notComparable);
      expect(_fate(_scan(1, steps: failed), _scan(2, dtcs: [pending])),
          FaultFate.notComparable);
      final uds = _d('P2002', DtcState.confirmed, 'UDS19');
      expect(_fate(_scan(1, dtcs: [uds], uds: true), _scan(2)),
          FaultFate.notComparable);
      expect(_fate(_scan(1, dtcs: [uds], uds: true), _scan(2, uds: true)),
          FaultFate.confirmed);
    });

    test('ABS والوسائد والشبكة لا تختبرها السيارة بنفسها', () {
      for (final code in ['C0035', 'B0001', 'U0121']) {
        expect(
            _fate(_scan(1, dtcs: [_d(code)]), _scan(2)), FaultFate.notTestable);
      }
    });

    test('الفحص السريع يعلن ما لم يقرأه، ولا يؤكد إصلاحاً', () {
      expect(_fate(broken, _quick(2, unread: [])), FaultFate.waiting);
      final pending = _scan(1, dtcs: [_d('P0171', DtcState.pending, '07')]);
      expect(_fate(pending, _quick(2, unread: ['pending'])),
          FaultFate.notComparable);
      expect(_fate(pending, _quick(2)), FaultFate.notComparable,
          reason: 'جلسة قديمة لم تسجّل ما لم يُقرأ');
      expect(ScanComparison.usable(_quick(2, unread: ['stored'])), isFalse);
    });
  });

  test('الفحص السابق: للمركبة نفسها، صالح، وفيه أعطال إن وُجد', () {
    final after = _scan(9);
    final scans = [
      after,
      _scan(10, dtcs: [_d('P0302')]),
      _scan(8),
      _scan(7, dtcs: [_d('P0302')], status: ScanStatus.failed),
      _scan(6, dtcs: [_d('P0302')], vehicleId: 'vehicle:other'),
      _scan(5, dtcs: [_d('P0302')]),
      _scan(4, dtcs: [_d('P0302')]),
    ];
    expect(ScanComparison.defaultBefore(after, scans)!.id, 'scan-5');
    expect(ScanComparison.earlier(after, scans).map((s) => s.id),
        ['scan-8', 'scan-5', 'scan-4']);
    expect(
        ScanComparison.defaultBefore(after, [after, scans[2]])!.id, 'scan-8');
    expect(ScanComparison.defaultBefore(after, [after]), isNull);
  });

  group('الشاشة', () {
    Future<void> pump(
      WidgetTester tester,
      List<DiagnosticScanSession> scans, {
      bool dark = false,
      double textScale = 1,
      VoidCallback? onNewScan,
      Widget? home,
    }) async {
      tester.view.physicalSize = const Size(320, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = _ScansController(scans);
      addTearDown(controller.dispose);
      await tester.pumpWidget(AppScope(
        controller: controller,
        child: MaterialApp(
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child:
                Directionality(textDirection: TextDirection.rtl, child: child!),
          ),
          home: home ??
              ScanComparisonScreen(after: scans.first, onNewScan: onNewScan),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> unmount(WidgetTester tester) =>
        tester.pumpWidget(const SizedBox.shrink());

    final cases = <String, (List<DiagnosticScanSession>, String)>{
      'بعد الورشة': (
        [
          _scan(9,
              dtcs: [_d('P0420')],
              complete: [..._continuous, _catalyst],
              incomplete: [_evap, 'نظام EGR/VVT'],
              km: 12),
          _scan(5, dtcs: [_d('P0302'), _d('P0171'), _d('P0420')], km: 900),
          _scan(4, dtcs: [_d('P0302')]),
        ],
        'اختفى عطلان، ولم يتأكد الإصلاح بعد'
      ),
      'تأكد': (
        [
          _scan(9, km: 230),
          _scan(5, dtcs: [_d('P0302'), _d('P0171')], km: 900)
        ],
        'لم تعد الأعطال بعد اختبار السيارة'
      ),
      'لم ينجح': (
        [
          _scan(9, dtcs: [_d('P0302'), _d('P0113')]),
          _scan(5, dtcs: [_d('P0302')])
        ],
        'العطل ما زال موجوداً، وظهر عطل جديد'
      ),
      'لا مقارنة': (
        [
          _scan(9, steps: {'dtc_pending': 'failed'}),
          _scan(5, dtcs: [_d('P0171', DtcState.pending, '07')])
        ],
        'لا يمكن مقارنة هذين الفحصين'
      ),
    };

    for (final MapEntry(key: name, value: (scans, title)) in cases.entries) {
      for (final dark in [false, true]) {
        testWidgets(
            '$name، ${dark ? 'داكن' : 'فاتح'}: بلا فيض بخط كبير، وتباين كافٍ',
            (tester) async {
          await pump(tester, scans, dark: dark, textScale: 1.6);
          expect(tester.takeException(), isNull);
          expect(find.text(title), findsOneWidget);
          await pump(tester, scans, dark: dark);
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await unmount(tester);
        });
      }
    }

    testWidgets('المسافة والاختبارات وزر الفحص الجديد', (tester) async {
      var opened = 0;
      await pump(tester, cases['بعد الورشة']!.$1, onNewScan: () => opened++);
      expect(find.textContaining('مُسحت الأعطال منذ 12 كم'), findsOneWidget);
      expect(find.text('اكتمل 4 من 6 اختبارات'), findsOneWidget);
      expect(find.byKey(const ValueKey('compare-waiting')), findsOneWidget);
      expect(find.byKey(const ValueKey('compare-stayed')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('compare-new-scan')));
      expect(opened, 1);
      await unmount(tester);
    });

    testWidgets('تغيير الفحص السابق يعيد المقارنة', (tester) async {
      await pump(tester, cases['بعد الورشة']!.$1);
      await tester.tap(find.byKey(const ValueKey('compare-change')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('عطل واحد').last);
      await tester.pumpAndSettle();
      expect(find.text('اختفى عطل، وظهر عطل جديد'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('الزر يظهر فقط حين يوجد فحص أقدم صالح', (tester) async {
      const home = Scaffold(body: CompareScansButton());
      final button = find.byKey(const ValueKey('compare-scans'));
      await pump(tester, [_scan(9)], home: home);
      expect(button, findsNothing);
      await pump(tester, cases['تأكد']!.$1, home: home);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('مقارنة فحصين'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('التحقق من الإصلاح في سجل الصيانة', () {
    Future<RepairVerification> verify(DiagnosticScanSession after) async {
      const vehicleId = 'vehicle:veh_1';
      final repository = LocalHealthRecordRepository();
      final controller =
          AppController(bleService: _FakeBle(), healthRepository: repository)
            ..startServices();
      addTearDown(controller.dispose);
      controller.selectVehicle(Vehicle(
          id: 'veh_1',
          vin: '1G1JC5444R7252367',
          vehicleName: 'Test car',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026)));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      Future<void> save(DiagnosticScanSession scan, List<String> codes) async {
        await repository.saveScan(scan);
        await repository.recordDtcObservation(
          vehicleId: vehicleId,
          scanId: scan.id,
          codes: codes,
          observedAt: scan.startedAt,
          source: ObservationOrigin.ecu,
        );
        await controller.loadHealthData(showLoading: false);
      }

      await save(_scan(1, dtcs: [_d('P0302')], km: 900), ['P0302']);
      final record = await controller.addMaintenanceRecord(
          type: MaintenanceType.repair, title: 'بوجيهات');
      expect(record!.dtcCodesBefore, ['P0302']);
      await save(after, [
        for (final d in (after.details!['dtcs'] as List))
          '${(d as Map)['code']}'
      ]);
      final updated = await controller.verifyMaintenanceRecord(record.id);
      return updated!.verification!;
    }

    final later = DateTime.now().toUtc().add(const Duration(minutes: 5));

    test('مسح الرمز وحده ليس تحسّناً، والقيمة المرسلة يقبلها الخادم', () async {
      final v = await verify(_scan(2,
          at: later, complete: _continuous, incomplete: [_evap], km: 3));
      expect(v.resolvedCodes, ['P0302']);
      expect(v.awaitingConfirmation, isTrue);
      expect(v.label, 'لم يتأكد بعد');
      expect(v.toJson()['outcome'], 'insufficientData');
      expect(RepairVerification.fromJson(v.toJson()).label, 'لم يتأكد بعد');
    });

    test('بعد اكتمال الاختبارات: تحسّن موثّق', () async {
      final v = await verify(_scan(2, at: later, km: 230));
      expect(v.outcome, RepairOutcome.improved);
      expect(v.awaitingConfirmation, isFalse);
    });

    test('عطل جديد: تدهور', () async {
      final v = await verify(_scan(2, at: later, dtcs: [_d('P0113')]));
      expect(v.outcome, RepairOutcome.worse);
      expect(v.newCodes, ['P0113']);
    });

    test('سجل قديم بلا درجات لا تتغير تسميته', () {
      final old = RepairVerification.fromJson(const {
        'outcome': 'insufficientData',
        'resolvedCodes': ['P0302'],
      });
      expect(old.label, 'بيانات غير كافية');
    });
  });
}
