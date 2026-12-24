import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../ble_obd_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../../widgets/common.dart';

/// حالة الاتصال كما تعرضها الرئيسية (الشارة في الشريط وبطاقة الترحيب).
///
/// تُشتق من حالة خدمة البلوتوث الفعلية ([ObdConnectionStatus]) مع محاولة
/// الاتصال الجارية من بطاقة الترحيب ونتيجتها؛ لا تُختلق حالة «متصل» أبداً.
enum HomeConnectionPhase { disconnected, connecting, connected, failed }

/// اشتقاق المرحلة من الحالة الفعلية.
///
/// [attempting]: محاولة أطلقها زر بطاقة الترحيب ولم تنتهِ بعد.
/// [attemptFailed]: آخر محاولة من البطاقة انتهت دون اتصال.
HomeConnectionPhase homeConnectionPhase(
  ObdConnectionStatus status, {
  bool attempting = false,
  bool attemptFailed = false,
}) =>
    switch (status) {
      ObdConnectionStatus.connected => HomeConnectionPhase.connected,
      ObdConnectionStatus.connecting ||
      ObdConnectionStatus.scanning ||
      ObdConnectionStatus.reconnecting =>
        HomeConnectionPhase.connecting,
      ObdConnectionStatus.error => attempting
          ? HomeConnectionPhase.connecting
          : HomeConnectionPhase.failed,
      ObdConnectionStatus.disconnected => attempting
          ? HomeConnectionPhase.connecting
          : attemptFailed
              ? HomeConnectionPhase.failed
              : HomeConnectionPhase.disconnected,
    };

/// نصوص الاتصال في الرئيسية بالعربية والإنجليزية (تتبع لغة التطبيق)، على
/// نمط `_Strings` في بطاقة المركبة.
class HomeConnectionStrings {
  const HomeConnectionStrings._(this.en);

  final bool en;

  static HomeConnectionStrings of(BuildContext context) =>
      HomeConnectionStrings._(
          Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  // ---- بطاقة الترحيب ----
  String get welcomeTitle =>
      _t('مرحباً بك في DriveScope', 'Welcome to DriveScope');
  String get welcomeBody => _t('صِل جهاز التشخيص لقراءة بيانات مركبتك.',
      'Connect your diagnostic device to read your vehicle data.');
  String get connect => _t('الاتصال بالجهاز', 'Connect to Device');
  String get retry => _t('إعادة المحاولة', 'Retry');
  String get manageDevices => _t('إدارة الأجهزة', 'Manage devices');
  String get failedMessage => _t(
      'تعذّر الاتصال بجهاز التشخيص. تأكد من تشغيل البلوتوث وقرب الجهاز، '
          'ثم أعد المحاولة.',
      "Couldn't connect to the diagnostic device. Make sure Bluetooth is on "
          'and the device is nearby, then try again.');

  /// تسمية زر الإجراء أثناء عملية جارية (من الحالة الفعلية).
  String busyAction(ObdConnectionStatus status) => switch (status) {
        ObdConnectionStatus.scanning => _t('جارٍ البحث…', 'Searching…'),
        ObdConnectionStatus.reconnecting =>
          _t('جارٍ إعادة الاتصال…', 'Reconnecting…'),
        _ => _t('جارٍ الاتصال…', 'Connecting…'),
      };

  // ---- شارة الحالة ----
  String badge(HomeConnectionPhase phase, ObdConnectionStatus status,
          {required bool vehicleSilent}) =>
      switch (phase) {
        HomeConnectionPhase.connected => vehicleSilent
            ? _t('الجهاز متصل', 'Device connected')
            : _t('متصل', 'Connected'),
        HomeConnectionPhase.connecting => switch (status) {
            ObdConnectionStatus.scanning => _t('جارٍ البحث', 'Searching'),
            ObdConnectionStatus.reconnecting =>
              _t('إعادة الاتصال', 'Reconnecting'),
            _ => _t('جارٍ الاتصال', 'Connecting'),
          },
        HomeConnectionPhase.failed => _t('تعذّر الاتصال', 'Connection failed'),
        HomeConnectionPhase.disconnected => _t('غير متصل', 'Disconnected'),
      };

  String badgeSemantics(String label, {required bool vehicleSilent}) =>
      _t('حالة الاتصال: $label', 'Connection status: $label') +
      (vehicleSilent
          ? _t(
              '، لا تواصل مع المركبة بعد', ', no response from the vehicle yet')
          : '');

  String get badgeHint =>
      _t('فتح إدارة الجهاز والاتصال', 'Open device and connection management');
}

// ============================================================
// شارة الحالة في الشريط
// ============================================================

/// شارة حالة الاتصال في شريط الرئيسية: تعرض المرحلة الفعلية، وتميّز
/// «الجهاز متصل» (Bluetooth فقط) عن «متصل» حين لا يرد ECU — فلا يُقدَّم
/// الاقتران وحده على أنه جاهزية المركبة.
///
/// [pulse] يعطي ارتداداً خفيفاً لحظة وصول بطاقة الترحيب إليها.
class HomeConnectionBadge extends StatelessWidget {
  const HomeConnectionBadge({
    super.key,
    required this.phase,
    required this.status,
    required this.vehicleLink,
    this.pulse,
  });

  final HomeConnectionPhase phase;
  final ObdConnectionStatus status;
  final VehicleLinkState vehicleLink;
  final Animation<double>? pulse;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = HomeConnectionStrings.of(context);
    final vehicleSilent = phase == HomeConnectionPhase.connected &&
        (vehicleLink == VehicleLinkState.noResponse ||
            vehicleLink == VehicleLinkState.standby);
    final label = s.badge(phase, status, vehicleSilent: vehicleSilent);
    final pillStatus = switch (phase) {
      HomeConnectionPhase.failed => ObdConnectionStatus.error,
      HomeConnectionPhase.connecting
          when status == ObdConnectionStatus.disconnected ||
              status == ObdConnectionStatus.error =>
        ObdConnectionStatus.connecting,
      _ => status,
    };
    final pill = StatusPill(
      status: pillStatus,
      compact: true,
      label: label,
      color: vehicleSilent ? palette.warning : null,
      semanticsLabel: s.badgeSemantics(label, vehicleSilent: vehicleSilent),
    );
    final animation = pulse;
    if (animation == null) return pill;
    return AnimatedBuilder(
      animation: animation,
      child: pill,
      builder: (context, child) =>
          Transform.scale(scale: 1 + .08 * animation.value, child: child),
    );
  }
}

// ============================================================
// انهيار بطاقة الترحيب نحو الشارة (حركة واحدة منسّقة)
// ============================================================

/// مدة انتقال الاتصال الناجح (طيّ بطاقة الترحيب وصعود بطاقة المركبة).
const Duration kWelcomeCollapseDuration = Duration(milliseconds: 350);

/// البديل عند «تقليل الحركة»: تلاشٍ فقط، بلا انتقال أو تحجيم.
const Duration kWelcomeReducedDuration = Duration(milliseconds: 160);

/// منحنى الطيّ والتحرك الموحّد ([AppMotion.move]): نفس المنحنى لارتفاع
/// الخانة وطيران البطاقة، فتبدو الحركة واحدة لا عدة حركات منفصلة.
const Curve kWelcomeCurve = AppMotion.move;

/// خانة بطاقة الترحيب داخل قائمة الرئيسية.
///
/// [progress]: 0 = البطاقة ظاهرة، 1 = مطويّة. ارتفاع الخانة (ومعه المسافة
/// أسفلها) يتقلص بنفس المنحنى، فتصعد بطاقة المركبة بحجمها وصورتها كما هما
/// (تتغير إزاحتها فقط). أثناء الطيران [flying] تكون البطاقة الحقيقية مخفية
/// هنا والطبقة المرئية في الـ Overlay. عند [reduced]: تلاشٍ ثم طيّ فوري.
class WelcomeCollapseSlot extends StatelessWidget {
  const WelcomeCollapseSlot({
    super.key,
    required this.progress,
    required this.flying,
    required this.reduced,
    required this.collapsed,
    required this.cardKey,
    required this.gap,
    required this.child,
  });

  final Animation<double> progress;
  final bool flying;
  final bool reduced;

  /// الهدف الحالي «مطويّة» — عند اكتمالها تُزال البطاقة من الشجرة.
  final bool collapsed;
  final GlobalKey cardKey;

  /// المسافة بين البطاقة وما يليها (تُطوى معها).
  final double gap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      child: child,
      builder: (context, child) {
        final t = progress.value;
        if (collapsed && t >= 1) return const SizedBox.shrink();
        final eased = kWelcomeCurve.transform(t);
        final heightFactor = reduced ? (t >= 1 ? 0.0 : 1.0) : 1 - eased;
        final double opacity = flying
            ? 0
            : reduced
                ? 1 - t
                : 1 - Curves.easeOut.transform(t);
        final scale = reduced || flying ? 1.0 : 1 - .03 * eased;
        return ExcludeSemantics(
          excluding: t > 0,
          // القص من الأسفل فقط وأثناء الحركة فقط، فلا يُقطع ظل البطاقة.
          child: ClipRect(
            clipBehavior: t > 0 ? Clip.hardEdge : Clip.none,
            clipper: const _BottomEdgeClipper(),
            child: Align(
              alignment: AlignmentDirectional.topCenter,
              heightFactor: heightFactor.clamp(0.0, 1.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KeyedSubtree(
                    key: cardKey,
                    child: Opacity(
                      opacity: opacity.clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: scale,
                        alignment: Alignment.topCenter,
                        child: child,
                      ),
                    ),
                  ),
                  SizedBox(height: gap),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// يقص ما يتجاوز أسفل الخانة فقط (الجوانب والأعلى مفتوحة للظل).
class _BottomEdgeClipper extends CustomClipper<Rect> {
  const _BottomEdgeClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
      -AppSpace.huge, -AppSpace.huge, size.width + AppSpace.huge, size.height);

  @override
  bool shouldReclip(_BottomEdgeClipper oldClipper) => false;
}

/// الطبقة المرئية لبطاقة الترحيب أثناء طيرانها نحو الشارة.
///
/// تُرسم في الـ Overlay فوق الشريط (فلا تُقص تحته)، من مستطيل البطاقة إلى
/// مركز الشارة الفعلي (يعمل في RTL وLTR وأي مقاس). تتقلص بنسبة ارتفاع
/// الشارة إلى ارتفاع البطاقة وتخفت تدريجياً.
class WelcomeFlightLayer extends StatelessWidget {
  const WelcomeFlightLayer({
    super.key,
    required this.progress,
    required this.from,
    required this.to,
    required this.child,
  });

  final Animation<double> progress;
  final Rect from;
  final Rect to;
  final Widget child;

  /// نسبة التحجيم النهائية: ارتفاع الشارة إلى ارتفاع البطاقة (حدود آمنة).
  double get endScale =>
      from.height <= 0 ? .2 : (to.height / from.height).clamp(.08, .6);

  @override
  Widget build(BuildContext context) {
    final delta = to.center - from.center;
    return Positioned.fromRect(
      rect: from,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: progress,
            child: RepaintBoundary(child: child),
            builder: (context, child) {
              final t = progress.value;
              final eased = kWelcomeCurve.transform(t);
              final scale = 1 + (endScale - 1) * eased;
              // المحتوى يخفت أولاً ثم الإطار يذوب عند الشارة.
              final opacity = 1 -
                  const Interval(.1, .9, curve: Curves.easeOut).transform(t);
              return Transform.translate(
                offset: delta * eased,
                child: Transform.scale(
                  scale: scale,
                  child: Opacity(opacity: opacity, child: child),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// ارتداد خفيف للشارة لحظة وصول البطاقة (0 → قمة → 0)، مشتق من نفس
/// المتحكم، فيبقى جزءاً من الانتقال نفسه لا حركة مستقلة.
class BadgeReceivePulse extends Animation<double>
    with AnimationWithParentMixin<double> {
  BadgeReceivePulse(this.parent, {required this.active});

  @override
  final Animation<double> parent;

  /// يعمل فقط أثناء الطيران الفعلي (لا عند العكس أو تقليل الحركة).
  final bool Function() active;

  @override
  double get value {
    if (!active()) return 0;
    final t = const Interval(.55, 1).transform(parent.value);
    return math.sin(math.pi * t);
  }
}
