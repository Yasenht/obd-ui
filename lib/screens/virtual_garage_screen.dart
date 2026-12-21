import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../controllers/garage_controller.dart';
import '../data/garage_store.dart' show GarageQuality;
import '../models/garage_model.dart';
import '../services/vehicle_motion_tracker.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import '../widgets/vehicle_3d/vehicle_3d_stage.dart';
import '../widgets/vehicle_3d/vehicle_3d_view.dart';
import '../widgets/vehicle_brand_logo.dart';
import '../widgets/vehicle_image_card.dart';
import '../widgets/virtual_garage/garage_body_strip.dart';
import '../widgets/virtual_garage/garage_controls.dart';
import '../widgets/virtual_garage/garage_engine.dart';
import '../widgets/virtual_garage/garage_provider_photo.dart';
import '../widgets/virtual_garage/garage_health_panel.dart';
import '../widgets/virtual_garage/garage_motion_panel.dart';
import '../widgets/virtual_garage/garage_panels.dart';
import '../widgets/virtual_garage/garage_strings.dart';
import 'home_widgets/vehicle_specs_editor.dart';

enum _Panel { views, customize, environment, interact, health }

/// المرآب الافتراضي: المركبة النشطة بمجسّم تفاعلي، وتخصيص مظهرها، وحالة
/// أنظمتها من بيانات التشخيص الموجودة.
class VirtualGarageScreen extends StatefulWidget {
  const VirtualGarageScreen({
    super.key,
    required this.app,
    this.engineFactory,
    this.embedded = false,
    this.onChooseVehicle,
    this.onFullscreen,
  });

  final AppController app;

  /// تبويب «وضع القيادة» داخل الهيكل الرئيسي: بلا زر رجوع، والهيكل يسأل
  /// [VirtualGarageScreenState.handleBack] عند الرجوع.
  final bool embedded;

  /// لا مركبة مختارة: يذهب إلى حيث تُختار.
  final VoidCallback? onChooseVehicle;

  /// ملء الشاشة: الهيكل يخفي الشريط السفلي.
  final ValueChanged<bool>? onFullscreen;

  /// للاختبارات: محرّك بديل بلا WebView.
  final GarageEngine Function()? engineFactory;

  static Future<void> open(BuildContext context) {
    final app = context.controller;
    return Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => VirtualGarageScreen(app: app)));
  }

  @override
  State<VirtualGarageScreen> createState() => VirtualGarageScreenState();
}

/// حالة عامة ليسألها الهيكل عند زر الرجوع.
class VirtualGarageScreenState extends State<VirtualGarageScreen>
    with WidgetsBindingObserver {
  late final GarageController _garage;
  final GlobalKey<Vehicle3DStageState> _stage = GlobalKey();
  _Panel? _panel;
  bool _fullscreen = false;
  bool _visible = true;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _garage =
        GarageController(app: widget.app, engineFactory: widget.engineFactory)
          ..onHotspot = (system) {
            if (mounted) unawaited(showGarageSystem(context, system));
          }
          ..addListener(_syncHotspots);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _garage.configure(
      // اختيار المستخدم أو النظام فقط. AppPolicies تقلّل حركة الواجهة أثناء
      // القيادة أيضاً، أما حركة السيارة هنا فهي المعلومة نفسها.
      reducedMotion: widget.app.reduceMotion ||
          WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
              .disableAnimations,
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
    );
    // شاشة أخرى فوقنا: لا رسم في الخلفية.
    _visible = TickerMode.valuesOf(context).enabled;
    _syncActive();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    _syncActive();
  }

  void _syncActive() => _garage.setActive(_visible &&
      _lifecycle != AppLifecycleState.paused &&
      _lifecycle != AppLifecycleState.hidden);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _garage.dispose();
    super.dispose();
  }

  List<Map<String, Object?>> _spots = const [];

  /// العلامات تظهر مع لوحة الصحة فقط، فلا تغطي السيارة بقية الوقت.
  void _syncHotspots() {
    if (!mounted) return;
    final items = _panel == _Panel.health && !_fullscreen && !_driving
        ? garageHotspots(_garage.health, _garage.capabilities.hotspots,
            GarageStrings.of(context))
        : const <Map<String, Object?>>[];
    if (items.toString() == _spots.toString()) return;
    _spots = items;
    _garage.showHotspots(items);
  }

  /// السيارة على الطريق: لوحة القيادة بدل شريط المرآب.
  bool get _driving =>
      _garage.motion.onRoad && _garage.phase == GaragePhase.ready;

  void _select(_Panel? panel) {
    AppHaptics.selection(context);
    setState(() => _panel = panel == _panel ? null : panel);
    if (_garage.comparing) _garage.compare(false);
    _syncHotspots();
  }

  /// true إن استهلك التبويب الرجوع (خرج من ملء الشاشة أو أغلق لوحة).
  bool handleBack() {
    if (_fullscreen) {
      _setFullscreen(false);
      return true;
    }
    if (_panel != null) {
      setState(() => _panel = null);
      _syncHotspots();
      return true;
    }
    return false;
  }

  void _setFullscreen(bool value) {
    setState(() => _fullscreen = value);
    widget.onFullscreen?.call(value);
    _syncHotspots();
  }

  void _view(GarageView view) {
    _garage.setView(view);
    if (Vehicle3DStage.poseFor(view) case final pose?) {
      _stage.currentState?.moveTo(pose);
    }
  }

  void _reset() {
    _garage.resetCamera();
    _stage.currentState
        ?.moveTo(Vehicle3DStage.poseFor(GarageView.frontThreeQuarter)!);
  }

  Future<void> _confirmLeave(GarageStrings s) async {
    final leave = await confirmAction(
      context,
      title: s.leaveTitle,
      message: s.leaveMessage,
      confirmLabel: s.leave,
      cancelLabel: s.stay,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _garage,
      builder: (context, _) {
        final s = GarageStrings.of(context);
        final scene = AnnotatedRegion<SystemUiOverlayStyle>(
          // المشهد داكن في الوضعين.
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: VehicleStage.edge,
            body: LayoutBuilder(
                builder: (context, constraints) =>
                    _layout(context, s, constraints.biggest)),
          ),
        );
        // داخل التبويب لا شيء يضيع بالمغادرة: الشاشة والتعديلات باقية.
        if (widget.embedded) return scene;
        return PopScope(
          canPop: !_garage.dirty && !_fullscreen,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_fullscreen) {
              _setFullscreen(false);
            } else {
              unawaited(_confirmLeave(s));
            }
          },
          child: scene,
        );
      },
    );
  }

  Widget _layout(BuildContext context, GarageStrings s, Size size) {
    // عريض أو أفقي: اللوحة بجانب السيارة لا تحتها.
    final wide =
        size.width >= AppBreakpoints.medium && size.width > size.height;
    final ready = _garage.phase == GaragePhase.ready;
    _garage.setBottomInset(_fullscreen || wide
        ? 0
        : _driving
            ? 262
            : _panel == null
                ? 0
                : size.height * .40);
    final insets = MediaQuery.paddingOf(context);
    final stage = Stack(
      fit: StackFit.expand,
      children: [
        _scene(context),
        _PhaseOverlay(
          garage: _garage,
          strings: s,
          onChooseVehicle: widget.onChooseVehicle,
        ),
      ],
    );
    if (_fullscreen) {
      return Stack(
        fit: StackFit.expand,
        children: [
          stage,
          // ملء الشاشة لا يخفي السرعة ولا حالة البيانات أثناء القيادة.
          if (_driving)
            PositionedDirectional(
              start: AppSpace.md,
              bottom: insets.bottom + AppSpace.md,
              child: GarageDriveHud(garage: _garage),
            ),
          PositionedDirectional(
            top: insets.top + AppSpace.sm,
            end: AppSpace.md,
            child: GarageRoundButton(
              icon: Icons.fullscreen_exit_rounded,
              tooltip: s.exitFullscreen,
              onPressed: () => _setFullscreen(false),
            ),
          ),
        ],
      );
    }

    final side = ready && !_driving
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GarageRoundButton(
                icon: Icons.fullscreen_rounded,
                tooltip: s.fullscreen,
                onPressed: () => _setFullscreen(true),
              ),
              GarageRoundButton(
                key: const ValueKey('garage-reset-camera'),
                icon: Icons.center_focus_strong_rounded,
                tooltip: s.resetCamera,
                onPressed: _reset,
              ),
              if (!_garage.basic && !AppMotion.reduced(context))
                GarageRoundButton(
                  icon: Icons.autorenew_rounded,
                  tooltip: s.autoRotate,
                  selected: _garage.autoRotate,
                  onPressed: _garage.locked ? null : _garage.toggleAutoRotate,
                ),
            ],
          )
        : null;
    final header = _Header(
      garage: _garage,
      strings: s,
      onSettings: () => unawaited(showGarageSettings(context, _garage)),
      onMatch: () => unawaited(_showMatch(context)),
      back: !widget.embedded,
    );
    final dock = !ready
        ? null
        : _driving
            ? GarageDriveCluster(
                garage: _garage, onFullscreen: () => _setFullscreen(true))
            : _Dock(
                panel: _panel,
                garage: _garage,
                strings: s,
                onSelect: _select,
                maxPanelHeight: wide ? size.height : size.height * .42,
                onView: _view,
              );

    if (wide) {
      return Row(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                stage,
                Positioned(top: 0, left: 0, right: 0, child: header),
                if (side != null)
                  PositionedDirectional(
                      end: AppSpace.md,
                      bottom: insets.bottom + AppSpace.md,
                      child: side),
              ],
            ),
          ),
          if (dock != null)
            SizedBox(
              width: (size.width * .4).clamp(300, 400),
              child: SafeArea(
                left: false,
                child: Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child:
                        Align(alignment: Alignment.bottomCenter, child: dock)),
              ),
            ),
        ],
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        stage,
        Positioned(top: 0, left: 0, right: 0, child: header),
        if (dock != null)
          Positioned(
            left: AppSpace.md,
            right: AppSpace.md,
            bottom: insets.bottom + AppSpace.md,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (side != null && _panel == null)
                  Align(alignment: AlignmentDirectional.centerEnd, child: side),
                const SizedBox(height: AppSpace.sm),
                // على الشاشات القصيرة يتقلص اللوح ويُمرَّر بدل أن يتجاوز.
                Flexible(child: dock),
              ],
            ),
          ),
      ],
    );
  }

  Widget _scene(BuildContext context) {
    final engine = _garage.engine;
    final showEngine =
        !_garage.basic && engine != null && _garage.phase == GaragePhase.ready;
    final preview = _garage.providerPreview;
    if (_garage.phase == GaragePhase.photo) {
      final vehicle = _garage.vehicle;
      return VehicleStage(
        child: vehicle == null
            ? null
            : preview != null
                ? GarageProviderPhoto(
                    url: preview,
                    fallback: VehicleImageCard(
                      vehicleId: vehicle.id,
                      make: vehicle.make,
                      model: vehicle.model,
                      year: vehicle.year,
                      generation: vehicle.specs?.generation,
                      height: 260,
                      borderRadius: BorderRadius.zero,
                    ),
                  )
                : Center(
                    child: VehicleImageCard(
                      vehicleId: vehicle.id,
                      make: vehicle.make,
                      model: vehicle.model,
                      year: vehicle.year,
                      generation: vehicle.specs?.generation,
                      height: 260,
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        // الرسّام المدمج للأجهزة التي لا تدعم المحرّك فقط: شكله يختلف عن
        // المجسّم الحديث، فلا يظهر قبله أثناء التحميل.
        if (_garage.basic)
          Vehicle3DStage(
            key: _stage,
            bodyType: _garage.query.bodyType,
            color: _garage.shownPaint,
            enabled: !_garage.locked,
          )
        else
          VehicleStage(
            // صورة المزوّد للسيارة نفسها ريثما يجهز المجسّم: لا انتظار أمام
            // مسرح فارغ، ولا تقدّم مزيّف.
            child: preview != null &&
                    (_garage.phase == GaragePhase.matching ||
                        _garage.phase == GaragePhase.loading)
                ? Opacity(
                    opacity: .55,
                    child: GarageProviderPhoto(
                        url: preview, fallback: const SizedBox.shrink()),
                  )
                : null,
          ),
        if (engine != null && !_garage.basic)
          AnimatedOpacity(
            opacity: showEngine ? 1 : 0,
            duration: AppMotion.duration(context, AppMotion.page),
            curve: AppMotion.standard,
            child: IgnorePointer(
              ignoring: !showEngine,
              child: Semantics(
                label: Vehicle3DStrings.of(context)
                    .semantics(_garage.query.bodyType),
                hint: Vehicle3DStrings.of(context).hint,
                child: engine.buildView(context),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _showMatch(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        sheetAnimationStyle: AppMotion.sheetStyle(context),
        builder: (context) => ListenableBuilder(
          listenable: _garage,
          builder: (context, _) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
              child: _MatchDetails(
                garage: _garage,
                onDone: () => Navigator.pop(context),
              ),
            ),
          ),
        ),
      );
}

/// شريط الهوية: الشعار والاسم والموديل وحالة المطابقة.
class _Header extends StatelessWidget {
  const _Header({
    required this.garage,
    required this.strings,
    required this.onSettings,
    required this.onMatch,
    required this.back,
  });

  final GarageController garage;
  final GarageStrings strings;
  final VoidCallback onSettings;
  final VoidCallback onMatch;
  final bool back;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final vehicle = garage.vehicle;
    final name = vehicle?.name.trim() ?? '';
    final model = [
      vehicle?.make,
      vehicle?.model,
      vehicle?.year?.toString(),
      vehicle?.specs?.trim,
    ].nonNulls.where((part) => part.trim().isNotEmpty).join(' ');
    final match = garage.match;
    final driving = garage.motion.onRoad && garage.phase == GaragePhase.ready;
    const shadow = [Shadow(color: Color(0x99000000), blurRadius: 12)];
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xB3000000), Color(0x00000000)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IconTheme(
                data: const IconThemeData(color: Colors.white),
                child: Row(
                  children: [
                    if (back)
                      const BackButton(color: Colors.white)
                    else
                      const SizedBox(width: AppSpace.lg),
                    if (vehicle?.make != null) ...[
                      VehicleBrandLogo(make: vehicle!.make, size: 36),
                      const SizedBox(width: AppSpace.md),
                    ],
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name.isEmpty ? s.title : name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: AppFontSize.titleLarge,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                shadows: shadow,
                              ),
                            ),
                            if (model.isNotEmpty)
                              Text(
                                model,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AppFontSize.bodySmall,
                                  color: Colors.white.withValues(alpha: .88),
                                  shadows: shadow,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('garage-quality'),
                      tooltip: s.settings,
                      color: Colors.white,
                      onPressed: onSettings,
                      icon: const Icon(Icons.tune_rounded),
                    ),
                  ],
                ),
              ),
              if (match != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
                  child: Wrap(
                    spacing: AppSpace.sm,
                    children: [
                      _MatchChip(kind: match.kind, strings: s, onTap: onMatch),
                      if (garage.motionSettings.sync &&
                          garage.phase == GaragePhase.ready)
                        GarageMotionChip(
                            motion: garage.motion, onTap: onSettings),
                    ],
                  ),
                ),
              if (garage.phase == GaragePhase.ready ||
                  garage.phase == GaragePhase.photo)
                GarageBodyStrip(states: garage.body),
              if (!driving) const GarageLiveStrip(),
              if (garage.motion.moving && garage.anyDoorOpen)
                _Banner(
                    icon: Icons.warning_amber_rounded, text: s.openWhileMoving),
              if (driving && garage.motion.mode == MotionMode.disconnected)
                _Banner(icon: Icons.link_off_rounded, text: s.dataLost),
              if (garage.basic &&
                  garage.store.quality != GarageQuality.basic &&
                  garage.phase == GaragePhase.ready)
                _Banner(icon: Icons.info_rounded, text: s.basicNotice),
              if (garage.demo)
                _Banner(icon: Icons.science_rounded, text: s.demoNote),
              if (garage.locked && !garage.passenger)
                _Banner(icon: Icons.front_hand_rounded, text: s.locked),
            ],
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          margin: const EdgeInsets.fromLTRB(
              AppSpace.lg, AppSpace.sm, AppSpace.lg, 0),
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: const Color(0xFF0F1216).withValues(alpha: .82),
            borderRadius: AppRadius.mdAll,
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: AppColors.warningOnDark),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(text,
                    style: const TextStyle(
                        fontSize: AppFontSize.bodySmall, color: Colors.white)),
              ),
            ],
          ),
        ),
      );
}

class _MatchChip extends StatelessWidget {
  const _MatchChip({
    required this.kind,
    required this.strings,
    required this.onTap,
  });

  final GarageMatchKind kind;
  final GarageStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (kind) {
      GarageMatchKind.exact => (
          Icons.verified_rounded,
          AppColors.successOnDark
        ),
      GarageMatchKind.generation => (
          Icons.check_circle_outline_rounded,
          AppColors.infoOnDark
        ),
      GarageMatchKind.approximate => (
          Icons.change_history_rounded,
          AppColors.warningOnDark
        ),
      GarageMatchKind.underReview => (
          Icons.hourglass_top_rounded,
          AppColors.infoOnDark
        ),
      GarageMatchKind.unavailable => (
          Icons.do_not_disturb_on_outlined,
          Colors.white70
        ),
    };
    return Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('garage-match'),
        onTap: onTap,
        borderRadius: AppRadius.pillAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md, vertical: AppSpace.xs + 2),
              decoration: BoxDecoration(
                color: const Color(0xFF0F1216).withValues(alpha: .72),
                borderRadius: AppRadius.pillAll,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: AppSpace.xs + 2),
                  Flexible(
                    child: Text(
                      strings.matchTitle(kind),
                      style: const TextStyle(
                        fontSize: AppFontSize.caption,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  const Icon(Icons.info_outline_rounded,
                      size: 14, color: Colors.white70),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ما يظهر فوق المشهد حين لا تكون السيارة جاهزة.
class _PhaseOverlay extends StatelessWidget {
  const _PhaseOverlay({
    required this.garage,
    required this.strings,
    this.onChooseVehicle,
  });

  final GarageController garage;
  final GarageStrings strings;
  final VoidCallback? onChooseVehicle;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final palette = Palette.of(context);
    final Widget? content = switch (garage.phase) {
      GaragePhase.ready => null,
      GaragePhase.matching || GaragePhase.loading => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 200,
              child: LinearProgressIndicator(
                value: garage.progress,
                minHeight: 5,
                borderRadius: AppRadius.pillAll,
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              garage.progress == null
                  ? s.preparing
                  : '${s.downloading} ${(garage.progress! * 100).round()}%',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppFontSize.bodySmall, color: palette.text),
            ),
          ],
        ),
      GaragePhase.failed => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.cloud_off_rounded, size: 32, color: palette.warning),
            const SizedBox(height: AppSpace.md),
            Text(
              s.failure(garage.failure!),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppFontSize.body, height: 1.5, color: palette.text),
            ),
            const SizedBox(height: AppSpace.lg),
            FilledButton(
              key: const ValueKey('garage-retry'),
              onPressed: () => unawaited(garage.retry()),
              child: Text(s.retry),
            ),
            const SizedBox(height: AppSpace.sm),
            TextButton(
              onPressed: () => unawaited(garage.decline()),
              child: Text(s.showPhoto),
            ),
          ],
        ),
      GaragePhase.approval => _MatchDetails(garage: garage),
      GaragePhase.photo => garage.vehicle == null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.noVehicle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: AppFontSize.body, color: palette.text)),
                if (onChooseVehicle case final choose?) ...[
                  const SizedBox(height: AppSpace.lg),
                  FilledButton(
                    key: const ValueKey('garage-choose-vehicle'),
                    onPressed: choose,
                    child: Text(s.chooseVehicle),
                  ),
                ],
              ],
            )
          : _MatchDetails(garage: garage),
    };
    if (content == null) return const SizedBox.shrink();
    final bottom = garage.phase == GaragePhase.approval ||
        garage.phase == GaragePhase.photo;
    return SafeArea(
      child: Align(
        alignment: bottom ? Alignment.bottomCenter : Alignment.center,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 480,
              maxHeight: MediaQuery.sizeOf(context).height * .62,
            ),
            child: GarageGlass(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شرح المطابقة وفروقها وأزرارها. تظهر قبل أول عرض لشكل تقريبي، ومن شارة
/// المطابقة في أي وقت.
class _MatchDetails extends StatelessWidget {
  const _MatchDetails({required this.garage, this.onDone});

  final GarageController garage;

  /// داخل ورقة: يغلقها بعد الاختيار.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final match = garage.match ?? GarageMatch.unavailable;
    final model = match.model;
    final showing = garage.phase == GaragePhase.ready;
    final muted = TextStyle(
        fontSize: AppFontSize.bodySmall, height: 1.5, color: palette.textMuted);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.matchTitle(match.kind),
            style: TextStyle(
                fontSize: AppFontSize.title,
                fontWeight: FontWeight.w800,
                color: palette.text)),
        const SizedBox(height: AppSpace.xs),
        Text(s.matchExplain(match.kind), style: muted),
        if (match.differences.isNotEmpty) ...[
          const SizedBox(height: AppSpace.md),
          for (final difference in match.differences)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs + 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.remove_rounded,
                        size: 16, color: palette.textMuted),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(s.difference(difference),
                        style: TextStyle(
                            fontSize: AppFontSize.bodySmall,
                            height: 1.4,
                            color: palette.text)),
                  ),
                ],
              ),
            ),
        ],
        if (model?.provider case final provider?) ...[
          const SizedBox(height: AppSpace.sm),
          Text(
              [
                '${s.source}: ${s.providerName(provider.id)}'
                    '${provider.generation == null ? '' : ' · ${provider.generation}'}',
                if (provider.watermarked) s.watermarkNote,
                if (model!.rigid) s.rigidNote,
              ].join('\n'),
              style: muted),
        ],
        if (garage.suggestedPreviewPaint case final paint?) ...[
          const SizedBox(height: AppSpace.xs),
          TextButton.icon(
            key: const ValueKey('garage-preview-paint'),
            onPressed: () => garage
                .setPreviewPaint(garage.previewPaint == null ? paint : null),
            icon: const Icon(Icons.palette_outlined, size: 18),
            label: Text(
                garage.previewPaint == null
                    ? s.nearestPaint(paint)
                    : s.originalPaint,
                textAlign: TextAlign.center),
          ),
          Text(s.paintPhotoOnly, style: muted),
        ],
        if (match.catalogIssue case final issue?) ...[
          const SizedBox(height: AppSpace.sm),
          Text(s.catalogIssue(issue), style: muted),
        ],
        if (onDone != null && model != null && model.provider == null) ...[
          const SizedBox(height: AppSpace.sm),
          Text(
              '${s.source}: ${model.source}\n'
              '${s.license}: ${model.attribution == null && model.bundled ? s.ownWork : model.licenseName}'
              '${model.attribution == null ? '' : '\n${model.attribution}'}',
              style: muted),
        ],
        const SizedBox(height: AppSpace.md),
        if (model != null && !showing)
          FilledButton(
            key: const ValueKey('garage-accept'),
            onPressed: () {
              unawaited(garage.accept());
              onDone?.call();
            },
            child: Text(s.approve, textAlign: TextAlign.center),
          ),
        if (garage.phase == GaragePhase.approval ||
            (showing && match.kind != GarageMatchKind.exact))
          TextButton(
            key: const ValueKey('garage-decline'),
            onPressed: () {
              unawaited(garage.decline());
              onDone?.call();
            },
            child: Text(s.showPhoto, textAlign: TextAlign.center),
          ),
        if (match.kind != GarageMatchKind.exact)
          TextButton(
            onPressed: () => unawaited(showVehicleSpecsEditor(context)),
            child: Text(s.completeSpecs, textAlign: TextAlign.center),
          ),
        // لا يظهر إلا إذا كان للخادم من يستقبل الطلب.
        if (garage.canRequestModel && match.kind != GarageMatchKind.exact)
          TextButton(
            key: const ValueKey('garage-request'),
            onPressed: () => unawaited(_request(context, s)),
            child: Text(s.requestModel, textAlign: TextAlign.center),
          ),
        // نسخة التطوير فقط: ما وصل من فهرس الخادم ولماذا رُفض، لتشخيص
        // التكامل على الهاتف بلا سجل تشغيل.
        if (kDebugMode) ...[
          const SizedBox(height: AppSpace.md),
          SelectableText(
            key: const ValueKey('garage-catalog-report'),
            garage.library.remote == null
                ? 'Catalog: off (GARAGE_MODEL_API=false)'
                : 'Catalog: ${garage.library.remote!.lastReport ?? 'no reply yet'}',
            textDirection: TextDirection.ltr,
            style: muted.copyWith(fontSize: AppFontSize.micro),
          ),
        ],
      ],
    );
  }

  Future<void> _request(BuildContext context, GarageStrings s) async {
    try {
      await garage.requestModel();
      if (context.mounted) showFeedback(context, s.requestSent);
    } on Exception {
      if (context.mounted) {
        showFeedback(context, s.requestFailed, tone: StatusTone.warning);
      }
    }
  }
}

/// شريط التحكم ولوحته القابلة للتوسع.
class _Dock extends StatelessWidget {
  const _Dock({
    required this.panel,
    required this.garage,
    required this.strings,
    required this.onSelect,
    required this.onView,
    required this.maxPanelHeight,
  });

  final _Panel? panel;
  final GarageController garage;
  final GarageStrings strings;
  final ValueChanged<_Panel?> onSelect;
  final ValueChanged<GarageView> onView;
  final double maxPanelHeight;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final caps = garage.capabilities;
    final items = [
      (_Panel.views, Icons.threesixty_rounded, s.views),
      if (garage.basic || caps.paint)
        (_Panel.customize, Icons.palette_rounded, s.customize),
      if (!garage.basic)
        (_Panel.environment, Icons.landscape_rounded, s.environment),
      if (!garage.basic && caps.hasInteractions)
        (_Panel.interact, Icons.touch_app_rounded, s.interact),
      (_Panel.health, Icons.monitor_heart_rounded, s.health),
    ];
    final open = items.any((item) => item.$1 == panel) ? panel : null;
    final content = switch (open) {
      null => null,
      _Panel.views => GarageViewsPanel(controller: garage, onView: onView),
      _Panel.customize => GarageCustomizePanel(controller: garage),
      _Panel.environment => GarageEnvironmentPanel(controller: garage),
      _Panel.interact => GarageInteractPanel(controller: garage),
      _Panel.health => GarageHealthPanel(health: garage.health),
    };
    return GarageGlass(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: AnimatedSize(
              duration: AppMotion.sizeDuration(context, AppMotion.card),
              curve: AppMotion.standard,
              alignment: Alignment.bottomCenter,
              child: content == null
                  ? const SizedBox(width: double.infinity)
                  : ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: maxPanelHeight),
                      child: SingleChildScrollView(
                        key: ValueKey('panel-${open!.name}'),
                        padding: const EdgeInsets.fromLTRB(
                            AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.sm),
                        child: content,
                      ),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.xs),
            child: Row(
              children: [
                for (final (id, icon, label) in items)
                  Expanded(
                    child: _DockItem(
                      key: ValueKey('dock-${id.name}'),
                      icon: icon,
                      label: label,
                      selected: id == open,
                      onTap: () => onSelect(id),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final color = selected ? accent.accentForegroundColor : palette.textMuted;
    return Semantics(
      button: true,
      expanded: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: MotionPress(
        child: InkWell(
          borderRadius: AppRadius.lgAll,
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.duration(context, AppMotion.short),
            curve: AppMotion.standard,
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(
                horizontal: 2, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: selected
                  ? accent.accentContainerColor
                  : accent.accentContainerColor.withValues(alpha: 0),
              borderRadius: AppRadius.lgAll,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(height: AppSpace.xxs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: AppFontSize.micro,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? palette.text : palette.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
