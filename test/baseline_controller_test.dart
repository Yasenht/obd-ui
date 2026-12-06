import 'package:drive_scope/data/baseline_store.dart';
import 'package:drive_scope/models/baseline.dart';
import 'package:drive_scope/models/live_sample.dart';
import 'package:drive_scope/models/vehicle_health.dart';
import 'package:drive_scope/screens/baseline_screen.dart';
import 'package:drive_scope/services/baseline_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

final DateTime base = DateTime.utc(2026, 11, 1, 12);

LiveSample idle(DateTime at, {num coolant = 90}) =>
    LiveSample(at: at, values: <String, num>{
      HealthSensorKeys.rpm: 750,
      HealthSensorKeys.speed: 0,
      HealthSensorKeys.coolant: coolant,
      HealthSensorKeys.battery: 14.1,
    });

class _Clock {
  DateTime now = base;
  DateTime call() => now;
}

void main() {
  setUpAll(() => initializeDateFormatting('ar'));
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('submit without a configured endpoint reports it and sends nothing',
      () async {
    final clock = _Clock();
    final controller =
        BaselineController(store: BaselineStore(), clock: clock.call);
    await controller.load('vehicle:a');
    controller.onLiveSample(idle(base));
    expect(await controller.submitNow(), isFalse);
    expect(
        controller.submitError, BaselineController.notConfiguredSubmitMessage);
    expect(controller.acceptedSampleCount, 1);
    expect(controller.remoteState, BaselineRemoteState.notConfigured);
    controller.dispose();
  });

  test('successful submit starts a new window; failure keeps the data',
      () async {
    final clock = _Clock();
    final sent = <BaselineCollectionBatch>[];
    var fail = true;
    final controller = BaselineController(
      store: BaselineStore(),
      clock: clock.call,
      appVersion: '0.1.0+1',
      submit: (batch) async {
        if (fail) throw Exception('HTTP 503');
        sent.add(batch);
      },
    );
    await controller.load('vehicle:a');
    for (var i = 0; i < 5; i++) {
      controller.onLiveSample(idle(base.add(Duration(seconds: i))));
    }

    expect(await controller.submitNow(), isFalse);
    expect(controller.submitError, contains('HTTP 503'));
    expect(controller.acceptedSampleCount, 5);
    expect(controller.lastSubmittedAt, isNull);

    fail = false;
    clock.now = base.add(const Duration(minutes: 1));
    expect(await controller.submitNow(), isTrue);
    expect(controller.submitError, isNull);
    expect(sent.single.acceptedSampleCount, 5);
    expect(sent.single.toJson()['appVersion'], '0.1.0+1');
    expect(controller.acceptedSampleCount, 0);
    expect(controller.lastSubmittedAt, clock.now);
    expect(controller.lastSubmittedReference, isNotEmpty);

    // الحالة محفوظة: إعادة التحميل تُظهر المرجع المُرسل.
    final reloaded = BaselineController(store: BaselineStore());
    await reloaded.load('vehicle:a');
    expect(reloaded.lastSubmittedAt, clock.now);
    controller.dispose();
    reloaded.dispose();
  });

  test('refreshRemote: null/exception → unavailable, never a fake result',
      () async {
    final clock = _Clock();
    Object? next;
    final controller = BaselineController(
      store: BaselineStore(),
      clock: clock.call,
      fetchRemote: (vehicleId) async {
        final value = next;
        if (value is Exception) throw value;
        return value as BaselineComparison?;
      },
    );
    await controller.load('vehicle:a');
    expect(controller.remoteState, BaselineRemoteState.neverFetched);

    next = null;
    await controller.refreshRemote();
    expect(controller.remoteState, BaselineRemoteState.unavailable);
    expect(controller.remoteError, BaselineController.nullRemoteMessage);
    expect(controller.remote, isNull);

    next = Exception('timeout');
    await controller.refreshRemote();
    expect(controller.remoteState, BaselineRemoteState.unavailable);
    expect(controller.remoteError, 'timeout');
    expect(controller.remote, isNull);

    next = const BaselineComparison(vehicleId: 'vehicle:other');
    await controller.refreshRemote();
    expect(controller.remoteState, BaselineRemoteState.unavailable);
    expect(controller.remote, isNull);

    next = const BaselineComparison(
        vehicleId: 'a', status: 'insufficient_data', completeness: 0.1);
    await controller.refreshRemote();
    expect(controller.remoteState, BaselineRemoteState.available);
    expect(controller.remote!.isInsufficientData, isTrue);
    expect(controller.remoteFetchedAt, base);

    // تُستعاد من التخزين كنسخة محفوظة.
    final reloaded = BaselineController(
      store: BaselineStore(),
      fetchRemote: (_) async => null,
    );
    await reloaded.load('vehicle:a');
    expect(reloaded.remoteFromCache, isTrue);
    expect(reloaded.remote!.status, 'insufficient_data');
    controller.dispose();
    reloaded.dispose();
  });

  test('persists every N samples and applies fault context set before load',
      () async {
    final clock = _Clock();
    final controller = BaselineController(
      store: BaselineStore(),
      clock: clock.call,
      persistEverySamples: 3,
      persistInterval: const Duration(hours: 1),
    );
    controller.setActiveFaultContext(['P0128']);
    await controller.load('vehicle:a');
    expect(controller.activeFaultCodes, ['P0128']);
    for (var i = 0; i < 3; i++) {
      controller.onLiveSample(idle(base.add(Duration(seconds: i))));
    }
    expect(controller.excludedDuringFaultCount, 3);
    expect(controller.acceptedSampleCount, 0);
    await Future<void>.delayed(Duration.zero);

    final probe = BaselineController(store: BaselineStore());
    await probe.load('vehicle:a');
    expect(probe.excludedDuringFaultCount, 3);
    controller.dispose();
    probe.dispose();
  });

  testWidgets('BaselineScreen renders all sections without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final controller = BaselineController(
      store: BaselineStore(),
      fetchRemote: (_) async => const BaselineComparison(
        vehicleId: 'vehicle:a',
        baselineVersion: '3',
        status: 'established',
        completeness: 0.9,
        deviations: [
          BaselineDeviation(
            sensorKey: 'coolant_c',
            referenceMean: 90,
            currentMean: 97,
            deviationPct: 7.8,
            severity: 'medium',
          ),
        ],
        recommendations: ['فحص منظم الحرارة'],
      ),
    );
    // التخزين الوهمي في الذاكرة: لا حاجة لـ runAsync (الذي يتعطل مع
    // مستقبلات مُجدولة في منطقة FakeAsync).
    await controller.load('vehicle:a');
    await controller.refreshRemote();
    final now = DateTime.now();
    for (var i = 0; i < 70; i++) {
      controller.onLiveSample(idle(now.subtract(Duration(seconds: 70 - i))));
    }
    controller.setActiveFaultContext(['P0128']);

    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: BaselineScreen(controller: controller, vehicleLabel: 'سيارة'),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('خط الأساس لدى الخادم'), findsOneWidget);
    expect(find.text('معتمد لدى الخادم'), findsOneWidget);
    // مؤشرات الانحراف المرئية تزيد ارتفاع بطاقة الخادم: نمرّر للقسم التالي.
    await tester.scrollUntilVisible(
        find.text('الجمع المحلي على هذا الجهاز'), 300);
    expect(find.text('الجمع المحلي على هذا الجهاز'), findsOneWidget);
    await tester.scrollUntilVisible(
        find.text('مقارنة محلية أولية — ليست حكم خط الأساس'), 300);
    expect(find.textContaining('الفرق النسبي'), findsWidgets);
    await tester.scrollUntilVisible(
        find.text('إعادة ضبط نافذة الجمع الحالية'), 300);
    expect(
        find.text(BaselineController.notConfiguredSubmitMessage), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
