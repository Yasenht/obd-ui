import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../../controllers/auth_controller.dart';
import '../../data/account_storage.dart';
import '../../models/account.dart';
import '../../models/credential_rules.dart';
import '../../services/health_backend_api.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/auth/auth_form.dart';
import '../../widgets/auth/auth_strings.dart';
import '../../widgets/common.dart';
import 'terms_screen.dart';

enum _Page { login, register, recover, invitation }

/// مسار الحساب كاملاً: الدخول، وإنشاء الحساب، والرمز، والاستعادة، وكلمة المرور
/// الأولى. مرحلة الجلسة في [AuthController] هي التي تقرر الشاشة، لا العكس.
class AuthFlowScreen extends StatefulWidget {
  const AuthFlowScreen({super.key, required this.auth, this.onClose});

  final AuthController auth;

  /// null = الدخول إلزامي ولا رجوع.
  final VoidCallback? onClose;

  static Future<void> open(BuildContext context, AuthController auth) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (context) => AuthFlowScreen(
              auth: auth, onClose: () => Navigator.of(context).pop())));

  @override
  State<AuthFlowScreen> createState() => _AuthFlowScreenState();
}

class _AuthFlowScreenState extends State<AuthFlowScreen> {
  _Page _page = _Page.login;
  String? _notice;

  @override
  void initState() {
    super.initState();
    if (widget.auth.stage != AuthStage.changingPassword) {
      unawaited(widget.auth.wakeServer());
    }
    if (widget.onClose == null) unawaited(_findDeviceData());
  }

  /// من استعمل التطبيق قبل الحسابات: بياناته باقية وتُنقل بعد الدخول. بلا هذه
  /// الرسالة قد يظنها ضاعت ويحذف التطبيق.
  bool _hasDeviceData = false;

  Future<void> _findDeviceData() async {
    try {
      final prefs = await const AccountStorage.device().prefs();
      if (mounted && prefs.containsKey('selected_vehicle_v1')) {
        setState(() => _hasDeviceData = true);
      }
    } on Object catch (error) {
      debugPrint('AuthFlowScreen: device data unknown ($error)');
    }
  }

  void _go(_Page page, {String? notice}) => setState(() {
        _page = page;
        _notice = notice;
      });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.auth,
        builder: (context, _) {
          final s = AuthStrings.of(context);
          final auth = widget.auth;
          final verifying = auth.stage == AuthStage.verifyingEmail;
          final root = _page == _Page.login && !verifying;
          return PopScope(
            canPop: root && widget.onClose != null,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (verifying) auth.cancelVerification();
              _go(_Page.login);
            },
            child: MotionSwitcher(
              duration: AppMotion.page,
              child: KeyedSubtree(
                key: ValueKey('${auth.stage.name}-${_page.name}'),
                child: switch (auth.stage) {
                  AuthStage.changingPassword => FirstPasswordScreen(auth: auth),
                  AuthStage.verifyingEmail => OtpVerificationScreen(
                      auth: auth,
                      onVerified: () => _go(_Page.login, notice: s.verifiedNow),
                      onBack: () {
                        auth.cancelVerification();
                        _go(_Page.login);
                      },
                    ),
                  _ => switch (_page) {
                      _Page.login => LoginScreen(
                          auth: auth,
                          notice: _notice ??
                              switch (auth.signOutReason) {
                                final reason? => s.signedOut(reason),
                                null when _hasDeviceData => s.deviceDataSafe,
                                null => null,
                              },
                          noticeTone: _notice != null
                              ? StatusTone.healthy
                              : auth.signOutReason != null
                                  ? StatusTone.warning
                                  : StatusTone.info,
                          onRegister: () => _go(_Page.register),
                          onForgot: () => _go(_Page.recover),
                          onInvitation: () => _go(_Page.invitation),
                          onClose: widget.onClose,
                        ),
                      _Page.register => RegistrationScreen(
                          auth: auth, onBack: () => _go(_Page.login)),
                      _Page.invitation => InvitationScreen(
                          auth: auth, onBack: () => _go(_Page.login)),
                      _Page.recover => PasswordRecoveryScreen(
                          auth: auth,
                          onBack: () => _go(_Page.login),
                          onDone: () =>
                              _go(_Page.login, notice: s.passwordResetNow),
                        ),
                    },
                },
              ),
            ),
          );
        },
      );
}

/// إرسال واحد في المرة: يمنع التكرار ويحوّل خطأ الخادم إلى حالة تُعرض.
mixin _Submitting<T extends StatefulWidget> on State<T> {
  bool busy = false;
  HealthApiException? failure;
  DateTime? _heldUntil;
  Timer? _holdTick;

  /// ثوانٍ باقية قبل أن يقبل الخادم محاولة أخرى (`Retry-After`). صفر = الآن.
  int get held {
    final left = _heldUntil?.difference(DateTime.now());
    return left == null || left.isNegative
        ? 0
        : (left.inMilliseconds / 1000).ceil();
  }

  void _hold(Duration wait) {
    _heldUntil = DateTime.now().add(wait);
    _holdTick?.cancel();
    _holdTick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (held == 0) {
        timer.cancel();
        _heldUntil = null;
        if (failure?.statusCode == 429) failure = null;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _holdTick?.cancel();
    super.dispose();
  }

  Future<bool> submit(Future<void> Function() action) async {
    if (busy) return false;
    setState(() {
      busy = true;
      failure = null;
    });
    HealthApiException? error;
    try {
      await action();
    } on HealthApiException catch (e) {
      error = e;
    }
    if (mounted) {
      setState(() {
        busy = false;
        failure = error;
      });
      if (error?.statusCode == 429 && error?.retryAfter != null) {
        _hold(error!.retryAfter!);
      }
    }
    return error == null;
  }
}

/// وقت قصير من اليسار إلى اليمين داخل النص العربي.
String _clock(int seconds) =>
    '\u2066${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}\u2069';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.auth,
    required this.onRegister,
    required this.onForgot,
    required this.onInvitation,
    this.notice,
    this.noticeTone = StatusTone.healthy,
    this.onClose,
  });

  final AuthController auth;
  final VoidCallback onRegister;
  final VoidCallback onForgot;
  final VoidCallback onInvitation;
  final String? notice;
  final StatusTone noticeTone;
  final VoidCallback? onClose;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with _Submitting {
  late final TextEditingController _username =
      TextEditingController(text: widget.auth.suggestedUsername);
  final TextEditingController _password = TextEditingController();
  bool _remember = true;
  bool _checked = false;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() => _checked = true);
    if (_username.text.trim().isEmpty || _password.text.isEmpty) return;
    final ok = await submit(() => widget.auth.login(
          username: CredentialRules.username(_username.text),
          password: _password.text,
          remember: _remember,
        ));
    // كلمة مرور خاطئة لا تبقى في الحقل.
    if (!ok && mounted && failure?.code == 'INVALID_CREDENTIALS') {
      _password.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    String? required(TextEditingController c) =>
        _checked && c.text.trim().isEmpty
            ? s.issue(CredentialIssue.required)
            : null;
    return AuthScaffold(
      brand: true,
      title: s.login,
      note: s.loginNote,
      onBack: widget.onClose,
      children: [
        if (failure == null)
          FormMessage(widget.notice, tone: widget.noticeTone),
        CredentialField(
          key: const ValueKey('login-username'),
          controller: _username,
          label: s.username,
          icon: Icons.person_outline_rounded,
          error: required(_username),
          autofill: const [AutofillHints.username],
          onChanged: (_) => setState(() {}),
        ),
        PasswordField(
          key: const ValueKey('login-password'),
          controller: _password,
          label: s.password,
          error: required(_password),
          action: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: () => unawaited(_login()),
        ),
        CheckboxListTile(
          key: const ValueKey('login-remember'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _remember,
          onChanged: busy ? null : (v) => setState(() => _remember = v!),
          title: Text(s.remember),
          subtitle: Text(s.rememberNote),
        ),
        const SizedBox(height: AppSpace.md),
        FormMessage(failure == null ? null : s.error(failure!)),
        ServerWakeNotice(widget.auth.waking),
        SubmitButton(
          key: const ValueKey('login-submit'),
          label: held > 0 ? s.retryIn(_clock(held)) : s.login,
          busy: busy,
          onPressed: held > 0 ? null : () => unawaited(_login()),
        ),
        const SizedBox(height: AppSpace.sm),
        TextButton(
          key: const ValueKey('login-forgot'),
          onPressed: busy ? null : widget.onForgot,
          child: Text(s.forgot),
        ),
        const SizedBox(height: AppSpace.sm),
        OutlinedButton.icon(
          key: const ValueKey('login-invitation'),
          onPressed: busy ? null : widget.onInvitation,
          icon: const Icon(Icons.confirmation_number_outlined, size: 18),
          label: Text(s.haveInvitation, textAlign: TextAlign.center),
        ),
        const SizedBox(height: AppSpace.lg),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(s.noAccount, style: TextStyle(color: palette.textMuted)),
            TextButton(
              key: const ValueKey('login-register'),
              onPressed: busy ? null : widget.onRegister,
              child: Text(s.createAccount),
            ),
          ],
        ),
      ],
    );
  }
}

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen(
      {super.key, required this.auth, required this.onBack});

  final AuthController auth;
  final VoidCallback onBack;

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen>
    with _Submitting {
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  DialCode _dial = kDialCodes.first;
  bool _accepted = false;
  bool _checked = false;

  Timer? _debounce;
  String _askedFor = '';
  bool? _available;
  bool _asking = false;

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_username, _email, _phone, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  /// يسأل الخادم بعد توقف الكتابة. رد قديم لا يظهر لاسم جديد، والفشل صامت:
  /// الخادم يحسم عند التسجيل.
  void _onUsername(String _) {
    _debounce?.cancel();
    final name = CredentialRules.username(_username.text);
    setState(() {
      _available = null;
      _asking = false;
    });
    if (CredentialRules.checkUsername(name) != null) return;
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      setState(() => _asking = true);
      _askedFor = name;
      bool? available;
      try {
        available = await widget.auth.api.usernameAvailable(name);
      } on HealthApiException {
        available = null;
      }
      if (!mounted || _askedFor != name) return;
      if (CredentialRules.username(_username.text) != name) return;
      setState(() {
        _asking = false;
        _available = available;
      });
    });
  }

  CredentialIssue? get _confirmIssue => _confirm.text.isEmpty
      ? CredentialIssue.required
      : _confirm.text == _password.text
          ? null
          : CredentialIssue.passwordMismatch;

  Future<void> _register() async {
    setState(() => _checked = true);
    final valid = [
      CredentialRules.checkUsername(_username.text),
      CredentialRules.checkEmail(_email.text),
      CredentialRules.checkPhone(_dial.code, _phone.text),
      CredentialRules.checkNewPassword(_password.text,
          username: _username.text),
      _confirmIssue,
    ].every((issue) => issue == null);
    if (!valid || !_accepted || _available == false) return;
    await submit(() => widget.auth.register(RegistrationRequest(
          username: CredentialRules.username(_username.text),
          email: _email.text.trim(),
          phone: CredentialRules.phone(_dial.code, _phone.text),
          password: _password.text,
          acceptedAt: DateTime.now(),
        )));
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    String? show(CredentialIssue? issue, String field) =>
        s.fieldError(failure, field) ??
        (_checked && issue != null ? s.issue(issue) : null);
    void changed(String _) => setState(() {});
    return AuthScaffold(
      title: s.createAccount,
      note: s.registerNote,
      onBack: busy ? null : widget.onBack,
      children: [
        CredentialField(
          key: const ValueKey('register-username'),
          controller: _username,
          label: s.username,
          icon: Icons.person_outline_rounded,
          helper: _asking
              ? s.checking
              : _available == true
                  ? s.usernameFree
                  : s.usernameHelp,
          error: _available == false
              ? s.usernameTaken
              : show(CredentialRules.checkUsername(_username.text), 'username'),
          suffix: _available == true
              ? Icon(Icons.check_circle_rounded,
                  size: 20, color: palette.success)
              : null,
          autofill: const [AutofillHints.newUsername],
          onChanged: _onUsername,
        ),
        CredentialField(
          key: const ValueKey('register-email'),
          controller: _email,
          label: s.email,
          icon: Icons.mail_outline_rounded,
          keyboard: TextInputType.emailAddress,
          error: show(CredentialRules.checkEmail(_email.text), 'email'),
          autofill: const [AutofillHints.email],
          onChanged: changed,
        ),
        PhoneField(
          controller: _phone,
          dial: _dial,
          onDial: (dial) => setState(() => _dial = dial),
          error: show(
              CredentialRules.checkPhone(_dial.code, _phone.text), 'phone'),
          onChanged: changed,
        ),
        PasswordField(
          key: const ValueKey('register-password'),
          controller: _password,
          label: s.password,
          isNew: true,
          error: show(
              CredentialRules.checkNewPassword(_password.text,
                  username: _username.text),
              'password'),
          onChanged: changed,
        ),
        PasswordStrengthMeter(
            password: _password.text, username: _username.text),
        PasswordField(
          key: const ValueKey('register-confirm'),
          controller: _confirm,
          label: s.confirmPassword,
          isNew: true,
          action: TextInputAction.done,
          error: _checked && _confirmIssue != null
              ? s.issue(_confirmIssue!)
              : null,
          onChanged: changed,
          onSubmitted: () => unawaited(_register()),
        ),
        CheckboxListTile(
          key: const ValueKey('register-accept'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _accepted,
          onChanged: busy ? null : (v) => setState(() => _accepted = v!),
          title: Text(s.accept),
          subtitle: _checked && !_accepted
              ? Text(s.mustAccept,
                  style: TextStyle(
                      color: palette.error, fontWeight: FontWeight.w600))
              : null,
          secondary: TextButton(
            onPressed: () => unawaited(TermsScreen.open(context)),
            child: Text(s.read),
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        FormMessage(failure == null ||
                s.shownInFields(
                    failure!, const {'username', 'email', 'phone', 'password'})
            ? null
            : s.error(failure!)),
        ServerWakeNotice(widget.auth.waking),
        SubmitButton(
          key: const ValueKey('register-submit'),
          label: held > 0 ? s.retryIn(_clock(held)) : s.createAccount,
          busy: busy,
          onPressed: held > 0 ? null : () => unawaited(_register()),
        ),
        const SizedBox(height: AppSpace.lg),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(s.haveAccount, style: TextStyle(color: palette.textMuted)),
            TextButton(
                onPressed: busy ? null : widget.onBack, child: Text(s.login)),
          ],
        ),
      ],
    );
  }
}

/// إدخال الرمز مع العدّ التنازلي وإعادة الإرسال. تستخدمه شاشتا تأكيد البريد
/// واستعادة كلمة المرور.
class OtpPanel extends StatefulWidget {
  const OtpPanel({
    super.key,
    required this.challenge,
    required this.onSubmit,
    required this.onResend,
  });

  final OtpChallenge challenge;

  /// يرمي [HealthApiException] عند الرفض.
  final Future<void> Function(String code) onSubmit;
  final Future<void> Function() onResend;

  @override
  State<OtpPanel> createState() => _OtpPanelState();
}

class _OtpPanelState extends State<OtpPanel> with _Submitting {
  final TextEditingController _code = TextEditingController();
  Timer? _tick;
  bool _done = false;
  bool _resent = false;

  /// الطلب كله انتهى على الخادم: لا رمز جديد له.
  bool get _gone => failure?.code == 'CHALLENGE_NOT_FOUND';

  /// رموز طُلبت من جديد دون أن تصل.
  int _resends = 0;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    _code.dispose();
    super.dispose();
  }

  Duration _until(DateTime at) {
    final left = at.difference(DateTime.now().toUtc());
    return left.isNegative ? Duration.zero : left;
  }

  Future<void> _submit() async {
    if (_code.text.length != CredentialRules.otpLength || _done) return;
    _resent = false;
    final ok = await submit(() async {
      await widget.onSubmit(_code.text);
      if (mounted) setState(() => _done = true);
    });
    if (!mounted) return;
    if (ok) {
      AppHaptics.success(context);
    } else if (failure?.kind != HealthApiErrorKind.network &&
        failure?.kind != HealthApiErrorKind.timeout) {
      _code.clear();
    }
  }

  Future<void> _resend() async {
    if (await submit(widget.onResend) && mounted) {
      _code.clear();
      setState(() {
        _resent = true;
        _resends++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    final wait = _until(widget.challenge.resendAt);
    final expired = _until(widget.challenge.expiresAt) == Duration.zero;
    final seconds = max((wait.inMilliseconds / 1000).ceil(), held);
    final locked = held > 0 && failure?.code != 'OTP_COOLDOWN';
    if (_done) {
      return Column(
        children: [
          const SizedBox(height: AppSpace.lg),
          const SuccessCheck(),
          const SizedBox(height: AppSpace.md),
          Semantics(
            liveRegion: true,
            child: Text(s.verified,
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: palette.success)),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OtpCodeField(
          controller: _code,
          enabled: !busy,
          hasError: failure != null,
          onCompleted: (_) => unawaited(_submit()),
        ),
        const SizedBox(height: AppSpace.lg),
        FormMessage(
          failure != null
              ? s.error(failure!)
              : expired
                  ? s.codeExpired
                  : _resent
                      ? s.codeSent
                      : null,
          tone: failure != null
              ? StatusTone.critical
              : expired
                  ? StatusTone.warning
                  : StatusTone.healthy,
        ),
        ListenableBuilder(
          listenable: _code,
          builder: (context, _) => SubmitButton(
            key: const ValueKey('otp-submit'),
            label: s.verify,
            busy: busy,
            busyLabel: s.verifying,
            onPressed: !locked &&
                    !_gone &&
                    _code.text.length == CredentialRules.otpLength
                ? () => unawaited(_submit())
                : null,
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        TextButton(
          key: const ValueKey('otp-resend'),
          onPressed:
              busy || _gone || seconds > 0 ? null : () => unawaited(_resend()),
          child: Text(seconds > 0 ? s.resendIn(_clock(seconds)) : s.resend),
        ),
        Text(_resends > 0 ? '${s.checkSpam}\n${s.codeTomorrow}' : s.checkSpam,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppFontSize.caption, color: palette.textMuted)),
      ],
    );
  }
}

class _SentTo extends StatelessWidget {
  const _SentTo(this.email);
  final String? email;

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xxl),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: s.sentTo(email)),
          if (email != null)
            TextSpan(
                text: ' \u2066$email\u2069',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: palette.text)),
        ]),
        style: TextStyle(
            fontSize: AppFontSize.body, height: 1.6, color: palette.textMuted),
      ),
    );
  }
}

class OtpVerificationScreen extends StatelessWidget {
  const OtpVerificationScreen({
    super.key,
    required this.auth,
    required this.onVerified,
    required this.onBack,
  });

  final AuthController auth;
  final VoidCallback onVerified;
  final VoidCallback onBack;

  Future<void> _correct(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        sheetAnimationStyle: AppMotion.sheetStyle(context),
        builder: (_) => _CorrectEmailSheet(auth: auth),
      );

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final challenge = auth.challenge;
    return AuthScaffold(
      title: s.verifyTitle,
      onBack: onBack,
      children: [
        if (challenge != null) ...[
          _SentTo(challenge.maskedEmail),
          OtpPanel(
            challenge: challenge,
            onSubmit: (code) async {
              await auth.verifyEmail(code);
              onVerified();
            },
            onResend: auth.resendCode,
          ),
          const SizedBox(height: AppSpace.lg),
          OutlinedButton(
            key: const ValueKey('otp-correct-email'),
            onPressed: () => unawaited(_correct(context)),
            child: Text(s.wrongEmail),
          ),
        ],
      ],
    );
  }
}

class _CorrectEmailSheet extends StatefulWidget {
  const _CorrectEmailSheet({required this.auth});
  final AuthController auth;

  @override
  State<_CorrectEmailSheet> createState() => _CorrectEmailSheetState();
}

class _CorrectEmailSheetState extends State<_CorrectEmailSheet>
    with _Submitting {
  final _email = TextEditingController();
  bool _checked = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _checked = true);
    if (CredentialRules.checkEmail(_email.text) != null) return;
    final ok = await submit(() => widget.auth.correctEmail(_email.text.trim()));
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final issue = CredentialRules.checkEmail(_email.text);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(AppSpace.xl, 0, AppSpace.xl,
            AppSpace.xl + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
                title: s.wrongEmail, icon: Icons.mail_outline_rounded),
            const SizedBox(height: AppSpace.lg),
            CredentialField(
              controller: _email,
              label: s.newEmail,
              keyboard: TextInputType.emailAddress,
              action: TextInputAction.done,
              error: s.fieldError(failure, 'email') ??
                  (_checked && issue != null ? s.issue(issue) : null),
              onChanged: (_) => setState(() {}),
              onSubmitted: () => unawaited(_send()),
            ),
            FormMessage(
                failure == null || s.shownInFields(failure!, const {'email'})
                    ? null
                    : s.error(failure!)),
            SubmitButton(
                label: s.sendCode,
                busy: busy,
                onPressed: () => unawaited(_send())),
          ],
        ),
      ),
    );
  }
}

/// استعادة كلمة المرور: الحساب، ثم الرمز، ثم كلمة جديدة.
class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({
    super.key,
    required this.auth,
    required this.onBack,
    required this.onDone,
  });

  final AuthController auth;
  final VoidCallback onBack;
  final VoidCallback onDone;

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen>
    with _Submitting {
  final _identifier = TextEditingController();
  OtpChallenge? _challenge;
  String? _resetToken;

  @override
  void dispose() {
    _identifier.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final text = _identifier.text.trim();
    if (text.isEmpty) return;
    await submit(() async {
      final challenge = await widget.auth.forgotPassword(text.toLowerCase());
      if (mounted) setState(() => _challenge = challenge);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final challenge = _challenge, token = _resetToken;
    if (token != null) {
      return ResetPasswordScreen(
        onBack: widget.onBack,
        onSubmit: (password) async {
          await widget.auth.api.resetPassword(token, password);
          widget.onDone();
        },
      );
    }
    if (challenge != null) {
      return AuthScaffold(
        title: s.verifyTitle,
        onBack: () => setState(() => _challenge = null),
        children: [
          _SentTo(challenge.maskedEmail),
          OtpPanel(
            challenge: challenge,
            onSubmit: (code) async {
              final token =
                  await widget.auth.api.verifyResetCode(challenge, code);
              if (mounted) setState(() => _resetToken = token);
            },
            onResend: () async {
              final next = await widget.auth.api.resend(challenge);
              if (mounted) setState(() => _challenge = next);
            },
          ),
        ],
      );
    }
    return AuthScaffold(
      title: s.recoverTitle,
      note: s.recoverNote,
      onBack: widget.onBack,
      children: [
        CredentialField(
          key: const ValueKey('recover-identifier'),
          controller: _identifier,
          label: s.identifier,
          icon: Icons.person_search_rounded,
          keyboard: TextInputType.emailAddress,
          action: TextInputAction.done,
          autofill: const [AutofillHints.username, AutofillHints.email],
          onChanged: (_) => setState(() {}),
          onSubmitted: () => unawaited(_start()),
        ),
        FormMessage(failure == null ? null : s.error(failure!)),
        ServerWakeNotice(widget.auth.waking),
        SubmitButton(
          key: const ValueKey('recover-submit'),
          label: held > 0 ? s.retryIn(_clock(held)) : s.sendCode,
          busy: busy,
          onPressed: held > 0 || _identifier.text.trim().isEmpty
              ? null
              : () => unawaited(_start()),
        ),
      ],
    );
  }
}

class ResetPasswordScreen extends StatelessWidget {
  const ResetPasswordScreen(
      {super.key, required this.onBack, required this.onSubmit});

  final VoidCallback onBack;
  final Future<void> Function(String password) onSubmit;

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    return AuthScaffold(
      title: s.newPassword,
      note: s.newPasswordNote,
      onBack: onBack,
      children: [
        NewPasswordForm(onSubmit: (_, password) => onSubmit(password)),
      ],
    );
  }
}

/// عضو أسطول جديد: اسمه ورمز المدير وكلمة مرور يختارها، ثم يدخل مباشرة.
class InvitationScreen extends StatefulWidget {
  const InvitationScreen({super.key, required this.auth, required this.onBack});

  final AuthController auth;
  final VoidCallback onBack;

  @override
  State<InvitationScreen> createState() => _InvitationScreenState();
}

class _InvitationScreenState extends State<InvitationScreen> with _Submitting {
  final _username = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _checked = false;

  @override
  void dispose() {
    for (final c in [_username, _code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  CredentialIssue? get _usernameIssue =>
      _username.text.trim().isEmpty ? CredentialIssue.required : null;

  bool get _codeComplete =>
      CredentialRules.invitationCode(_code.text).length ==
      CredentialRules.invitationLength;

  CredentialIssue? get _passwordIssue =>
      CredentialRules.checkNewPassword(_password.text,
          username: CredentialRules.username(_username.text));

  CredentialIssue? get _confirmIssue => _confirm.text.isEmpty
      ? CredentialIssue.required
      : _confirm.text == _password.text
          ? null
          : CredentialIssue.passwordMismatch;

  Future<void> _accept() async {
    setState(() => _checked = true);
    if (_usernameIssue != null ||
        !_codeComplete ||
        _passwordIssue != null ||
        _confirmIssue != null) {
      return;
    }
    await submit(() => widget.auth.acceptInvitation(
          username: CredentialRules.username(_username.text),
          code: CredentialRules.invitationCode(_code.text),
          password: _password.text,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final failure = this.failure;
    final refused = failure?.code == 'INVITATION_INVALID';
    String? show(CredentialIssue? issue) =>
        _checked && issue != null ? s.issue(issue) : null;
    void changed(String _) => setState(() {});
    return AuthScaffold(
      title: s.invitationTitle,
      note: s.invitationNote,
      onBack: widget.onBack,
      children: [
        CredentialField(
          key: const ValueKey('invitation-username'),
          controller: _username,
          label: s.username,
          icon: Icons.person_outline_rounded,
          error: show(_usernameIssue),
          autofill: const [AutofillHints.username],
          onChanged: changed,
        ),
        CredentialField(
          key: const ValueKey('invitation-code'),
          controller: _code,
          label: s.invitationCode,
          icon: Icons.confirmation_number_outlined,
          error: refused
              ? s.error(failure!)
              : _checked && !_codeComplete
                  ? s.invitationCodeLength
                  : null,
          // الرفض يخص الرمز المرسل، لا الذي يُكتب الآن.
          onChanged: (_) => setState(() {
            if (refused) this.failure = null;
          }),
        ),
        PasswordField(
          key: const ValueKey('invitation-password'),
          controller: _password,
          label: s.newPassword,
          isNew: true,
          error: s.fieldError(failure, 'newPassword') ?? show(_passwordIssue),
          onChanged: changed,
        ),
        PasswordStrengthMeter(
            password: _password.text,
            username: CredentialRules.username(_username.text)),
        PasswordField(
          key: const ValueKey('invitation-confirm'),
          controller: _confirm,
          label: s.confirmPassword,
          isNew: true,
          action: TextInputAction.done,
          error: show(_confirmIssue),
          onChanged: changed,
          onSubmitted: () => unawaited(_accept()),
        ),
        FormMessage(failure == null ||
                refused ||
                s.shownInFields(failure, const {'newPassword'})
            ? null
            : s.invitationError(failure)),
        ServerWakeNotice(widget.auth.waking),
        SubmitButton(
          key: const ValueKey('invitation-submit'),
          label: held > 0 ? s.retryIn(_clock(held)) : s.activateAccount,
          busy: busy,
          onPressed: held > 0 ? null : () => unawaited(_accept()),
        ),
      ],
    );
  }
}

/// أول دخول بكلمة مرور مؤقتة: لا يُفتح التطبيق قبل تغييرها.
class FirstPasswordScreen extends StatelessWidget {
  const FirstPasswordScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    return AuthScaffold(
      title: s.firstLoginTitle,
      note: s.firstLoginNote,
      actions: [
        TextButton(
            onPressed: () => unawaited(auth.logout()), child: Text(s.logout)),
      ],
      children: [
        NewPasswordForm(
          currentLabel: s.temporaryPassword,
          username: auth.account?.username ?? '',
          onSubmit: (current, password) =>
              auth.changePassword(current: current, next: password),
        ),
      ],
    );
  }
}

/// كلمة مرور جديدة وتأكيدها، ومعها الحالية عند الحاجة.
class NewPasswordForm extends StatefulWidget {
  const NewPasswordForm({
    super.key,
    required this.onSubmit,
    this.currentLabel,
    this.username = '',
  });

  final Future<void> Function(String current, String password) onSubmit;

  /// null = لا تُطلب الحالية (استعادة برمز).
  final String? currentLabel;
  final String username;

  @override
  State<NewPasswordForm> createState() => _NewPasswordFormState();
}

class _NewPasswordFormState extends State<NewPasswordForm> with _Submitting {
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _checked = false;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  CredentialIssue? get _passwordIssue =>
      CredentialRules.checkNewPassword(_password.text,
          username: widget.username) ??
      (widget.currentLabel != null && _password.text == _current.text
          ? CredentialIssue.passwordSame
          : null);

  CredentialIssue? get _confirmIssue => _confirm.text.isEmpty
      ? CredentialIssue.required
      : _confirm.text == _password.text
          ? null
          : CredentialIssue.passwordMismatch;

  bool get _currentMissing =>
      widget.currentLabel != null && _current.text.isEmpty;

  Future<void> _save() async {
    setState(() => _checked = true);
    if (_currentMissing || _passwordIssue != null || _confirmIssue != null) {
      return;
    }
    await submit(() => widget.onSubmit(_current.text, _password.text));
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    String? show(CredentialIssue? issue) =>
        _checked && issue != null ? s.issue(issue) : null;
    void changed(String _) => setState(() {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.currentLabel != null)
          PasswordField(
            key: const ValueKey('password-current'),
            controller: _current,
            label: widget.currentLabel!,
            error: failure?.code == 'WRONG_PASSWORD'
                ? s.error(failure!)
                : show(_currentMissing ? CredentialIssue.required : null),
            onChanged: changed,
          ),
        PasswordField(
          key: const ValueKey('password-new'),
          controller: _password,
          label: s.newPassword,
          isNew: true,
          error: failure?.code == 'PASSWORD_REUSED'
              ? s.error(failure!)
              : s.fieldError(failure, 'newPassword') ?? show(_passwordIssue),
          onChanged: changed,
        ),
        PasswordStrengthMeter(
            password: _password.text, username: widget.username),
        PasswordField(
          key: const ValueKey('password-confirm'),
          controller: _confirm,
          label: s.confirmPassword,
          isNew: true,
          action: TextInputAction.done,
          error: show(_confirmIssue),
          onChanged: changed,
          onSubmitted: () => unawaited(_save()),
        ),
        FormMessage(failure == null ||
                const {'WRONG_PASSWORD', 'PASSWORD_REUSED'}
                    .contains(failure!.code) ||
                s.shownInFields(failure!, const {'newPassword'})
            ? null
            : s.error(failure!)),
        SubmitButton(
          key: const ValueKey('password-save'),
          label: s.savePassword,
          busy: busy,
          onPressed: () => unawaited(_save()),
        ),
      ],
    );
  }
}
