import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/app_controller.dart';
import '../models/body_signals.dart';
import '../services/body_signal_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import '../widgets/virtual_garage/garage_body_strip.dart';
import '../widgets/virtual_garage/garage_strings.dart';
import 'diagnostic_common.dart';

/// «أبواب سيارتي وأضواؤها»: تعريف كل إشارة من السيارة نفسها، وحالتها الآن.
class BodySignalsScreen extends StatefulWidget {
  const BodySignalsScreen({super.key, required this.app});

  final AppController app;

  static Future<void> open(BuildContext context, AppController app) =>
      Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => BodySignalsScreen(app: app)));

  @override
  State<BodySignalsScreen> createState() => _BodySignalsScreenState();
}

class _BodySignalsScreenState extends State<BodySignalsScreen> {
  BodySignalService get _service => widget.app.bodySignals;
  bool _supported = false;

  @override
  void initState() {
    super.initState();
    _service.watch();
    unawaited(_service.load());
    widget.app.addListener(_onApp);
    _onApp();
  }

  /// يفحص السيارة عند أول اتصال وكل اتصال بعده.
  void _onApp() {
    final supported = widget.app.supportsBodySignals;
    if (supported && !_supported) unawaited(_service.probe());
    _supported = supported;
  }

  @override
  void dispose() {
    widget.app.removeListener(_onApp);
    _service.unwatch();
    super.dispose();
  }

  BodySignalIssue? get _issue {
    final app = widget.app;
    if (!app.connected) return BodySignalIssue.disconnected;
    if (!app.supportsBodySignals) return BodySignalIssue.firmware;
    return _service.issue;
  }

  Future<void> _copyRaw(GarageStrings s) async {
    try {
      await Clipboard.setData(ClipboardData(text: await _service.rawLines()));
      if (mounted) showFeedback(context, s.bodyCopied);
    } on BodySignalException catch (error) {
      if (mounted) {
        showFeedback(context, s.bodyIssue(error.issue),
            tone: StatusTone.warning);
      }
    }
  }

  Future<void> _learn(BodySignal signal) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        sheetAnimationStyle: AppMotion.sheetStyle(context),
        builder: (context) => _LearnSheet(app: widget.app, signal: signal),
      );

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.bodyTitle)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.app, _service]),
          builder: (context, _) {
            final issue = _issue;
            final blocked = switch (issue) {
              BodySignalIssue.disconnected ||
              BodySignalIssue.firmware ||
              BodySignalIssue.notCan =>
                true,
              _ => widget.app.vehicleInMotion,
            };
            return ListView(
              padding: const EdgeInsets.all(AppSpace.lg),
              children: [
                if (issue != null) ...[
                  DiagNotice(
                    key: ValueKey('body-issue-${issue.name}'),
                    message: s.bodyIssue(issue),
                    color: AppColors.warning,
                    icon: Icons.info_rounded,
                    action: switch (issue) {
                      BodySignalIssue.disconnected ||
                      BodySignalIssue.firmware =>
                        null,
                      BodySignalIssue.format => TextButton(
                          onPressed: () => unawaited(_copyRaw(s)),
                          child: Text(s.bodyCopyRaw)),
                      _ => TextButton(
                          onPressed: () => unawaited(_service.probe()),
                          child: Text(s.bodyCheck)),
                    },
                  ),
                  const SizedBox(height: AppSpace.md),
                ],
                DiagNotice(message: '${s.bodyIntro}\n${s.bodyNote}'),
                for (final group in BodySignalGroup.values) ...[
                  const SizedBox(height: AppSpace.lg),
                  DiagCard(
                    title: s.bodyGroup(group),
                    icon: switch (group) {
                      BodySignalGroup.openings => Icons.sensor_door_rounded,
                      BodySignalGroup.lights => Icons.highlight_rounded,
                      BodySignalGroup.other => Icons.more_horiz_rounded,
                    },
                    child: Column(
                      children: [
                        for (final signal in BodySignal.values)
                          if (signal.group == group)
                            _SignalTile(
                              signal: signal,
                              service: _service,
                              onLearn: blocked
                                  ? null
                                  : () => unawaited(_learn(signal)),
                            ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SignalTile extends StatelessWidget {
  const _SignalTile({
    required this.signal,
    required this.service,
    required this.onLearn,
  });

  final BodySignal signal;
  final BodySignalService service;
  final VoidCallback? onLearn;

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final known = service.learned.containsKey(signal);
    final ambiguous = known && service.bits[signal] == null;
    final state = service.states[signal];
    final (text, color) = !known
        ? (s.bodyUnknown, palette.textMuted)
        : ambiguous
            ? (s.bodyAmbiguous, palette.warning)
            : state == null
                ? (s.bodyWaiting, palette.textMuted)
                : (
                    s.bodyState(signal, state),
                    state ? palette.warning : palette.success
                  );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(bodySignalIcon(signal), size: 20, color: color),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: MergeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.bodySignal(signal),
                      style: TextStyle(
                          fontSize: AppFontSize.body,
                          fontWeight: FontWeight.w700,
                          color: palette.text)),
                  Text(text,
                      key: ValueKey('body-state-${signal.name}'),
                      style: TextStyle(
                          fontSize: AppFontSize.caption, color: color)),
                ],
              ),
            ),
          ),
          if (!known)
            TextButton(
              key: ValueKey('body-learn-${signal.name}'),
              onPressed: onLearn,
              child: Text(s.bodyDefine),
            )
          else
            PopupMenuButton<bool>(
              key: ValueKey('body-menu-${signal.name}'),
              tooltip: s.bodySignal(signal),
              onSelected: (again) =>
                  again ? onLearn?.call() : unawaited(service.forget(signal)),
              itemBuilder: (context) => [
                PopupMenuItem(
                    value: true,
                    enabled: onLearn != null,
                    child: Text(s.bodyRedefine)),
                PopupMenuItem(value: false, child: Text(s.bodyForget)),
              ],
            ),
        ],
      ),
    );
  }
}

/// ثلاث خطوات: مغلق، مفتوح، مغلق. التطبيق يستمع في كل خطوة ثم يقارن.
class _LearnSheet extends StatefulWidget {
  const _LearnSheet({required this.app, required this.signal});

  final AppController app;
  final BodySignal signal;

  @override
  State<_LearnSheet> createState() => _LearnSheetState();
}

class _LearnSheetState extends State<_LearnSheet> {
  final List<List<CanFrame>> _captures = [];
  bool _busy = false;
  bool? _learned;
  BodySignalIssue? _issue;

  BodySignalService get _service => widget.app.bodySignals;

  Future<void> _listen() async {
    setState(() {
      _busy = true;
      _issue = null;
    });
    BodySignalIssue? issue;
    bool? learned;
    try {
      if (widget.app.vehicleInMotion) {
        throw const BodySignalException(BodySignalIssue.moving);
      }
      _captures.add(await _service.scan());
      if (_captures.length == 3) {
        learned = await _service.learn(widget.signal,
            before: _captures[0], during: _captures[1], after: _captures[2]);
      }
    } on BodySignalException catch (error) {
      issue = error.issue;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _issue = issue;
      _learned = learned;
    });
    if (learned ?? false) AppHaptics.success(context);
  }

  void _restart() => setState(() {
        _captures.clear();
        _learned = null;
        _issue = null;
      });

  @override
  Widget build(BuildContext context) {
    final s = GarageStrings.of(context);
    final palette = Palette.of(context);
    final step = _captures.length.clamp(0, 2);
    final learned = _learned;
    return SafeArea(
      child: SingleChildScrollView(
        padding:
            const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: s.bodySignal(widget.signal),
              subtitle: learned == null ? s.learnStep(step + 1) : null,
              icon: bodySignalIcon(widget.signal),
            ),
            const SizedBox(height: AppSpace.sm),
            if (learned != null)
              DiagNotice(
                key: ValueKey('learn-result-$learned'),
                message: learned ? s.learnDone : s.learnNothing,
                color: learned ? AppColors.success : AppColors.warning,
                icon: learned ? Icons.check_circle_rounded : Icons.info_rounded,
              )
            else
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.learnAction(widget.signal, on: step == 1),
                      style: TextStyle(
                          fontSize: AppFontSize.titleLarge,
                          fontWeight: FontWeight.w800,
                          color: palette.text),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(s.learnHint,
                        style: TextStyle(
                            fontSize: AppFontSize.bodySmall,
                            height: 1.5,
                            color: palette.textMuted)),
                  ],
                ),
              ),
            if (_issue case final issue?) ...[
              const SizedBox(height: AppSpace.md),
              DiagNotice(
                  message: s.bodyIssue(issue),
                  color: AppColors.warning,
                  icon: Icons.info_rounded),
            ],
            const SizedBox(height: AppSpace.lg),
            if (learned != null)
              FilledButton(
                key: const ValueKey('learn-done'),
                onPressed: () => Navigator.pop(context),
                child: Text(s.done),
              )
            else
              FilledButton.icon(
                key: const ValueKey('learn-listen'),
                onPressed: _busy ? null : () => unawaited(_listen()),
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.hearing_rounded, size: 20),
                label: Text(_busy ? s.listening : s.listen),
              ),
            if (!_busy && (_captures.isNotEmpty || learned == false))
              TextButton(
                key: const ValueKey('learn-restart'),
                onPressed: _restart,
                child: Text(s.learnAgain),
              ),
          ],
        ),
      ),
    );
  }
}
