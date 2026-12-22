/// عرض رصيد الذكاء الاصطناعي: بطاقة الحساب، وسطر الشاشات، ورسالة انتهاء الحد.
///
/// لا يظهر شيء حين لا تُعرف الأرقام (خادم أقدم أو لا اتصال).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/ai_usage_controller.dart';
import '../models/ai_usage.dart';
import '../screens/diagnostic_common.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';

class AiUsageStrings {
  const AiUsageStrings(this.en);

  final bool en;

  static AiUsageStrings of(BuildContext context) => AiUsageStrings(
      Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String _t(String ar, String english) => en ? english : ar;

  String get title => _t('استخدام الذكاء الاصطناعي', 'AI usage');
  String get cachedNote =>
      _t('النتائج المحفوظة لا تُحسب.', 'Saved results do not count.');

  String name(AiUse use) => switch (use) {
        AiUse.analyses => _t('تحليل الأعطال', 'Fault analyses'),
        AiUse.assistant => _t('رسائل المساعد', 'Assistant messages'),
        AiUse.fleetAssistant =>
          _t('رسائل مساعد الأسطول', 'Fleet assistant messages'),
      };

  String left(int count) => _t('متبقٍ $count', '$count left');
  String usedOf(AiMeter meter) => _t('استخدمت ${meter.used} من ${meter.limit}',
      'Used ${meter.used} of ${meter.limit}');

  /// «متبقٍ 15 رسالة» بتمييز العدد الصحيح.
  String leftOf(AiUse use, int count) {
    if (en) {
      final noun = use == AiUse.analyses
          ? (count == 1 ? 'analysis' : 'analyses')
          : (count == 1 ? 'message' : 'messages');
      return '$count $noun left';
    }
    return 'متبقٍ ${use == AiUse.analyses ? _count(count, 'تحليل واحد', 'تحليلان', 'تحليلات', 'تحليلاً', 'تحليل') : _count(count, 'رسالة واحدة', 'رسالتان', 'رسائل', 'رسالة', 'رسالة')}';
  }

  static String _count(
      int n, String one, String two, String few, String many, String hundred) {
    if (n == 1) return one;
    if (n == 2) return two;
    final rest = n % 100;
    if (rest >= 3 && rest <= 10) return '$n $few';
    return '$n ${rest >= 11 ? many : hundred}';
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  /// «2:00 ص» بتوقيت الهاتف.
  String clock(DateTime time) {
    final local = time.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final half = local.hour < 12 ? _t('ص', 'AM') : _t('م', 'PM');
    return '$hour:${_two(local.minute)} $half';
  }

  /// «اليوم 2:00 ص» أو «غداً 2:00 ص».
  String moment(DateTime time, DateTime now) {
    final at = time.toLocal();
    final from = now.toLocal();
    final days = DateTime.utc(at.year, at.month, at.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;
    final day = switch (days) {
      0 => _t('اليوم', 'today'),
      1 => _t('غداً', 'tomorrow'),
      _ => '${at.day}/${at.month}',
    };
    return _t('$day ${clock(time)}', '$day at ${clock(time)}');
  }

  /// «بعد 3 ساعات و20 دقيقة»، مقرّبة إلى الدقيقة التالية.
  String after(Duration wait) {
    final total = (wait.inSeconds / 60).ceil().clamp(1, 1 << 30);
    final hours = total ~/ 60;
    final minutes = total % 60;
    if (en) {
      return 'in ${[
        if (hours > 0) '$hours h',
        if (minutes > 0) '$minutes min',
      ].join(' ')}';
    }
    return 'بعد ${[
      if (hours > 0) _count(hours, 'ساعة', 'ساعتين', 'ساعات', 'ساعة', 'ساعة'),
      if (minutes > 0)
        _count(minutes, 'دقيقة', 'دقيقتين', 'دقائق', 'دقيقة', 'دقيقة'),
    ].join(' و')}';
  }

  String renews(DateTime time, DateTime now) => _t(
      'يتجدد ${moment(time, now)}، ${after(time.difference(now))}',
      'Renews ${moment(time, now)}, ${after(time.difference(now))}');
  String renewsShort(DateTime time, DateTime now) =>
      _t('يتجدد ${moment(time, now)}', 'Renews ${moment(time, now)}');

  String leftUntil(AiUse use, AiMeter meter, DateTime now) => _t(
      '${leftOf(use, meter.remaining)} حتى ${moment(meter.resetsAt, now)}',
      '${leftOf(use, meter.remaining)} until ${moment(meter.resetsAt, now)}');

  String exhausted(AiUse use) => use == AiUse.analyses
      ? _t('انتهت تحليلات اليوم', "Today's analyses are used up")
      : _t('انتهت رسائل اليوم', "Today's messages are used up");

  String exhaustedMessage(AiUse use, AiMeter meter, DateTime now) {
    final at = moment(meter.resetsAt, now);
    return use == AiUse.analyses
        ? _t(
            '${usedOf(meter)}. يمكنك التحليل من جديد $at.\n'
                'الفحص وقراءة الأعطال ومسحها تعمل كالمعتاد.',
            '${usedOf(meter)}. You can analyse again $at.\n'
                'Scanning, reading and clearing faults work as usual.')
        : _t('${usedOf(meter)}. يمكنك الإرسال من جديد $at.',
            '${usedOf(meter)}. You can send again $at.');
  }

  String get stopped => _t('خدمة الذكاء الاصطناعي متوقفة مؤقتاً',
      'The AI service is paused for now');
  String stoppedMessage(AiMeter meter, DateTime now) => _t(
      '${meter.exhausted ? '' : 'رصيدك لم ينتهِ. '}'
          'تعود في موعد التجدد، ${moment(meter.resetsAt, now)}.',
      '${meter.exhausted ? '' : 'Your own limit is not used up. '}'
          'It returns at the renewal time, ${moment(meter.resetsAt, now)}.');
}

/// يعيد البناء مع الأرقام ومع مرور الوقت، ويجلبها من جديد عند موعد التجدد.
class AiUsageBuilder extends StatefulWidget {
  const AiUsageBuilder({
    super.key,
    required this.controller,
    required this.builder,
    this.load = false,
  });

  final AiUsageController controller;

  /// [usage] فارغ حين لا تُعرف الأرقام.
  final Widget Function(BuildContext context, AiUsage? usage) builder;

  /// يجلب الأرقام عند فتح الشاشة.
  final bool load;

  @override
  State<AiUsageBuilder> createState() => _AiUsageBuilderState();
}

class _AiUsageBuilderState extends State<AiUsageBuilder> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _schedule();
    if (widget.load) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.controller.refresh());
      });
    }
  }

  @override
  void didUpdateWidget(AiUsageBuilder old) {
    super.didUpdateWidget(old);
    if (identical(old.controller, widget.controller)) return;
    old.controller.removeListener(_changed);
    widget.controller.addListener(_changed);
    _schedule();
  }

  void _changed() {
    _schedule();
    setState(() {});
  }

  /// لا مؤقت ما دامت الأرقام غير معروفة.
  void _schedule() {
    if (widget.controller.usage == null) {
      _tick?.cancel();
      _tick = null;
      return;
    }
    _tick ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (widget.controller.expired) {
        _tick?.cancel();
        _tick = null;
        unawaited(widget.controller.refresh());
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.controller.usage);
}

/// البطاقة الكاملة: ما استُخدم وما تبقى ومتى يتجدد.
class AiUsageCard extends StatelessWidget {
  const AiUsageCard({
    super.key,
    required this.controller,
    this.fleet = false,
    this.load = false,
  });

  final AiUsageController controller;

  /// يضيف حد مساعد الأسطول.
  final bool fleet;
  final bool load;

  @override
  Widget build(BuildContext context) => AiUsageBuilder(
        controller: controller,
        load: load,
        builder: (context, usage) {
          if (usage == null) return const SizedBox.shrink();
          final s = AiUsageStrings.of(context);
          final palette = Palette.of(context);
          final muted = TextStyle(
              fontSize: AppFontSize.caption, color: palette.textMuted);
          final meters = <(AiUse, AiMeter)>[
            if (usage.analyses case final meter?) (AiUse.analyses, meter),
            if (usage.assistant case final meter?) (AiUse.assistant, meter),
            if (usage.fleetAssistant case final meter? when fleet)
              (AiUse.fleetAssistant, meter),
          ];
          final first = meters.first.$2;
          return DiagCard(
            key: const ValueKey('ai-usage-card'),
            title: s.title,
            icon: Icons.auto_awesome_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!usage.available) ...[
                  DiagNotice(
                    title: s.stopped,
                    message: s.stoppedMessage(first, controller.now),
                    color: palette.warning,
                    icon: Icons.pause_circle_outline_rounded,
                  ),
                  const SizedBox(height: AppSpace.md),
                ],
                for (final (use, meter) in meters) ...[
                  _MeterView(use: use, meter: meter),
                  const SizedBox(height: AppSpace.lg),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.schedule_rounded,
                        size: AppSizes.iconSm, color: palette.textMuted),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(s.renews(first.resetsAt, controller.now),
                          style: muted.copyWith(color: palette.text)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                Text(s.cachedNote, style: muted),
              ],
            ),
          );
        },
      );
}

class _MeterView extends StatelessWidget {
  const _MeterView({required this.use, required this.meter});

  final AiUse use;
  final AiMeter meter;

  @override
  Widget build(BuildContext context) {
    final s = AiUsageStrings.of(context);
    final palette = Palette.of(context);
    final tone = meter.exhausted
        ? palette.error
        : meter.low
            ? palette.warning
            : null;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpace.sm,
            children: [
              Text(s.name(use),
                  style: TextStyle(
                      fontSize: AppFontSize.body,
                      fontWeight: FontWeight.w600,
                      color: palette.text)),
              Text(s.left(meter.remaining),
                  style: TextStyle(
                      fontSize: AppFontSize.body,
                      fontWeight: FontWeight.w800,
                      color: tone == null
                          ? palette.text
                          : palette.readable(tone))),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          ExcludeSemantics(
            child: AnimatedProgressBar(value: meter.fraction, color: tone),
          ),
          const SizedBox(height: AppSpace.xs),
          Text(s.usedOf(meter),
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted)),
        ],
      ),
    );
  }
}

/// سطر واحد: ما تبقى ومتى يتجدد. الضغط يفتح التفاصيل.
class AiUsageLine extends StatelessWidget {
  const AiUsageLine({super.key, required this.controller, required this.use});

  final AiUsageController controller;
  final AiUse use;

  Future<void> _open(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        sheetAnimationStyle: AppMotion.sheetStyle(context),
        builder: (_) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.screen, 0, AppSpace.screen, AppSpace.lg),
            child: AiUsageCard(
                controller: controller, fleet: use == AiUse.fleetAssistant),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => AiUsageBuilder(
        controller: controller,
        load: true,
        builder: (context, usage) {
          final meter = usage?.meter(use);
          if (usage == null || meter == null) return const SizedBox.shrink();
          final s = AiUsageStrings.of(context);
          final palette = Palette.of(context);
          final (text, tone) = !usage.available
              ? (s.stopped, palette.warning)
              : meter.exhausted
                  ? (s.exhausted(use), palette.error)
                  : (
                      s.leftOf(use, meter.remaining),
                      meter.low ? palette.warning : palette.onPrimary
                    );
          final color = palette.readable(tone);
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.md),
            child: Material(
              color: palette.surface,
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.mdAll,
                side: BorderSide(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                button: true,
                child: InkWell(
                  key: const ValueKey('ai-usage-line'),
                  onTap: () => unawaited(_open(context)),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                        minHeight: AppSizes.minTouchTarget),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.md, vertical: AppSpace.sm),
                      child: Row(
                        children: [
                          Icon(Icons.auto_awesome_rounded,
                              size: AppSizes.iconSm, color: color),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: AppSpace.md,
                              children: [
                                Text(text,
                                    style: TextStyle(
                                        fontSize: AppFontSize.bodySmall,
                                        fontWeight: FontWeight.w700,
                                        color: meter.low || !usage.available
                                            ? color
                                            : palette.text)),
                                Text(
                                    s.renewsShort(
                                        meter.resetsAt, controller.now),
                                    style: TextStyle(
                                        fontSize: AppFontSize.caption,
                                        color: palette.textMuted)),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpace.xs),
                          Icon(Icons.chevron_left_rounded,
                              size: AppSizes.iconMd, color: palette.textMuted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

/// انتهى الحد أو توقفت الخدمة، مع موعد العودة.
class AiLimitNotice extends StatelessWidget {
  const AiLimitNotice({super.key, required this.controller, required this.use});

  final AiUsageController controller;
  final AiUse use;

  @override
  Widget build(BuildContext context) {
    final usage = controller.usage;
    final meter = usage?.meter(use);
    if (usage == null || meter == null) return const SizedBox.shrink();
    final s = AiUsageStrings.of(context);
    return Semantics(
      liveRegion: true,
      child: DiagNotice(
        key: const ValueKey('ai-limit-notice'),
        title: usage.available ? s.exhausted(use) : s.stopped,
        message: usage.available
            ? s.exhaustedMessage(use, meter, controller.now)
            : s.stoppedMessage(meter, controller.now),
        color: Palette.of(context).warning,
        icon: usage.available
            ? Icons.hourglass_bottom_rounded
            : Icons.pause_circle_outline_rounded,
      ),
    );
  }
}

/// يعرض [child] (رسالة الخطأ المعتادة)، أو سبب الحد اليومي إن كان هو السبب.
class AiLimitGate extends StatelessWidget {
  const AiLimitGate({
    super.key,
    required this.controller,
    required this.use,
    required this.refusal,
    required this.child,
  });

  final AiUsageController controller;
  final AiUse use;

  /// null = الخطأ لا علاقة له بالحدود.
  final AiRefusal? refusal;
  final Widget child;

  @override
  Widget build(BuildContext context) => refusal == null
      ? child
      : AiUsageBuilder(
          controller: controller,
          builder: (context, _) => controller.blocked(use, refusal)
              ? AiLimitNotice(controller: controller, use: use)
              : child,
        );
}

/// فوق مربع الكتابة: لا يظهر إلا حين يقل المتبقي أو ينتهي.
class AiUsageComposerNotice extends StatelessWidget {
  const AiUsageComposerNotice(
      {super.key,
      required this.controller,
      required this.use,
      this.compact = false});

  final AiUsageController controller;
  final AiUse use;

  /// سطر بدل البطاقة، حين تأخذ لوحة المفاتيح معظم الشاشة.
  final bool compact;

  @override
  Widget build(BuildContext context) => AiUsageBuilder(
        controller: controller,
        load: true,
        builder: (context, usage) {
          final meter = usage?.meter(use);
          if (usage == null || meter == null) return const SizedBox.shrink();
          final stopped = !usage.available || meter.exhausted;
          if (!stopped && !meter.low) return const SizedBox.shrink();
          final palette = Palette.of(context);
          final s = AiUsageStrings.of(context);
          return Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.sm),
            child: stopped && !compact
                ? AiLimitNotice(controller: controller, use: use)
                : Text(
                    stopped
                        ? '${usage.available ? s.exhausted(use) : s.stopped}. '
                            '${s.renewsShort(meter.resetsAt, controller.now)}'
                        : s.leftUntil(use, meter, controller.now),
                    key: const ValueKey('ai-usage-low'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        fontWeight: FontWeight.w600,
                        color: palette.readable(palette.warning)),
                  ),
          );
        },
      );
}
