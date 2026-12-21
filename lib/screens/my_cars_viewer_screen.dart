import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../controllers/garage_catalog_probe.dart';
import '../controllers/garage_controller.dart';
import '../models/garage_model.dart';
import '../theme/app_colors.dart';
import '../widgets/common.dart';
import '../widgets/virtual_garage/garage_engine.dart';
import '../widgets/virtual_garage/garage_probe_strings.dart';

/// سيارة من سيارات المستخدم كما يُسأل عنها الفهرس.
@immutable
class MyCarEntry {
  const MyCarEntry(
      {required this.id,
      required this.name,
      required this.query,
      this.current = false});

  final String id;
  final String name;
  final GarageVehicleQuery query;
  final bool current;

  String get description => [query.make, query.model, query.year]
      .where((part) => part != null && '$part'.trim().isNotEmpty)
      .join(' ');

  /// المركبة الحالية، ثم سيارات الأسطول المحمّلة، بلا تكرار.
  static List<MyCarEntry> of(AppController app) {
    final cars = <MyCarEntry>[];
    if (app.vehicleDetails case final v?) {
      cars.add(MyCarEntry(
          id: v.id,
          name: v.name,
          current: true,
          query: GarageController.queryOf(app,
              make: v.make, model: v.model, year: v.year, specs: v.specs)));
    }
    for (final item in app.fleet?.vehicles.data?.items ?? const []) {
      final v = item.vehicle;
      if (cars.any((car) => car.id == v.id)) continue;
      cars.add(MyCarEntry(
          id: v.id,
          name: v.vehicleName,
          query: GarageController.queryOf(app,
              make: v.make,
              model: v.model,
              year: v.year,
              specs: app.vehicleSpecStore.specsFor(v.id) ?? v.specs)));
    }
    return cars;
  }
}

/// «عرض سياراتي» — نافذة اختبار من «الأدوات»: تطلب مجسّم سيارة من فهرس
/// الخادم الأحدث فقط، وتعرضه، أو تشرح عند أي خطوة توقف ولماذا ومن يصلحه.
class MyCarsViewerScreen extends StatefulWidget {
  const MyCarsViewerScreen({super.key, this.engineFactory});

  /// للاختبارات؛ الافتراضي العارض الحقيقي (Three.js).
  final GarageEngine Function()? engineFactory;

  @override
  State<MyCarsViewerScreen> createState() => _MyCarsViewerScreenState();
}

class _MyCarsViewerScreenState extends State<MyCarsViewerScreen> {
  GarageCatalogProbe? _probe;
  String? _selected;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_probe != null) return;
    final app = context.controller;
    _probe = GarageCatalogProbe(
      library: app.garageLibrary,
      signedIn: () => app.auth?.signedIn,
      engineFactory: widget.engineFactory ?? WebGarageEngine.new,
    );
  }

  @override
  void dispose() {
    _probe?.dispose();
    super.dispose();
  }

  void _copy(GarageProbeStrings s, MyCarEntry? car) {
    unawaited(Clipboard.setData(
        ClipboardData(text: probeReportText(_probe!, s, car?.name))));
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s.copied)));
  }

  @override
  Widget build(BuildContext context) {
    final s = GarageProbeStrings.of(context);
    final app = context.controller;
    final probe = _probe!;
    return Scaffold(
      appBar: AppBar(title: Text(s.title)),
      body: ListenableBuilder(
        listenable: Listenable.merge([app, probe]),
        builder: (context, _) {
          final palette = Palette.of(context);
          final cars = MyCarEntry.of(app);
          final car = cars.where((c) => c.id == _selected).firstOrNull ??
              cars.firstOrNull;
          return ListView(
            padding: kScreenPadding,
            children: [
              Text(s.intro,
                  style: TextStyle(
                      fontSize: AppFontSize.caption,
                      height: 1.5,
                      color: palette.textMuted)),
              const SizedBox(height: AppSpace.lg),
              SectionHeader(title: s.myCars, icon: Icons.directions_car_rounded),
              const SizedBox(height: AppSpace.sm),
              if (cars.isEmpty)
                Text(s.noCars,
                    key: const ValueKey('my-cars-empty'),
                    style: TextStyle(color: palette.textMuted))
              else
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    for (final entry in cars)
                      ChoiceChip(
                        key: ValueKey('my-car:${entry.id}'),
                        selected: entry.id == car?.id,
                        onSelected: probe.running
                            ? null
                            : (_) => setState(() => _selected = entry.id),
                        label: Text(
                          [
                            entry.name,
                            if (entry.description.isNotEmpty &&
                                entry.description != entry.name)
                              entry.description,
                            if (entry.current) s.currentCar,
                          ].join(' · '),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: AppSpace.md),
              FilledButton.icon(
                key: const ValueKey('my-cars-run'),
                onPressed: probe.running
                    ? null
                    : () => unawaited(probe.run(car?.query)),
                icon: probe.running
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.play_arrow_rounded),
                label: Text(probe.running
                    ? s.running
                    : probe.started
                        ? s.again
                        : s.run),
              ),
              const SizedBox(height: AppSpace.lg),
              _Viewer(probe: probe, strings: s),
              if (probe.shown) ...[
                const SizedBox(height: AppSpace.sm),
                _Outcome(probe: probe, strings: s),
              ],
              if (probe.started) ...[
                const SizedBox(height: AppSpace.xl),
                SectionHeader(title: s.steps, icon: Icons.checklist_rounded),
                const SizedBox(height: AppSpace.sm),
                for (final step in probe.steps)
                  _StepCard(
                      step: step,
                      strings: s,
                      records: step.stage == GarageProbeStage.records
                          ? probe.records
                          : const []),
                const SizedBox(height: AppSpace.sm),
                OutlinedButton.icon(
                  key: const ValueKey('my-cars-copy'),
                  onPressed: probe.running ? null : () => _copy(s, car),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(s.copy),
                ),
                const SizedBox(height: AppSpace.lg),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Viewer extends StatelessWidget {
  const _Viewer({required this.probe, required this.strings});

  final GarageCatalogProbe probe;
  final GarageProbeStrings strings;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final engine = probe.engine;
    final display = probe.steps.last;
    final failed = probe.failure != null;
    final progress = probe.progress;
    final String? message = switch (display.state) {
      _ when failed => strings.viewerFailed,
      GarageProbeState.passed || GarageProbeState.warning => null,
      _ when progress != null =>
        strings.downloading((progress * 100).round()),
      GarageProbeState.running => strings.viewerLoading,
      _ when probe.running => strings.running,
      _ => strings.viewerIdle,
    };
    return ClipRRect(
      borderRadius: AppRadius.lgAll,
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border.all(color: palette.border),
            borderRadius: AppRadius.lgAll,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (engine != null && !failed)
                KeyedSubtree(
                    key: const ValueKey('my-cars-viewer'),
                    child: engine.buildView(context)),
              if (message != null)
                Center(
                  // نص مكبّر على شاشة ضيقة: يمرّر بدل أن يتجاوز الإطار.
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          failed
                              ? Icons.error_outline_rounded
                              : Icons.view_in_ar_rounded,
                          size: 36,
                          color: failed ? palette.error : palette.textMuted,
                        ),
                        const SizedBox(height: AppSpace.sm),
                        Text(message,
                            key: const ValueKey('my-cars-viewer-message'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: palette.textMuted)),
                        if (progress != null) ...[
                          const SizedBox(height: AppSpace.md),
                          SizedBox(
                            width: 160,
                            child: LinearProgressIndicator(value: progress),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome({required this.probe, required this.strings});

  final GarageCatalogProbe probe;
  final GarageProbeStrings strings;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final approximate = probe.match?.kind == GarageMatchKind.approximate;
    final model = probe.match?.model;
    final color = approximate ? palette.warning : palette.success;
    return Column(
      key: const ValueKey('my-cars-outcome'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
                approximate
                    ? Icons.info_outline_rounded
                    : Icons.check_circle_rounded,
                size: 18,
                color: color),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                  approximate ? strings.successApprox : strings.success,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        if (model != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 26, top: 2),
            child: Text(
              [
                model.id,
                model.source,
                if (model.provider?.watermarked ?? false) strings.watermark,
              ].join(' · '),
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted),
            ),
          ),
      ],
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard(
      {required this.step, required this.strings, this.records = const []});

  final GarageProbeStep step;
  final GarageProbeStrings strings;
  final List<GarageProbeRecord> records;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final (icon, color) = switch (step.state) {
      GarageProbeState.waiting => (Icons.circle_outlined, palette.textMuted),
      GarageProbeState.running => (Icons.more_horiz_rounded, palette.info),
      GarageProbeState.passed => (Icons.check_circle_rounded, palette.success),
      GarageProbeState.warning => (Icons.info_rounded, palette.warning),
      GarageProbeState.failed => (Icons.cancel_rounded, palette.error),
      GarageProbeState.skipped => (Icons.remove_circle_outline, palette.disabled),
    };
    final issue = step.issue;
    final small =
        TextStyle(fontSize: AppFontSize.caption, color: palette.textMuted);
    return Card(
      key: ValueKey('my-cars-step:${step.stage.name}'),
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(strings.stage(step.stage),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                Text(strings.state(step.state),
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: color,
                        fontWeight: FontWeight.w600)),
              ],
            ),
            if (issue != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(strings.issueTitle(issue),
                  key: ValueKey('my-cars-issue:${issue.name}'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: color)),
              const SizedBox(height: AppSpace.xs),
              Text(strings.issueExplain(issue),
                  style: const TextStyle(height: 1.45)),
              const SizedBox(height: AppSpace.sm),
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: '${strings.whatToDo} '
                          '(${strings.owner(GarageProbeStrings.ownerOf(issue))}): ',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  TextSpan(text: strings.issueFix(issue)),
                ]),
                style: const TextStyle(height: 1.45),
              ),
            ],
            for (final record in records)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.sm),
                child: Row(
                  key: ValueKey('my-cars-record:${record.id}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                        record.accepted
                            ? Icons.check_rounded
                            : Icons.close_rounded,
                        size: 16,
                        color: record.accepted ? palette.success : palette.error),
                    const SizedBox(width: AppSpace.xs),
                    Expanded(
                      child: Text(
                        [
                          record.id,
                          if (record.problem case final problem?)
                            strings.recordProblem(problem)
                          else if (record.host case final host?)
                            strings.hostRejected(host)
                          else
                            strings.recordAccepted,
                          if (record.covers case final covers?)
                            strings.covers(covers),
                        ].join(' — '),
                        style: const TextStyle(fontSize: AppFontSize.caption),
                      ),
                    ),
                  ],
                ),
              ),
            if (step.detail != null || step.facts.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              Directionality(
                textDirection: TextDirection.ltr,
                child: SelectableText(
                  [...step.facts, if (step.detail != null) step.detail!]
                      .join('\n'),
                  style: small.copyWith(fontFamily: 'monospace'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// نص التقرير لفريق الخادم: الخطوات والأسباب والتفاصيل التقنية، بلا روابط
/// ولا رموز دخول.
String probeReportText(
    GarageCatalogProbe probe, GarageProbeStrings s, String? carName) {
  final lines = <String>[
    'DriveScope — ${s.title}',
    DateTime.now().toUtc().toIso8601String(),
    if (carName != null) carName,
  ];
  for (final step in probe.steps) {
    lines.add('');
    lines.add('[${step.stage.name}] ${s.stage(step.stage)}: '
        '${s.state(step.state)}');
    if (step.issue case final issue?) {
      lines
        ..add('  ${issue.name}: ${s.issueTitle(issue)}')
        ..add('  ${s.issueExplain(issue)}')
        ..add('  ${s.whatToDo}: ${s.issueFix(issue)}');
    }
    for (final fact in step.facts) {
      lines.add('  $fact');
    }
    if (step.detail case final detail?) {
      lines.add('  ${detail.replaceAll('\n', '\n  ')}');
    }
    if (step.stage == GarageProbeStage.records) {
      for (final r in probe.records) {
        lines.add('  - ${r.id}: '
            '${r.problem?.reason ?? (r.host != null ? 'file host ${r.host} not allowed' : 'accepted')}'
            '${r.covers == null ? '' : ' (covers ${r.covers})'}');
      }
    }
  }
  return lines.join('\n');
}
