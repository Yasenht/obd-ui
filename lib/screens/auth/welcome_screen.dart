import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../controllers/app_scope.dart';
import '../../controllers/auth_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/auth/auth_strings.dart';
import '../../widgets/welcome/drive_button.dart';
import '../../widgets/welcome/welcome_motion.dart';
import '../../widgets/welcome/welcome_scene.dart';

/// يعرض الترحيب في كل تشغيل للتطبيق، ثم [child]: التطبيق لمن سجّل الدخول،
/// وشاشة الدخول لغيره.
class WelcomeGate extends StatefulWidget {
  const WelcomeGate(
      {super.key, required this.auth, required this.child, this.onOpened});

  /// null = بلا حسابات: لا ترحيب.
  final AuthController? auth;
  final Widget child;
  final VoidCallback? onOpened;

  /// هل يُعرض الترحيب الآن؟
  static bool pending(AuthController? auth) =>
      auth != null && !auth.welcomeOpened;

  @override
  State<WelcomeGate> createState() => _WelcomeGateState();
}

class _WelcomeGateState extends State<WelcomeGate> {
  /// نسخة واحدة: إعادة بناء ما فوقها لا تعيد بناء المشهد فيتقطع.
  late final Widget _welcome =
      WelcomeScreen(key: const ValueKey('welcome'), onOpened: _opened);

  @override
  void initState() {
    super.initState();
    // الخادم يستيقظ أثناء الترحيب، فلا ينتظره المستخدم عند الدخول.
    if (WelcomeGate.pending(widget.auth) && !widget.auth!.signedIn) {
      unawaited(widget.auth!.wakeServer());
    }
  }

  void _opened() {
    setState(() => widget.auth!.welcomeOpened = true);
    widget.onOpened?.call();
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: AppMotion.duration(context, AppMotion.emphasis),
        switchInCurve: AppMotion.standard,
        // الترحيب يبقى تحت الشاشة التالية حتى تكتمل، فلا يظهر سواد بينهما.
        switchOutCurve: const Interval(0, .01),
        child: WelcomeGate.pending(widget.auth)
            ? _welcome
            : KeyedSubtree(key: const ValueKey('after'), child: widget.child),
      );
}

/// شاشة الترحيب: سيارة في الليل، وزر على شكل سيارة صغيرة. كلما سُحبت كشف
/// الخط ما بداخل السيارة وأضاءت مصابيحها، ثم يُستدعى [onOpened].
///
/// الشاشة ليلية دائماً، وألوانها من ألوان التطبيق التي اختارها المستخدم.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.onOpened});

  final VoidCallback onOpened;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  final WelcomeMotion _motion = WelcomeMotion();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  VideoPlayerController? _video;
  bool _videoReady = false;
  bool _videoFailed = false;
  Duration _videoAt = Duration.zero;
  ui.FragmentShader? _shader;

  List<Map<String, PartTrack>> _tracks = const [];
  List<PartLabel> _labels = const [];

  bool _explaining = false;
  Timer? _explainTimer;

  @override
  void initState() {
    super.initState();
    _motion.onOpened = widget.onOpened;
    unawaited(_loadParts());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = AppMotion.reduced(context);
    _motion.still = still;
    if (still) {
      _ticker.stop();
      if (_video?.value.isPlaying ?? false) unawaited(_video!.pause());
    } else {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        unawaited(_ticker.start());
      }
      if (_video == null) {
        unawaited(_loadVideo());
      } else if (_videoReady) {
        unawaited(_video!.play());
      }
    }
    _buildLabels();
  }

  @override
  void dispose() {
    _explainTimer?.cancel();
    _ticker.dispose();
    unawaited(_video?.dispose());
    for (final label in _labels) {
      label.text.dispose();
    }
    _motion.dispose();
    _shader?.dispose();
    super.dispose();
  }

  Future<void> _loadParts() async {
    try {
      final shots =
          jsonDecode(await rootBundle.loadString(WelcomeFilm.parts)) as List;
      final tracks = [
        for (final shot in shots.cast<Map<String, dynamic>>())
          {
            for (final part in shot.entries)
              part.key: [
                for (final at in (part.value as List).cast<List<dynamic>>())
                  ((at[0] as num).toDouble(), (at[1] as num).toDouble()),
              ],
          },
      ];
      if (mounted) setState(() => _tracks = tracks);
    } on Object catch (error) {
      // الأسماء زينة: المشهد يعمل بلاها.
      debugPrint('WelcomeScreen: part names unavailable ($error)');
    }
  }

  Future<void> _loadVideo() async {
    final video = _video = VideoPlayerController.asset(
      WelcomeFilm.video,
      // بلا صوت: لا يوقف موسيقى المستخدم.
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      await _loadShader();
      if (!mounted) return;
      await video.initialize();
      if (!mounted) return;
      await video.setLooping(true);
      await video.setVolume(0);
      if (!mounted) return;
      if (!_motion.still) await video.play();
      if (!mounted) return;
      video.addListener(_onVideo);
      _motion.filmSecond = 0;
      setState(() => _videoReady = true);
    } on Object catch (error) {
      debugPrint('WelcomeScreen: still picture instead of video ($error)');
      if (mounted) setState(() => _videoFailed = true);
    }
  }

  /// قبل الفيديو: طريقة الرسم لا تتبدّل أثناء عرضه.
  Future<void> _loadShader() async {
    if (_shader != null || !ui.ImageFilter.isShaderFilterSupported) return;
    try {
      final program = await ui.FragmentProgram.fromAsset(WelcomeFilm.shader);
      if (mounted) _shader = program.fragmentShader();
    } on Object catch (error) {
      debugPrint('WelcomeScreen: film drawn in layers ($error)');
    }
  }

  void _onVideo() {
    final value = _video!.value;
    if (value.hasError && !_videoFailed) {
      _motion.filmSecond = WelcomeFilm.stillSecond;
      setState(() => _videoFailed = true);
    } else if (value.isPlaying && value.position != _videoAt) {
      _videoAt = value.position;
      _motion.syncFilm(value.position.inMicroseconds / 1e6);
    }
  }

  void _tick(Duration now) {
    final seconds = (now - _last).inMicroseconds / 1e6;
    _last = now;
    final playing = _videoReady && !_videoFailed && _video!.value.isPlaying;
    _motion.advance(seconds, filmPlaying: playing);
  }

  void _buildLabels() {
    final s = AuthStrings.of(context);
    final style = Theme.of(context)
        .textTheme
        .titleSmall!
        .copyWith(color: AppColors.darkText, height: 1.4);
    for (final label in _labels) {
      label.text.dispose();
    }
    PartLabel label(int shot, String part, PartSide side, String name) =>
        PartLabel(
          shot,
          part,
          side,
          TextPainter(
            text: TextSpan(text: name, style: style),
            textDirection: TextDirection.rtl,
            textScaler:
                MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
          )..layout(),
        );
    _labels = [
      label(1, 'brakeF', PartSide.below, s.partBrakes),
      label(1, 'gearbox', PartSide.above, s.partGearbox),
      label(1, 'engine', PartSide.above, s.partEngine),
      label(2, 'engine', PartSide.right, s.partEngine),
      label(2, 'gearbox', PartSide.left, s.partGearbox),
      label(2, 'brakeR', PartSide.right, s.partBrakes),
      label(2, 'exhaust', PartSide.left, s.partExhaust),
      label(3, 'engine', PartSide.above, s.partEngine),
      label(3, 'brakeF', PartSide.below, s.partBrakes),
    ];
  }

  void _explain() {
    _explainTimer?.cancel();
    setState(() => _explaining = true);
    _explainTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _explaining = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    // تغيّر ألوان التطبيق يغيّر الثيم. أما المتحكم فيُقرأ بلا متابعة: يُشعر مع
    // كل قراءة وبحث عن الجهاز، وكل إعادة بناء هنا تقطيع في الفيلم.
    Theme.of(context);
    final colors = context
        .getInheritedWidgetOfExactType<AppScope>()!
        .controller
        .themeSettings
        .colors;
    return Theme(
      data: AppTheme.dark(colors),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Builder(
          builder: (context) => Scaffold(
            backgroundColor: Palette.of(context).background,
            body: LayoutBuilder(builder: _scene),
          ),
        ),
      ),
    );
  }

  static const double _roadMaxWidth = 440;
  static const double _roadBottom = 26;

  Widget _scene(BuildContext context, BoxConstraints constraints) {
    final size = constraints.biggest;
    final safe = MediaQuery.paddingOf(context);
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final s = AuthStrings.of(context);
    final room = size.width - safe.horizontal;
    final roadWidth = math.min(room - AppSpace.xl * 2, _roadMaxWidth);
    final frame = WelcomeFrame(
      size: size,
      road: Rect.fromLTWH(
        safe.left + (room - roadWidth) / 2,
        size.height - safe.bottom - _roadBottom - DriveCar.roadHeight,
        roadWidth,
        DriveCar.roadHeight,
      ),
    );
    final bg = palette.background;
    final useVideo = _videoReady && !_videoFailed && !_motion.still;
    final short = size.height < 520;

    return Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: Colors.black),
      ExcludeSemantics(
        child: IgnorePointer(
          child: Stack(fit: StackFit.expand, children: [
            RepaintBoundary(
              // أثناء تحضير الفيديو تبقى الخلفية سوداء ثم يظهر بهدوء.
              child: AnimatedOpacity(
                opacity: useVideo || _videoFailed || _motion.still ? 1 : 0,
                duration: AppMotion.duration(context, AppMotion.emphasis),
                child: WelcomeFilmView(
                  motion: _motion,
                  frame: frame,
                  source: useVideo
                      ? VideoPlayer(_video!)
                      : Image.asset(WelcomeFilm.still,
                          fit: BoxFit.fill, gaplessPlayback: true),
                  partColor: accent.accentForegroundColor,
                  shader: useVideo ? _shader : null,
                  bodyColor: Color.lerp(
                      palette.textMuted, accent.accentForegroundColor, .12)!,
                ),
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(
                painter: ScanGlowPainter(
                    motion: _motion,
                    frame: frame,
                    color: accent.accentForegroundColor),
              ),
            ),
            // ثابت: يُسجَّل مرة، ولا يُعاد مع كل إطار.
            RepaintBoundary(
              child: Stack(fit: StackFit.expand, children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.topCenter,
                      radius: 1,
                      colors: [
                        accent.accentForegroundColor.withValues(alpha: .15),
                        accent.accentForegroundColor.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        bg.withValues(alpha: short ? .6 : .35),
                        bg.withValues(alpha: short ? .6 : 0),
                        bg.withValues(alpha: short ? .6 : 0),
                        bg.withValues(alpha: .82),
                        bg,
                      ],
                      stops: const [0, .14, .44, .62, .76],
                    ),
                  ),
                ),
              ]),
            ),
            RepaintBoundary(
                child: CustomPaint(
              painter: ScanPainter(
                motion: _motion,
                frame: frame,
                color: accent.accentForegroundColor,
                labels: _labels,
                tracks: _tracks,
              ),
            )),
          ]),
        ),
      ),
      Padding(
        padding: safe,
        child: Column(children: [
          const SizedBox(height: AppSpace.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xxl),
            child: MotionEntrance(child: _Brand(accent: accent)),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SingleChildScrollView(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.xxl, AppSpace.lg, AppSpace.xxl, 0),
                child: SizedBox(
                  width: math.max(roadWidth, 0),
                  child: MotionEntrance(index: 1, child: _copy(context, s)),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
            child: Semantics(
              liveRegion: _explaining,
              child: AnimatedOpacity(
                opacity: _explaining ? 1 : 0,
                duration: AppMotion.duration(context, AppMotion.short),
                child: Text(
                  s.welcomeHow,
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium!
                      .copyWith(color: accent.accentForegroundColor),
                ),
              ),
            ),
          ),
          SizedBox(
            width: roadWidth,
            child: DriveButton(
              motion: _motion,
              word: s.welcomeDrag,
              label: s.welcomeStart,
              onExplain: _explain,
            ),
          ),
          const SizedBox(height: _roadBottom),
        ]),
      ),
      IgnorePointer(
        child: CustomPaint(
          painter: BloomPainter(
              motion: _motion, frame: frame, color: accent.accentColor),
        ),
      ),
    ]);
  }

  Widget _copy(BuildContext context, AuthStrings s) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            s.welcomeTitle,
            style: text.displayLarge!
                .copyWith(fontWeight: FontWeight.w700, height: 1.25),
            textScaler:
                MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        Text(s.welcomeNote, style: text.bodyLarge),
      ],
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.accent});
  final AppAccentColor accent;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
              color: accent.accentColor, borderRadius: AppRadius.mdAll),
          child: Icon(Icons.directions_car_filled_rounded,
              size: AppSizes.iconMd, color: accent.onAccentColor),
        ),
        const SizedBox(width: AppSpace.sm),
        Flexible(
          child: Text('DriveScope',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge),
        ),
      ]);
}
