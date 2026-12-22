// المصادقة والجلسة وعزل بيانات الحسابات، ضد خادم وهمي يفرض القواعد.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:drive_scope/controllers/auth_controller.dart';
import 'package:drive_scope/data/account_storage.dart';
import 'package:drive_scope/data/session_store.dart';
import 'package:drive_scope/models/account.dart';
import 'package:drive_scope/models/credential_rules.dart';
import 'package:drive_scope/services/health_backend_api.dart';
import 'package:drive_scope/services/session_http_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_account_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAccountServer server;
  late MemorySessionStore store;
  late DateTime now;

  AuthController create() => AuthController(
        store: store,
        clock: () => now,
        publicApi: HealthBackendApi(
            baseUrl: testBase, client: server.client(), maxRetries: 0),
        protectedApi: (auth) => HealthBackendApi(
          baseUrl: testBase,
          maxRetries: 0,
          client: SessionHttpClient(
              credentials: auth,
              accountId: auth.account?.id,
              baseUrl: testBase,
              inner: server.client()),
        ),
      );

  HealthBackendApi apiFor(AuthController auth) => HealthBackendApi(
        baseUrl: testBase,
        maxRetries: 0,
        client: SessionHttpClient(
            credentials: auth,
            accountId: auth.activeAccountId,
            baseUrl: testBase,
            inner: server.client()),
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime.utc(2026, 12, 17, 12);
    store = MemorySessionStore();
    server = FakeAccountServer(users: [
      FakeUser('u1', 'yasmin', 'Long-Enough-1', email: 'y@example.test'),
      FakeUser('u2', 'omar', 'Other-Pass-22', email: 'o@example.test'),
    ]);
  });

  Future<AuthController> signedIn(
      [String user = 'yasmin', String password = 'Long-Enough-1']) async {
    final auth = create();
    await auth.restore();
    await auth.login(username: user, password: password);
    return auth;
  }

  Matcher failsWith(String code) =>
      throwsA(isA<HealthApiException>().having((e) => e.code, 'code', code));

  group('قواعد الإدخال', () {
    test('اسم المستخدم والبريد والهاتف', () {
      expect(CredentialRules.checkUsername('Yasmin_1'), isNull);
      for (final bad in ['ab', '1abc', 'a b c', 'ياسمين', 'a' * 31]) {
        expect(
            CredentialRules.checkUsername(bad), CredentialIssue.usernameFormat,
            reason: bad);
      }
      expect(CredentialRules.checkEmail('a.b+c@mail.example.ly'), isNull);
      for (final bad in [
        'a@b',
        'a@b..c',
        'a b@c.ly',
        '@c.ly',
        'a@c.ly,x@y.z'
      ]) {
        expect(CredentialRules.checkEmail(bad), isNotNull, reason: bad);
      }
      expect(CredentialRules.phone('+218', '091 234-5678'), '+218912345678');
      expect(CredentialRules.phone('+218', '٠٩١٢٣٤٥٦٧٨'), '+218912345678');
      expect(CredentialRules.phone('+218', '+20 100 1234567'), '+201001234567');
      expect(
          CredentialRules.phone('+218', '0020 100 1234567'), '+201001234567');
      expect(CredentialRules.checkPhone('+218', '123'),
          CredentialIssue.phoneFormat);
    });

    test('قوة كلمة المرور: الشائع واسم المستخدم والتكرار ضعيفة', () {
      for (final bad in [
        'short',
        'Password123',
        'aaaaaaaaaaaaaa',
        'yasmin-is-here-1'
      ]) {
        expect(CredentialRules.strength(bad, username: 'yasmin'),
            PasswordStrength.weak,
            reason: bad);
      }
      expect(CredentialRules.strength('green river stone lamp'),
          PasswordStrength.strong);
    });

    test('كلمة المرور المؤقتة عشوائية وتقبلها القواعد', () {
      final made = {
        for (var i = 0; i < 200; i++) CredentialRules.temporaryPassword()
      };
      expect(made, hasLength(200));
      for (final password in made) {
        expect(CredentialRules.checkNewPassword(password), isNull,
            reason: password);
        expect(password, isNot(matches(RegExp('[0O1lIi]'))));
      }
      expect(CredentialRules.temporaryPassword(Random(1)),
          CredentialRules.temporaryPassword(Random(1)));
    });
  });

  group('التسجيل والتحقق', () {
    RegistrationRequest request({String user = 'salma', String? email}) =>
        RegistrationRequest(
          username: user,
          email: email ?? '$user@example.test',
          phone: '+218912345678',
          password: 'green-river-9',
          acceptedAt: now,
        );

    test('حساب جديد لا يدخل قبل تأكيد البريد', () async {
      final auth = create();
      await auth.restore();
      await auth.register(request());
      expect(auth.stage, AuthStage.verifyingEmail);
      expect(auth.activeAccountId, isNull);
      expect(store.session, isNull);

      await expectLater(auth.verifyEmail('000000'), failsWith('OTP_INVALID'));
      await auth.verifyEmail('583921');
      expect(auth.stage, AuthStage.signedOut);
      expect(auth.suggestedUsername, 'salma');
      await auth.login(username: 'salma', password: 'green-river-9');
      expect(auth.activeAccountId, isNotNull);
      auth.dispose();
    });

    test('الرمز لمرة واحدة، والجديد يلغي القديم', () async {
      final auth = create();
      await auth.restore();
      await auth.register(request());
      final first = auth.challenge!;
      await auth.resendCode();
      expect(auth.challenge!.id, isNot(first.id));
      await expectLater(auth.api.verifyEmail(first, '583921'),
          failsWith('CHALLENGE_NOT_FOUND'));
      final second = auth.challenge!;
      await auth.verifyEmail('583921');
      await expectLater(auth.api.verifyEmail(second, '583921'),
          failsWith('CHALLENGE_NOT_FOUND'));
      auth.dispose();
    });

    test('محاولات كثيرة تقفل الرمز', () async {
      final auth = create();
      await auth.restore();
      await auth.register(request());
      for (var i = 0; i < 5; i++) {
        await expectLater(
            auth.verifyEmail('11111$i'), failsWith('OTP_INVALID'));
      }
      await expectLater(auth.verifyEmail('583921'), failsWith('OTP_LOCKED'));
      auth.dispose();
    });

    test('اسم أو بريد مكرر: خطأ عند الحقل نفسه', () async {
      final auth = create();
      await auth.restore();
      await expectLater(
          auth.register(request(user: 'yasmin')),
          throwsA(isA<HealthApiException>().having(
              (e) => e.fieldErrors, 'fields', {'username': 'USERNAME_TAKEN'})));
      await expectLater(
          auth.register(request(email: 'y@example.test')),
          throwsA(isA<HealthApiException>().having(
              (e) => e.fieldErrors, 'fields', {'email': 'EMAIL_TAKEN'})));
      expect(auth.stage, AuthStage.signedOut);
      expect(await auth.api.usernameAvailable('yasmin'), isFalse);
      expect(await auth.api.usernameAvailable('salma'), isTrue);
      auth.dispose();
    });

    test('دخول بحساب غير مؤكد يفتح شاشة الرمز', () async {
      server.users['yasmin']!
        ..verified = false
        ..status = 'pending_verification';
      final auth = await signedIn();
      expect(auth.stage, AuthStage.verifyingEmail);
      expect(auth.challenge!.maskedEmail, isNotNull);
      expect(auth.activeAccountId, isNull);
      auth.dispose();
    });
  });

  group('الجلسة', () {
    test('دخول ناجح يُحفظ بلا كلمة المرور، ويُستعاد', () async {
      final auth = await signedIn();
      expect(auth.account!.username, 'yasmin');
      expect(store.session!.encode(), isNot(contains('Long-Enough-1')));
      expect('${store.session!.tokens}', isNot(contains('a1')));
      auth.dispose();
      final again = create();
      await again.restore();
      expect(again.activeAccountId, 'u1');
      again.dispose();
    });

    test('خطأ واحد لاسم مجهول ولكلمة خاطئة', () async {
      final auth = create();
      await auth.restore();
      await expectLater(auth.login(username: 'nobody', password: 'x'),
          failsWith('INVALID_CREDENTIALS'));
      await expectLater(auth.login(username: 'yasmin', password: 'x'),
          failsWith('INVALID_CREDENTIALS'));
      auth.dispose();
    });

    test('«أبقني مسجّلاً» غير مختارة: لا شيء يُحفظ', () async {
      final auth = create();
      await auth.restore();
      await auth.login(
          username: 'yasmin', password: 'Long-Enough-1', remember: false);
      expect(auth.signedIn, isTrue);
      now = now.add(const Duration(hours: 1));
      await apiFor(auth)
          .request('GET', 'anything')
          .then((_) {}, onError: (_) {});
      expect(server.refreshes, 1);
      expect(store.session, isNull, reason: 'ولا بعد تجديد الرمز');
      auth.dispose();
    });

    test('حساب موقوف لا يدخل', () async {
      server.users['yasmin']!.status = 'suspended';
      final auth = create();
      await auth.restore();
      await expectLater(
          auth.login(username: 'yasmin', password: 'Long-Enough-1'),
          failsWith('ACCOUNT_SUSPENDED'));
      expect(auth.activeAccountId, isNull);
      auth.dispose();
    });

    test('رمز قارب الانتهاء يُجدَّد مرة واحدة لطلبات متزامنة', () async {
      final auth = await signedIn();
      server.route = (request, user) async =>
          FakeAccountServer.ok({'user': user?.username});
      now = now.add(const Duration(minutes: 15));
      final api = apiFor(auth);
      final results = await Future.wait([
        for (var i = 0; i < 6; i++) api.request('GET', 'item/$i'),
      ]);
      expect(results, everyElement({'user': 'yasmin'}));
      expect(server.refreshes, 1);
      auth.dispose();
    });

    test('رمز رفضه الخادم قبل موعده: تجديد ثم إعادة الطلب بجسمه', () async {
      final auth = await signedIn();
      server
        ..access.clear()
        ..route = (request, user) async => FakeAccountServer.ok(
            {'user': user?.username, 'body': request.body});
      final data = await apiFor(auth).request('PUT', 'item', body: {'a': 1});
      expect(data, {'user': 'yasmin', 'body': '{"a":1}'});
      expect(server.refreshes, 1);
      auth.dispose();
    });

    test('جلسة أُلغيت من جهاز آخر: خروج مع السبب، ولا حلقة تجديد', () async {
      final auth = await signedIn();
      server.revokeAll('yasmin');
      await expectLater(apiFor(auth).request('GET', 'item'),
          throwsA(isA<HealthApiException>()));
      expect(auth.stage, AuthStage.signedOut);
      expect(auth.signOutReason, SignOutReason.revoked);
      expect(store.session, isNull);
      expect(server.refreshes, 1);
      auth.dispose();
    });

    test('انقطاع الإنترنت أثناء التجديد لا يُخرج المستخدم', () async {
      final auth = await signedIn();
      now = now.add(const Duration(hours: 2));
      server.offline = true;
      await expectLater(
          apiFor(auth).request('GET', 'item'),
          throwsA(isA<HealthApiException>()
              .having((e) => e.kind, 'kind', HealthApiErrorKind.network)));
      expect(auth.signedIn, isTrue);
      expect(store.session, isNotNull);
      auth.dispose();
    });

    test('بلا إنترنت طويلاً: حساب الأسطول 3 أيام والشخصي 30', () async {
      for (final (managed, days, allowed) in [
        (false, 29, true),
        (false, 31, false),
        (true, 2, true),
        (true, 4, false),
      ]) {
        server = FakeAccountServer(users: [
          FakeUser('u1', 'yasmin', 'Long-Enough-1', managed: managed)
        ]);
        now = DateTime.utc(2026, 12, 17);
        store = MemorySessionStore();
        (await signedIn()).dispose();
        server.offline = true;
        now = now.add(Duration(days: days));
        final auth = create();
        await auth.restore();
        expect(auth.signedIn, allowed, reason: 'managed=$managed days=$days');
        if (!allowed) {
          expect(auth.signOutReason, SignOutReason.offlineTooLong);
        }
        await pumpEventQueue();
        auth.dispose();
      }
    });

    test('غاب طويلاً وعاد والإنترنت متاح: يؤكد الخادم بلا كلمة مرور', () async {
      (await signedIn()).dispose();
      now = now.add(const Duration(days: 60));
      final auth = create();
      await auth.restore();
      expect(auth.signedIn, isTrue);
      expect(store.session!.confirmedAt, now);
      auth.dispose();
    });

    test('بقي مفتوحاً بلا إنترنت بعد المهلة: يُغلق عند العودة إليه', () async {
      final auth = await signedIn();
      server.offline = true;
      now = now.add(const Duration(days: 31));
      await auth.refreshAccount();
      expect(auth.signOutReason, SignOutReason.offlineTooLong);
      auth.dispose();
    });

    test('الخروج يمسح الجهاز ولو تعذّر الخادم، والكل يلغي الجميع', () async {
      final auth = await signedIn();
      server.offline = true;
      await auth.logout();
      expect(store.session, isNull);
      expect(auth.stage, AuthStage.signedOut);
      server.offline = false;
      await auth.login(username: 'yasmin', password: 'Long-Enough-1');
      await auth.logoutAll();
      expect(server.access.values, isNot(contains('yasmin')));
      expect(store.session, isNull);
      auth.dispose();
    });

    test('الخروج يُبقي بيانات الهاتف، ويمسحها إن اختار المستخدم', () async {
      final auth = await signedIn();
      await auth.logout();
      expect(auth.takeErase('u1'), isFalse);
      await auth.login(username: 'yasmin', password: 'Long-Enough-1');
      await auth.logout(erase: true);
      expect(auth.takeErase('u2'), isFalse);
      expect(auth.takeErase('u1'), isTrue);
      await auth.login(username: 'yasmin', password: 'Long-Enough-1');
      await auth.logoutAll(erase: true);
      expect(auth.takeErase('u1'), isTrue);

      // فشل الخروج من كل الأجهزة لا يمسح شيئاً.
      await auth.login(username: 'yasmin', password: 'Long-Enough-1');
      server.offline = true;
      await expectLater(
          auth.logoutAll(erase: true), throwsA(isA<HealthApiException>()));
      expect(auth.signedIn, isTrue);
      expect(auth.takeErase('u1'), isFalse);
      auth.dispose();
    });

    test('حذف الحساب: بكلمة المرور، ثم خروج نهائي', () async {
      final auth = await signedIn();
      await expectLater(
          auth.deleteAccount('wrong'), failsWith('WRONG_PASSWORD'));
      expect(auth.signedIn, isTrue);
      expect(store.session, isNotNull);
      expect(auth.takeErase('u1'), isFalse);

      await auth.deleteAccount('Long-Enough-1');
      expect(auth.stage, AuthStage.signedOut);
      expect(auth.signOutReason, SignOutReason.deleted);
      expect(store.session, isNull);
      expect(auth.takeErase('u2'), isFalse);
      expect(auth.takeErase('u1'), isTrue);
      expect(auth.takeErase('u1'), isFalse, reason: 'مرة واحدة');
      await expectLater(
          auth.login(username: 'yasmin', password: 'Long-Enough-1'),
          failsWith('INVALID_CREDENTIALS'));
      auth.dispose();
    });

    test('حذف الحساب: رفض أو انقطاع أو مسار غائب لا يغيّر شيئاً', () async {
      final auth = await signedIn();
      Future<void> refused() async {
        await expectLater(auth.deleteAccount('Long-Enough-1'),
            throwsA(isA<HealthApiException>()));
        expect(auth.signedIn, isTrue);
        expect(store.session, isNotNull);
        expect(auth.takeErase('u1'), isFalse);
      }

      server.users['yasmin']!.memberships = [membershipJson('f1')];
      await refused();
      server.users['yasmin']!.memberships = [];
      server.supportsDeletion = false;
      await refused();
      server.offline = true;
      server.requests.clear();
      await refused();
      expect(server.requests.where((r) => r.method == 'DELETE'), hasLength(1),
          reason: 'لا إعادة تلقائية لطلب حذف');
      auth.dispose();
    });

    test('إيقاف الحساب أثناء الاستخدام يُخرجه', () async {
      final auth = await signedIn();
      server.route =
          (_, __) async => FakeAccountServer.fail(403, 'ACCOUNT_SUSPENDED');
      await expectLater(apiFor(auth).request('GET', 'item'),
          throwsA(isA<HealthApiException>()));
      expect(auth.signOutReason, SignOutReason.suspended);
      auth.dispose();
    });
  });

  group('الرمز لا يتسرب', () {
    test('يُرسل إلى خادم DriveScope وحده', () async {
      final auth = await signedIn();
      server.route = (_, __) async => FakeAccountServer.ok({});
      final client = SessionHttpClient(
          credentials: auth,
          accountId: 'u1',
          baseUrl: testBase,
          inner: server.client());
      for (final (url, sent) in [
        ('$testBase/item', true),
        ('https://tile.openstreetmap.org/1/1/1.png', false),
        ('https://api.example.test.evil.test/api/item', false),
        ('http://api.example.test/api/item', false),
        ('https://api.example.test/other', false),
        ('https://api.example.test/apix/item', false),
      ]) {
        await client.get(Uri.parse(url));
        expect(server.requests.last.headers.containsKey('Authorization'), sent,
            reason: url);
      }
      auth.dispose();
    });

    test('طلب بدأ لحساب لا يُكمل لحساب آخر', () async {
      final auth = await signedIn();
      final gate = Completer<void>();
      server.route = (_, __) async {
        await gate.future;
        return FakeAccountServer.ok({'secret': 'yasmin'});
      };
      final api = apiFor(auth);
      final pending = api.request('GET', 'slow');
      final outcome = expectLater(pending, throwsA(isA<HealthApiException>()));
      await pumpEventQueue();
      await auth.logout();
      await auth.login(username: 'omar', password: 'Other-Pass-22');
      gate.complete();
      await outcome;
      // العميل القديم لا يعمل برمز الحساب الجديد.
      server.route =
          (_, user) async => FakeAccountServer.ok({'user': user?.username});
      await expectLater(
          api.request('GET', 'x'), throwsA(isA<HealthApiException>()));
      expect(await apiFor(auth).request('GET', 'x'), {'user': 'omar'});
      auth.dispose();
    });

    test('تبديل الحساب أثناء التجديد لا يخلط الرموز', () async {
      final auth = await signedIn();
      now = now.add(const Duration(hours: 1));
      final api = apiFor(auth);
      final pending =
          api.request('GET', 'x').then((_) => 'ok', onError: (_) => 'rejected');
      await auth.logout();
      await auth.login(username: 'omar', password: 'Other-Pass-22');
      expect(await pending, 'rejected');
      expect(auth.account!.username, 'omar');
      expect(store.session!.account.id, 'u2');
      auth.dispose();
    });

    test('HTTP غير مشفّر مرفوض', () {
      final api = HealthBackendApi(
          baseUrl: 'http://api.example.test/api', client: server.client());
      expect(() => api.request('POST', 'auth/login', body: {'password': 'x'}),
          throwsA(isA<HealthApiException>()));
      expect(server.requests, isEmpty);
    });
  });

  group('كلمة المرور', () {
    test('استعادة: نفس الرد لحساب غير موجود، ثم رمز وكلمة جديدة', () async {
      final auth = create();
      await auth.restore();
      final missing = await auth.api.forgotPassword('nobody');
      final real = await auth.api.forgotPassword('yasmin');
      expect(missing.maskedEmail, isNull);
      expect(real.maskedEmail, isNull);
      final token = await auth.api.verifyResetCode(real, '583921');
      await auth.api.resetPassword(token, 'brand-new-pass-7');
      await expectLater(
          auth.login(username: 'yasmin', password: 'Long-Enough-1'),
          failsWith('INVALID_CREDENTIALS'));
      await auth.login(username: 'yasmin', password: 'brand-new-pass-7');
      expect(auth.signedIn, isTrue);
      auth.dispose();
    });

    test('كلمة مؤقتة: لا دخول قبل تغييرها', () async {
      server.users['driver'] = FakeUser('d1', 'driver', 'Temp-Pass-2345',
          managed: true, mustChange: true);
      final auth = await signedIn('driver', 'Temp-Pass-2345');
      expect(auth.stage, AuthStage.changingPassword);
      expect(auth.activeAccountId, isNull);
      await expectLater(
          auth.changePassword(current: 'wrong', next: 'my-own-pass-88'),
          failsWith('WRONG_PASSWORD'));
      expect(auth.stage, AuthStage.changingPassword,
          reason: 'كلمة خاطئة ليست انتهاء جلسة');
      await auth.changePassword(
          current: 'Temp-Pass-2345', next: 'my-own-pass-88');
      expect(auth.activeAccountId, 'd1');
      auth.dispose();
    });
  });

  group('بيانات الهاتف لكل حساب', () {
    test('حسابان لا يريان بيانات بعضهما، والمظهر مشترك', () async {
      const a = AccountStorage('u1'), b = AccountStorage('u2');
      const device = AccountStorage.device();
      await (await a.prefs()).setString('trips', 'A');
      await (await b.prefs()).setString('trips', 'B');
      await (await a.prefs()).setString('app_theme_mode_v1', 'dark');
      expect((await a.prefs()).getString('trips'), 'A');
      expect((await b.prefs()).getString('trips'), 'B');
      expect((await device.prefs()).getString('trips'), isNull);
      expect((await b.prefs()).getString('app_theme_mode_v1'), 'dark');
      expect((await a.prefs()).getKeys(), {'trips', 'app_theme_mode_v1'});
      await (await a.prefs()).clear();
      expect((await a.prefs()).getString('trips'), isNull);
      expect((await b.prefs()).getString('trips'), 'B');
      final all = await SharedPreferences.getInstance();
      expect(all.getKeys().join(), isNot(contains('u1')),
          reason: 'معرّف الحساب لا يظهر في المفاتيح');
    });

    test('محو بيانات حساب محذوف لا يمس غيره', () async {
      final root = await Directory.systemTemp.createTemp('acct');
      addTearDown(() => root.delete(recursive: true));
      AccountStorage of(String id) =>
          AccountStorage(id, baseDirectory: () async => root);
      Future<File> route(String id) async =>
          File('${(await of(id).directory()).path}/trip_routes/v/t.csv')
              .create(recursive: true);
      final gone = await route('u1'), kept = await route('u2');
      await (await of('u1').prefs()).setString('trips', 'A');
      await (await of('u2').prefs()).setString('trips', 'B');
      await (await of('u1').prefs()).setString('app_theme_mode_v1', 'dark');

      final late = await of('u1').prefs();
      await of('u1').erase();
      expect(await late.setString('trips', 'late'), isFalse,
          reason: 'كتابة متأخرة لا تعيد البيانات');
      final all = await SharedPreferences.getInstance();
      expect(
          all.getKeys().where((k) => k.startsWith(of('u1').prefix)), isEmpty);
      expect(gone.existsSync(), isFalse);
      expect((await of('u2').prefs()).getString('trips'), 'B');
      expect(kept.existsSync(), isTrue);
      expect(all.getString('app_theme_mode_v1'), 'dark');

      of('u1').open();
      expect(await late.setString('trips', 'new'), isTrue);

      // بيانات الهاتف بلا حساب لا تُمحى من هنا.
      await all.setString('selected_vehicle_v1', 'x');
      await const AccountStorage.device().erase();
      expect(all.getString('selected_vehicle_v1'), 'x');
    });

    test('بيانات ما قبل الحساب تُنقل بعد الموافقة فقط', () async {
      final root = await Directory.systemTemp.createTemp('acct');
      addTearDown(() => root.delete(recursive: true));
      final route = File('${root.path}/trip_routes/v/t.csv');
      await route.create(recursive: true);
      SharedPreferences.setMockInitialValues({
        'selected_vehicle_v1': '{"id":"x"}',
        'trip_log.v1': <String>['1', '2'],
        'app_theme_mode_v1': 'dark',
      });
      AccountStorage of(String id) =>
          AccountStorage(id, baseDirectory: () async => root);
      expect(await of('u1').shouldOfferDeviceData(), isTrue);
      await of('u1').declineDeviceData();
      expect(await of('u1').shouldOfferDeviceData(), isFalse);
      expect((await of('u1').prefs()).getString('selected_vehicle_v1'), isNull);

      expect(await of('u2').shouldOfferDeviceData(), isTrue);
      await of('u2').claimDeviceData();
      final mine = await of('u2').prefs();
      expect(mine.getString('selected_vehicle_v1'), '{"id":"x"}');
      expect(mine.getStringList('trip_log.v1'), ['1', '2']);
      final all = await SharedPreferences.getInstance();
      expect(all.containsKey('selected_vehicle_v1'), isFalse);
      expect(all.getString('app_theme_mode_v1'), 'dark');
      expect(route.existsSync(), isFalse);
      expect(
          File('${(await of('u2').directory()).path}/trip_routes/v/t.csv')
              .existsSync(),
          isTrue);
      expect(await of('u3').shouldOfferDeviceData(), isFalse);
    });
  });

  test('رد الخادم الحالي بلا حساب لا يُعدّ حساباً', () async {
    // `GET auth/me` على الخادم الحالي يعيد {} لمن لا جلسة له.
    expect(UserAccount.fromJson(const <String, dynamic>{}), isNull);
    expect(AccountStatus.parse('something_new'), AccountStatus.disabled);
    expect(StoredSession.decode('{"v":1}'), isNull);
    expect(StoredSession.decode('{'), isNull);
  });

  test('عميل بلا حساب لا يرسل رمزاً ولا يعمل بعد دخول حساب', () async {
    final auth = create();
    await auth.restore();
    server.route = (_, __) async => FakeAccountServer.ok({});
    final anonymous = SessionHttpClient(
        credentials: auth,
        accountId: null,
        baseUrl: testBase,
        inner: server.client());
    await anonymous.get(Uri.parse('$testBase/item'));
    expect(server.requests.last.headers, isNot(contains('Authorization')));
    await auth.login(username: 'yasmin', password: 'Long-Enough-1');
    await expectLater(anonymous.get(Uri.parse('$testBase/item')),
        throwsA(isA<http.ClientException>()));
    auth.dispose();
  });
}
