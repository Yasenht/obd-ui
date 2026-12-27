import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/session_store.dart';
import '../models/account.dart';
import '../services/auth_api.dart';
import '../services/health_backend_api.dart';
import '../services/session_http_client.dart';

enum AuthStage {
  restoring,
  signedOut,

  /// حساب بريده غير مؤكد: [AuthController.challenge] ينتظر الرمز.
  verifyingEmail,

  /// دخل بكلمة مرور مؤقتة: لا شيء متاح قبل تغييرها.
  changingPassword,
  signedIn,
}

/// لماذا خرج المستخدم دون أن يطلب.
enum SignOutReason {
  expired,
  revoked,
  suspended,
  disabled,
  offlineTooLong,

  /// حذف المستخدم حسابه بنفسه.
  deleted,
}

/// لا تطبيق بلا حساب: قرار المالك (2026-12-17) بعد أن صار الخادم يتطلبه.
///
/// `--dart-define=AUTH_REQUIRED=false` يعيده اختيارياً دون تعديل الكود.
const bool kAuthRequired =
    bool.fromEnvironment('AUTH_REQUIRED', defaultValue: true);

/// الجلسة الحالية: الدخول والخروج والتجديد والاستعادة.
///
/// لا يحفظ كلمة المرور ولا يسجّلها، ولا يرسل الرموز إلا إلى خادم DriveScope.
class AuthController extends ChangeNotifier implements SessionCredentials {
  AuthController({
    SessionStore? store,
    HealthBackendApi? publicApi,
    HealthBackendApi Function(AuthController auth)? protectedApi,
    DateTime Function()? clock,
  })  : _store = store ?? SecureSessionStore(),
        _now = clock ?? DateTime.now {
    final open = publicApi ?? HealthBackendApi();
    api = AuthApi(
      public: open,
      clock: _now,
      protected: () => protectedApi != null
          ? protectedApi(this)
          : HealthBackendApi(
              baseUrl: open.baseUrl,
              client: SessionHttpClient(
                  credentials: this,
                  inner: _http,
                  accountId: account?.id,
                  baseUrl: open.baseUrl),
            ),
    );
  }

  /// يُجدَّد الرمز قبل انتهائه بهذا الهامش.
  static const Duration _renewMargin = Duration(seconds: 45);

  /// أقصى مدة عمل بلا تأكيد من الخادم. أقصر لحسابات الأسطول: سائق أُلغي وصوله
  /// لا يبقى داخلاً بمجرد إطفاء الإنترنت.
  static const Duration personalOffline = Duration(days: 30);
  static const Duration fleetOffline = Duration(days: 3);

  final SessionStore _store;
  final http.Client _http = http.Client();
  final DateTime Function() _now;
  late final AuthApi api;

  AuthStage _stage = AuthStage.restoring;
  AuthStage get stage => _stage;
  UserAccount? _account;
  UserAccount? get account => _account;
  OtpChallenge? _challenge;
  OtpChallenge? get challenge => _challenge;
  SignOutReason? _reason;
  SignOutReason? get signOutReason => _reason;

  /// اسم المستخدم لملء شاشة الدخول بعد التأكيد أو الاستعادة.
  String? _suggestedUsername;
  String? get suggestedUsername => _suggestedUsername;

  AuthTokens? _tokens;
  DateTime? _confirmedAt;
  bool _remember = true;
  Future<String?>? _renewing;
  bool _disposed = false;

  bool get signedIn => _stage == AuthStage.signedIn;

  /// فُتحت شاشة الترحيب في هذا التشغيل. هنا لا في الهاتف: تظهر من جديد كلما
  /// فُتح التطبيق، ولا تتكرر عند الدخول أو تبديل الحساب.
  bool welcomeOpened = false;

  /// معرّف الحساب الذي تُفتح بياناته. null = بلا حساب.
  String? get activeAccountId => signedIn ? _account?.id : null;

  /// الخادم يستيقظ منذ [_wakeNotice]: تعرض الشاشة «جارٍ الاتصال بالخادم…».
  final ValueNotifier<bool> waking = ValueNotifier(false);
  static const Duration _wakeNotice = Duration(seconds: 3);
  static const Duration _staysAwake = Duration(minutes: 10);
  DateTime? _awakeAt;
  Future<void>? _wake;

  /// ينتظر استيقاظ الخادم قبل الدخول والتسجيل، حتى لا تنتهي مهلة الطلب نفسه.
  Future<void> wakeServer() {
    final at = _awakeAt;
    if (at != null && _now().difference(at) < _staysAwake) {
      return Future.value();
    }
    return _wake ??= () async {
      final slow = Timer(_wakeNotice, () {
        if (!_disposed) waking.value = true;
      });
      try {
        if (await api.wake()) _awakeAt = _now();
      } finally {
        slow.cancel();
        _wake = null;
        if (!_disposed) waking.value = false;
      }
    }();
  }

  void _set(AuthStage stage) {
    _stage = stage;
    if (!_disposed) notifyListeners();
  }

  // ---- الاستعادة ----

  Future<void> restore() async {
    final stored = await _store.read();
    if (_disposed || _stage != AuthStage.restoring) return;
    if (stored == null) return _set(AuthStage.signedOut);
    _tokens = stored.tokens;
    _account = stored.account;
    _confirmedAt = stored.confirmedAt;
    if (_offlineTooLong) {
      // ربما الإنترنت متاح الآن: يؤكد الخادم الحساب بدل طلب كلمة المرور.
      try {
        await renew(stored.account.id, stored.tokens.access);
      } on HealthApiException {
        // بلا إنترنت.
      }
      // انتهت الجلسة أثناء السؤال، أو أكدها الخادم فدخلت.
      if (_disposed || _stage != AuthStage.restoring) return;
      if (_offlineTooLong) return _end(SignOutReason.offlineTooLong);
    }
    _enter(_account!);
    // تأكيد في الخلفية: قد يكون الحساب أُوقف أو تغيّرت صلاحياته.
    unawaited(refreshAccount());
  }

  bool get _offlineTooLong {
    final at = _confirmedAt, account = _account;
    if (at == null || account == null) return true;
    final limit = account.type == AccountType.fleetManaged
        ? fleetOffline
        : personalOffline;
    return _now().toUtc().difference(at) > limit;
  }

  /// الوجهة بحسب حالة الحساب: لا يدخل إلا حساب نشط مؤكد بكلمة مرور دائمة.
  void _enter(UserAccount account) {
    _account = account;
    _reason = null;
    _set(switch (account.status) {
      AccountStatus.active => account.mustChangePassword
          ? AuthStage.changingPassword
          : AuthStage.signedIn,
      _ => AuthStage.signedOut,
    });
  }

  Future<void> _accept(AuthGrant grant) async {
    _tokens = grant.tokens;
    _confirmedAt = _now().toUtc();
    _challenge = null;
    _suggestedUsername = null;
    if (grant.account.status != AccountStatus.active) {
      await _end(grant.account.status == AccountStatus.suspended
          ? SignOutReason.suspended
          : SignOutReason.disabled);
      return;
    }
    _account = grant.account;
    await _save();
    _enter(grant.account);
  }

  Future<void> _save() async {
    final tokens = _tokens, account = _account, at = _confirmedAt;
    if (!_remember || tokens == null || account == null || at == null) return;
    try {
      await _store.write(
          StoredSession(tokens: tokens, account: account, confirmedAt: at));
    } on Exception catch (error) {
      // الجلسة تعمل الآن، وسيُطلب الدخول عند الفتح التالي.
      debugPrint('AuthController: session not saved (${error.runtimeType})');
    }
  }

  // ---- التسجيل والتحقق ----

  Future<void> register(RegistrationRequest request) async {
    await wakeServer();
    final challenge = await api.register(request);
    _challenge = challenge;
    _suggestedUsername = request.username;
    _set(AuthStage.verifyingEmail);
  }

  Future<void> verifyEmail(String code) async {
    await api.verifyEmail(_challenge!, code);
    _challenge = null;
    _set(AuthStage.signedOut);
  }

  Future<void> resendCode() async {
    _challenge = await api.resend(_challenge!);
    _set(_stage);
  }

  Future<void> correctEmail(String email) async {
    _challenge = await api.correctEmail(_challenge!, email);
    _set(_stage);
  }

  void cancelVerification() {
    _challenge = null;
    _set(AuthStage.signedOut);
  }

  // ---- الدخول والخروج ----

  Future<void> login(
      {required String username,
      required String password,
      bool remember = true}) async {
    _remember = remember;
    _reason = null;
    await wakeServer();
    try {
      await _accept(await api.login(
          username: username, password: password, remember: remember));
      if (!remember) await _store.clear();
    } on HealthApiException catch (error) {
      if (error.code != 'EMAIL_NOT_VERIFIED') rethrow;
      // حساب صحيح لم يؤكد بريده: إلى شاشة الرمز.
      _challenge = api.challengeOf(error.details, OtpPurpose.emailVerification);
      _suggestedUsername = username;
      _set(AuthStage.verifyingEmail);
    }
  }

  /// يفعّل حساب عضو أسطول برمز الدعوة ويدخل به.
  Future<void> acceptInvitation(
      {required String username,
      required String code,
      required String password}) async {
    _remember = true;
    _reason = null;
    await wakeServer();
    await _accept(await api.acceptInvitation(
        username: username, code: code, password: password));
  }

  /// يخرج من هذا الجهاز دائماً، ولو تعذّر إبلاغ الخادم.
  ///
  /// [erase]: اختار المستخدم مسح بيانات حسابه من هذا الهاتف أيضاً.
  Future<void> logout({bool erase = false}) async {
    final refresh = _tokens?.refresh;
    if (erase) _eraseAccountId = _account?.id;
    await _end(null);
    if (refresh == null) return;
    try {
      await api.logout(refresh);
    } on HealthApiException catch (error) {
      debugPrint('AuthController: remote logout failed (${error.kind.name})');
    }
  }

  /// يلغي كل الجلسات على الخادم أولاً: فشله يُعرض ولا يُدّعى نجاحه.
  Future<void> logoutAll({bool erase = false}) async {
    await api.logoutAll();
    if (erase) _eraseAccountId = _account?.id;
    await _end(null);
  }

  String? _eraseAccountId;

  /// هل تُمسح بيانات هذا الحساب من الهاتف بعد خروجه (حُذف، أو طلب المستخدم
  /// ذلك عند الخروج)؟ يُجاب مرة واحدة.
  bool takeErase(String? accountId) {
    if (accountId == null || _eraseAccountId != accountId) return false;
    _eraseAccountId = null;
    return true;
  }

  /// يحذف الحساب على الخادم أولاً. إن رفض أو تعذّر فلا يتغير شيء على الهاتف.
  Future<void> deleteAccount(String password) async {
    final id = _account?.id;
    if (id == null) return;
    await api.deleteAccount(password);
    if (_account?.id != id) return;
    _eraseAccountId = id;
    await _end(SignOutReason.deleted);
  }

  Future<void> _end(SignOutReason? reason) async {
    _tokens = null;
    _account = null;
    _confirmedAt = null;
    _challenge = null;
    _renewing = null;
    _reason = reason;
    _set(AuthStage.signedOut);
    await _store.clear();
  }

  // ---- كلمة المرور ----

  Future<OtpChallenge> forgotPassword(String identifier) async {
    await wakeServer();
    return api.forgotPassword(identifier);
  }

  Future<void> changePassword(
          {required String current, required String next}) async =>
      _accept(await api.changePassword(current: current, next: next));

  // ---- الحساب ----

  Future<void> refreshAccount() async {
    final id = _account?.id;
    if (id == null) return;
    try {
      _adopt(id, await api.me());
    } on HealthApiException catch (error) {
      // بلا إنترنت: تستمر الجلسة المحفوظة ضمن المهلة.
      debugPrint('AuthController: account not refreshed (${error.kind.name})');
      if (_account?.id == id && _offlineTooLong) {
        await _end(SignOutReason.offlineTooLong);
      }
    }
  }

  Future<void> updateProfile(
      {required String displayName, required String phone}) async {
    final id = _account?.id;
    if (id == null) return;
    _adopt(id, await api.updateProfile(displayName: displayName, phone: phone));
  }

  void _adopt(String id, UserAccount next) {
    // رد وصل بعد تبديل الحساب، أو يخص حساباً آخر.
    if (_account?.id != id || next.id != id) return;
    if (next.status != AccountStatus.active) {
      unawaited(_end(next.status == AccountStatus.suspended
          ? SignOutReason.suspended
          : SignOutReason.disabled));
      return;
    }
    _confirmedAt = _now().toUtc();
    _enter(next);
    unawaited(_save());
  }

  // ---- SessionCredentials ----

  @override
  bool isCurrent(String? accountId) =>
      accountId ==
      (_stage == AuthStage.changingPassword ? _account?.id : activeAccountId);

  @override
  Future<String?> accessTokenFor(String accountId) async {
    final tokens = _tokens;
    if (tokens == null || _account?.id != accountId) return null;
    if (!tokens.expiresWithin(_renewMargin, _now())) return tokens.access;
    try {
      return await renew(accountId, tokens.access);
    } on HealthApiException {
      // تعذّر التجديد الآن. الرمز الحالي يكفي ما دام لم ينتهِ.
      if (!tokens.expiresWithin(Duration.zero, _now())) return tokens.access;
      rethrow;
    }
  }

  @override
  Future<String?> renew(String accountId, String rejected) {
    final tokens = _tokens;
    if (tokens == null || _account?.id != accountId) return Future.value();
    // جدّده طلب آخر للتو.
    if (tokens.access != rejected) return Future.value(tokens.access);
    final running = _renewing;
    if (running != null) return running;
    late final Future<String?> future;
    future = _renew(accountId, tokens).whenComplete(() {
      if (identical(_renewing, future)) _renewing = null;
    });
    return _renewing = future;
  }

  Future<String?> _renew(String accountId, AuthTokens old) async {
    try {
      final result = await api.refresh(old.refresh);
      // خرج المستخدم أو بدّل حسابه أثناء التجديد: الرمز الجديد لا يُستخدم.
      if (_account?.id != accountId || !identical(_tokens, old)) return null;
      _tokens = result.tokens;
      _confirmedAt = _now().toUtc();
      await _save();
      if (result.account case final account?) _adopt(accountId, account);
      return _tokens?.access;
    } on HealthApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        if (_account?.id == accountId && identical(_tokens, old)) {
          await _end(_reasonOf(error.code));
        }
        return null;
      }
      rethrow;
    }
  }

  static SignOutReason _reasonOf(String? code) => switch (code) {
        'ACCOUNT_SUSPENDED' => SignOutReason.suspended,
        'ACCOUNT_DISABLED' => SignOutReason.disabled,
        'SESSION_REVOKED' || 'TOKEN_REUSED' => SignOutReason.revoked,
        _ => SignOutReason.expired,
      };

  /// الخادم يرفض الطلبات بلا حساب: بيانات الهاتف باقية، والمزامنة متوقفة.
  bool _signInRequired = false;
  bool get signInRequired => _signInRequired && _stage == AuthStage.signedOut;

  @override
  void onSignInRequired() {
    if (_signInRequired) return;
    _signInRequired = true;
    if (!_disposed) notifyListeners();
  }

  @override
  void onAccountDenied(String accountId, String code) {
    if (_account?.id != accountId) return;
    if (code == 'PASSWORD_CHANGE_REQUIRED') {
      if (_stage == AuthStage.signedIn) _set(AuthStage.changingPassword);
      return;
    }
    unawaited(_end(_reasonOf(code)));
  }

  @override
  void dispose() {
    _disposed = true;
    waking.dispose();
    _http.close();
    super.dispose();
  }
}
