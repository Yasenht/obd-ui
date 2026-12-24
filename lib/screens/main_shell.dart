import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../models/fleet.dart' show FleetPermission;
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/fleet/fleet_widgets.dart' show PermissionGate;
import 'all_tools_screen.dart';
import 'faults_screen.dart';
import 'health_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'vehicle_assistant_screen.dart';
import 'virtual_garage_screen.dart';

/// وجهة تبويب واحدة (نظام تنقّل واحد يعرض كشريط سفلي أو شريط جانبي).
class _ShellDestination {
  const _ShellDestination(this.label, this.icon, this.selectedIcon,
      {this.labelEn});
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// تسمية إنجليزية عند لغة en (null = العربية في اللغتين كما كانت).
  final String? labelEn;

  String labelFor(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'en'
          ? labelEn ?? label
          : label;
}

/// ترتيب التبويبات (مصدر واحد — لا أرقام ثابتة في الشاشات).
const int kHomeTabIndex = 0;

/// ToolsNavigationTab: ومنها «الأعطال» و«الصحة».
const int kToolsTabIndex = 1;

/// وضع القيادة: السيارة ثلاثية الأبعاد والمرآب ([VirtualGarageScreen]).
const int kDriveTabIndex = 2;

/// AINavigationTab.
const int kAssistantTabIndex = 3;

const List<_ShellDestination> _destinations = [
  _ShellDestination('الرئيسية', Icons.home_outlined, Icons.home_rounded,
      labelEn: 'Home'),
  // ToolsNavigationTab: شبكة كل الأدوات (AllToolsScreen).
  _ShellDestination(
      'الأدوات', Icons.grid_view_outlined, Icons.grid_view_rounded,
      labelEn: 'Tools'),
  _ShellDestination('وضع القيادة', Icons.directions_car_outlined,
      Icons.directions_car_filled_rounded,
      labelEn: 'Drive'),
  // AINavigationTab: حلّ محل «السجل» الذي انتقل إلى شريط الرئيسية
  // (HeaderHistoryButton). شاشة السجل ومسارها وبياناتها باقية كما هي.
  _ShellDestination(
      'اسأل AI', Icons.auto_awesome_outlined, Icons.auto_awesome_rounded,
      labelEn: 'Ask AI'),
  _ShellDestination(
      'الإعدادات', Icons.settings_outlined, Icons.settings_rounded,
      labelEn: 'Settings'),
];

/// الهيكل الرئيسي: خمسة تبويبات مع حماية حالة الشاشات عبر IndexedStack
/// (لا تُفقد البيانات ولا تتوقف العمليات الجارية عند التنقل).
///
/// - هاتف/لوحي عمودي: شريط تنقّل سفلي.
/// - شاشة عريضة (≥ 840): شريط جانبي على جهة البداية (يمين في العربية).
/// - زر الرجوع في تبويب غير الرئيسية يعيد للرئيسية بدل الخروج.
/// - الضغط على التبويب الحالي مرة أخرى يمرّر قائمته للأعلى.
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

  /// تبويب المساعد يُبنى عند أول زيارة فقط: لا طلبات محادثات/اقتراحات
  /// للخادم عند الإقلاع لمن لا يفتحه.
  bool _assistantVisited = false;

  /// كذلك وضع القيادة: محرّكه ثقيل، فلا يعمل إلا لمن يفتحه.
  bool _driveVisited = false;
  final GlobalKey<VirtualGarageScreenState> _drive = GlobalKey();
  bool _driveFullscreen = false;
  late final AnimationController _transition = AnimationController(
    vsync: this,
    duration: AppMotion.page,
    value: 1,
  );
  int _direction = 1;

  /// متحكم تمرير أساسي لكل تبويب: القوائم داخل التبويب ترتبط به تلقائياً
  /// (primary)، فيمكن إعادتها للأعلى دون معرفة تفاصيل كل شاشة.
  final List<ScrollController> _scrollControllers =
      List.generate(_destinations.length, (_) => ScrollController());

  /// التبويب المعروض حالياً.
  int get currentIndex => _index;

  void selectTab(int index) {
    if (_index == index) {
      _scrollToTop(index);
      return;
    }
    AppHaptics.selection(context);
    setState(() {
      _direction = index > _index ? 1 : -1;
      _index = index;
      if (index == kAssistantTabIndex) _assistantVisited = true;
      if (index == kDriveTabIndex) _driveVisited = true;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _transition.value = 1;
    } else {
      _transition.forward(from: 0);
    }
  }

  void _scrollToTop(int index) {
    final controller = _scrollControllers[index];
    final reduced = MediaQuery.disableAnimationsOf(context);
    for (final position in controller.positions.toList()) {
      if (position.pixels <= 0) continue;
      if (reduced) {
        position.jumpTo(0);
      } else {
        position.animateTo(0,
            duration: AppMotion.emphasis, curve: AppMotion.emphasized);
      }
    }
  }

  @override
  void dispose() {
    _transition.dispose();
    for (final controller in _scrollControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _tab(int index, Widget child) => TickerMode(
        enabled: _index == index,
        child: PrimaryScrollController(
          controller: _scrollControllers[index],
          child: VisibleAppScope(child: child),
        ),
      );

  Widget _icon(BuildContext context, int index, {required bool selected}) {
    final destination = _destinations[index];
    Widget icon = Icon(selected ? destination.selectedIcon : destination.icon);
    // الأيقونة المختارة «تنبض» مرة واحدة عند الاختيار (مع حركة المؤشر).
    if (selected && !AppMotion.reduced(context)) {
      icon = TweenAnimationBuilder<double>(
        key: ValueKey('nav-icon-pop-$index'),
        tween: Tween<double>(begin: .82, end: 1),
        duration: AppMotion.card,
        curve: AppMotion.spring,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: icon,
      );
    }
    // الأعطال داخل الأدوات: عددها يبقى ظاهراً في الشريط.
    if (index != kToolsTabIndex) return icon;
    // العدد وحده يتبع المتحكم، لا هيكل التطبيق كله.
    return Builder(builder: (context) {
      final count = context.controller.dtcCodes.length;
      return Semantics(
        label: count == 0 ? null : '$count أكواد أعطال',
        child: Badge(
          isLabelVisible: count > 0,
          label: Text('$count'),
          child: icon,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;

    final body = AnimatedBuilder(
      animation: _transition,
      child: RepaintBoundary(
          child: IndexedStack(
        index: _index,
        children: [
          _tab(kHomeTabIndex, const HomeScreen()),
          _tab(kToolsTabIndex, const AllToolsScreen()),
          _tab(
            kDriveTabIndex,
            _driveVisited
                ? PermissionGate(
                    permission: FleetPermission.useGarage,
                    child: Builder(
                      builder: (context) => VirtualGarageScreen(
                        key: _drive,
                        app: context.controller,
                        embedded: true,
                        onChooseVehicle: () => selectTab(kHomeTabIndex),
                        onFullscreen: (value) =>
                            setState(() => _driveFullscreen = value),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          _tab(
            kAssistantTabIndex,
            _assistantVisited
                ? const PermissionGate(
                    permission: FleetPermission.useAssistant,
                    child: VehicleAssistantScreen(source: 'navigation_tab'))
                : const SizedBox.shrink(),
          ),
          _tab(4, const SettingsScreen()),
        ],
      )),
      builder: (context, child) {
        final progress = Curves.easeOutCubic.transform(_transition.value);
        final rtl = Directionality.of(context) == TextDirection.rtl;
        return Opacity(
          opacity: progress,
          child: FractionalTranslation(
            translation:
                Offset((rtl ? -1 : 1) * _direction * .025 * (1 - progress), 0),
            child: child,
          ),
        );
      },
    );

    return PopScope(
      // الرجوع من أي تبويب غير الرئيسية يعيد للرئيسية أولاً.
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _index == 0) return;
        if (_index == kDriveTabIndex &&
            (_drive.currentState?.handleBack() ?? false)) {
          return;
        }
        selectTab(kHomeTabIndex);
      },
      child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppBreakpoints.expanded;
        final bare = _driveFullscreen && _index == kDriveTabIndex;
        if (wide) {
          return Scaffold(
            body: Row(
              children: [
                if (!bare)
                  SafeArea(
                    right: false,
                    left: false,
                    child: NavigationRail(
                      selectedIndex: _index,
                      onDestinationSelected: selectTab,
                      groupAlignment: -0.85,
                      leading: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.lg),
                        child: Icon(Icons.directions_car_filled_rounded,
                            color: palette.onPrimary, size: 28),
                      ),
                      destinations: [
                        for (var i = 0; i < _destinations.length; i++)
                          NavigationRailDestination(
                            icon: _icon(context, i, selected: false),
                            selectedIcon: _icon(context, i, selected: true),
                            label: Text(_destinations[i].labelFor(context)),
                          ),
                      ],
                    ),
                  ),
                if (!bare) VerticalDivider(width: 1, color: palette.border),
                Expanded(child: body),
              ],
            ),
          );
        }
        return Scaffold(
          body: body,
          bottomNavigationBar: bare
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: palette.border)),
                  ),
                  child: NavigationBar(
                    selectedIndex: _index,
                    onDestinationSelected: selectTab,
                    // ارتفاع يتسع مع تكبير الخط حتى لا تُقص التسميات.
                    height: 66 + (textScale - 1).clamp(0, 1) * 26,
                    animationDuration:
                        AppMotion.duration(context, AppMotion.card),
                    // خمسة تبويبات: على الهواتف الضيقة (< 70 لكل تبويب) تظهر تسمية
                    // المختار فقط — لا تسميات متزاحمة أو مقصوصة، والأيقونات
                    // ومساحات اللمس كاملة، وقارئ الشاشة يقرأ كل التسميات.
                    labelBehavior: constraints.maxWidth / _destinations.length <
                            70
                        ? NavigationDestinationLabelBehavior.onlyShowSelected
                        : NavigationDestinationLabelBehavior.alwaysShow,
                    destinations: [
                      for (var i = 0; i < _destinations.length; i++)
                        NavigationDestination(
                          icon: _icon(context, i, selected: false),
                          selectedIcon: _icon(context, i, selected: true),
                          label: _destinations[i].labelFor(context),
                        ),
                    ],
                  ),
                ),
        );
      }),
    );
  }
}

/// فتح شاشة الأعطال (من «الأدوات» أو ملخص الرئيسية).
void openFaults(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const PermissionGate(
            permission: FleetPermission.readDtc, child: FaultsScreen())));

/// فتح تبويب الأدوات (ToolsNavigationTab → AllToolsScreen) من أي شاشة —
/// مسار «عرض المزيد» في الرئيسية.
void openToolsTab(BuildContext context) {
  MainShell.maybeOf(context)?.selectTab(kToolsTabIndex);
}

/// فتح تبويب المساعد الذكي (AINavigationTab) من أي شاشة.
void openAssistantTab(BuildContext context) {
  MainShell.maybeOf(context)?.selectTab(kAssistantTabIndex);
}

/// فتح شاشة الصحة (من «الأدوات» أو ملخص الرئيسية أو تنبيه).
void openHealth(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const PermissionGate(
            permission: FleetPermission.viewHealthHistory,
            child: HealthScreen())));
