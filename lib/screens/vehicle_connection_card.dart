import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_scope.dart';
import '../models/protocol_detection.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'diagnostic_common.dart';

/// بطاقة «الاتصال بالمركبة وكشف البروتوكول» (فيرموير 5.2.0+):
/// مراحل الاتصال، تقدم الكشف، البروتوكول المكتشف، سبب الفشل، الاختيار اليدوي
/// للبروتوكول، أدوات الاتصال، وتصدير سجل الكشف.
class VehicleConnectionCard extends StatefulWidget {
  const VehicleConnectionCard({super.key});

  @override
  State<VehicleConnectionCard> createState() => _VehicleConnectionCardState();
}

class _VehicleConnectionCardState extends State<VehicleConnectionCard> {
  AppController? _watched;
  bool _exporting = false;
  bool _showProtocols = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = context.controller;
    if (!identical(controller, _watched)) {
      _watched?.watchDetection(false);
      _watched = controller..watchDetection(true);
    }
  }

  @override
  void dispose() {
    _watched?.watchDetection(false);
    super.dispose();
  }

  void _snack(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<String?> Function() action) async {
    final result = await action();
    if (!mounted) return;
    _snack(result ?? (context.controller.error ?? 'تعذر تنفيذ الأمر.'));
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('مسح البروتوكول المحفوظ؟'),
        content: const Text(
          'سيُنسى البروتوكول المختار يدوياً وآخر بروتوكول نجح (في الجهاز '
          'وفي التطبيق لهذه المركبة)، ويعود الجهاز إلى الكشف التلقائي. '
          'الاتصال الحالي بالمركبة لا ينقطع.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('مسح'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(context.controller.clearProtocolCache);
  }

  Future<void> _select(int? protocolId) async {
    final c = context.controller;
    final option = c.protocolCatalog?.byId(protocolId);
    if (option != null && option.experimental) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('بروتوكول تجريبي'),
          content: Text(
            '${option.label}: غير موثّق من مصنّع المعالج المساعد ولم يُتحقق '
            'منه على مركبة. يُستخدم للقراءة فقط وقد لا يعمل. هل تريد اختياره؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('اختيار'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _run(() => c.selectVehicleProtocol(protocolId));
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    String? report;
    String? error;
    try {
      report = await context.controller.buildDetectionLogReport();
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    setState(() => _exporting = false);
    if (report == null) {
      _snack('تعذر قراءة سجل الكشف: $error');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ReportSheet(report: report!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final phase = c.connectionPhase;
    final status = c.detectionStatus;
    final catalog = c.protocolCatalog;
    final supported = c.supportsDetection;
    final phaseColor = _phaseColor(phase, palette);
    final busy = c.detectionActionBusy;

    return DiagCard(
      title: 'الاتصال بالمركبة وكشف البروتوكول',
      subtitle: 'اتصال Bluetooth لا يعني الاتصال بالمركبة: يُعدّ الاتصال '
          'قائماً فقط بعد رد صالح من وحدة التحكم.',
      icon: Icons.settings_input_component_rounded,
      iconColor: phaseColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: DiagTag(
              label: phase.label,
              color: phaseColor,
              icon: _phaseIcon(phase),
            ),
          ),
          const SizedBox(height: 12),
          _PhaseSteps(phase: phase),
          const SizedBox(height: 12),
          if (!c.connected)
            Text(
              'اتصل بجهاز Freematics لعرض حالة الاتصال بالمركبة.',
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted),
            )
          else if (!supported) ...[
            DiagNotice(
              title: 'أدوات كشف البروتوكول غير متاحة',
              color: AppColors.warning,
              icon: Icons.system_update_alt_rounded,
              message: c.firmwareInfo == null
                  ? 'لم يُتعرّف على الفيرموير بعد.'
                  : 'الفيرموير الحالي (${c.firmwareInfo!.displayVersion}) لا '
                      'يدعم DET?/PROTO=. حالة المركبة تُستنتج من STAT? وردود '
                      'OBD فقط. حدّث إلى فيرموير 5.2.0 لتفعيل الكشف المحسّن '
                      'والاختيار اليدوي وسجل الكشف.',
            ),
          ] else ...[
            if (status == null)
              Text(
                'جارٍ قراءة حالة الكشف (DET?)...',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted),
              )
            else ...[
              if (status.running) _DetectionProgress(status: status),
              if (status.ecuConnected) _DetectedProtocol(status: status),
              if (!status.running &&
                  !status.ecuConnected &&
                  status.lastResult != InitResultKind.ok &&
                  status.lastResult != InitResultKind.unknown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DiagNotice(
                    title: 'آخر محاولة: ${status.lastResult.label}',
                    color: status.lastResult.isUnsupported
                        ? AppColors.error
                        : AppColors.warning,
                    icon: Icons.report_gmailerrorred_rounded,
                    message: status.lastResult.advice,
                  ),
                ),
              _StatusRows(status: status),
            ],
            const Divider(height: 22),
            _ManualSelection(
              catalog: catalog,
              selected: status?.selectedProtocol,
              enabled: !busy,
              onSelect: _select,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ToolButton(
                  icon: Icons.replay_rounded,
                  label: 'إعادة محاولة الاتصال',
                  onPressed: busy ? null : () => _run(c.retryVehicleConnection),
                ),
                _ToolButton(
                  icon: Icons.travel_explore_rounded,
                  label: 'إعادة الكشف الكامل',
                  onPressed:
                      busy ? null : () => _run(c.restartProtocolDetection),
                ),
                _ToolButton(
                  icon: Icons.restart_alt_rounded,
                  label: 'إعادة ضبط جلسة التشخيص',
                  onPressed: busy
                      ? null
                      : () async {
                          final ok = await confirmAction(
                            context,
                            title: 'إعادة ضبط جلسة التشخيص؟',
                            message: 'سيُعاد تهيئة الاتصال بوحدة التحكم من '
                                'جديد. لا يحذف ذلك الأكواد أو السجل.',
                            confirmLabel: 'إعادة الضبط',
                            icon: Icons.restart_alt_rounded,
                          );
                          if (ok) _run(c.resetDiagnosticSession);
                        },
                ),
                _ToolButton(
                  icon: Icons.delete_sweep_outlined,
                  label: 'مسح البروتوكول المحفوظ',
                  onPressed: busy ? null : _confirmClear,
                ),
                _ToolButton(
                  icon: Icons.ios_share_rounded,
                  label: _exporting ? 'جارٍ القراءة...' : 'تصدير سجل الكشف',
                  onPressed: _exporting ? null : _export,
                ),
              ],
            ),
            if (catalog != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () =>
                      setState(() => _showProtocols = !_showProtocols),
                  icon: Icon(
                    _showProtocols
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                  ),
                  label: Text(
                      'البروتوكولات المدعومة (${catalog.protocols.length - 1})'),
                ),
              ),
              if (_showProtocols) _ProtocolList(catalog: catalog),
            ],
          ],
        ],
      ),
    );
  }
}

Color _phaseColor(VehicleConnectionPhase phase, Palette palette) =>
    switch (phase) {
      VehicleConnectionPhase.ecuConnected =>
        palette.isDark ? AppColors.oliveLight : AppColors.success,
      VehicleConnectionPhase.detecting ||
      VehicleConnectionPhase.protocolDetected ||
      VehicleConnectionPhase.bluetoothConnected ||
      VehicleConnectionPhase.interfaceAvailable =>
        palette.onPrimary,
      VehicleConnectionPhase.unsupportedProtocol => AppColors.error,
      VehicleConnectionPhase.noEcuResponse ||
      VehicleConnectionPhase.initializationFailed ||
      VehicleConnectionPhase.interrupted =>
        AppColors.warning,
      VehicleConnectionPhase.bluetoothDisconnected => palette.textMuted,
    };

IconData _phaseIcon(VehicleConnectionPhase phase) => switch (phase) {
      VehicleConnectionPhase.ecuConnected => Icons.check_circle_rounded,
      VehicleConnectionPhase.detecting => Icons.radar_rounded,
      VehicleConnectionPhase.protocolDetected => Icons.hourglass_top_rounded,
      VehicleConnectionPhase.bluetoothDisconnected =>
        Icons.bluetooth_disabled_rounded,
      VehicleConnectionPhase.bluetoothConnected => Icons.bluetooth_rounded,
      VehicleConnectionPhase.interfaceAvailable => Icons.memory_rounded,
      VehicleConnectionPhase.unsupportedProtocol => Icons.block_rounded,
      VehicleConnectionPhase.noEcuResponse => Icons.portable_wifi_off_rounded,
      VehicleConnectionPhase.initializationFailed =>
        Icons.error_outline_rounded,
      VehicleConnectionPhase.interrupted => Icons.pause_circle_outline_rounded,
    };

/// أربع مراحل: Bluetooth ← واجهة التشخيص ← كشف البروتوكول ← وحدة التحكم.
class _PhaseSteps extends StatelessWidget {
  const _PhaseSteps({required this.phase});

  final VehicleConnectionPhase phase;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    // 0 = لا شيء، 1 = Bluetooth، 2 = الواجهة، 3 = البروتوكول، 4 = ECU
    final reached = switch (phase) {
      VehicleConnectionPhase.bluetoothDisconnected => 0,
      VehicleConnectionPhase.interrupted => 1,
      VehicleConnectionPhase.bluetoothConnected => 1,
      VehicleConnectionPhase.interfaceAvailable ||
      VehicleConnectionPhase.detecting ||
      VehicleConnectionPhase.unsupportedProtocol ||
      VehicleConnectionPhase.noEcuResponse ||
      VehicleConnectionPhase.initializationFailed =>
        2,
      VehicleConnectionPhase.protocolDetected => 3,
      VehicleConnectionPhase.ecuConnected => 4,
    };
    final failedAt = phase.isProblem && reached >= 2 ? 3 : null;
    const labels = ['Bluetooth', 'واجهة التشخيص', 'البروتوكول', 'وحدة التحكم'];
    final active = palette.success;
    String stateOf(int i) => i < reached
        ? 'مكتمل'
        : failedAt == i + 1
            ? 'تعذّر'
            : phase == VehicleConnectionPhase.detecting && i == 2
                ? 'جارٍ'
                : 'لم يبدأ';
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: Semantics(
              label: '${labels[i]}: ${stateOf(i)}',
              excludeSemantics: true,
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: AppMotion.duration(context, AppMotion.card),
                    curve: AppMotion.standard,
                    height: 5,
                    decoration: BoxDecoration(
                      color: i < reached
                          ? active
                          : failedAt == i + 1
                              ? palette.warning
                              : phase == VehicleConnectionPhase.detecting &&
                                      i == 2
                                  ? palette.onPrimary.withValues(alpha: 0.55)
                                  : palette.border,
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // أيقونة الحالة: لا يُعتمد على اللون وحده.
                      Icon(
                        i < reached
                            ? Icons.check_circle_rounded
                            : failedAt == i + 1
                                ? Icons.error_outline_rounded
                                : phase == VehicleConnectionPhase.detecting &&
                                        i == 2
                                    ? Icons.sync_rounded
                                    : Icons.radio_button_unchecked_rounded,
                        size: 12,
                        color: i < reached
                            ? active
                            : failedAt == i + 1
                                ? palette.warning
                                : palette.textMuted,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppFontSize.micro,
                            fontWeight:
                                i < reached ? FontWeight.w700 : FontWeight.w500,
                            color:
                                i < reached ? palette.text : palette.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (i < labels.length - 1) const SizedBox(width: 6),
        ],
      ],
    );
  }
}

class _DetectionProgress extends StatelessWidget {
  const _DetectionProgress({required this.status});

  final DetectionStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final option = c.protocolCatalog?.byId(status.tryingProtocol);
    final name = option?.label ??
        (status.tryingProtocol == null
            ? '—'
            : protocolLabel(protocolCodeForId(status.tryingProtocol!)));
    final steps = status.steps;
    final extra = steps > 0 && status.step > steps;
    final value = steps <= 0 ? null : (status.step / steps).clamp(0.0, 1.0);
    final elapsed = (status.elapsedMs / 1000).toStringAsFixed(0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: palette.onPrimary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: palette.onPrimary.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              extra
                  ? 'خطوة توافق إضافية ${status.step}: $name'
                  : 'الخطوة ${status.step} من $steps: $name',
              style: TextStyle(
                fontSize: AppFontSize.bodySmall,
                fontWeight: FontWeight.w800,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${detectionModeLabel(status.mode)} • المرحلة: '
              '${detectionPassLabel(status.pass)}'
              '${option == null ? '' : ' • ${option.initLabel}'} • $elapsed ث',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
            if (status.lastAttemptResult != null &&
                status.lastAttemptResult != InitResultKind.ok) ...[
              const SizedBox(height: 4),
              Text(
                'المحاولة السابقة: ${status.lastAttemptResult!.label}',
                style: const TextStyle(
                    fontSize: AppFontSize.micro, color: AppColors.warning),
              ),
            ],
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.xs),
              child: LinearProgressIndicator(
                value: extra ? null : value,
                minHeight: 5,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'تهيئة K-Line (5-baud) قد تستغرق حتى 6 ثوانٍ لكل محاولة. '
              'أبقِ المفتاح على وضع التشغيل.',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetectedProtocol extends StatelessWidget {
  const _DetectedProtocol({required this.status});

  final DetectionStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final id = status.activeProtocol;
    final option = c.protocolCatalog?.byId(id);
    final color = palette.isDark ? AppColors.oliveLight : AppColors.success;
    final pids = status.supportedPidsInFirstRange;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(kRadiusSmall),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              option?.label ??
                  (id == null
                      ? 'بروتوكول غير محدد (بحث تلقائي)'
                      : protocolLabel(protocolCodeForId(id))),
              style: TextStyle(
                fontSize: AppFontSize.bodySmall,
                fontWeight: FontWeight.w800,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                DiagTag(
                  label:
                      status.activeAuto ? 'بالبحث التلقائي' : 'بتهيئة مباشرة',
                  color: color,
                  icon: Icons.verified_rounded,
                ),
                if (option != null)
                  DiagTag(
                    label: option.isKLine
                        ? 'K-Line'
                        : option.isCan
                            ? 'CAN'
                            : option.bus,
                    color: palette.textMuted,
                  ),
                if (status.canBits > 0)
                  DiagTag(
                    label: 'معرّف ${status.canBits}-bit',
                    color: palette.textMuted,
                  ),
                if (pids != null)
                  DiagTag(
                    label: '$pids PID مدعوم (01-20)',
                    color: palette.textMuted,
                  ),
              ],
            ),
            if (status.description != null) ...[
              const SizedBox(height: 6),
              Text(
                status.description!,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: AppFontSize.micro,
                  fontFamily: 'monospace',
                  color: palette.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusRows extends StatelessWidget {
  const _StatusRows({required this.status});

  final DetectionStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final catalog = c.protocolCatalog;
    String name(int? id) {
      if (id == null) return 'لا يوجد';
      return catalog?.byId(id)?.label ?? protocolLabel(protocolCodeForId(id));
    }

    final next = status.nextRoundMs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DiagInfoRow(
          label: 'وضع الاختيار',
          value: status.selectedProtocol == null
              ? 'كشف تلقائي'
              : 'يدوي: ${name(status.selectedProtocol)}',
          valueColor:
              status.selectedProtocol == null ? null : AppColors.warning,
        ),
        DiagInfoRow(
          label: 'المحفوظ في الجهاز',
          value: name(status.cachedProtocol),
          note: 'آخر بروتوكول نجح؛ يُجرَّب أولاً عند الاتصال التالي.',
        ),
        if (c.savedVehicleProtocol != null)
          DiagInfoRow(
            label: 'المحفوظ لهذه المركبة',
            value: name(c.savedVehicleProtocol),
          ),
        if (status.round > 0)
          DiagInfoRow(
            label: 'آخر جولة كشف',
            value: '#${status.round} • ${detectionModeLabel(status.mode)}'
                '${status.lastDurationMs > 0 ? ' • ${(status.lastDurationMs / 1000).toStringAsFixed(1)} ث' : ''}',
          ),
        if (status.failedRounds > 0)
          DiagInfoRow(
            label: 'جولات فاشلة متتالية',
            value: '${status.failedRounds}',
            valueColor: AppColors.warning,
          ),
        if (!status.ecuConnected && !status.running && next != null)
          DiagInfoRow(
            label: 'المحاولة التلقائية التالية',
            value: next == 0 ? 'الآن' : 'بعد ${(next / 1000).ceil()} ث',
            note: 'الجهاز يعيد المحاولة تلقائياً؛ الجولات الكاملة متباعدة '
                '(60 ث ثم حتى 5 د) لتجنب إغراق وحدة التحكم بالطلبات.',
          ),
        DiagInfoRow(
          label: 'جهد البطارية',
          value: status.voltage == null
              ? 'غير معروف'
              : '${status.voltage!.toStringAsFixed(1)} V',
          valueColor: palette.text,
        ),
      ],
    );
  }
}

class _ManualSelection extends StatelessWidget {
  const _ManualSelection({
    required this.catalog,
    required this.selected,
    required this.enabled,
    required this.onSelect,
  });

  final ObdProtocolCatalog? catalog;
  final int? selected;
  final bool enabled;
  final ValueChanged<int?> onSelect;

  static const int _auto = -1;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final options = catalog?.selectable
            .where((p) => !p.isAutomatic)
            .toList(growable: false) ??
        const <ObdProtocolOption>[];
    final current = selected ?? _auto;
    final known = current == _auto || options.any((p) => p.id == current);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'اختيار البروتوكول',
          style: TextStyle(
            fontSize: AppFontSize.bodySmall,
            fontWeight: FontWeight.w800,
            color: palette.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'الكشف التلقائي مستحسن. اختر بروتوكولاً يدوياً فقط إن عرفت بروتوكول '
          'مركبتك؛ تظهر هنا فقط البروتوكولات التي يدعمها الجهاز.',
          style:
              TextStyle(fontSize: AppFontSize.micro, color: palette.textMuted),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          key: ValueKey('proto-$current-${options.length}'),
          initialValue: known ? current : _auto,
          isExpanded: true,
          decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          items: [
            const DropdownMenuItem<int>(
              value: _auto,
              child: Text('كشف تلقائي (مستحسن)'),
            ),
            for (final p in options)
              DropdownMenuItem<int>(
                value: p.id,
                child: Text(
                  '${p.label} • ${p.baudLabel}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: !enabled || catalog == null
              ? null
              : (value) {
                  if (value == null || value == current) return;
                  onSelect(value == _auto ? null : value);
                },
        ),
        if (catalog != null && catalog!.notSupported.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'غير مدعوم في هذا الجهاز: '
            '${catalog!.notSupported.map((c) => protocolLabel(c)).join('، ')} '
            '(لا يحتوي Freematics ONE+ على دارة J1850).',
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
        ],
      ],
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 17),
      label: Text(label, style: const TextStyle(fontSize: AppFontSize.caption)),
    );
  }
}

class _ProtocolList extends StatelessWidget {
  const _ProtocolList({required this.catalog});

  final ObdProtocolCatalog catalog;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in catalog.protocols.where((p) => !p.isAutomatic))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(kRadiusSmall),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.label,
                    style: TextStyle(
                      fontSize: AppFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${p.initLabel} • ${p.baudLabel} • ATSP ${p.hexId}',
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.textMuted),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (p.autoCandidate)
                        DiagTag(
                            label: 'ضمن الكشف التلقائي',
                            color: palette.onPrimary),
                      if (p.manual)
                        DiagTag(label: 'اختيار يدوي', color: palette.textMuted),
                      if (p.experimental)
                        const DiagTag(
                          label: 'تجريبي — غير متحقق منه',
                          color: AppColors.warning,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        Text(
          'مدعوم = منفّذ في الفيرموير والمعالج المساعد. التوافق مع مركبة بعينها '
          'لا يُؤكد إلا بالاختبار عليها (انظر PROTOCOL_COMPATIBILITY_MATRIX.md).',
          style:
              TextStyle(fontSize: AppFontSize.micro, color: palette.textMuted),
        ),
      ],
    );
  }
}

/// عرض تقرير سجل الكشف مع النسخ والمشاركة كملف PDF.
class _ReportSheet extends StatelessWidget {
  const _ReportSheet({required this.report});

  final String report;

  Future<Uint8List> _pdf() async {
    final doc = pw.Document();
    final font = pw.Font.courier();
    final lines = report.split('\n');
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => [
          for (final line in lines)
            pw.Text(line, style: pw.TextStyle(font: font, fontSize: 7.5)),
        ],
      ),
    );
    return doc.save();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'سجل كشف البروتوكول',
              style: TextStyle(
                fontSize: AppFontSize.title,
                fontWeight: FontWeight.w800,
                color: palette.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'لا يتضمن VIN أو الموقع أو إعدادات الشبكة؛ معرّف الجهاز مُخفى '
              'جزئياً.',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.5,
              ),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(kRadiusSmall),
                  border: Border.all(color: palette.border),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    report,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: AppFontSize.tick,
                      fontFamily: 'monospace',
                      color: palette.text,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: report));
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                            const SnackBar(content: Text('تم نسخ السجل')));
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('نسخ'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final bytes = await _pdf();
                      await Printing.sharePdf(
                        bytes: bytes,
                        filename: 'obd-detection-log-'
                            '${DateTime.now().toIso8601String().split('T').first}.pdf',
                        subject: 'سجل كشف بروتوكول المركبة',
                      );
                    },
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text('مشاركة PDF'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
