import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'controllers/app_controller.dart';
import 'controllers/app_scope.dart';
import 'screens/main_shell.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'widgets/app_motion.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');
  final controller = AppController();
  await controller.loadPreferences();
  unawaited(controller.loadHistory());
  unawaited(controller.loadHealthData());
  runApp(AppScope(controller: controller, child: const ObdScannerApp()));
}

class ObdScannerApp extends StatefulWidget {
  const ObdScannerApp({super.key});

  @override
  State<ObdScannerApp> createState() => _ObdScannerAppState();
}

class _ObdScannerAppState extends State<ObdScannerApp> {
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() => _showSplash = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'DriveScope — فاحص OBD',
      themeMode: controller.themeMode,
      themeAnimationDuration:
          controller.reduceMotion ? Duration.zero : AppMotion.card,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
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
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: _showSplash ? const SplashScreen() : _BootShell(),
    );
  }
}

class _BootShell extends StatefulWidget {
  const _BootShell();

  @override
  State<_BootShell> createState() => _BootShellState();
}

class _BootShellState extends State<_BootShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppScope.of(context).startServices();
    });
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
