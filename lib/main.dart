import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'controllers/account_host.dart';
import 'controllers/app_controller.dart';
import 'controllers/app_scope.dart';
import 'controllers/auth_controller.dart';
import 'models/vehicle_notification.dart';
import 'screens/auth/account_gate.dart';
import 'screens/home_widgets/vehicle_overview.dart'
    show buildNotificationsScreen, openNotificationLink;
import 'screens/main_shell.dart';
import 'screens/notifications_screen.dart' show notificationSeverityColor;
import 'services/app_log.dart';
import 'services/vehicle_catalog.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'widgets/app_motion.dart';

void main() async {
  installAppLog();
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  final auth = AuthController();
  // بلا انتظار: قد يسأل الخادم. [AccountHost] يعرض التحميل حتى تُعرف الجلسة.
  unawaited(auth.restore());
  // كتالوج المركبات المضمّن: تحميل مسبق في الخلفية حتى تفتح شاشة إضافة
  // المركبة فوراً (حتى اكتماله تعمل القائمة الأصلية).
  unawaited(VehicleCatalog.shared.load());
  runApp(AccountHost(auth: auth, child: const ObdScannerApp()));
}

class ObdScannerApp extends StatefulWidget {
  const ObdScannerApp({super.key});

  @override
  State<ObdScannerApp> createState() => _ObdScannerAppState();
}

class _ObdScannerAppState extends State<ObdScannerApp> {
  bool _showSplash = true;
  late final AppController _controller =
      context.getInheritedWidgetOfExactType<AppScope>()!.controller;
  late Object _look = _lookNow();

  /// كل ما يستعمله جذر التطبيق من المتحكم. غيره (قراءات، سجل، رحلة) لا يعيد
  /// بناء الجذر: الشاشات تتابعه بنفسها.
  Object _lookNow() => (
        _controller.themeMode,
        _controller.themeSettings.colors,
        _controller.reduceMotion || _controller.vehicleInMotion,
        _controller.reduceMotion,
        _controller.hapticsEnabled,
      );

  void _onControllerChanged() {
    final next = _lookNow();
    if (next != _look) setState(() => _look = next);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _look = _lookNow();
    _controller.addListener(_onControllerChanged);
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() => _showSplash = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'DriveScope — فاحص OBD',
      themeMode: controller.themeMode,
      themeAnimationDuration:
          controller.reduceMotion ? Duration.zero : AppMotion.card,
      theme: AppTheme.light(controller.themeSettings.colors),
      darkTheme: AppTheme.dark(controller.themeSettings.colors),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // دعم العربية الكامل: اتجاه RTL عبر كامل شجرة التطبيق.
      // سياسة الحركة الموحدة: تُعطَّل الحركات غير الأساسية عند تفعيلها في
      // النظام، أو بخيار المستخدم في الإعدادات، أو أثناء حركة المركبة
      // (سرعة حديثة مقروءة فعلاً) حتى لا تشتت السائق.
      builder: (context, child) => AppPolicies(
        reduceMotion: controller.reduceMotion || controller.vehicleInMotion,
        hapticsEnabled: controller.hapticsEnabled,
        child: Directionality(
          textDirection: TextDirection.rtl,
          // لمس الشاشة (في أي شاشة) نشاط فعلي؛ لا يعترض اللمسات.
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => controller.userActivity.recordInteraction(),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
      home: _showSplash
          ? const SplashScreen()
          : const AccountGate(child: _BootShell()),
    );
  }
}

class _BootShell extends StatefulWidget {
  const _BootShell();

  @override
  State<_BootShell> createState() => _BootShellState();
}

class _BootShellState extends State<_BootShell> {
  AppController? _controller;
  AppLifecycleListener? _lifecycle;
  StreamSubscription<VehicleNotification>? _alertsSub;
  StreamSubscription<String>? _openSub;

  /// توقيع اللافتة الحرجة المعروضة (لتجنب إعادة عرضها بلا تغيير).
  String? _bannerSignature;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = _controller = AppScope.of(context);
      controller.startServices();
      // دورة حياة التطبيق: المراقبة تعرف متى يكون في الخلفية (الحالة
      // المعروضة لا تدّعي أنها نشطة إن لم يسمح النظام بذلك).
      _lifecycle =
          AppLifecycleListener(onStateChange: controller.onAppLifecycleChanged);
      // فتح التطبيق أمام المستخدم (لا تشغيل في الخلفية).
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        unawaited(controller.userActivity.onForeground());
      }
      _alertsSub = controller.inAppAlerts.listen(_showInAppAlert);
      _openSub = controller.notificationOpenRequests.listen(_openNotification);
      controller.notificationCenter.addListener(_syncCriticalBanner);
      final pending = controller.takePendingNotificationOpen();
      if (pending != null) _openNotification(pending);
      _syncCriticalBanner();
      unawaited(AccountGate.afterOpen(context, controller));
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    unawaited(_alertsSub?.cancel());
    unawaited(_openSub?.cancel());
    _controller?.notificationCenter.removeListener(_syncCriticalBanner);
    super.dispose();
  }

  /// فتح تفاصيل التنبيه مباشرة (من إشعار النظام أو الشريط).
  void _openNotification(String id) {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final notification = controller.notificationCenter.byId(id);
    final link = notification?.link;
    if (link != null) {
      openNotificationLink(context, link);
    } else {
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => buildNotificationsScreen(controller)));
    }
  }

  /// تنبيه داخل التطبيق وهو في الواجهة. أثناء الحركة لا يظهر إلا المرتفع
  /// والحرج حتى لا يتشتت السائق؛ الحرج تتولاه اللافتة الثابتة.
  void _showInAppAlert(VehicleNotification n) {
    final controller = _controller;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (controller == null || messenger == null || !mounted) return;
    final prefs = controller.monitoringSettings.preferences;
    if (controller.hapticsEnabled && prefs.vibration) {
      if (n.severity == NotificationSeverity.critical) {
        unawaited(HapticFeedback.heavyImpact());
      } else if (n.severity == NotificationSeverity.high) {
        unawaited(HapticFeedback.mediumImpact());
      }
    }
    if (n.isActiveCritical) return;
    if (controller.vehicleInMotion &&
        n.severity.rank < NotificationSeverity.high.rank) {
      return;
    }
    final color = notificationSeverityColor(n.severity, Palette.of(context));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        content: Row(
          children: [
            Icon(Icons.notifications_active_rounded, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                n.system == null ? n.title : '${n.title}\n${n.system}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'عرض',
          onPressed: () => _openNotification(n.id),
        ),
      ));
  }

  /// لافتة ثابتة أعلى الشاشة ما دام تنبيه حرج نشطاً (غير محلول وغير
  /// مُقرّ به) — في كل الشاشات، حتى يُحل أو يُقرّ به المستخدم.
  void _syncCriticalBanner() {
    final controller = _controller;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (controller == null || messenger == null || !mounted) return;
    final critical = controller.notificationCenter
        .activeCritical(vehicleId: controller.healthVehicleId);
    if (critical.isEmpty) {
      if (_bannerSignature != null) {
        _bannerSignature = null;
        messenger.hideCurrentMaterialBanner();
      }
      return;
    }
    final top = critical.first;
    final signature = '${top.id}|${critical.length}';
    if (signature == _bannerSignature) return;
    _bannerSignature = signature;
    messenger
      ..hideCurrentMaterialBanner()
      ..showMaterialBanner(MaterialBanner(
        backgroundColor: Color.alphaBlend(
            AppColors.error.withValues(alpha: 0.12),
            Theme.of(context).colorScheme.surface),
        leading: const Icon(Icons.warning_amber_rounded,
            color: AppColors.error, size: 28),
        content: Semantics(
          liveRegion: true,
          child: Text(
            [
              critical.length > 1
                  ? '${top.title} (+${critical.length - 1} حرجة أخرى)'
                  : top.title,
              if (top.recommendation != null) top.recommendation!,
            ].join('\n'),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _openNotification(top.id),
            child: const Text('عرض التفاصيل'),
          ),
          TextButton(
            onPressed: () =>
                unawaited(controller.acknowledgeNotification(top.id)),
            child: const Text('تم الاطلاع'),
          ),
        ],
      ));
  }

  @override
  Widget build(BuildContext context) => const MainShell();
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.oliveDark,
      body: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(
              begin: AppMotion.reduced(context) ? 1 : 0.85, end: 1),
          duration:
              AppMotion.duration(context, const Duration(milliseconds: 700)),
          curve: Curves.easeOutBack,
          builder: (context, value, child) {
            return Transform.scale(scale: value, child: child);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 28,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.directions_car_filled_rounded,
                  size: 52,
                  color: AppColors.lightBorder,
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'DriveScope',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: AppColors.darkText,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'مركز تشخيص المركبات عبر OBD-II',
                style: TextStyle(
                  color: AppColors.lightBorder,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// يطبّق سياسات الواجهة العامة على كل الشجرة مرة واحدة:
/// - تقليل الحركة (يُدمج مع إعداد النظام عبر [MediaQueryData.disableAnimations]
///   فتحترمه كل ويدجتات Flutter ومكوّنات [AppMotion] تلقائياً)؛
/// - سقف تكبير الخط [AppTypeScale.maxTextScale] (يحترم إعداد الوصولية
///   حتى 160٪ دون كسر التخطيطات الكثيفة)؛
/// - تفضيل الاهتزاز اللمسي عبر [MotionSettings].
class AppPolicies extends StatelessWidget {
  const AppPolicies({
    super.key,
    required this.reduceMotion,
    required this.hapticsEnabled,
    required this.child,
  });

  final bool reduceMotion;
  final bool hapticsEnabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final disable = media.disableAnimations || reduceMotion;
    // الشاشات العريضة جداً (لوحي أفقي/سطح مكتب): عمود تطبيق موسَّط بعرض
    // مقروء بدل تمديد البطاقات والأسطر على كامل العرض.
    final tooWide = media.size.width > AppBreakpoints.appMaxWidth;
    final Widget content = MediaQuery(
      data: media.copyWith(
        disableAnimations: disable,
        textScaler: media.textScaler.clamp(
          minScaleFactor: 1,
          maxScaleFactor: AppTypeScale.maxTextScale,
        ),
        size: tooWide
            ? Size(AppBreakpoints.appMaxWidth, media.size.height)
            : media.size,
      ),
      child: MotionSettings(hapticsEnabled: hapticsEnabled, child: child),
    );
    if (!tooWide) return content;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: SizedBox(width: AppBreakpoints.appMaxWidth, child: content),
      ),
    );
  }
}
