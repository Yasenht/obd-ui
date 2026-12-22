import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../controllers/app_controller.dart';
import '../../controllers/app_scope.dart';
import '../../controllers/auth_controller.dart';
import '../../models/account.dart';
import '../../models/credential_rules.dart';
import '../../services/health_backend_api.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/auth/auth_form.dart';
import '../../widgets/auth/auth_strings.dart';
import '../../widgets/common.dart';
import '../diagnostic_common.dart';
import 'auth_flow_screen.dart';

/// بطاقة الحساب في الإعدادات: الدخول، أو فتح الحساب.
class AccountEntryCard extends StatelessWidget {
  const AccountEntryCard({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: auth,
        builder: (context, _) {
          final s = AuthStrings.of(context);
          final account = auth.signedIn ? auth.account : null;
          return Card(
            child: ListTile(
              key: const ValueKey('settings-account'),
              leading: account == null
                  ? const Icon(Icons.account_circle_outlined)
                  : _Initial(account.name),
              title: Text(account?.name ?? s.login),
              subtitle: Text(account == null
                  ? s.accountSignedOut
                  : '\u2066@${account.username}\u2069'),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () => unawaited(account == null
                  ? AuthFlowScreen.open(context, auth)
                  : AccountScreen.open(context)),
            ),
          );
        },
      );
}

class _Initial extends StatelessWidget {
  const _Initial(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    final accent = AppAccentColor.of(context);
    return CircleAvatar(
      radius: 20,
      backgroundColor: accent.accentColor,
      foregroundColor: accent.onAccentColor,
      child: Text(name.characters.first.toUpperCase(),
          style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }
}

/// إدارة الحساب: بياناتي، وكلمة المرور، والأجهزة، والخروج.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, required this.app});

  final AppController app;

  static Future<void> open(BuildContext context) {
    final app = context.controller;
    return Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => AccountScreen(app: app)));
  }

  Future<void> _logout(BuildContext context, AuthStrings s) async {
    final erase = await _LogoutDialog.ask(
      context,
      title: s.logoutAsk,
      message: s.logoutMessage(app.outbox.items.length),
      confirmLabel: s.logout,
      pending: app.outbox.items.length,
      icon: Icons.logout_rounded,
    );
    // الشجرة كلها تُستبدل بعد الخروج، فلا رجوع إلى هذه الشاشة.
    if (erase != null) await app.auth!.logout(erase: erase);
  }

  Future<void> _logoutAll(BuildContext context, AuthStrings s) async {
    final erase = await _LogoutDialog.ask(
      context,
      title: s.logoutAll,
      message: s.logoutAllMessage,
      confirmLabel: s.logoutAll,
      pending: app.outbox.items.length,
      icon: Icons.devices_rounded,
    );
    if (erase == null) return;
    try {
      await app.auth!.logoutAll(erase: erase);
    } on HealthApiException catch (error) {
      if (context.mounted) {
        showFeedback(context, s.error(error), tone: StatusTone.critical);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final auth = app.auth!;
    return Scaffold(
      appBar: AppBar(title: Text(s.account)),
      body: ListenableBuilder(
        listenable: auth,
        builder: (context, _) {
          final account = auth.account;
          if (account == null) return const SizedBox.shrink();
          return ListView(
            padding: kScreenPadding,
            children: [
              _ProfileCard(auth: auth, account: account),
              const SizedBox(height: AppSpace.xl),
              SectionHeader(title: s.security, icon: Icons.shield_outlined),
              const SizedBox(height: AppSpace.sm),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      key: const ValueKey('account-password'),
                      leading: const Icon(Icons.lock_outline_rounded),
                      title: Text(s.changePassword),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  ChangePasswordScreen(auth: auth))),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const ValueKey('account-sessions'),
                      leading: const Icon(Icons.devices_rounded),
                      title: Text(s.sessions),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  SessionManagementScreen(auth: auth))),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.xxl),
              OutlinedButton.icon(
                key: const ValueKey('account-logout'),
                onPressed: () => unawaited(_logout(context, s)),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(s.logout),
              ),
              const SizedBox(height: AppSpace.sm),
              TextButton(
                key: const ValueKey('account-logout-all'),
                onPressed: () => unawaited(_logoutAll(context, s)),
                child: Text(s.logoutAll),
              ),
              TextButton(
                key: const ValueKey('account-delete'),
                style: TextButton.styleFrom(
                    foregroundColor: Palette.of(context).error),
                onPressed: () => unawaited(showDialog<void>(
                  context: context,
                  animationStyle: AppMotion.sheetStyle(context),
                  builder: (_) => _DeleteAccountDialog(auth: auth),
                )),
                child: Text(s.deleteAccount),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// تأكيد الخروج، مع سؤال المستخدم كل مرة عن بياناته على هذا الهاتف (قرار
/// المالك، 2026-12-22). الافتراضي الإبقاء عليها.
class _LogoutDialog extends StatefulWidget {
  const _LogoutDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.pending,
    required this.icon,
  });

  final String title;
  final String message;
  final String confirmLabel;

  /// سجلات لم تصل إلى الخادم بعد.
  final int pending;
  final IconData icon;

  /// null = إلغاء، true = خروج مع مسح بيانات الهاتف.
  static Future<bool?> ask(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required int pending,
    required IconData icon,
  }) =>
      showDialog<bool>(
        context: context,
        animationStyle: AppMotion.sheetStyle(context),
        builder: (_) => _LogoutDialog(
          title: title,
          message: message,
          confirmLabel: confirmLabel,
          pending: pending,
          icon: icon,
        ),
      );

  @override
  State<_LogoutDialog> createState() => _LogoutDialogState();
}

class _LogoutDialogState extends State<_LogoutDialog> {
  bool _erase = false;

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    return AlertDialog(
      scrollable: true,
      icon: Icon(widget.icon,
          color: _erase ? palette.error : palette.onPrimary, size: 28),
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.message),
          const SizedBox(height: AppSpace.md),
          CheckboxListTile(
            key: const ValueKey('logout-erase'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _erase,
            onChanged: (value) => setState(() => _erase = value ?? false),
            title: Text(s.eraseOnLogout),
            subtitle: Text(s.eraseOnLogoutNote),
          ),
          FormMessage(_erase && widget.pending > 0
              ? s.erasePending(widget.pending)
              : null),
        ],
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const ValueKey('logout-confirm'),
          style: _erase
              ? FilledButton.styleFrom(
                  backgroundColor: palette.error,
                  foregroundColor:
                      palette.isDark ? AppColors.oliveDark : Colors.white)
              : null,
          onPressed: () => Navigator.pop(context, _erase),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// تأكيد حذف الحساب بكلمة المرور. يبقى مفتوحاً عند الفشل ليظهر السبب.
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.auth});

  final AuthController auth;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  HealthApiException? _failure;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    HealthApiException? failure;
    try {
      // النجاح يستبدل الشجرة كلها بشاشة الدخول.
      await widget.auth.deleteAccount(_password.text);
    } on HealthApiException catch (error) {
      failure = error;
    }
    if (!mounted) return;
    if (failure == null) return Navigator.pop(context);
    setState(() {
      _busy = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    final failure = _failure;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        icon:
            Icon(Icons.delete_forever_rounded, color: palette.error, size: 28),
        title: Text(s.deleteAccountAsk),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.deleteAccountMessage),
            const SizedBox(height: AppSpace.lg),
            PasswordField(
              key: const ValueKey('delete-password'),
              controller: _password,
              label: s.deleteAccountPassword,
              action: TextInputAction.done,
              onChanged: (_) => setState(() => _failure = null),
              onSubmitted: () => unawaited(_delete()),
            ),
            FormMessage(failure == null ? null : s.deleteAccountError(failure)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(s.cancel),
          ),
          FilledButton(
            key: const ValueKey('delete-confirm'),
            style: FilledButton.styleFrom(
                backgroundColor: palette.error,
                foregroundColor:
                    palette.isDark ? AppColors.oliveDark : Colors.white),
            onPressed: _busy || _password.text.isEmpty
                ? null
                : () => unawaited(_delete()),
            child: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text(s.deleteAccount),
          ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatefulWidget {
  const _ProfileCard({required this.auth, required this.account});

  final AuthController auth;
  final UserAccount account;

  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard> {
  late final _name = TextEditingController(text: widget.account.displayName);
  late final _phone = TextEditingController(text: widget.account.phone);
  bool _busy = false;
  HealthApiException? _failure;
  bool _checked = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool get _changed =>
      _name.text.trim() != (widget.account.displayName ?? '') ||
      _phone.text.trim() != (widget.account.phone ?? '');

  Future<void> _save(AuthStrings s) async {
    setState(() => _checked = true);
    if (_name.text.trim().isEmpty ||
        CredentialRules.checkPhone('', _phone.text) != null) {
      return;
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    HealthApiException? failure;
    try {
      await widget.auth.updateProfile(
          displayName: _name.text.trim(),
          phone: CredentialRules.phone('', _phone.text));
    } on HealthApiException catch (error) {
      failure = error;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = failure;
    });
    if (failure == null) showFeedback(context, s.saved);
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    final account = widget.account;
    final phoneIssue = CredentialRules.checkPhone('', _phone.text);
    return DiagCard(
      title: '\u2066@${account.username}\u2069',
      icon: Icons.person_outline_rounded,
      subtitle:
          account.email == null ? s.noEmail : '\u2066${account.email}\u2069',
      trailing: account.email == null
          ? null
          : Text(account.emailVerified ? s.emailConfirmed : s.emailUnconfirmed,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: account.emailVerified
                      ? palette.success
                      : palette.warning)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpace.md),
          CredentialField(
            key: const ValueKey('profile-name'),
            controller: _name,
            label: s.displayName,
            latin: false,
            error: _checked && _name.text.trim().isEmpty
                ? s.issue(CredentialIssue.required)
                : null,
            autofill: const [AutofillHints.name],
            onChanged: (_) => setState(() {}),
          ),
          CredentialField(
            key: const ValueKey('profile-phone'),
            controller: _phone,
            label: s.phone,
            keyboard: TextInputType.phone,
            action: TextInputAction.done,
            error: s.fieldError(_failure, 'phone') ??
                (_checked && phoneIssue != null ? s.issue(phoneIssue) : null),
            onChanged: (_) => setState(() {}),
          ),
          FormMessage(
              _failure == null || s.shownInFields(_failure!, const {'phone'})
                  ? null
                  : s.error(_failure!)),
          SubmitButton(
            key: const ValueKey('profile-save'),
            label: s.save,
            busy: _busy,
            onPressed: _changed ? () => unawaited(_save(s)) : null,
          ),
        ],
      ),
    );
  }
}

class ChangePasswordScreen extends StatelessWidget {
  const ChangePasswordScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    return AuthScaffold(
      title: s.changePassword,
      note: s.newPasswordNote,
      onBack: () => Navigator.pop(context),
      children: [
        NewPasswordForm(
          currentLabel: s.currentPassword,
          username: auth.account?.username ?? '',
          onSubmit: (current, password) async {
            await auth.changePassword(current: current, next: password);
            if (!context.mounted) return;
            showFeedback(context, s.passwordChanged);
            Navigator.pop(context);
          },
        ),
      ],
    );
  }
}

/// الأجهزة المسجّل دخولها، وإنهاء أي منها.
class SessionManagementScreen extends StatefulWidget {
  const SessionManagementScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<SessionManagementScreen> createState() =>
      _SessionManagementScreenState();
}

class _SessionManagementScreenState extends State<SessionManagementScreen> {
  List<AccountSession>? _sessions;
  HealthApiException? _error;
  String? _ending;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final sessions = await widget.auth.api.sessions();
      // هذا الجهاز أولاً، ثم الأحدث نشاطاً.
      sessions.sort((a, b) => a.current != b.current
          ? (a.current ? -1 : 1)
          : (b.lastActiveAt ?? DateTime(0))
              .compareTo(a.lastActiveAt ?? DateTime(0)));
      if (mounted) setState(() => _sessions = sessions);
    } on HealthApiException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _end(AccountSession session, AuthStrings s) async {
    final ok = await confirmAction(
      context,
      title: s.endSessionAsk,
      message: session.device ?? s.unknownDevice,
      confirmLabel: s.endSession,
      cancelLabel: s.cancel,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _ending = session.id);
    try {
      await widget.auth.api.revokeSession(session.id);
      if (!mounted) return;
      showFeedback(context, s.sessionEnded);
      await _load();
    } on HealthApiException catch (error) {
      if (mounted) {
        showFeedback(context, s.error(error), tone: StatusTone.critical);
      }
    } finally {
      if (mounted) setState(() => _ending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AuthStrings.of(context);
    final palette = Palette.of(context);
    final sessions = _sessions;
    final format = DateFormat.yMMMd(s.en ? 'en' : 'ar').add_Hm();
    return Scaffold(
      appBar: AppBar(title: Text(s.sessions)),
      body: sessions == null
          ? _error == null
              ? const SkeletonList()
              : Center(
                  child: SingleChildScrollView(
                    child: EmptyState.kind(
                      _error!.isEndpointUnavailable
                          ? StateKind.backendUnavailable
                          : StateKind.error,
                      title: s.sessions,
                      message: s.error(_error!),
                      onRetry: () => unawaited(_load()),
                      retryLabel: s.retry,
                    ),
                  ),
                )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: kScreenPadding,
                children: [
                  DiagNotice(message: s.sessionsNote),
                  const SizedBox(height: AppSpace.lg),
                  for (final session in sessions)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.smartphone_rounded),
                        title: Text(session.device ?? s.unknownDevice),
                        subtitle: Text(session.current
                            ? s.thisDevice
                            : s.lastActive(session.lastActiveAt == null
                                ? '—'
                                : format
                                    .format(session.lastActiveAt!.toLocal()))),
                        trailing: session.current
                            ? Icon(Icons.check_circle_rounded,
                                color: palette.success,
                                semanticLabel: s.thisDevice)
                            : _ending == session.id
                                ? const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : TextButton(
                                    key: ValueKey('session-${session.id}'),
                                    onPressed: _ending == null
                                        ? () => unawaited(_end(session, s))
                                        : null,
                                    child: Text(s.endSession),
                                  ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
