import 'package:drive_scope/controllers/app_controller.dart';
import 'package:drive_scope/controllers/app_scope.dart';
import 'package:drive_scope/models/vehicle_management.dart';
import 'package:drive_scope/screens/vehicle_assistant_screen.dart';
import 'package:drive_scope/services/drive_lock.dart';
import 'package:drive_scope/theme/app_theme.dart';
import 'package:drive_scope/widgets/drive_lock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _App extends AppController {
  bool moving = false;
  bool passenger = false;

  @override
  bool get driveLocked => moving && !passenger;
  @override
  void setPassengerMode(bool value) {
    passenger = value;
    notifyListeners();
  }

  void move(bool value) {
    moving = value;
    notifyListeners();
  }
}

/// DS-34: تشتيت السائق أثناء الحركة.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('قاعدة القفل', () {
    late DriveLock lock;
    var changes = 0;
    setUp(() {
      changes = 0;
      lock = DriveLock(
          onChanged: () => changes++, staleAfter: const Duration(seconds: 12));
    });
    tearDown(() => lock.dispose());

    testWidgets('وقفة قصيرة لا تفتح، و5 ثوانٍ تفتح', (tester) async {
      lock.onSpeed(moving: true);
      expect(lock.moving, isTrue);
      lock.onSpeed(moving: false);
      await tester.pump(const Duration(seconds: 3));
      lock.onSpeed(moving: false); // قراءة صفر ثانية لا تمدد المهلة.
      expect(lock.moving, isTrue);
      lock.onSpeed(moving: true);
      await tester.pump(const Duration(seconds: 6));
      expect(lock.moving, isTrue, reason: 'عادت الحركة قبل انتهاء المهلة');
      lock.onSpeed(moving: false);
      await tester.pump(const Duration(seconds: 3));
      lock.onSpeed(moving: false);
      await tester.pump(const Duration(milliseconds: 2100));
      expect(lock.moving, isFalse);
      expect(changes, 2);
    });

    testWidgets('توقفت القراءات: لا قفل على سرعة قديمة', (tester) async {
      lock.onSpeed(moving: true);
      await tester.pump(const Duration(seconds: 13));
      expect(lock.moving, isFalse);
    });

    test('تأكيد الراكب: لرحلة واحدة ومركبة واحدة', () {
      lock.setPassenger(true, vehicleId: 'a');
      lock.onTrip('t1'); // بدأت الرحلة بعد التأكيد.
      expect(lock.isPassenger('a'), isTrue);
      expect(lock.isPassenger('b'), isFalse);
      lock.onDisconnected('t1'); // انقطاع قصير والرحلة مستمرة.
      expect(lock.isPassenger('a'), isTrue);
      lock.onTrip(null);
      expect(lock.isPassenger('a'), isFalse);

      lock.setPassenger(true, vehicleId: 'a');
      lock.onDisconnected(null);
      expect(lock.isPassenger('a'), isFalse);
    });
  });

  group('الكتابة', () {
    late _App app;
    Future<void> pump(WidgetTester tester, Widget home) => tester.pumpWidget(
          AppScope(
            controller: app,
            child: MaterialApp(
              theme: AppTheme.dark(),
              builder: (context, child) => Directionality(
                textDirection: TextDirection.rtl,
                child: DriveTypingGuard(controller: app, child: child!),
              ),
              home: home,
            ),
          ),
        );
    final notice = find.byKey(const ValueKey('drive-typing-notice'));
    bool typing(WidgetTester tester) => tester.testTextInput.hasAnyClients;

    setUp(() => app = _App());
    tearDown(() => app.dispose());

    testWidgets('تتوقف في نافذة وتعود عند التوقف، والنص باقٍ', (tester) async {
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const AlertDialog(content: TextField()),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'زيت');
      expect(typing(tester), isTrue);
      expect(notice, findsNothing);

      app.move(true);
      await tester.pumpAndSettle();
      expect(typing(tester), isFalse);
      expect(notice, findsOneWidget);
      expect(find.text('زيت'), findsOneWidget);

      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(typing(tester), isFalse, reason: 'إعادة الضغط لا تفتح الكتابة');

      await tester.pump(DriveTypingGuard.noticeDuration);
      expect(notice, findsNothing);

      app.move(false);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(typing(tester), isTrue);
    });

    testWidgets('الراكب يكتب أثناء الحركة', (tester) async {
      await pump(tester, const Scaffold(body: TextField()));
      app.move(true);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(typing(tester), isFalse);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.tap(find.byKey(const ValueKey('drive-lock-passenger')));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(typing(tester), isTrue);
    });

    testWidgets('المساعد: لوحة بدل المحادثة أثناء الحركة فقط', (tester) async {
      app.selectVehicle(Vehicle(
        id: '7',
        vin: '1HGCM82633A004352',
        vehicleName: 'كامري',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ));
      await pump(tester, const VehicleAssistantScreen(source: 'test'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(DriveLockPanel), findsNothing);
      app.move(true);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(DriveLockPanel), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      app.move(false);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(DriveLockPanel), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
