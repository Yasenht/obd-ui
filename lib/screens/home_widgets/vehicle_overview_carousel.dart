import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/app_scope.dart';
import '../../models/maintenance_plan.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/common.dart';
import '../live_data_screen.dart';
import '../maintenance_center_screen.dart'
    show
        maintenanceCategoryIcon,
        maintenanceRemainingText,
        maintenanceStateColor,
        maintenanceStateIcon;
import 'vehicle_overview.dart' show VehicleOverviewCard, openMaintenanceCenter;

// ============================================================
// VehicleOverviewCarousel — دوّار نظرة المركبة أسفل بطاقة المركبة
// ============================================================
//
// ثلاث صفحات تُسحب أفقياً (بالترتيب):
//   1. FavoriteLiveGaugesPage   — المقاييس المفضلة من البيانات الحية.
//   2. VehicleHealthStatusPage  — بطاقة «حالة المركبة» الحالية كما هي.
//   3. MaintenanceOverviewPage  — ملخص مركز الصيانة.
//
// كل البيانات من AppController ومركز الصيانة (مصدر واحد للحقيقة): لا
// استطلاع OBD ولا اشتراك Bluetooth إضافي، ولا تدوير تلقائي للصفحات.
// المعرّفات التقنية موثّقة في UI_COMPONENT_REGISTRY.md.

/// نصوص الدوّار بالعربية والإنجليزية (تتبع لغة التطبيق).
class _Strings {
  const _Strings._(this.en);

  final bool en;

  static _Strings of(BuildContext context) =>
      _Strings._(Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  List<String> get pageNames => [
        _t('المقاييس المفضلة', 'Favorite gauges'),
        _t('حالة المركبة', 'Vehicle status'),
        _t('الصيانة', 'Maintenance'),
      ];

  /// أسماء قصيرة لشريط التبديل: ثلاثة في عرض 320.
  List<String> get tabNames => [
        _t('المقاييس', 'Gauges'),
        _t('حالة المركبة', 'Status'),
        _t('الصيانة', 'Maintenance'),
      ];
  String pageOf(int index, int count) => _t(
      'الصفحة ${index + 1} من $count: ${pageNames[index]}',
      'Page ${index + 1} of $count: ${pageNames[index]}');

  // ---- المقاييس المفضلة ----
  String get favoritesTitle => pageNames[0];
  String get liveNow => _t('تحديث مباشر', 'Live');
  String get waitingReadings => _t('بانتظار القراءات', 'Waiting for readings');
  String get notCollecting => _t('لا جمع حي الآن — تُعرض آخر القراءات المحفوظة',
      'Not collecting now — showing last saved readings');
  String get openLiveData => _t('البيانات الحية', 'Live data');
  String get emptyTitle => _t('لا مقاييس مفضلة بعد', 'No favorite gauges yet');
  String get emptyBody => _t(
      'اضغط النجمة على أي حساس في شاشة البيانات الحية (حتى '
          '${LiveDataScreen.maxFavorites}) ليظهر هنا بقراءته المباشرة.',
      'Star any sensor on the Live Data screen (up to '
          '${LiveDataScreen.maxFavorites}) to see its live reading here.');
  String get chooseFavorites =>
      _t('اختيار المقاييس المفضلة', 'Choose favorite gauges');

  // ---- الصيانة ----
  String get maintenanceTitle => pageNames[2];
  String get maintenanceSubtitle =>
      _t('من مركز الصيانة', 'From the Maintenance Center');
  String get overdue => _t('تحتاج إجراءً', 'Needs action');
  String get upcoming => _t('تقترب', 'Upcoming');
  String get healthy => _t('ضمن الموعد', 'On schedule');
  String get unknown => _t('بيانات غير كافية', 'Not enough data');
  String unknownNote(int n) => _t(
      '$n ${n == 1 ? 'بند' : 'بنود'} بلا بيانات كافية — لا تُعدّ سليمة. '
          'أضف عداد آخر صيانة أو تاريخها في مركز الصيانة.',
      '$n ${n == 1 ? 'item has' : 'items have'} too little data — not counted '
          'as on schedule. Add the last service odometer or date in the '
          'Maintenance Center.');
  String get priority => _t('الأهم الآن', 'Most important now');
  String get allOnSchedule => _t('كل البنود المفعّلة ضمن مواعيدها.',
      'All active items are within their intervals.');
  String get noVehicle =>
      _t('اختر مركبة لعرض خطة صيانتها.', 'Select a vehicle to see its plan.');
  String get noPlan => _t('لا خطة صيانة بعد', 'No maintenance plan yet');
  String get noPlanBody => _t(
      'أضف بنود الصيانة أو البنود المقترحة في مركز الصيانة لمتابعتها هنا.',
      'Add maintenance items or the suggested defaults in the Maintenance '
          'Center to track them here.');
  String get loading =>
      _t('جارٍ تحميل خطة الصيانة', 'Loading maintenance plan');
  String get viewMore => _t('عرض المزيد', 'View More');
  String stateLabel(MaintenanceDueState state) => en
      ? switch (state) {
          MaintenanceDueState.ok => 'On schedule',
          MaintenanceDueState.upcoming => 'Coming up',
          MaintenanceDueState.dueNow => 'Due now',
          MaintenanceDueState.overdue => 'Overdue',
          MaintenanceDueState.unknown => 'Not enough data',
        }
      : state.label;
}

/// VehicleOverviewCarousel — الدوّار الرئيسي (شريط تبديل + 3 صفحات).
class VehicleOverviewCarousel extends StatefulWidget {
  const VehicleOverviewCarousel({super.key});

  /// عدد الصفحات.
  static const int pageCount = 3;

  @override
  State<VehicleOverviewCarousel> createState() =>
      _VehicleOverviewCarouselState();
}

class _VehicleOverviewCarouselState extends State<VehicleOverviewCarousel> {
  final PageController _controller = PageController();
  final List<double?> _heights =
      List<double?>.filled(VehicleOverviewCarousel.pageCount, null);
  int _current = 0;

  /// ارتفاع مبدئي حتى تُقاس الصفحة الأولى (إطار واحد).
  static const double _fallbackHeight = 300;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double get _page {
    if (_controller.hasClients && _controller.position.haveDimensions) {
      return _controller.page ?? _current.toDouble();
    }
    return _current.toDouble();
  }

  void _onMeasured(int index, double height) {
    if (!mounted || _heights[index] == height) return;
    setState(() => _heights[index] = height);
  }

  double _heightAt(int index) {
    final known = _heights[index];
    if (known != null) return known;
    // صفحة لم تُقس بعد: أقرب صفحة مقيسة (لا قفزة إلى قيمة عشوائية).
    for (var d = 1; d < _heights.length; d++) {
      for (final i in [index - d, index + d]) {
        if (i >= 0 && i < _heights.length && _heights[i] != null) {
          return _heights[i]!;
        }
      }
    }
    return _fallbackHeight;
  }

  /// الارتفاع يتبع موضع السحب بين صفحتين (لا قفزة عند الوصول).
  double _heightFor(double page) {
    final lower = page.floor().clamp(0, _heights.length - 1);
    final upper = page.ceil().clamp(0, _heights.length - 1);
    return lerpDouble(_heightAt(lower), _heightAt(upper), page - lower)!;
  }

  void _goTo(int index) {
    if (index == _current && (_page - index).abs() < .01) return;
    final reduced = AppMotion.reduced(context);
    if (reduced) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(index,
          duration: AppMotion.page, curve: AppMotion.move);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    const pages = <Widget>[
      FavoriteLiveGaugesPage(key: ValueKey('carousel-page-favorites')),
      VehicleHealthStatusPage(key: ValueKey('carousel-page-health')),
      MaintenanceOverviewPage(key: ValueKey('carousel-page-maintenance')),
    ];

    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => VehicleOverviewPageIndicator(
              count: pages.length,
              page: _page,
              onSelect: _goTo,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final page = _page;
              final settled = (page - page.round()).abs() < .001;
              // أثناء السحب: الارتفاع يتبع الإصبع مباشرة؛ بعد الاستقرار:
              // تغيّر المحتوى (مفضلة جديدة، تحميل الصيانة) يتحرك بنعومة.
              return TweenAnimationBuilder<double>(
                tween: Tween<double>(end: _heightFor(page)),
                duration: settled && !reduced ? AppMotion.card : Duration.zero,
                curve: AppMotion.standard,
                builder: (context, height, child) =>
                    SizedBox(height: height, child: child),
                child: child,
              );
            },
            child: PageView.builder(
              controller: _controller,
              // صفحة مجاورة مبنية مسبقاً: تُقاس قبل الوصول إليها.
              allowImplicitScrolling: true,
              itemCount: pages.length,
              onPageChanged: (index) {
                AppHaptics.selection(context);
                setState(() => _current = index);
              },
              itemBuilder: (context, index) => _CarouselPage(
                controller: _controller,
                index: index,
                fallbackPage: _current,
                reduced: reduced,
                onMeasured: (height) => _onMeasured(index, height),
                child: pages[index],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// صفحة واحدة داخل الدوّار: تُقاس بارتفاعها الطبيعي، وتتقلص وتخفت قليلاً
/// كلما ابتعدت عن المركز (فتنفصل البطاقات أثناء السحب وتلتصق عند الثبات).
class _CarouselPage extends StatelessWidget {
  const _CarouselPage({
    required this.controller,
    required this.index,
    required this.fallbackPage,
    required this.reduced,
    required this.onMeasured,
    required this.child,
  });

  final PageController controller;
  final int index;
  final int fallbackPage;
  final bool reduced;
  final ValueChanged<double> onMeasured;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final measured = OverflowBox(
      alignment: Alignment.topCenter,
      minHeight: 0,
      maxHeight: double.infinity,
      child: _SizeReporter(
        onHeight: onMeasured,
        // هامش صغير لظل البطاقة داخل حدود القص.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
          child: RepaintBoundary(child: child),
        ),
      ),
    );
    if (reduced) return measured;
    return AnimatedBuilder(
      animation: controller,
      child: measured,
      builder: (context, child) {
        final page = controller.hasClients && controller.position.haveDimensions
            ? controller.page ?? fallbackPage.toDouble()
            : fallbackPage.toDouble();
        final distance = math.min(1.0, (page - index).abs());
        final eased = Curves.easeOut.transform(distance);
        return Opacity(
          opacity: 1 - .4 * eased,
          child: Transform.scale(
            scale: 1 - .06 * eased,
            alignment: Alignment.topCenter,
            child: child,
          ),
        );
      },
    );
  }
}

/// يبلّغ عن الارتفاع الطبيعي لابنه بعد التخطيط (لا يغيّر التخطيط نفسه).
class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onHeight);

  @override
  void updateRenderObject(
      BuildContext context, _RenderSizeReporter renderObject) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (_reported == height) return;
    _reported = height;
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}

// ============================================================
// VehicleOverviewPageIndicator — شريط التبديل فوق البطاقات
// ============================================================

/// شريط بثلاثة أقسام فوق البطاقات: يسمّي ما يمكن السحب إليه، وكبسولته تتبع
/// موضع السحب نفسه (لا حركة مستقلة متأخرة). الضغط على قسم ينتقل إليه.
class VehicleOverviewPageIndicator extends StatelessWidget {
  const VehicleOverviewPageIndicator({
    super.key,
    required this.count,
    required this.page,
    required this.onSelect,
  });

  final int count;
  final double page;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = _Strings.of(context);
    final accent = AppAccentColor.of(context);
    final position = page.clamp(0.0, count - 1.0);
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: AppRadius.pillAll,
        border: Border.all(color: palette.border),
      ),
      child: Stack(
        children: [
          Align(
            alignment: AlignmentDirectional(
                count < 2 ? 0 : position / (count - 1) * 2 - 1, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / count,
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xs),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.accentColor,
                    borderRadius: AppRadius.pillAll,
                  ),
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < count; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: page.round() == i,
                    inMutuallyExclusiveGroup: true,
                    label: s.pageOf(i, count),
                    onTap: () => onSelect(i),
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: ValueKey('carousel-indicator-$i'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(i),
                      child: Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              s.tabNames[i],
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: AppFontSize.bodySmall,
                                fontWeight: FontWeight.w800,
                                color: Color.lerp(
                                    palette.text,
                                    accent.onAccentColor,
                                    1 - math.min(1.0, (page - i).abs())),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// FavoriteLiveGaugesPage — الصفحة 1: المقاييس المفضلة
// ============================================================

/// المقاييس المفضلة من شاشة البيانات الحية، بالمقياس نفسه
/// ([FavoriteSensorGaugeCard]). القراءات من الجمع الحي المركزي فقط.
class FavoriteLiveGaugesPage extends StatefulWidget {
  const FavoriteLiveGaugesPage({super.key});

  @override
  State<FavoriteLiveGaugesPage> createState() => _FavoriteLiveGaugesPageState();
}

class _FavoriteLiveGaugesPageState extends State<FavoriteLiveGaugesPage> {
  /// يعيد حساب «منذ…/قديمة» حين لا تصل قراءات جديدة (لا طلبات OBD).
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !TickerMode.valuesOf(context).enabled) return;
      if (context.controller.favoriteLiveKeys.isEmpty) return;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _openLiveData() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const LiveDataScreen()));

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final s = _Strings.of(context);
    final palette = Palette.of(context);
    final keys = LiveDataScreen.orderedFavorites(controller);
    final now = DateTime.now();
    final anyFresh = keys.any((key) {
      final value = controller.liveValue(key);
      return value != null &&
          !value.isStaleAt(now, AppController.liveStaleAfter);
    });
    final status = !controller.liveEnabled
        ? s.notCollecting
        : anyFresh
            ? s.liveNow
            : s.waitingReadings;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: s.favoritesTitle,
              subtitle: keys.isEmpty ? null : status,
              icon: Icons.star_rounded,
              iconColor: palette.warning,
              action: keys.isEmpty
                  ? null
                  : OpenLiveDataButton(onPressed: _openLiveData),
            ),
            const SizedBox(height: AppSpace.md),
            if (keys.isEmpty)
              FavoriteGaugesEmptyState(onOpenLiveData: _openLiveData)
            else
              LayoutBuilder(builder: (context, constraints) {
                const spacing = AppSpace.sm;
                final columns =
                    (constraints.maxWidth / 150).floor().clamp(2, 3).toInt();
                final width =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (var i = 0; i < keys.length; i++)
                      SizedBox(
                        key: ValueKey('favorite-gauge:${keys[i]}'),
                        width: width,
                        // ظهور متتابع عند الإضافة فقط (لا يُعاد مع كل قراءة).
                        child: MotionEntrance(
                          index: i,
                          child: FavoriteSensorGaugeCard(
                            valueKey: keys[i],
                            now: now,
                            onOpen: _openLiveData,
                          ),
                        ),
                      ),
                  ],
                );
              }),
          ],
        ),
      ),
    );
  }
}

/// FavoriteGaugesEmptyState — لا مفضلة بعد: شرح + زر للبيانات الحية.
class FavoriteGaugesEmptyState extends StatelessWidget {
  const FavoriteGaugesEmptyState({super.key, required this.onOpenLiveData});

  final VoidCallback onOpenLiveData;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = _Strings.of(context);
    return Column(
      children: [
        const SizedBox(height: AppSpace.xs),
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: palette.tint(palette.warning, .12),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.star_outline_rounded,
              size: 28, color: palette.warning),
        ),
        const SizedBox(height: AppSpace.md),
        Text(s.emptyTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppFontSize.title,
                fontWeight: FontWeight.w800,
                color: palette.text)),
        const SizedBox(height: AppSpace.xs),
        Text(s.emptyBody,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppFontSize.bodySmall,
                height: 1.5,
                color: palette.textMuted)),
        const SizedBox(height: AppSpace.lg),
        OpenLiveDataButton(onPressed: onOpenLiveData, prominent: true),
      ],
    );
  }
}

/// OpenLiveDataButton — فتح شاشة البيانات الحية (لاختيار المفضلة).
///
/// [prominent]: زر ممتلئ عريض (الحالة الفارغة)؛ وإلا رابط مدمج في الترويسة.
class OpenLiveDataButton extends StatelessWidget {
  const OpenLiveDataButton({
    super.key,
    required this.onPressed,
    this.prominent = false,
  });

  final VoidCallback onPressed;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final s = _Strings.of(context);
    void press() {
      AppHaptics.selection(context);
      onPressed();
    }

    if (prominent) {
      return MotionPress(
        child: FilledButton.tonalIcon(
          key: const ValueKey('open-live-data-button'),
          onPressed: press,
          icon: const Icon(Icons.speed_rounded, size: AppSizes.iconMd),
          label: Text(s.chooseFavorites),
        ),
      );
    }
    return MotionPress(
      child: TextButton(
        key: const ValueKey('open-live-data-button'),
        onPressed: press,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, AppSizes.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.openLiveData),
            const SizedBox(width: AppSpace.xxs),
            Icon(
              Directionality.of(context) == TextDirection.rtl
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded,
              size: AppSizes.iconMd,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// VehicleHealthStatusPage — الصفحة 2: حالة المركبة (كما هي)
// ============================================================

/// بطاقة «حالة المركبة» الحالية ([VehicleOverviewCard]) دون إعادة تصميم:
/// نفس التقييم والألوان والمؤشرات والإجراءات ومصادر البيانات.
class VehicleHealthStatusPage extends StatelessWidget {
  const VehicleHealthStatusPage({super.key});

  @override
  Widget build(BuildContext context) => const VehicleOverviewCard();
}

// ============================================================
// MaintenanceOverviewPage — الصفحة 3: ملخص مركز الصيانة
// ============================================================

/// ملخص مركز الصيانة: تصنيفه نفسه ([MaintenanceDueState]) دون إعادة حساب.
/// البنود بلا بيانات كافية لا تُعدّ سليمة أبداً.
class MaintenanceOverviewPage extends StatelessWidget {
  const MaintenanceOverviewPage({super.key});

  /// أقصى عدد بنود في «الأهم الآن» (المتأخر أولاً ثم القريب).
  static const int maxPriorityItems = 3;

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final center = controller.maintenanceCenter;
    final s = _Strings.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: ListenableBuilder(
          listenable: center,
          builder: (context, _) {
            final vehicle = controller.vehicleDetails;
            final key = vehicle == null ? null : 'vehicle:${vehicle.id.trim()}';
            // بيانات مركبة أخرى (قبل اكتمال تحميل المختارة) لا تُعرض.
            final ready = key != null && center.vehicleId == key;
            final statuses = ready
                ? center.statuses.where((st) => st.item.enabled).toList()
                : const <MaintenanceDueStatus>[];
            final Widget body;
            if (key == null) {
              body = _MaintenanceNote(text: s.noVehicle);
            } else if (!ready || (center.loading && statuses.isEmpty)) {
              body = SkeletonList(count: 2, itemHeight: 56, label: s.loading);
            } else if (statuses.isEmpty) {
              body = _MaintenanceEmpty(title: s.noPlan, body: s.noPlanBody);
            } else {
              body = _MaintenanceSummary(statuses: statuses);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: s.maintenanceTitle,
                  subtitle: s.maintenanceSubtitle,
                  icon: Icons.build_circle_outlined,
                ),
                const SizedBox(height: AppSpace.md),
                MotionSwitcher(
                  child: KeyedSubtree(
                    key: ValueKey(
                        '${key ?? 'none'}|${ready ? statuses.length : -1}'),
                    child: body,
                  ),
                ),
                if (key != null) ...[
                  const SizedBox(height: AppSpace.md),
                  ViewMoreMaintenanceButton(
                      onPressed: () => openMaintenanceCenter(context)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MaintenanceSummary extends StatelessWidget {
  const _MaintenanceSummary({required this.statuses});

  final List<MaintenanceDueStatus> statuses;

  @override
  Widget build(BuildContext context) {
    final s = _Strings.of(context);
    final attention = statuses
        .where((st) =>
            st.state == MaintenanceDueState.overdue ||
            st.state == MaintenanceDueState.dueNow)
        .toList()
      ..sort((a, b) => a.state.sortOrder.compareTo(b.state.sortOrder));
    final upcoming =
        statuses.where((st) => st.state == MaintenanceDueState.upcoming);
    final healthy = statuses.where((st) => st.state == MaintenanceDueState.ok);
    final unknown =
        statuses.where((st) => st.state == MaintenanceDueState.unknown).length;
    final priority = <MaintenanceDueStatus>[
      ...attention,
      ...upcoming,
    ].take(MaintenanceOverviewPage.maxPriorityItems).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                  child: OverdueMaintenanceSummary(count: attention.length)),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                  child: UpcomingMaintenanceSummary(count: upcoming.length)),
              const SizedBox(width: AppSpace.sm),
              Expanded(child: HealthyMaintenanceSummary(count: healthy.length)),
            ],
          ),
        ),
        if (unknown > 0) ...[
          const SizedBox(height: AppSpace.sm),
          _MaintenanceNote(
              text: s.unknownNote(unknown), icon: Icons.help_outline_rounded),
        ],
        const SizedBox(height: AppSpace.md),
        if (priority.isEmpty)
          _MaintenanceNote(
            text: s.allOnSchedule,
            icon: Icons.check_circle_outline_rounded,
          )
        else ...[
          Text(s.priority,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: Palette.of(context).textMuted)),
          const SizedBox(height: AppSpace.sm),
          for (var i = 0; i < priority.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.sm),
            MaintenanceItemCard(
                key: ValueKey('maintenance-item:${priority[i].item.id}'),
                status: priority[i]),
          ],
        ],
      ],
    );
  }
}

/// خلية عدّ واحدة (مشتركة بين الملخصات الثلاثة).
class _CountCell extends StatelessWidget {
  const _CountCell({
    required this.label,
    required this.count,
    required this.state,
  });

  final String label;
  final int count;
  final MaintenanceDueState state;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = count == 0
        ? palette.textMuted
        : palette.readable(maintenanceStateColor(state, palette));
    return Semantics(
      label: '$label: $count',
      excludeSemantics: true,
      child: Material(
        color: palette.tint(color, .07),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.mdAll,
          side: BorderSide(color: color.withValues(alpha: .25)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            AppHaptics.selection(context);
            openMaintenanceCenter(context);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(
                vertical: AppSpace.sm + 2, horizontal: AppSpace.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(maintenanceStateIcon(state), size: 18, color: color),
                const SizedBox(height: AppSpace.xs),
                AnimatedNumber(
                  value: count,
                  format: (v) => '${v.round()}',
                  style: TextStyle(
                    fontSize: AppFontSize.headline,
                    fontWeight: FontWeight.w900,
                    color: count == 0 ? palette.textMuted : palette.text,
                  ),
                ),
                Text(label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                        fontSize: AppFontSize.micro,
                        fontWeight: FontWeight.w600,
                        color: palette.textMuted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// OverdueMaintenanceSummary — المتأخر والمستحق الآن (يحتاج إجراءً).
class OverdueMaintenanceSummary extends StatelessWidget {
  const OverdueMaintenanceSummary({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => _CountCell(
      label: _Strings.of(context).overdue,
      count: count,
      state: MaintenanceDueState.overdue);
}

/// UpcomingMaintenanceSummary — بنود يقترب موعدها.
class UpcomingMaintenanceSummary extends StatelessWidget {
  const UpcomingMaintenanceSummary({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => _CountCell(
      label: _Strings.of(context).upcoming,
      count: count,
      state: MaintenanceDueState.upcoming);
}

/// HealthyMaintenanceSummary — بنود ضمن فتراتها (لا تشمل غير المعروفة).
class HealthyMaintenanceSummary extends StatelessWidget {
  const HealthyMaintenanceSummary({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => _CountCell(
      label: _Strings.of(context).healthy,
      count: count,
      state: MaintenanceDueState.ok);
}

/// MaintenanceItemCard — بند صيانة واحد: الفئة، الحالة، المتبقي، والتقدّم
/// (إن حُسب بموثوقية). يفتح مركز الصيانة.
class MaintenanceItemCard extends StatelessWidget {
  const MaintenanceItemCard({super.key, required this.status});

  final MaintenanceDueStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = _Strings.of(context);
    final color =
        palette.readable(maintenanceStateColor(status.state, palette));
    final remaining = maintenanceRemainingText(status, english: s.en);
    final stateLabel = s.stateLabel(status.state);
    final progress = status.progress;
    return Semantics(
      button: true,
      label: '${status.item.title}: $stateLabel'
          '${remaining == null ? '' : '، $remaining'}',
      excludeSemantics: true,
      child: MotionPress(
        child: Material(
          color: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.mdAll,
            side: BorderSide(
                color:
                    palette.border.withValues(alpha: palette.isDark ? .5 : 1)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              AppHaptics.selection(context);
              openMaintenanceCenter(context);
            },
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.sm + 2),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: palette.tint(color, .12),
                      borderRadius: AppRadius.mdAll,
                    ),
                    child: Icon(maintenanceCategoryIcon(status.item.category),
                        size: AppSizes.iconMd, color: color),
                  ),
                  const SizedBox(width: AppSpace.sm + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(status.item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: AppFontSize.bodySmall,
                                      fontWeight: FontWeight.w800,
                                      color: palette.text)),
                            ),
                            const SizedBox(width: AppSpace.xs),
                            Icon(maintenanceStateIcon(status.state),
                                size: AppSizes.iconXs, color: color),
                            const SizedBox(width: AppSpace.xxs),
                            Text(stateLabel,
                                style: TextStyle(
                                    fontSize: AppFontSize.micro,
                                    fontWeight: FontWeight.w700,
                                    color: color)),
                          ],
                        ),
                        if (remaining != null) ...[
                          const SizedBox(height: AppSpace.xxs),
                          Text(remaining,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: AppFontSize.caption,
                                  color: palette.textMuted)),
                        ],
                        if (progress != null) ...[
                          const SizedBox(height: AppSpace.xs + 2),
                          AnimatedProgressBar(
                            value: progress.clamp(0, 1).toDouble(),
                            color: color,
                            height: 5,
                            semanticsLabel: status.item.title,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ViewMoreMaintenanceButton — «عرض المزيد»: يفتح مركز الصيانة الموجود.
class ViewMoreMaintenanceButton extends StatelessWidget {
  const ViewMoreMaintenanceButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final s = _Strings.of(context);
    final accent = AppAccentColor.of(context);
    return MotionPress(
      child: OutlinedButton(
        key: const ValueKey('view-more-maintenance-button'),
        style: OutlinedButton.styleFrom(
          foregroundColor: accent.accentForegroundColor,
          side: BorderSide(color: accent.accentBorderColor, width: 1.2),
          minimumSize: const Size.fromHeight(AppSizes.minTouchTarget),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        ),
        onPressed: () {
          AppHaptics.selection(context);
          onPressed();
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(s.viewMore),
            const SizedBox(width: AppSpace.xs),
            Icon(
              Directionality.of(context) == TextDirection.rtl
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded,
              size: AppSizes.iconMd,
            ),
          ],
        ),
      ),
    );
  }
}

class _MaintenanceNote extends StatelessWidget {
  const _MaintenanceNote({required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon ?? Icons.info_outline_rounded,
            size: AppSizes.iconSm, color: palette.textMuted),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  height: 1.45,
                  color: palette.textMuted)),
        ),
      ],
    );
  }
}

class _MaintenanceEmpty extends StatelessWidget {
  const _MaintenanceEmpty({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Column(
      children: [
        Icon(Icons.event_note_outlined, size: 32, color: palette.textMuted),
        const SizedBox(height: AppSpace.sm),
        Text(title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppFontSize.body,
                fontWeight: FontWeight.w800,
                color: palette.text)),
        const SizedBox(height: AppSpace.xs),
        Text(body,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppFontSize.caption,
                height: 1.45,
                color: palette.textMuted)),
      ],
    );
  }
}
