import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../models/vehicle_health.dart';
import '../services/dtc_classifier.dart';
import '../services/scan_comparison.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'diagnostic_scanner_screen.dart';

/// زر «قارن بفحص سابق». لا يظهر ما لم يوجد فحص أقدم صالح للمقارنة.
///
/// دون [scanId] يقارن أحدث فحص محفوظ للمركبة الحالية.
class CompareScansButton extends StatelessWidget {
  const CompareScansButton({super.key, this.scanId, this.onNewScan});

  final String? scanId;

  /// ما يفعله «فحص جديد»؛ الافتراضي فتح شاشة الفحص الشامل.
  final VoidCallback? onNewScan;

  @override
  Widget build(BuildContext context) {
    final scans = context.controller.healthScans;
    final usable = scans.where(ScanComparison.usable).toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final after = scanId == null
        ? usable.firstOrNull
        : usable.where((item) => item.id == scanId).firstOrNull;
    if (after == null || ScanComparison.earlier(after, scans).isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
        child: OutlinedButton.icon(
          key: const ValueKey('compare-scans'),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) =>
                ScanComparisonScreen(after: after, onNewScan: onNewScan),
          )),
          icon: const Icon(Icons.compare_arrows_rounded, size: 20),
          label: const Text('قارن بفحص سابق'),
        ),
      ),
    );
  }
}

/// شاشة «مقارنة فحصين»: هل زال العطل فعلاً، أم مُسح رمزه فقط؟
class ScanComparisonScreen extends StatefulWidget {
  const ScanComparisonScreen({super.key, required this.after, this.onNewScan});

  final DiagnosticScanSession after;
  final VoidCallback? onNewScan;

  @override
  State<ScanComparisonScreen> createState() => _ScanComparisonScreenState();
}

class _ScanComparisonScreenState extends State<ScanComparisonScreen> {
  /// اختيار المستخدم؛ null = الاختيار التلقائي.
  String? _beforeId;

  Future<void> _pickBefore(
      List<DiagnosticScanSession> candidates, String selectedId) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (context) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
                child: Semantics(
                  header: true,
                  child: Text(
                    'اختر الفحص قبل الإصلاح',
                    style: TextStyle(
                      fontSize: AppFontSize.title,
                      fontWeight: FontWeight.w800,
                      color: Palette.of(context).text,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              for (final item in candidates)
                ListTile(
                  selected: item.id == selectedId,
                  minVerticalPadding: AppSpace.md,
                  title: Text(formatRecordTime(item.startedAt.toLocal())),
                  subtitle: Text(_faultCount(item)),
                  trailing: item.id == selectedId
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(context).pop(item.id),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _beforeId = picked);
  }

  void _newScan() {
    final custom = widget.onNewScan;
    if (custom != null) {
      custom();
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const DiagnosticScannerScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final scans = context.controller.healthScans;
    final candidates = ScanComparison.earlier(widget.after, scans);
    final before =
        candidates.where((item) => item.id == _beforeId).firstOrNull ??
            ScanComparison.defaultBefore(widget.after, scans);
    return Scaffold(
      appBar: AppBar(title: const Text('مقارنة فحصين')),
      body: ListView(
        padding: kScreenPadding,
        children: before == null
            ? const [
                EmptyState(
                  icon: Icons.compare_arrows_rounded,
                  title: 'لا يوجد فحص سابق للمقارنة',
                  message: 'افحص السيارة قبل الإصلاح وبعده لتظهر المقارنة '
                      'هنا.',
                ),
              ]
            : _content(before, candidates),
      ),
    );
  }

  List<Widget> _content(
      DiagnosticScanSession before, List<DiagnosticScanSession> candidates) {
    final comparison = ScanComparison.of(before, widget.after);
    return [
      _ScansCard(
        before: before,
        after: widget.after,
        onChange: candidates.length < 2
            ? null
            : () => _pickBefore(candidates, before.id),
      ),
      _SummaryCard(
        comparison: comparison,
        comprehensive: widget.after.mode == ScanMode.comprehensive,
        onNewScan: _newScan,
      ),
      for (final fate in const [
        FaultFate.appeared,
        FaultFate.stayed,
        FaultFate.waiting,
        FaultFate.notTestable,
        FaultFate.confirmed,
        FaultFate.notComparable,
      ])
        if (comparison.count(fate) > 0)
          _FateCard(fate: fate, codes: comparison.codes(fate)),
    ];
  }
}

/// «عطل» بصيغة العدد العربية.
String _faults(int count) => switch (count) {
      1 => 'عطل',
      2 => 'عطلان',
      <= 10 => '$count أعطال',
      _ => '$count عطلاً',
    };

String _faultCount(DiagnosticScanSession session) {
  final count = ScanFaults.fromSession(session).states.length;
  return switch (count) {
    0 => 'لا أعطال',
    1 => 'عطل واحد',
    _ => _faults(count),
  };
}

/// الفعل يوافق العدد: عطل اختفى، 3 أعطال اختفت.
String _verb(int count, String single, String plural) =>
    '${count >= 3 && count <= 10 ? plural : single} ${_faults(count)}';

class _ScansCard extends StatelessWidget {
  const _ScansCard({
    required this.before,
    required this.after,
    required this.onChange,
  });

  final DiagnosticScanSession before;
  final DiagnosticScanSession after;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    Widget side(String label, DiagnosticScanSession scan, {Widget? action}) =>
        Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted)),
              const SizedBox(height: 2),
              Text(
                formatRecordTime(scan.startedAt.toLocal()),
                style: TextStyle(
                  fontSize: AppFontSize.bodySmall,
                  fontWeight: FontWeight.w700,
                  height: 1.45,
                  color: palette.text,
                ),
              ),
              Text(_faultCount(scan),
                  style: TextStyle(
                      fontSize: AppFontSize.caption,
                      color: palette.textMuted,
                      height: 1.5)),
              if (action != null) action,
            ],
          ),
        );
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: side(
                'قبل',
                before,
                action: onChange == null
                    ? null
                    : TextButton(
                        key: const ValueKey('compare-change'),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(
                              AppSizes.minTouchTarget, AppSizes.minTouchTarget),
                          alignment: AlignmentDirectional.centerStart,
                        ),
                        onPressed: onChange,
                        child: const Text('تغيير'),
                      ),
              ),
            ),
            VerticalDivider(width: 1, color: palette.border),
            Expanded(child: side('بعد', after)),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.comparison,
    required this.comprehensive,
    required this.onNewScan,
  });

  final ScanComparison comparison;

  /// الفحص الشامل وحده يقرأ اختبارات المركبة.
  final bool comprehensive;
  final VoidCallback onNewScan;

  int _n(FaultFate fate) => comparison.count(fate);

  StatusTone get _tone {
    final stayed = _n(FaultFate.stayed);
    if (_n(FaultFate.appeared) > 0) return StatusTone.critical;
    if (stayed > 0 && comparison.gone == 0) return StatusTone.critical;
    if (stayed > 0 || comparison.unconfirmed) return StatusTone.warning;
    if (_n(FaultFate.notComparable) > 0) return StatusTone.neutral;
    return comparison.gone > 0 ? StatusTone.healthy : StatusTone.neutral;
  }

  String get _title {
    final gone = comparison.gone;
    final stayed = _n(FaultFate.stayed);
    final appeared = _n(FaultFate.appeared);
    final appearedText =
        '${_verb(appeared, 'ظهر', 'ظهرت')} ${switch (appeared) {
      2 => 'جديدان',
      >= 3 && <= 10 => 'جديدة',
      _ => 'جديد',
    }}';
    if (gone > 0) {
      final goneText = _verb(gone, 'اختفى', 'اختفت');
      if (appeared > 0) return '$goneText، و$appearedText';
      if (comparison.unconfirmed) return '$goneText، ولم يتأكد الإصلاح بعد';
      if (stayed > 0) return '$goneText، و${_verb(stayed, 'بقي', 'بقيت')}';
      return gone == 1
          ? 'لم يعد العطل بعد اختبار السيارة'
          : 'لم تعد الأعطال بعد اختبار السيارة';
    }
    if (stayed > 0) {
      final stayedText =
          stayed == 1 ? 'العطل ما زال موجوداً' : 'الأعطال ما زالت موجودة';
      return appeared > 0 ? '$stayedText، و$appearedText' : stayedText;
    }
    if (appeared > 0) return appearedText;
    return _n(FaultFate.notComparable) > 0
        ? 'لا يمكن مقارنة هذين الفحصين'
        : 'لا أعطال في الفحصين';
  }

  String? get _clearedKm {
    final km = comparison.after.kmSinceClear;
    return comparison.cleared && km != null ? '${km.round()} كم' : null;
  }

  bool get _waiting => _n(FaultFate.waiting) > 0;

  /// المركبة ترسل اختباراتها، وبقي منها ما لم يكتمل.
  bool get _showTests =>
      _waiting &&
      comparison.after.testsReported &&
      comparison.after.testsIncomplete.isNotEmpty;

  List<String> get _lines {
    final after = comparison.after;
    final km = _clearedKm;
    if (_waiting) {
      final cleared = km != null
          ? 'مُسحت الأعطال منذ $km. '
          : comparison.cleared
              ? 'مُسحت الأعطال بين الفحصين. '
              : '';
      if (_showTests) {
        return [
          '$cleared${cleared.isEmpty ? 'لم' : 'ولم'} تكمل السيارة اختبار '
              'نفسها، فقد يعود العطل.',
          'قُد السيارة بشكل عادي عدة أيام، ثم أعد الفحص.',
        ];
      }
      if (!comprehensive) {
        return [
          '$cleared'
              'هذا الفحص السريع لا يقرأ اختبارات السيارة. أجرِ فحصاً شاملاً '
              'لتعرف هل تأكد الإصلاح.',
        ];
      }
      if (comparison.permanentLeft) {
        return [
          '$cleared'
              'ما زال العطل في السجل الدائم، ولا تزيله السيارة إلا بعد أن '
              'تتأكد بنفسها. قُدها عدة أيام، ثم أعد الفحص.',
        ];
      }
      if (after.testsPassed) {
        return [
          '$cleared'
              'لم تُقرأ الأعطال المعلّقة في هذا الفحص. أعد الفحص للتأكد.',
        ];
      }
      return [
        '$cleared'
            'لم ترسل السيارة حالة اختباراتها، فلا يمكن تأكيد الإصلاح من '
            'هذا الفحص.',
      ];
    }
    return [
      if (_n(FaultFate.confirmed) > 0)
        'أكملت السيارة ${after.testsTotal} من ${after.testsTotal} اختبارات'
            '${km == null ? '' : ' بعد $km من المسح'}، ولم يرجع '
            '${_n(FaultFate.confirmed) == 1 ? 'العطل' : 'أي عطل منها'}.',
      if (_n(FaultFate.stayed) > 0 && comparison.gone == 0)
        'اعرض هذه المقارنة على الورشة قبل دفع إصلاح آخر.',
      if (comparison.faults.isEmpty) 'لم يقرأ أي من الفحصين عطلاً.',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final tone = _tone;
    final after = comparison.after;
    final done = after.testsComplete.length;
    final lines = _lines;
    return Card(
      key: const ValueKey('compare-summary'),
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: palette.tint(tone.color(palette)),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      _waiting && tone == StatusTone.warning
                          ? Icons.hourglass_bottom_rounded
                          : tone.icon,
                      color: tone.color(palette),
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        _title,
                        style: TextStyle(
                          fontSize: AppFontSize.titleLarge,
                          fontWeight: FontWeight.w800,
                          height: 1.35,
                          color: palette.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (lines.isNotEmpty || _waiting)
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, line) in lines.indexed) ...[
                    if (index > 0) const SizedBox(height: AppSpace.sm),
                    Text(line,
                        style: TextStyle(
                            fontSize: AppFontSize.body,
                            height: 1.5,
                            color: palette.text)),
                  ],
                  if (_showTests) ...[
                    const SizedBox(height: AppSpace.md),
                    Text('اكتمل $done من ${after.testsTotal} اختبارات',
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted)),
                    const SizedBox(height: AppSpace.sm),
                    AnimatedProgressBar(
                      value: done / after.testsTotal,
                      semanticsLabel: 'اختبارات السيارة المكتملة',
                    ),
                  ],
                  if (_waiting) ...[
                    const SizedBox(height: AppSpace.lg),
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                          minHeight: AppSizes.minTouchTarget),
                      child: ElevatedButton(
                        key: const ValueKey('compare-new-scan'),
                        onPressed: onNewScan,
                        child: const Text('فحص جديد'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FateCard extends StatelessWidget {
  const _FateCard({required this.fate, required this.codes});

  final FaultFate fate;
  final List<String> codes;

  (String, String?, StatusTone, IconData) get _look => switch (fate) {
        FaultFate.appeared => (
            'ظهر',
            null,
            StatusTone.critical,
            Icons.add_circle_outline_rounded
          ),
        FaultFate.stayed => (
            'بقي',
            null,
            StatusTone.critical,
            Icons.error_outline_rounded
          ),
        FaultFate.waiting => (
            'اختفى، وينتظر التأكد',
            null,
            StatusTone.warning,
            Icons.hourglass_bottom_rounded
          ),
        FaultFate.notTestable => (
            'اختفى',
            'لا تختبر السيارة هذا النوع بنفسها. اطلب من الورشة تأكيد الإصلاح.',
            StatusTone.warning,
            Icons.handyman_outlined
          ),
        FaultFate.confirmed => (
            'اختفى وتأكد',
            null,
            StatusTone.healthy,
            Icons.check_circle_outline_rounded
          ),
        FaultFate.notComparable => (
            'لا يمكن المقارنة',
            'لم يُقرأ هذا النوع من الأعطال في أحد الفحصين.',
            StatusTone.neutral,
            Icons.help_outline_rounded
          ),
      };

  static String _name(String code) {
    final fault = DtcAlertClassifier.assess(code);
    final description = fault.description ?? '';
    return description.isEmpty ? 'عطل في ${fault.systemLabel}' : description;
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final (title, note, tone, icon) = _look;
    return Card(
      key: ValueKey('compare-${fate.name}'),
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                    child: Icon(icon, size: 20, color: tone.color(palette))),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title,
                        style: TextStyle(
                            fontSize: AppFontSize.body,
                            fontWeight: FontWeight.w800,
                            color: palette.text)),
                  ),
                ),
              ],
            ),
            if (note != null) ...[
              const SizedBox(height: AppSpace.xs),
              Text(note,
                  style: TextStyle(
                      fontSize: AppFontSize.caption,
                      height: 1.5,
                      color: palette.textMuted)),
            ],
            for (final (index, code) in codes.indexed) ...[
              if (index == 0)
                const SizedBox(height: AppSpace.sm)
              else
                Divider(height: AppSpace.lg, color: palette.border),
              Text.rich(
                TextSpan(children: [
                  // عزل الرمز اللاتيني حتى لا ينقلب داخل السطر العربي.
                  TextSpan(
                      text: '\u2066$code\u2069 ',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: _name(code)),
                ]),
                style: TextStyle(
                    fontSize: AppFontSize.body,
                    height: 1.5,
                    color: palette.text),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
