import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../models/fleet.dart' show FleetPermission;
import '../models/trip.dart';
import '../models/trip_location.dart';
import '../services/street_tile_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/fleet/fleet_widgets.dart' show PermissionGate;
import '../widgets/common.dart';
import '../widgets/page_information.dart';
import 'trip_street_layer.dart';
import 'trips_screen.dart' show formatKm, formatTripDuration;

// ============================================================
// TripRouteScreen + TripRouteMap — المسار المسجّل لرحلة
// ============================================================
//
// يُرسم المسار من نقاط الجهاز الفعلية بإسقاط مركاتور. حيث انقطع الموقع يبقى
// فراغ. خريطة الشوارع خلفه اختيارية وبموافقة: تحميلها يكشف المنطقة لمزوّدها.

class _Strings {
  const _Strings._(this.en);
  final bool en;

  static _Strings of(BuildContext context) =>
      _Strings._(Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  String get title => _t('مسار الرحلة', 'Trip route');
  String get start => _t('البداية', 'Start');
  String get end => _t('النهاية', 'End');
  String get fit => _t('عرض المسار كاملاً', 'Fit route');
  String get showStreets => _t('إظهار الشوارع', 'Show streets');
  String get hideStreets => _t('إخفاء الشوارع', 'Hide streets');
  String get streetsFailed =>
      _t('تعذّر تحميل الشوارع', 'Streets could not be loaded');
  String get consentTitle => _t('إظهار خريطة الشوارع؟', 'Show the street map?');
  String get consentBody => _t(
      'لتحميل الخريطة يعرف مزوّدها (OpenStreetMap) المنطقة التي تشاهدها '
          'وعنوان الإنترنت لهاتفك.\n\n'
          'لا يُرسل مسارك ولا بيانات سيارتك، ويمكنك إخفاء الشوارع في أي وقت.',
      'To load the map, its provider (OpenStreetMap) learns the area you are '
          "viewing and your phone's internet address.\n\n"
          'Your route and vehicle data are not sent, and you can hide the '
          'streets at any time.');
  String get consentNo => _t('ليس الآن', 'Not now');
  String get distance => _t('المسافة', 'Distance');
  String get duration => _t('المدة', 'Duration');
  String get km => _t('كم', 'km');
  String get m => _t('م', 'm');
  String gaps(int n) => en
      ? 'Route incomplete: location was lost $n ${n == 1 ? 'time' : 'times'}. '
          'Nothing is drawn there.'
      : 'المسار غير مكتمل: انقطع الموقع ${n == 1 ? 'مرة' : n == 2 ? 'مرتين' : '$n مرات'}، '
          'ولا يُرسم شيء مكانه.';
  String get missingTitle =>
      _t('لا مسار لهذه الرحلة', 'No route for this trip');
  String get missingBody => _t(
      'لم يُسجَّل موقع كافٍ، أو حُذف المسار من هذا الهاتف.',
      'Not enough location was recorded, or the route was deleted from this '
          'phone.');
  String mapLabel(int gaps) => en
      ? 'Map of the recorded route${gaps > 0 ? ', with $gaps gaps' : ''}'
      : 'رسم المسار المسجّل${gaps > 0 ? '، وفيه $gaps انقطاع' : ''}';
}

Future<void> openTripRoute(BuildContext context, TripSummary trip) =>
    Navigator.of(context).push(
        MaterialPageRoute<void>(
            builder: (_) => PermissionGate(
                permission: FleetPermission.viewRoutes,
                child: TripRouteScreen(trip: trip))));

class TripRouteScreen extends StatefulWidget {
  const TripRouteScreen({super.key, required this.trip, this.route});

  final TripSummary trip;

  /// مسار جاهز (للاختبارات)؛ null = يُقرأ من ملف الرحلة.
  final TripRoute? route;

  @override
  State<TripRouteScreen> createState() => _TripRouteScreenState();
}

class _TripRouteScreenState extends State<TripRouteScreen> {
  Future<TripRoute>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ready = widget.route;
    _route ??= ready != null
        ? Future<TripRoute>.value(ready)
        : context.controller.tripRoutes.loadRoute(
            widget.trip.vehicleId, widget.trip.id,
            endedAt: widget.trip.endedAt);
  }

  Widget _map(TripRoute route) {
    // تعمل الشاشة أيضاً بلا AppScope (مسار جاهز): بلا شوارع.
    final streets = AppScope.maybeOf(context)?.streetTiles;
    if (streets == null || !streets.available) {
      return TripRouteMap(route: route);
    }
    return ListenableBuilder(
      listenable: streets,
      builder: (context, _) => TripRouteMap(
        route: route,
        streets: streets,
        onToggleStreets: () => _toggleStreets(streets),
      ),
    );
  }

  Future<void> _toggleStreets(StreetTileService streets) async {
    AppHaptics.selection(context);
    // بعد الموافقة الأولى: إظهار وإخفاء مباشران.
    if (streets.consent != null) return streets.setEnabled(!streets.enabled);
    final s = _Strings.of(context);
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.consentTitle),
        content: SingleChildScrollView(
          child: Text(s.consentBody, style: const TextStyle(height: 1.55)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.consentNo),
          ),
          FilledButton(
            key: const ValueKey('trip-street-consent'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.showStreets),
          ),
        ],
      ),
    );
    if (agreed == true) await streets.setEnabled(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = _Strings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.title),
        actions: const [
          PageInformationButton(page: PageInfo.tripRoute),
          SizedBox(width: AppSpace.xs),
        ],
      ),
      body: FutureBuilder<TripRoute>(
        future: _route,
        builder: (context, snapshot) {
          final route = snapshot.data;
          if (route == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!route.isDrawable) {
            return Center(
              child: SingleChildScrollView(
                padding: kScreenPadding,
                child: EmptyState(
                  icon: Icons.location_off_outlined,
                  title: s.missingTitle,
                  message: s.missingBody,
                ),
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _map(route)),
              _RouteFooter(trip: widget.trip, route: route),
            ],
          );
        },
      ),
    );
  }
}

class _RouteFooter extends StatelessWidget {
  const _RouteFooter({required this.trip, required this.route});

  final TripSummary trip;
  final TripRoute route;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = _Strings.of(context);
    Widget stat(String label, String value) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted)),
              Text(value,
                  style: TextStyle(
                      fontSize: AppFontSize.titleLarge,
                      fontWeight: FontWeight.w800,
                      color: palette.text)),
            ],
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.card,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  stat(
                      s.distance,
                      trip.distanceKm == null
                          ? '—'
                          : '${trip.hasEstimatedDistance ? '≈ ' : ''}'
                              '${formatKm(trip.distanceKm!)} ${s.km}'),
                  stat(s.duration, formatTripDuration(trip.durationSeconds)),
                ],
              ),
              if (route.gapCount > 0) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  s.gaps(route.gapCount),
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    height: AppTypeScale.arabicHeight,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// إسقاط مركاتور لمسار داخل مستطيل العرض (بمقياس موحّد، الشمال للأعلى).
class TripRouteProjection {
  TripRouteProjection(TripRoute route, this.size) {
    var minX = double.infinity, maxX = double.negativeInfinity;
    var minY = double.infinity, maxY = double.negativeInfinity;
    for (final point in route.points) {
      final x = _x(point), y = _y(point);
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }
    _centerX = (minX + maxX) / 2;
    _centerY = (minY + maxY) / 2;
    final latitude = route.points.first.latitude * math.pi / 180;
    _metersPerUnit = _radius * math.cos(latitude).abs();
    // مسار قصير جداً لا يملأ الشاشة (تكبير مبالغ فيه لخطأ GNSS).
    final minSpan = _minSpanM / math.max(_metersPerUnit, 1);
    final spanX = math.max(maxX - minX, minSpan);
    final spanY = math.max(maxY - minY, minSpan);
    final width = math.max(size.width - 2 * _padding, 1);
    final height = math.max(size.height - _padding - _bottomPadding, 1);
    _scale = math.min(width / spanX, height / spanY);
  }

  static const double _radius = 6378137;
  static const double _padding = 48;

  /// أسفل الخريطة لزر العرض الكامل ومقياس المسافة: لا تقع علامة تحتهما.
  static const double _bottomPadding = 96;
  static const double _minSpanM = 200;

  final Size size;
  late final double _centerX;
  late final double _centerY;
  late final double _scale;
  late final double _metersPerUnit;

  static double _x(TripLocationPoint p) => p.longitude * math.pi / 180;
  static double _y(TripLocationPoint p) {
    final lat = p.latitude.clamp(-85.0, 85.0) * math.pi / 180;
    return math.log(math.tan(math.pi / 4 + lat / 2));
  }

  Offset project(TripLocationPoint point) => fromWorld(_x(point), _y(point));

  double get _middleY => (size.height + _padding - _bottomPadding) / 2;

  /// من إحداثيات مركاتور (راديان) إلى الشاشة، والعكس.
  Offset fromWorld(double x, double y) => Offset(
        size.width / 2 + (x - _centerX) * _scale,
        _middleY - (y - _centerY) * _scale,
      );

  Offset toWorld(Offset screen) => Offset(
        (screen.dx - size.width / 2) / _scale + _centerX,
        (_middleY - screen.dy) / _scale + _centerY,
      );

  /// عرض العالم كله بالبكسل بلا تكبير (لاختيار مستوى خريطة الشوارع).
  double get pixelsPerWorld => _scale * 2 * math.pi;

  /// متر لكل بكسل بلا تكبير.
  double get metersPerPixel => _metersPerUnit / _scale;
}

/// TripRouteMap — رسم المسار مع تكبير وسحب، وعلامتي البداية والنهاية.
class TripRouteMap extends StatefulWidget {
  const TripRouteMap({
    super.key,
    required this.route,
    this.streets,
    this.onToggleStreets,
  });

  final TripRoute route;

  /// خريطة الشوارع؛ null = غير متاحة.
  final StreetTileService? streets;
  final VoidCallback? onToggleStreets;

  @override
  State<TripRouteMap> createState() => _TripRouteMapState();
}

class _TripRouteMapState extends State<TripRouteMap>
    with SingleTickerProviderStateMixin {
  final TransformationController _view = TransformationController();
  late final AnimationController _fit;
  Matrix4Tween? _fitTween;

  @override
  void initState() {
    super.initState();
    _fit = AnimationController(vsync: this, duration: AppMotion.page)
      ..addListener(_onFit);
  }

  @override
  void dispose() {
    _fit.dispose();
    _view.dispose();
    super.dispose();
  }

  void _onFit() {
    final tween = _fitTween;
    if (tween == null) return;
    _view.value = tween.transform(AppMotion.standard.transform(_fit.value));
  }

  void _fitRoute() {
    AppHaptics.selection(context);
    if (AppMotion.reduced(context)) {
      _view.value = Matrix4.identity();
      return;
    }
    _fitTween =
        Matrix4Tween(begin: _view.value.clone(), end: Matrix4.identity());
    _fit.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final s = _Strings.of(context);
    final route = widget.route;
    final streets = widget.streets;
    final showStreets = streets?.enabled ?? false;
    // سطر المصدر أسفل الخريطة لا يغطيه شيء: ما فوقه يرتفع.
    final bottom = showStreets ? 36.0 : AppSpace.lg;
    // الإحداثيات مطلقة (الشرق يميناً): لا تنعكس مع اتجاه اللغة.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(builder: (context, constraints) {
        final size = constraints.biggest;
        final projection = TripRouteProjection(route, size);
        return Semantics(
          key: const ValueKey('trip-route-map'),
          label: s.mapLabel(route.gapCount),
          container: true,
          child: ClipRect(
            child: ColoredBox(
              color: palette.surface,
              child: Stack(
                children: [
                  if (showStreets)
                    Positioned.fill(
                      child: TripStreetLayer(
                          tiles: streets!, projection: projection, view: _view),
                    ),
                  Positioned.fill(
                    child: CustomPaint(
                      key: const ValueKey('trip-route-paint'),
                      painter: _RoutePainter(
                        route: route,
                        projection: projection,
                        view: _view,
                        line: accent.accentControlColor,
                        casing: palette.card,
                        grid: showStreets
                            ? null
                            : palette.border.withValues(alpha: .6),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: InteractiveViewer(
                      transformationController: _view,
                      minScale: .5,
                      maxScale: 40,
                      boundaryMargin: const EdgeInsets.all(double.infinity),
                      onInteractionStart: (_) => _fit.stop(),
                      child: SizedBox.fromSize(size: size),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ListenableBuilder(
                        listenable: _view,
                        builder: (context, _) {
                          Offset at(TripLocationPoint p) =>
                              MatrixUtils.transformPoint(
                                  _view.value, projection.project(p));
                          final start = at(route.start!);
                          final end = at(route.end!);
                          // التسمية نحو داخل الشاشة؛ وإن عادت الرحلة إلى
                          // بدايتها تُرفع تسمية النهاية أو تُخفض قليلاً.
                          bool toLeft(Offset o) => o.dx > size.width * .65;
                          final near = (start - end).distance < 60;
                          final shift = !near
                              ? 0.0
                              : end.dy > start.dy
                                  ? 24.0
                                  : -24.0;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              TripEndMarker(
                                  at: end,
                                  label: s.end,
                                  labelLeft: toLeft(near ? start : end),
                                  labelShift: shift,
                                  mapWidth: size.width),
                              TripStartMarker(
                                  at: start,
                                  label: s.start,
                                  labelLeft: toLeft(start),
                                  mapWidth: size.width),
                              Positioned(
                                left: AppSpace.lg,
                                bottom: bottom,
                                child: _ScaleBar(
                                  metersPerPixel: projection.metersPerPixel /
                                      _view.value.getMaxScaleOnAxis(),
                                  strings: s,
                                  boxed: showStreets,
                                ),
                              ),
                              if (showStreets)
                                Positioned(
                                  left: AppSpace.sm,
                                  right: AppSpace.sm,
                                  bottom: AppSpace.xs,
                                  child: Align(
                                      alignment: Alignment.bottomLeft,
                                      child: _Attribution(
                                          tiles: streets!, strings: s)),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  Positioned(
                    right: AppSpace.lg,
                    bottom: bottom,
                    child: Row(
                      children: [
                        if (widget.onToggleStreets != null) ...[
                          TripStreetToggle(
                            label: showStreets ? s.hideStreets : s.showStreets,
                            selected: showStreets,
                            onPressed: widget.onToggleStreets!,
                          ),
                          const SizedBox(width: AppSpace.sm),
                        ],
                        FitTripRouteButton(label: s.fit, onPressed: _fitRoute),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// FitTripRouteButton — يعيد العرض إلى المسار كاملاً.
class FitTripRouteButton extends StatelessWidget {
  const FitTripRouteButton(
      {super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return MotionPress(
      child: IconButton(
        key: const ValueKey('fit-trip-route'),
        tooltip: label,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: palette.card,
          foregroundColor: palette.text,
          side: BorderSide(color: palette.border),
        ),
        icon: const Icon(Icons.fit_screen_rounded),
      ),
    );
  }
}

/// TripStreetToggle — إظهار خريطة الشوارع أو إخفاؤها.
class TripStreetToggle extends StatelessWidget {
  const TripStreetToggle({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    return MotionPress(
      child: IconButton(
        key: const ValueKey('trip-street-toggle'),
        tooltip: label,
        isSelected: selected,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor:
              selected ? accent.accentContainerColor : palette.card,
          foregroundColor:
              selected ? accent.accentForegroundColor : palette.text,
          side: BorderSide(
              color: selected ? accent.accentBorderColor : palette.border),
        ),
        icon: const Icon(Icons.map_outlined),
        selectedIcon: const Icon(Icons.map_rounded),
      ),
    );
  }
}

/// مصدر الخريطة — إلزامي وظاهر دائماً مع الشوارع، أو سبب غيابها.
class _Attribution extends StatelessWidget {
  const _Attribution({required this.tiles, required this.strings});

  final StreetTileService tiles;
  final _Strings strings;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return ListenableBuilder(
      listenable: tiles,
      builder: (context, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
        decoration: BoxDecoration(
          color: palette.card.withValues(alpha: .85),
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        child: Text(
          tiles.failing
              ? '${StreetMapConfig.attribution} • ${strings.streetsFailed}'
              : StreetMapConfig.attribution,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: AppFontSize.tick, color: palette.text),
        ),
      ),
    );
  }
}

/// TripStartMarker — بداية الرحلة.
class TripStartMarker extends StatelessWidget {
  const TripStartMarker(
      {super.key,
      required this.at,
      required this.label,
      required this.labelLeft,
      required this.mapWidth});
  final Offset at;
  final String label;
  final bool labelLeft;
  final double mapWidth;

  @override
  Widget build(BuildContext context) => _Marker(
        at: at,
        label: label,
        labelLeft: labelLeft,
        mapWidth: mapWidth,
        color: Palette.of(context).success,
        icon: Icons.trip_origin_rounded,
      );
}

/// TripEndMarker — نهاية الرحلة المسجّلة.
class TripEndMarker extends StatelessWidget {
  const TripEndMarker(
      {super.key,
      required this.at,
      required this.label,
      required this.labelLeft,
      required this.mapWidth,
      this.labelShift = 0});
  final Offset at;
  final String label;
  final bool labelLeft;
  final double mapWidth;

  /// إزاحة التسمية رأسياً حين تقترب من تسمية البداية.
  final double labelShift;

  @override
  Widget build(BuildContext context) => _Marker(
        at: at,
        label: label,
        labelLeft: labelLeft,
        mapWidth: mapWidth,
        labelShift: labelShift,
        color: Palette.of(context).text,
        icon: Icons.flag_rounded,
      );
}

class _Marker extends StatelessWidget {
  const _Marker({
    required this.at,
    required this.label,
    required this.labelLeft,
    required this.mapWidth,
    required this.color,
    required this.icon,
    this.labelShift = 0,
  });

  final Offset at;
  final String label;
  final bool labelLeft;
  final double mapWidth;
  final Color color;
  final IconData icon;
  final double labelShift;

  static const double _dot = 26;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final dot = Container(
      width: _dot,
      height: _dot,
      decoration: BoxDecoration(
        color: palette.card,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
      ),
      child: Icon(icon, size: 14, color: color),
    );
    final tag = Transform.translate(
      offset: Offset(0, labelShift),
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.xs + 2, vertical: AppSpace.xxs),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: AppRadius.smAll,
          border: Border.all(color: palette.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: AppFontSize.micro,
            fontWeight: FontWeight.w700,
            color: palette.text,
          ),
        ),
      ),
    );
    const gap = SizedBox(width: AppSpace.xs);
    // مركز الدائرة على النقطة تماماً، والتسمية على أحد جانبيها.
    return Positioned(
      left: labelLeft ? null : at.dx - _dot / 2,
      right: labelLeft ? mapWidth - at.dx - _dot / 2 : null,
      top: at.dy - _dot / 2,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: labelLeft ? [tag, gap, dot] : [dot, gap, tag],
      ),
    );
  }
}

/// أكبر رقم «جميل» (1/2/5 × 10^n متر) لا يتجاوز [maxMeters].
double niceScaleMeters(double maxMeters) {
  if (!maxMeters.isFinite || maxMeters <= 0) return 0;
  final power =
      math.pow(10, (math.log(maxMeters) / math.ln10).floor()).toDouble();
  for (final step in const [5, 2, 1]) {
    if (step * power <= maxMeters) return step * power;
  }
  return power;
}

class _ScaleBar extends StatelessWidget {
  const _ScaleBar({
    required this.metersPerPixel,
    required this.strings,
    this.boxed = false,
  });

  final double metersPerPixel;
  final _Strings strings;

  /// خلفية خفيفة ليُقرأ المقياس فوق الشوارع.
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final meters = niceScaleMeters(metersPerPixel * 110);
    if (meters <= 0) return const SizedBox.shrink();
    final label = meters >= 1000
        ? '${(meters / 1000).toStringAsFixed(0)} ${strings.km}'
        : '${meters >= 1 ? meters.toStringAsFixed(0) : meters} ${strings.m}';
    final bar = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: AppFontSize.micro,
                fontWeight: FontWeight.w700,
                color: palette.text)),
        Container(
          width: meters / metersPerPixel,
          height: 6,
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: palette.text, width: 1.5),
              right: BorderSide(color: palette.text, width: 1.5),
              bottom: BorderSide(color: palette.text, width: 1.5),
            ),
          ),
        ),
      ],
    );
    if (!boxed) return bar;
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.xs, vertical: AppSpace.xxs),
      decoration: BoxDecoration(
        color: palette.card.withValues(alpha: .85),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: bar,
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter({
    required this.route,
    required this.projection,
    required this.view,
    required this.line,
    required this.casing,
    required this.grid,
  }) : super(repaint: view);

  final TripRoute route;
  final TripRouteProjection projection;
  final TransformationController view;
  final Color line;
  final Color casing;
  final Color? grid;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final matrix = view.value;
    _paintGrid(canvas, size, matrix);
    Offset at(TripLocationPoint point) =>
        MatrixUtils.transformPoint(matrix, projection.project(point));
    Paint stroke(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final paths = <Path>[];
    for (final segment in route.segments) {
      final path = Path();
      Offset? last;
      for (final point in segment) {
        final offset = at(point);
        if (last == null) {
          path.moveTo(offset.dx, offset.dy);
        } else if ((offset - last).distanceSquared < 2.25 &&
            !identical(point, segment.last)) {
          // نقاط أقرب من بكسل ونصف لا تُرى: رحلة طويلة تبقى سلسة.
          continue;
        } else {
          path.lineTo(offset.dx, offset.dy);
        }
        last = offset;
      }
      if (segment.length == 1) path.lineTo(last!.dx, last.dy + .01);
      paths.add(path);
    }
    for (final path in paths) {
      canvas.drawPath(path, stroke(casing, 8));
    }
    for (final path in paths) {
      canvas.drawPath(path, stroke(line, 4.5));
    }
    // طرفا كل انقطاع: دائرة مفرغة، بلا خط بينهما.
    for (var i = 1; i < route.segments.length; i++) {
      for (final point in [
        route.segments[i - 1].last,
        route.segments[i].first,
      ]) {
        final center = at(point);
        canvas
          ..drawCircle(center, 5, Paint()..color = casing)
          ..drawCircle(center, 5, stroke(line, 2));
      }
    }
  }

  void _paintGrid(Canvas canvas, Size size, Matrix4 matrix) {
    final origin = MatrixUtils.transformPoint(
        matrix, Offset(size.width / 2, size.height / 2));
    final metersPerPixel =
        projection.metersPerPixel / matrix.getMaxScaleOnAxis();
    final color = grid;
    final step = niceScaleMeters(metersPerPixel * 110) / metersPerPixel;
    if (color == null || !step.isFinite || step < 8) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = origin.dx % step; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = origin.dy % step; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.route != route ||
      old.projection.size != projection.size ||
      old.line != line ||
      old.casing != casing ||
      old.grid != grid;
}
