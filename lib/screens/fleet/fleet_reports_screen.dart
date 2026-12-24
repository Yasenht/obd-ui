import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../controllers/fleet_controller.dart';
import '../../models/fleet.dart';
import '../../services/report_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';
import '../../widgets/fleet/fleet_strings.dart';
import '../../widgets/fleet/fleet_widgets.dart';
import '../report_preview.dart';

enum _Compare { distance, consumption, trips, health, faults, cost }

/// تقارير الأسطول ومقارنة السيارات خلال فترة.
class FleetReportsScreen extends StatefulWidget {
  const FleetReportsScreen({super.key, required this.fleet});

  final FleetController fleet;

  @override
  State<FleetReportsScreen> createState() => _FleetReportsScreenState();
}

class _FleetReportsScreenState extends State<FleetReportsScreen> {
  FleetPeriod _period = FleetPeriod.month;
  late (DateTime, DateTime) _range = _period.range(widget.fleet.now());
  _Compare _compare = _Compare.distance;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() => widget.fleet.loadReport(_range.$1, _range.$2);

  Future<void> _select(FleetPeriod period) async {
    var range = period.range(widget.fleet.now());
    if (period == FleetPeriod.custom) {
      final now = widget.fleet.now();
      final picked = await showDateRangePicker(
          context: context, firstDate: DateTime(now.year - 5), lastDate: now);
      if (picked == null || !mounted) return;
      // يوم النهاية مشمول كاملاً.
      range = (
        picked.start,
        DateTime(picked.end.year, picked.end.month, picked.end.day + 1)
      );
    }
    setState(() {
      _period = period;
      _range = range;
    });
    await _load();
  }

  num? _value(FleetReportRow row) => switch (_compare) {
        _Compare.distance => row.distanceKm,
        _Compare.consumption => row.consumption,
        _Compare.trips => row.trips,
        _Compare.health => row.healthScore,
        _Compare.faults => row.activeFaults,
        _Compare.cost => row.maintenanceCost,
      };

  String _label(_Compare value, FleetStrings s) => switch (value) {
        _Compare.distance => s.distance,
        _Compare.consumption => s.consumption,
        _Compare.trips => s.trips,
        _Compare.health => s.health,
        _Compare.faults => s.faults,
        _Compare.cost => s.cost,
      };

  String _unit(FleetReport report, FleetStrings s) => switch (_compare) {
        _Compare.distance => s.km,
        _Compare.consumption => s.per100,
        _Compare.cost => report.currency ?? '',
        _ => '',
      };

  String _rangeText(FleetStrings s) {
    final date = DateFormat.yMMMd(s.en ? 'en' : 'ar');
    final last = _range.$2.subtract(const Duration(days: 1));
    return '${date.format(_range.$1)} – ${date.format(last)}';
  }

  void _export(FleetReport report, FleetStrings s) {
    final name = widget.fleet.membership?.fleetName ?? s.title;
    String cell(num? value, {int digits = 0}) =>
        value == null ? '—' : FleetVehicleCard.number(value, digits: digits);
    unawaited(openPdfPreview(
      context,
      title: s.reportTitle,
      fileName: defaultReportFileName('fleet'),
      build: () => DiagnosticReportService().build(
        DiagnosticReportData(
          title: s.reportTitle,
          subtitle: '$name — ${_rangeText(s)}',
          vehicleLabel: null,
          vin: null,
          scannedAt: report.generatedAt?.toLocal() ?? DateTime.now(),
          dtcCodes: const [],
          freezeFrameCodes: const [],
          milStatus: null,
          liveMetrics: const {},
          analysis: null,
          extraSections: [
            ReportSection(
              title: s.vehicles,
              headers: [
                s.vehicles,
                '${s.distance} (${s.km})',
                s.trips,
                s.per100,
                s.health,
                s.faults,
              ],
              rows: [
                for (final row in report.rows)
                  [
                    row.name,
                    cell(row.distanceKm),
                    cell(row.trips),
                    cell(row.consumption, digits: 1),
                    cell(row.healthScore),
                    cell(row.activeFaults),
                  ],
              ],
            ),
            if (report.rows.any((r) => r.repeatedFaults.isNotEmpty))
              ReportSection(title: s.repeatedFaults, paragraphs: [
                for (final row in report.rows)
                  if (row.repeatedFaults.isNotEmpty)
                    '${row.name}: ${row.repeatedFaults.join('، ')}',
              ]),
            if (report.rows.any((r) => r.maintenanceCost != null))
              ReportSection(
                title: s.cost,
                headers: [s.vehicles, '${s.cost} ${report.currency ?? ''}'],
                rows: [
                  for (final row in report.rows)
                    if (row.maintenanceCost != null)
                      [row.name, cell(row.maintenanceCost)],
                ],
              ),
            if (report.drivers.isNotEmpty)
              ReportSection(
                title: s.driverActivity,
                paragraphs: [s.driverNote],
                headers: [s.driver, s.trips, '${s.distance} (${s.km})'],
                rows: [
                  for (final (name, trips, distance) in report.drivers)
                    [name, cell(trips), cell(distance)],
                ],
              ),
          ],
        ),
        // النوع لا يُطبع: العنوان أعلاه يحل محله. لا أقسام فحص.
        options: const ReportOptions(type: ReportType.maintenance),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = FleetStrings.of(context);
    final fleet = widget.fleet;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.reports),
        actions: [
          ListenableBuilder(
            listenable: fleet,
            builder: (context, _) {
              final report = fleet.report.data;
              return IconButton(
                key: const ValueKey('fleet-report-export'),
                tooltip: s.exportPdf,
                onPressed: report == null ||
                        report.rows.isEmpty ||
                        !fleet.can(FleetPermission.exportReports)
                    ? null
                    : () => _export(report, s),
                icon: const Icon(Icons.picture_as_pdf_rounded),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
              children: [
                for (final period in FleetPeriod.values)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: AppSpace.sm),
                    child: ChoiceChip(
                      key: ValueKey('period-${period.name}'),
                      label: Text(s.period(period)),
                      selected: _period == period,
                      onSelected: (_) => unawaited(_select(period)),
                    ),
                  ),
              ],
            ),
          ),
          Text(_rangeText(s),
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: Palette.of(context).textMuted)),
          Expanded(
            child: ListenableBuilder(
              listenable: fleet,
              builder: (context, _) => FleetLoadView<FleetReport>(
                value: fleet.report,
                now: fleet.now,
                onRetry: () => unawaited(_load()),
                isEmpty: (report) => report.rows.isEmpty,
                empty: EmptyState.kind(StateKind.insufficientData,
                    title: s.noReport, message: s.noMatchNote),
                builder: (context, report) => _report(context, s, report),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _report(BuildContext context, FleetStrings s, FleetReport report) {
    final palette = Palette.of(context);
    final measured = [
      for (final row in report.rows)
        if (_value(row) case final value?) (row, value),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final missing = report.rows.length - measured.length;
    final repeated = [
      for (final row in report.rows)
        if (row.repeatedFaults.isNotEmpty) row,
    ];
    return ListView(
      padding: kScreenPadding,
      children: [
        SectionHeader(title: s.compareBy, icon: Icons.compare_arrows_rounded),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final value in _Compare.values)
              if (value != _Compare.consumption ||
                  widget.fleet.can(FleetPermission.viewFuel))
                ChoiceChip(
                  key: ValueKey('compare-${value.name}'),
                  label: Text(_label(value, s)),
                  selected: _compare == value,
                  onSelected: (_) => setState(() => _compare = value),
                ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        if (measured.isEmpty)
          Text(s.noData, style: TextStyle(color: palette.textMuted))
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (row, value) in measured)
                    _CompareBar(
                      label: row.name,
                      text:
                          '${FleetVehicleCard.number(value, digits: _compare == _Compare.consumption ? 1 : 0)}'
                          ' ${_unit(report, s)}',
                      fraction: measured.first.$2 == 0
                          ? 0
                          : value / measured.first.$2,
                    ),
                  if (missing > 0)
                    Text(s.missing(missing),
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted)),
                ],
              ),
            ),
          ),
        if (repeated.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xl),
          SectionHeader(title: s.repeatedFaults, icon: Icons.repeat_rounded),
          const SizedBox(height: AppSpace.sm),
          Card(
            child: Column(
              children: [
                for (final row in repeated)
                  ListTile(
                    title: Text(row.name),
                    subtitle: Wrap(
                      spacing: AppSpace.sm,
                      runSpacing: AppSpace.xs,
                      children: [
                        for (final code in row.repeatedFaults)
                          DtcCodeBadge(code: code),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (report.drivers.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xl),
          SectionHeader(
              title: s.driverActivity,
              subtitle: s.driverNote,
              icon: Icons.groups_rounded),
          const SizedBox(height: AppSpace.sm),
          Card(
            child: Column(
              children: [
                for (final (name, trips, distance) in report.drivers)
                  ListTile(
                    title: Text(name),
                    subtitle: Text([
                      '${s.trips}: ${trips ?? '—'}',
                      '${s.distance}: ${distance == null ? '—' : '${FleetVehicleCard.number(distance)} ${s.km}'}',
                    ].join(' • ')),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _CompareBar extends StatelessWidget {
  const _CompareBar(
      {required this.label, required this.text, required this.fraction});

  final String label;
  final String text;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.text)),
                ),
                const SizedBox(width: AppSpace.sm),
                Text(text.trim(),
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: palette.text)),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            ClipRRect(
              borderRadius: AppRadius.pillAll,
              child: LinearProgressIndicator(
                value: fraction.clamp(0, 1).toDouble(),
                minHeight: 8,
                backgroundColor: palette.surface,
                color: accent.accentControlColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
