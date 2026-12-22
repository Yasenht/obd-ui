import 'dart:async';

import 'package:flutter/material.dart';

import '../data/account_storage.dart';
import '../services/health_backend_api.dart';
import '../services/session_http_client.dart';
import '../theme/app_colors.dart';
import 'app_controller.dart';
import 'app_scope.dart';
import 'auth_controller.dart';

/// يبني [AppController] لكل حساب، ويستبدله كاملاً عند تبديل الحساب.
///
/// الاستبدال بدل المسح: كل ما في الذاكرة (قراءات، محادثات، رحلة جارية، طلبات)
/// يخص حساباً واحداً ويُتلف معه، فلا يُنسى شيء منه في الحساب التالي.
class AccountHost extends StatefulWidget {
  const AccountHost({
    super.key,
    required this.auth,
    required this.child,
    this.create = createController,
  });

  final AuthController auth;
  final Widget child;

  /// للاختبارات.
  final AppController Function(AuthController auth, String? accountId) create;

  static AppController createController(
          AuthController auth, String? accountId) =>
      AppController(
        auth: auth,
        storage: AccountStorage(accountId),
        apiClient: SessionHttpClient(
          credentials: auth,
          accountId: accountId,
          baseUrl: HealthBackendApi().baseUrl,
        ),
      );

  static AccountHostState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<AccountHostState>();

  @override
  State<AccountHost> createState() => AccountHostState();
}

class AccountHostState extends State<AccountHost> {
  AppController? _controller;
  int _version = 0;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    widget.auth.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    widget.auth.removeListener(_sync);
    _controller?.dispose();
    super.dispose();
  }

  bool get _current =>
      _controller != null &&
      _controller!.storage.accountId == widget.auth.activeAccountId;

  void _sync() {
    if (!_working && widget.auth.stage != AuthStage.restoring && !_current) {
      unawaited(reload());
    }
  }

  /// يبني المتحكم من جديد (بعد نقل بيانات الهاتف إلى الحساب مثلاً).
  Future<void> reload() async {
    if (_working) return;
    _working = true;
    try {
      do {
        final old = _controller;
        if (old != null) {
          setState(() => _controller = null);
          await old.prepareToClose();
          old.dispose();
          // بعد الإغلاق لا قبله: الإغلاق نفسه يكتب آخر البيانات.
          if (widget.auth.takeDeleted(old.storage.accountId)) {
            await old.storage.erase();
          }
        }
        AccountStorage(widget.auth.activeAccountId).open();
        final next = widget.create(widget.auth, widget.auth.activeAccountId);
        await next.loadPreferences();
        if (!mounted) return next.dispose();
        unawaited(next.loadHistory());
        unawaited(next.loadHealthData());
        setState(() {
          _controller = next;
          _version++;
        });
        // تبدّل الحساب مرة أخرى أثناء البناء.
      } while (!_current);
    } finally {
      _working = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return const ColoredBox(
        color: AppColors.oliveDark,
        child: Center(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: CircularProgressIndicator(color: AppColors.lightBorder),
          ),
        ),
      );
    }
    // المفتاح يهدم شاشات الحساب السابق ومسارات التنقل فوقها.
    return KeyedSubtree(
      key: ValueKey(_version),
      child: AppScope(controller: controller, child: widget.child),
    );
  }
}
