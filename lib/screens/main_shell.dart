import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import 'faults_screen.dart';
import 'health_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';

/// الهيكل الرئيسي: شريط تنقّل سفلي بخمسة تبويبات مع حماية حالة
/// الشاشات عبر IndexedStack (لا يُفقد البيانات عند التنقل).
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  /// عرف ثابت للوحدة — ولا يُستخدم إلا للـ debugging.
  static const String debugLabel = 'MainShell';

  /// الوصول إلى حالة الهيكل (لتغيير التبويب من الشاشات الأخرى).
  static MainShellState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<MainShellState>();

  @override
  State<MainShell> createState() => MainShellState();
}

class MainShellState extends State<MainShell>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  late final AnimationController _transition = AnimationController(
    vsync: this,
    duration: AppMotion.page,
    value: 1,
  );
  int _direction = 1;

  void selectTab(int index) {
    if (_index == index) return;
    setState(() {
      _direction = index > _index ? 1 : -1;
      _index = index;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _transition.value = 1;
    } else {
      _transition.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final controller = context.controller;

    return Scaffold(
      body: AnimatedBuilder(
        animation: _transition,
        child: IndexedStack(
          index: _index,
          children: [
            TickerMode(enabled: _index == 0, child: const HomeScreen()),
            TickerMode(enabled: _index == 1, child: const FaultsScreen()),
            TickerMode(enabled: _index == 2, child: const HealthScreen()),
            TickerMode(enabled: _index == 3, child: const HistoryScreen()),
            TickerMode(enabled: _index == 4, child: const SettingsScreen()),
          ],
        ),
        builder: (context, child) {
          final progress = Curves.easeOutCubic.transform(_transition.value);
          final rtl = Directionality.of(context) == TextDirection.rtl;
          return Opacity(
            opacity: progress,
            child: FractionalTranslation(
              translation: Offset(
                  (rtl ? -1 : 1) * _direction * .025 * (1 - progress), 0),
              child: child,
            ),
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: selectTab,
        height: 66,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: palette.onPrimary),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: controller.dtcCodes.isNotEmpty,
              label: Text('${controller.dtcCodes.length}'),
              backgroundColor: AppColors.error,
              child: const Icon(Icons.warning_amber_outlined),
            ),
            selectedIcon: const Icon(Icons.warning_amber_rounded),
            label: 'الأعطال',
          ),
          NavigationDestination(
            icon: const Icon(Icons.health_and_safety_outlined),
            selectedIcon:
                Icon(Icons.health_and_safety_rounded, color: palette.onPrimary),
            label: 'الصحة',
          ),
          NavigationDestination(
            icon: const Icon(Icons.history_rounded),
            selectedIcon: Icon(Icons.history_rounded, color: palette.onPrimary),
            label: 'السجل',
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon:
                Icon(Icons.settings_rounded, color: palette.onPrimary),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}

/// فتح تبويب الأعطال من أي شاشة (مثل زر «عرض الأعطال والتفاصيل» في الرئيسية).
void openFaultsTab(BuildContext context) {
  MainShell.maybeOf(context)?.selectTab(1);
}
