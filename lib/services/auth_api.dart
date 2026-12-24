/// مسارات الحساب على الخادم، فوق [HealthBackendApi.request].
///
/// العقد في AUTHENTICATION_AND_FLEET_MANAGEMENT_BACKEND_REQUIREMENTS.md، ورد
/// الخادم في LOGIN_FRONTEND_GUIDE.md. المسارات تردّ على الخادم الحي منذ
/// 2026-12-17. 404 بلا رمز يعني مساراً غير منشور، ويُقال للمستخدم كما هو.
library;

import 'dart:io' show Platform;

import '../models/account.dart';
import 'health_backend_api.dart';

/// نتيجة دخول ناجح.
typedef AuthGrant = ({AuthTokens tokens, UserAccount account});

class AuthApi {
  AuthApi({
    required this.public,
    required this.protected,
    String? deviceName,
    DateTime Function()? clock,
  })  : deviceName = deviceName ?? _platformName,
        _now = clock ?? DateTime.now;

  /// بلا رمز: الدخول والتسجيل والاستعادة.
  final HealthBackendApi public;

  /// برمز الحساب الحالي.
  final HealthBackendApi Function() protected;
  final String deviceName;

  /// نوع الهاتف وإصدار نظامه فقط: يكفي لتمييز الأجهزة في قائمة الجلسات، ولا
  /// يحمل اسماً شخصياً أو معرّفاً.
  static String get _platformName {
    final version = RegExp(r'\d+(\.\d+)*')
            .firstMatch(Platform.operatingSystemVersion)
            ?.group(0) ??
        '';
    return switch (Platform.operatingSystem) {
      'ios' => 'iPhone • iOS $version',
      'android' => 'Android $version',
      final other => other,
    };
  }

  final DateTime Function() _now;

  static HealthApiException _invalid() => const HealthApiException(
        'استجابة الخادم لا تحتوي بيانات الحساب المتوقعة.',
        kind: HealthApiErrorKind.invalidResponse,
      );

  AuthGrant _grant(dynamic data) {
    final json = HealthBackendApi.mapOf(data);
    final tokens = AuthTokens.fromJson(json, _now());
    final account = UserAccount.fromJson(json['account']);
    if (tokens == null || account == null) throw _invalid();
    return (tokens: tokens, account: account);
  }

  OtpChallenge challengeOf(dynamic data, OtpPurpose purpose) =>
      OtpChallenge.fromJson(data, purpose, _now()) ?? (throw _invalid());

  /// يوقظ الخادم النائم: الاستضافة المجانية تحتاج نحو دقيقة. أي رد، ولو خطأ،
  /// يعني أنه مستيقظ. false = لا اتصال.
  Future<bool> wake() async {
    try {
      await public.request('GET', 'health/healthz',
          timeout: const Duration(seconds: 90), idempotent: false);
    } on HealthApiException catch (error) {
      return error.kind != HealthApiErrorKind.network &&
          error.kind != HealthApiErrorKind.timeout;
    }
    return true;
  }

  // ---- التسجيل والتحقق ----

  /// null = تعذّر السؤال الآن (الخادم يحسم عند التسجيل على أي حال).
  Future<bool?> usernameAvailable(String username) async {
    final data = await public.request('GET', 'auth/username-availability',
        query: {'username': username});
    final value = data is Map ? data['available'] : null;
    return value is bool ? value : null;
  }

  Future<OtpChallenge> register(RegistrationRequest request) async =>
      challengeOf(
          await public.request('POST', 'auth/register', body: request.toJson()),
          OtpPurpose.emailVerification);

  Future<void> verifyEmail(OtpChallenge challenge, String code) =>
      public.request('POST', 'auth/email/verify',
          body: {'challengeId': challenge.id, 'code': code});

  Future<OtpChallenge> correctEmail(
          OtpChallenge challenge, String email) async =>
      challengeOf(
          await public.request('POST', 'auth/email/change',
              body: {'challengeId': challenge.id, 'email': email}),
          OtpPurpose.emailVerification);

  Future<OtpChallenge> resend(OtpChallenge challenge) async => challengeOf(
      await public.request('POST', 'auth/otp/resend',
          body: {'challengeId': challenge.id}),
      challenge.purpose);

  // ---- الدخول والجلسة ----

  Future<AuthGrant> login(
          {required String username,
          required String password,
          required bool remember}) async =>
      _grant(await public.request('POST', 'auth/login', body: {
        'username': username,
        'password': password,
        'remember': remember,
        'deviceName': deviceName,
      }));

  /// عضو أسطول يختار كلمة مروره برمز الدعوة، ويدخل بها فوراً.
  ///
  /// لا يُعاد تلقائياً: الرمز لمرة واحدة، والإعادة بعد ضياع الرد تُرفض.
  Future<AuthGrant> acceptInvitation(
          {required String username,
          required String code,
          required String password}) async =>
      _grant(await public.request('POST', 'auth/invitations/accept',
          body: {
            'username': username,
            'code': code,
            'newPassword': password,
            'remember': true,
            'deviceName': deviceName,
          },
          idempotent: false));

  Future<({AuthTokens tokens, UserAccount? account})> refresh(
      String refreshToken) async {
    final json = HealthBackendApi.mapOf(await public
        .request('POST', 'auth/refresh', body: {'refreshToken': refreshToken}));
    final tokens = AuthTokens.fromJson(json, _now());
    if (tokens == null) throw _invalid();
    return (tokens: tokens, account: UserAccount.fromJson(json['account']));
  }

  Future<UserAccount> me() async =>
      UserAccount.fromJson(await protected().request('GET', 'auth/me')) ??
      (throw _invalid());

  Future<UserAccount> updateProfile(
          {required String displayName, required String phone}) async =>
      UserAccount.fromJson(await protected().request('PATCH', 'auth/me',
          body: {'displayName': displayName, 'phone': phone})) ??
      (throw _invalid());

  Future<void> logout(String refreshToken) =>
      public.request('POST', 'auth/logout',
          body: {'refreshToken': refreshToken},
          timeout: const Duration(seconds: 8));

  /// يحذف الحساب وبياناته على الخادم نهائياً، بعد تأكيد كلمة المرور.
  ///
  /// لا يُعاد تلقائياً: ضياع الرد لا يعني أن الحذف لم يحدث.
  Future<void> deleteAccount(String password) =>
      protected().request('DELETE', 'auth/me',
          body: {'password': password}, idempotent: false);

  Future<void> logoutAll() => protected().request('POST', 'auth/logout-all');

  Future<List<AccountSession>> sessions() async => [
        for (final json in HealthBackendApi.listOf(
            await protected().request('GET', 'auth/sessions')))
          if (AccountSession.fromJson(json) case final session?) session,
      ];

  Future<void> revokeSession(String id) =>
      protected().request('DELETE', 'auth/sessions/${Uri.encodeComponent(id)}');

  // ---- كلمة المرور ----

  Future<OtpChallenge> forgotPassword(String identifier) async => challengeOf(
      await public.request('POST', 'auth/password/forgot',
          body: {'identifier': identifier}),
      OtpPurpose.passwordReset);

  /// يعيد رمز إعادة تعيين قصير العمر، لمرة واحدة.
  Future<String> verifyResetCode(OtpChallenge challenge, String code) async {
    final json = HealthBackendApi.mapOf(await public.request(
        'POST', 'auth/password/verify',
        body: {'challengeId': challenge.id, 'code': code}));
    return textOrNull(json['resetToken']) ?? (throw _invalid());
  }

  Future<void> resetPassword(String resetToken, String password) =>
      public.request('POST', 'auth/password/reset',
          body: {'resetToken': resetToken, 'newPassword': password});

  /// الجلسات الأخرى تُلغى، ولهذا الجهاز رمزان جديدان.
  Future<AuthGrant> changePassword(
          {required String current, required String next}) async =>
      _grant(await protected().request('POST', 'auth/password/change',
          body: {'currentPassword': current, 'newPassword': next}));
}
