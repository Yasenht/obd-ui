import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../ble_obd_service.dart';
import '../controllers/app_controller.dart';
import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/ai_usage.dart';
import '../models/diagnostic_scan.dart';
import '../models/fault_insight.dart';
import '../models/dtc_analysis.dart';
import '../models/odometer.dart';
import '../models/vehicle_health.dart';
import '../obd_frames.dart';
import '../obd_monitor_units.dart';
import '../services/diagnostic_scan_service.dart';
import '../services/drive_verdict.dart';
import '../services/dtc_analysis_response_mapper.dart';
import '../theme/app_colors.dart';
import '../widgets/ai_usage.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import '../widgets/diagnostic_fault_card.dart';
import '../widgets/drive_verdict_card.dart';
import 'device_management_screen.dart';
import 'diagnostic_common.dart';
import 'fault_details_screen.dart';
import 'scan_comparison_screen.dart';
import 'vehicle_assistant_screen.dart';
import 'vehicle_systems_screen.dart';
import '../models/protocol_detection.dart';

/// شاشة الفحص الشامل للقراءة فقط (§16.2).
///
/// كل ما يُعرض هنا مصدره [AppController.lastScanResult] وحالة الاتصال
/// الفعلية؛ لا قيم افتراضية ولا بيانات تجريبية. الأنظمة غير المقروءة لا
/// تُعرض سليمة أبداً.
class DiagnosticScannerScreen extends StatefulWidget {
  const DiagnosticScannerScreen({super.key});

  @override
  State<DiagnosticScannerScreen> createState() =>
      _DiagnosticScannerScreenState();
}

void _push(BuildContext context, Widget screen) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
}

/// سبب تعطيل زر بدء الفحص (null = يمكن البدء).
String? _scanBlockReason(AppController c) {
  if (c.comprehensiveScanning) return null;
  if (!c.connected) {
    return switch (c.status) {
      ObdConnectionStatus.reconnecting =>
        'انقطع الاتصال — جارٍ إعادة الاتصال بالجهاز...',
      ObdConnectionStatus.connecting => 'جارٍ الاتصال بالجهاز...',
      _ => 'اتصل بجهاز التشخيص أولاً.',
    };
  }
  if (c.vehicleDetails == null) {
    return 'اختر مركبة مسجّلة (الاسم ورقم الهيكل) أولاً.';
  }
  if (c.vehicleUnsupported) {
    return 'المركبة المختارة غير مدعومة للفحص (سنة صنع قبل OBD-II).';
  }
  if (c.vinMismatch) {
    return 'رقم الهيكل المقروء لا يطابق المركبة المختارة.';
  }
  if (!c.canDiagnose) return 'المركبة المختارة لا تحمل رقم هيكل صالحاً.';
  if (c.busy) return 'عملية أخرى جارية على الجهاز — انتظر انتهاءها.';
  return null;
}

ScanStepResult? _stepById(ComprehensiveScanResult r, String id) =>
    r.steps.where((step) => step.id == id).firstOrNull;

/// هل قُرئت الخطوة فعلاً (نجحت أو ردّت بلا بيانات)؟
bool _stepRead(ComprehensiveScanResult r, String id) {
  final step = _stepById(r, id);
  return step != null &&
      (step.status == ScanStepStatus.ok || step.status == ScanStepStatus.empty);
}

/// نفس قاعدة التنبيهات المحلية للأعطال الحرجة في المتحكم.
bool _isCriticalFault(DtcFault fault) => AppController.isCriticalFault(fault);

Color _stepStatusColor(ScanStepStatus status, Palette palette) =>
    switch (status) {
      ScanStepStatus.ok => palette.onPrimary,
      ScanStepStatus.failed => palette.error,
      ScanStepStatus.empty ||
      ScanStepStatus.unsupported ||
      ScanStepStatus.skipped =>
        palette.textMuted,
    };

String _sourceLabel(String mode) => switch (mode.toUpperCase()) {
      '03' => 'Mode 03',
      '07' => 'Mode 07',
      '0A' => 'Mode 0A',
      'UDS19' => 'UDS 0x19',
      _ => mode,
    };

String _hex2(int value) =>
    value.toRadixString(16).padLeft(2, '0').toUpperCase();

class _DiagnosticScannerScreenState extends State<DiagnosticScannerScreen> {
  bool _enhanced = false;
  bool _cancelRequested = false;

  Future<void> _start() async {
    final controller = context.controller;
    setState(() => _cancelRequested = false);
    final result = await controller.runComprehensiveScan(enhanced: _enhanced);
    if (!mounted) return;
    setState(() => _cancelRequested = false);
    // ملاحظة النتيجة بنبرة الحالة الفعلية (نجاح/جزئي/فشل) وأيقونتها.
    final StatusTone tone = result == null
        ? StatusTone.critical
        : result.cancelled || result.completeness != ScanCompleteness.complete
            ? StatusTone.warning
            : StatusTone.healthy;
    showFeedback(
      context,
      result == null
          ? FriendlyError.from(controller.error ?? 'لم يكتمل الفحص.').message
          : !identical(result, controller.lastScanResult)
              ? '${result.cancelled ? 'أُلغي الفحص' : 'توقف الفحص'} قبل اكتمال '
                  'قراءة الأعطال — بقيت نتيجة الفحص السابق.'
              : result.cancelled
                  ? 'أُلغي الفحص — النتائج تشمل الخطوات المنفّذة فقط.'
                  : '${result.completeness.label}: '
                      '${result.allCodes.length} كود مُبلَّغ عنه',
      tone: tone,
    );
  }

  /// مغادرة الشاشة أثناء الفحص لا تلغيه: نوضح ذلك ونطلب تأكيداً حتى لا
  /// يُقاطع المستخدم عملية تشخيص دون قصد.
  Future<void> _confirmLeaveDuringScan() async {
    final leave = await confirmAction(
      context,
      title: 'الفحص ما زال جارياً',
      message: 'سيستمر الفحص في الخلفية ويمكنك العودة لهذه الشاشة لرؤية '
          'النتيجة. لإيقافه استخدم «إلغاء الفحص».',
      confirmLabel: 'مغادرة الشاشة',
      cancelLabel: 'البقاء',
      icon: Icons.manage_search_rounded,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  void _cancel() {
    context.controller.cancelComprehensiveScan();
    setState(() => _cancelRequested = true);
  }

  /// جواب «هل أقود السيارة؟» يسبق تفاصيل النتيجة.
  Widget _driveVerdict(AppController c, ComprehensiveScanResult result) {
    final now = DateTime.now();
    return DriveVerdictCard(
      verdict: DriveVerdict.evaluate(
        result: result,
        currentDtcs: c.scannedDtcs,
        thresholds: c.activeVehicleThresholds.$1,
        now: now,
      ),
      scannedAt: result.completedAt,
      now: now,
      onShowFault: (code, ecuId) =>
          _push(context, FaultDetailsScreen(code: code, ecuId: ecuId)),
      onRescan: c.comprehensiveScanning || _scanBlockReason(c) != null
          ? null
          : _start,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final result = c.lastScanResult;
    final showLegacy = (c.firmwareInfo != null && !c.firmwareV2) ||
        (result?.legacyFirmware ?? false);
    // طلب الإلغاء يخص الفحص الجاري فقط (قد يبدأ فحص لاحق من مكان آخر).
    if (!c.comprehensiveScanning) _cancelRequested = false;

    return PopScope(
      canPop: !c.comprehensiveScanning,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeaveDuringScan();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الفحص الشامل'),
          actions: [
            IconButton(
              tooltip: 'أنظمة المركبة',
              onPressed: () => _push(context, const VehicleSystemsScreen()),
              icon: const Icon(Icons.account_tree_rounded),
            ),
            IconButton(
              tooltip: 'إدارة الجهاز',
              onPressed: () => _push(context, const DeviceManagementScreen()),
              icon: const Icon(Icons.developer_board_rounded),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: ListView(
          padding: kScreenPadding,
          children: [
            if (c.error != null) ...[
              ErrorBanner(message: c.error!, onDismiss: c.clearError),
              const SizedBox(height: 12),
            ],
            const _ScannerHeaderCard(),
            if (showLegacy) ...[
              const LegacyFirmwareNotice(),
              const SizedBox(height: 12),
            ],
            if (c.vinMismatch) ...[
              const DiagNotice(
                title: 'رقم الهيكل غير مطابق',
                message: 'رقم الهيكل المقروء من المركبة يختلف عن المركبة '
                    'المختارة. لا تُحفظ نتائج الفحص حتى تختار المركبة الصحيحة.',
                color: AppColors.error,
                icon: Icons.gpp_maybe_rounded,
              ),
              const SizedBox(height: 12),
            ],
            if (!c.connected && !c.comprehensiveScanning)
              _DisconnectedCard(hasResult: result != null)
            else if (c.vehicleDetails == null)
              const _NoVehicleCard(),
            _ScanControlCard(
              enhanced: _enhanced,
              cancelRequested: _cancelRequested,
              onEnhancedChanged: (value) => setState(() => _enhanced = value),
              onStart: _start,
              onCancel: _cancel,
            ),
            if (result == null && !c.comprehensiveScanning)
              const Card(
                margin: EdgeInsets.only(bottom: 12),
                child: EmptyState(
                  icon: Icons.fact_check_outlined,
                  title: 'لم يُجرَ فحص شامل بعد',
                  message: 'ابدأ الفحص لقراءة الأكواد المخزّنة والمعلّقة '
                      'والدائمة، ومصباح العطل والجاهزية، وإطارات التجميد، '
                      'ونتائج Mode 06، ووحدات التحكم المستجيبة.',
                  compact: true,
                ),
              ),
            if (result != null) ...[
              if (c.comprehensiveScanning) ...[
                const DiagNotice(
                  message: 'النتائج أدناه من الفحص السابق — يجري الآن فحص جديد '
                      'وستُستبدل عند اكتماله.',
                  icon: Icons.history_rounded,
                ),
                const SizedBox(height: 12),
              ],
              _driveVerdict(c, result),
              if (!c.comprehensiveScanning)
                CompareScansButton(
                  scanId: c.lastScanSessionId,
                  onNewScan: () => Navigator.of(context).pop(),
                ),
              _ResultHeaderCard(result: result),
              _SummaryMetrics(result: result),
              const SizedBox(height: 12),
              _MilReadinessCard(result: result),
              DiagCard(
                title: 'حالة الأنظمة',
                subtitle: 'كل نظام كما صنّفه الفحص — غير المدعوم أو غير '
                    'المقروء لا يُعدّ سليماً.',
                icon: Icons.account_tree_rounded,
                child: VehicleSystemsList(systems: result.systems),
              ),
              _FaultsBySystemCard(result: result),
              _FreezeFramesCard(result: result),
              _Mode06Card(result: result),
              _EcusCard(result: result),
              _DistancesCard(result: result),
              _StepsLogCard(result: result),
              const SizedBox(height: 4),
              const SectionHeader(
                title: 'الإجراءات',
                subtitle: 'تحليل، حفظ، تقرير، ومسح الأكواد',
                icon: Icons.task_alt_rounded,
              ),
              const SizedBox(height: 10),
              // §11: المساعد الذكي مع نتيجة هذا الفحص (أكواد، تقرير، إطارات).
              if (!c.comprehensiveScanning)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: AskAssistantButton(
                    source: 'diagnostic_scanner',
                    hint: 'اسأل AI عن نتيجة هذا الفحص',
                    attachments: (c, language) => [
                      c.assistantCurrentReportAttachment(language),
                      ...c.assistantActiveDtcAttachments(language),
                      ...c.assistantFreezeFrameAttachments(language),
                    ],
                    promptAr: 'لخّص نتيجة هذا الفحص: ما المشكلات الحالية وما '
                        'الذي يحتاج انتباهاً فورياً؟',
                    promptEn: 'Summarise this scan: what are the current '
                        'problems and what needs immediate attention?',
                  ),
                ),
              _AnalysisActionCard(result: result),
              _SaveSessionCard(result: result),
              const _ReportCard(),
              const _ClearCodesCard(),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// الترويسة: المركبة، Bluetooth، تواصل المركبة، الفيرموير
// ============================================================

class _ScannerHeaderCard extends StatelessWidget {
  const _ScannerHeaderCard();

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final vehicle = c.vehicleDetails;
    final details = vehicle == null
        ? null
        : [
            vehicle.make,
            vehicle.model,
            vehicle.year?.toString(),
          ].whereType<String>().where((s) => s.isNotEmpty).join(' ');
    final linkColor = switch (c.vehicleLink) {
      VehicleLinkState.active => palette.healthy,
      VehicleLinkState.noResponse ||
      VehicleLinkState.standby =>
        palette.warning,
      VehicleLinkState.unknown => palette.textMuted,
    };
    final readVin = c.vin;
    return DiagCard(
      title: vehicle?.name.isNotEmpty == true
          ? vehicle!.name
          : vehicle == null
              ? 'لا توجد مركبة مسجّلة'
              : 'مركبة بلا اسم',
      subtitle: details,
      icon: Icons.directions_car_filled_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (vehicle != null)
            DiagInfoRow(
                label: 'رقم الهيكل (VIN)', value: vehicle.vin, ltr: true),
          if (readVin != null &&
              vehicle != null &&
              readVin.trim().toUpperCase() != vehicle.vin.trim().toUpperCase())
            DiagInfoRow(
              label: 'VIN المقروء من المركبة',
              value: readVin,
              ltr: true,
              valueColor: AppColors.error,
            ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(status: c.status, compact: true),
              DiagTag(
                label: 'المركبة: ${c.connectionPhase.label}',
                color: linkColor,
                icon: Icons.cable_rounded,
              ),
              DiagTag(
                label: c.firmwareLabel ??
                    (c.connected
                        ? 'جارٍ التعرف على الفيرموير'
                        : 'الفيرموير غير معروف'),
                color: c.firmwareInfo == null
                    ? palette.textMuted
                    : c.firmwareV2
                        ? palette.onPrimary
                        : AppColors.warning,
                icon: Icons.memory_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DisconnectedCard extends StatelessWidget {
  const _DisconnectedCard({required this.hasResult});

  final bool hasResult;

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final reconnecting = c.status == ObdConnectionStatus.reconnecting;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: EmptyState(
        icon: reconnecting
            ? Icons.bluetooth_searching_rounded
            : Icons.bluetooth_disabled_rounded,
        title: reconnecting
            ? 'جارٍ إعادة الاتصال بالجهاز'
            : 'جهاز التشخيص غير متصل',
        message: 'اتصل بجهاز Freematics عبر Bluetooth لبدء فحص جديد.'
            '${hasResult ? ' النتائج أدناه من آخر فحص وليست قراءة حالية.' : ''}',
        compact: true,
        action: OutlinedButton.icon(
          onPressed: () => _push(context, const DeviceManagementScreen()),
          icon: const Icon(Icons.developer_board_rounded, size: 18),
          label: const Text('إدارة الجهاز والاتصال'),
        ),
      ),
    );
  }
}

class _NoVehicleCard extends StatelessWidget {
  const _NoVehicleCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      margin: EdgeInsets.only(bottom: 12),
      child: EmptyState(
        icon: Icons.no_crash_rounded,
        title: 'لا توجد مركبة مسجّلة',
        message: 'اختر مركبة مسجّلة أو سجّل مركبة بالاسم ورقم الهيكل (VIN) من '
            'الشاشة الرئيسية قبل الفحص — تُربط كل نتائج الفحص والتحليل '
            'والتقرير برقم هيكل واحد.',
        compact: true,
      ),
    );
  }
}

// ============================================================
// التحكم بالفحص: البدء، UDS المحسّن، التقدّم، الإلغاء
// ============================================================

class _ScanControlCard extends StatelessWidget {
  const _ScanControlCard({
    required this.enhanced,
    required this.cancelRequested,
    required this.onEnhancedChanged,
    required this.onStart,
    required this.onCancel,
  });

  final bool enhanced;
  final bool cancelRequested;
  final ValueChanged<bool> onEnhancedChanged;
  final VoidCallback onStart;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final scanning = c.comprehensiveScanning;
    final reason = _scanBlockReason(c);
    final udsUnsupported =
        c.firmwareInfo != null && !c.firmwareInfo!.supportsUds;
    final progress = c.scanProgress;

    return DiagCard(
      title: 'فحص شامل للقراءة فقط',
      subtitle: 'يقرأ ما تبلغ به وحدات التحكم فعلاً دون أي كتابة أو برمجة. '
          'المسح متاح فقط من قسم الإجراءات وبعد تأكيد صريح.',
      icon: Icons.manage_search_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: enhanced && !udsUnsupported,
            onChanged: scanning || udsUnsupported ? null : onEnhancedChanged,
            title: Text(
              'فحص محسّن UDS (تجريبي)',
              style: TextStyle(
                fontSize: AppFontSize.bodySmall,
                fontWeight: FontWeight.w700,
                color: palette.text,
              ),
            ),
            subtitle: Text(
              'قراءة فقط (خدمة 0x19). يُجرَّب على الوحدات المكتشفة عند '
              'العناوين 7E0–7E7 فقط، وقد ترفضه بعض الوحدات أو لا ترد.'
              '${udsUnsupported ? ' غير مدعوم في الفيرموير الحالي.' : ''}',
              style: TextStyle(
                fontSize: AppFontSize.micro,
                color: palette.textMuted,
                height: 1.45,
              ),
            ),
          ),
          if (scanning) ...[
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                // مؤشر انشغال غير محدد: لا يدّعي نسبة إنجاز بنفسه.
                ScanPulse(
                  icon: Icons.manage_search_rounded,
                  color: palette.onPrimary,
                  size: 64,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: MotionSwitcher(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        'النظام الجاري فحصه: ${progress?.label ?? 'تهيئة الفحص...'}',
                        key: ValueKey(progress?.label),
                        style: TextStyle(
                          fontSize: AppFontSize.bodySmall,
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            // التقدّم الحقيقي: الخطوات المكتملة فعلاً (الخطوة الحالية لم
            // تنتهِ بعد)، وشريط غير محدد قبل أول خطوة.
            AnimatedProgressBar(
              value: progress == null
                  ? null
                  : ((progress.step - 1).clamp(0, progress.total) /
                          progress.total)
                      .toDouble(),
              busy: true,
              semanticsLabel: 'تقدّم الفحص الشامل',
            ),
            const SizedBox(height: AppSpace.sm - 2),
            if (progress != null)
              Text(
                'الخطوة ${progress.step} من ${progress.total}',
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted),
              ),
            const SizedBox(height: 10),
            SizedBox(
              height: AppSizes.minTouchTarget,
              child: OutlinedButton.icon(
                onPressed: cancelRequested ? null : onCancel,
                icon: const Icon(Icons.stop_circle_outlined, size: 19),
                label: Text(cancelRequested
                    ? 'جارٍ الإلغاء بعد الخطوة الحالية...'
                    : 'إلغاء الفحص'),
              ),
            ),
          ] else ...[
            const SizedBox(height: 6),
            SizedBox(
              height: AppSizes.minTouchTarget,
              child: ElevatedButton.icon(
                onPressed: reason == null ? onStart : null,
                icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
                label: const Text('بدء الفحص الشامل'),
              ),
            ),
            if (reason != null) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 14, color: palette.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      reason,
                      style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.textMuted,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ============================================================
// ترويسة النتيجة: الاكتمال، البروتوكول، VIN، الحالة الجزئية/الفاشلة
// ============================================================

class _ResultHeaderCard extends StatelessWidget {
  const _ResultHeaderCard({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final r = result;
    final color = switch (r.completeness) {
      ScanCompleteness.complete => palette.onPrimary,
      ScanCompleteness.partial => palette.warning,
      ScanCompleteness.failed => palette.error,
    };
    // بعد مسح الأكواد أو قراءة أحدث تتغيّر قائمة الأكواد الحالية في المتحكم
    // بينما تبقى هذه النتيجة كما هي — ننبّه بدل عرضها كحالة راهنة.
    final stale = DriveVerdict.codesChangedSince(r, c.scannedDtcs);
    final failedSteps =
        r.steps.where((s) => s.status == ScanStepStatus.failed).toList();
    final unsupportedSteps =
        r.steps.where((s) => s.status == ScanStepStatus.unsupported).toList();
    final seconds = r.completedAt.difference(r.startedAt).inSeconds;

    return DiagCard(
      title: 'نتيجة الفحص: ${r.completeness.label}',
      subtitle: '${formatRecordTime(r.completedAt.toLocal())} • '
          'المدة $seconds ث',
      icon: switch (r.completeness) {
        ScanCompleteness.complete => Icons.fact_check_rounded,
        ScanCompleteness.partial => Icons.rule_rounded,
        ScanCompleteness.failed => Icons.error_outline_rounded,
      },
      iconColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              DiagTag(
                label: r.completeness.label,
                color: color,
                icon: Icons.donut_large_rounded,
              ),
              if (r.enhancedAttempted)
                DiagTag(
                  label: 'جُرّب UDS المحسّن',
                  color: palette.onPrimary,
                  icon: Icons.science_outlined,
                ),
              if (r.legacyFirmware)
                const DiagTag(
                  label: 'فيرموير v1 — فحص محدود',
                  color: AppColors.warning,
                  icon: Icons.memory_rounded,
                ),
            ],
          ),
          const SizedBox(height: 10),
          DiagInfoRow(
            label: 'البروتوكول',
            value: r.protocol?.isNotEmpty == true ? r.protocol! : 'غير محدد',
            ltr: r.protocol?.isNotEmpty == true,
          ),
          DiagInfoRow(
            label: 'VIN المقروء',
            value: r.vin?.isNotEmpty == true ? r.vin! : 'لم يُقرأ',
            ltr: r.vin?.isNotEmpty == true,
          ),
          if (stale) ...[
            const SizedBox(height: 4),
            const DiagNotice(
              title: 'النتيجة أقدم من آخر قراءة للأكواد',
              message: 'تغيّرت قائمة الأكواد منذ هذا الفحص (مسح للأكواد أو '
                  'قراءة أحدث). أعد الفحص الشامل لتحديث النتائج.',
              color: AppColors.warning,
              icon: Icons.history_toggle_off_rounded,
            ),
            const SizedBox(height: 6),
          ],
          if (r.cancelled) ...[
            const SizedBox(height: 4),
            const DiagNotice(
              title: 'أُلغي الفحص',
              message: 'توقف الفحص قبل اكتماله — النتائج تشمل الخطوات '
                  'المنفّذة فقط، والأنظمة غير المقروءة لا تُعدّ سليمة.',
              color: AppColors.warning,
              icon: Icons.stop_circle_outlined,
            ),
          ] else if (r.completeness == ScanCompleteness.partial) ...[
            const SizedBox(height: 4),
            DiagNotice(
              title: 'فحص جزئي',
              message: 'لم تكتمل بعض الخطوات'
                  '${failedSteps.isNotEmpty ? ': ${failedSteps.map((s) => s.label).join('، ')}' : unsupportedSteps.isNotEmpty ? ': ${unsupportedSteps.map((s) => s.label).join('، ')}' : ''}. '
                  'النتائج تعكس ما قُرئ فعلاً فقط، والأنظمة غير المقروءة لا '
                  'تُعدّ سليمة.',
              color: AppColors.warning,
              icon: Icons.rule_rounded,
            ),
          ] else if (r.completeness == ScanCompleteness.failed) ...[
            const SizedBox(height: 4),
            DiagNotice(
              title: 'فشل الفحص',
              message: 'تعذر الحصول على ردود صالحة من المركبة'
                  '${failedSteps.isNotEmpty ? ': ${failedSteps.map((s) => s.detail.isNotEmpty ? s.detail : s.label).join(' • ')}' : ''}. '
                  'لم تُحدَّث قائمة الأعطال. تحقق من تشغيل المفتاح واتصال '
                  'الجهاز بالمنفذ ثم أعد المحاولة.',
              color: AppColors.error,
              icon: Icons.error_outline_rounded,
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// ملخص الأرقام
// ============================================================

class _SummaryMetrics extends StatelessWidget {
  const _SummaryMetrics({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final r = result;
    final codes = r.allCodes;
    final storedRead = _stepRead(r, 'dtc_stored');
    final pendingRead = _stepRead(r, 'dtc_pending');
    final permanentRead = _stepRead(r, 'dtc_permanent');
    final confirmed = r.dtcs
        .where(
            (d) => d.state == DtcState.stored || d.state == DtcState.confirmed)
        .map((d) => d.code)
        .toSet()
        .length;
    final pending = r.pendingCodes.length;
    final permanent = r.permanentCodes.length;
    final scanned = r.scannedSystems.length;
    final total =
        r.systems.isEmpty ? VehicleSystemId.values.length : r.systems.length;
    final coverage = total == 0 ? 0 : (scanned * 100 / total).round();

    final analysis = c.dtcAnalysis;
    final String critical;
    if (codes.isEmpty) {
      critical = storedRead ? '0' : '—';
    } else if (c.dtcAnalysisLoading) {
      critical = '…';
    } else if (analysis == null) {
      critical = '—';
    } else {
      critical = '${codes.where((code) {
        final fault = analysis.faultForCode(code);
        return fault != null && !fault.failed && _isCriticalFault(fault);
      }).length}';
    }

    Color countColor(int value, Color active) =>
        value > 0 ? active : palette.textMuted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            MetricTile(
              icon: Icons.fact_check_outlined,
              label: 'أنظمة مفحوصة',
              value: '$scanned',
              color: palette.onPrimary,
            ),
            const SizedBox(width: 8),
            MetricTile(
              icon: Icons.report_gmailerrorred_rounded,
              label: 'أعطال مؤكدة',
              value: storedRead ? '$confirmed' : '—',
              color: countColor(confirmed, AppColors.error),
            ),
            const SizedBox(width: 8),
            MetricTile(
              icon: Icons.hourglass_top_rounded,
              label: 'معلّقة',
              value: pendingRead ? '$pending' : '—',
              color: countColor(pending, AppColors.warning),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            MetricTile(
              icon: Icons.lock_clock_rounded,
              label: 'دائمة',
              value: permanentRead ? '$permanent' : '—',
              color: countColor(permanent, AppColors.error),
            ),
            const SizedBox(width: 8),
            MetricTile(
              icon: Icons.priority_high_rounded,
              label: 'حرجة',
              value: critical,
              color: critical != '0' && critical != '—' && critical != '…'
                  ? AppColors.error
                  : palette.textMuted,
            ),
            const SizedBox(width: 8),
            MetricTile(
              icon: Icons.radar_rounded,
              label: 'التغطية',
              value: '$scanned/$total',
              color: palette.onPrimary,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'التغطية = الأنظمة المقروءة فعلاً من إجمالي $total نظاماً '
          '($coverage%). «—» تعني أن القيمة لم تُقرأ في هذا الفحص'
          '${codes.isNotEmpty && analysis == null && !c.dtcAnalysisLoading ? '، وعدد الحرجة يتطلب تحليل الأكواد عبر الخادم' : ''}.',
          style: TextStyle(
              fontSize: AppFontSize.micro,
              color: palette.textMuted,
              height: 1.4),
        ),
      ],
    );
  }
}

// ============================================================
// مصباح العطل والجاهزية
// ============================================================

class _MilReadinessCard extends StatelessWidget {
  const _MilReadinessCard({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final r = result;
    final milColor = r.milOn == null
        ? palette.textMuted
        : r.milOn!
            ? palette.error
            : palette.onPrimary;
    final milLabel = r.milOn == null
        ? 'مصباح العطل: غير مقروء'
        : r.milOn!
            ? 'مصباح العطل: مضاء'
            : 'مصباح العطل: مطفأ';

    return DiagCard(
      title: 'مصباح العطل (MIL) والجاهزية',
      subtitle: 'كما أبلغت به وحدة المحرك عبر PID 01.',
      icon: Icons.warning_amber_rounded,
      iconColor: r.milOn == true ? AppColors.error : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: DiagTag(
              label: milLabel,
              color: milColor,
              icon: Icons.lightbulb_outline_rounded,
            ),
          ),
          const SizedBox(height: 8),
          DiagInfoRow(
            label: 'عدد الأكواد حسب ECU',
            value: r.milDtcCount == null ? 'غير مقروء' : '${r.milDtcCount}',
          ),
          if (!r.readinessReported)
            DiagInfoRow(
              label: 'جاهزية المراقبات',
              value: 'غير مقروءة',
              valueColor: palette.textMuted,
              note: r.legacyFirmware
                  ? 'فيرموير v1 لا يقرأ بايتات الجاهزية.'
                  : 'لم تصل بايتات الجاهزية من ECU — هذا لا يعني اكتمالها.',
            )
          else if (r.readinessIncomplete.isEmpty && r.readinessComplete.isEmpty)
            const DiagInfoRow(
              label: 'جاهزية المراقبات',
              value: 'لم تُبلغ ECU عن مراقبات مدعومة',
            )
          else ...[
            _ReadinessGroup(
              title: 'غير مكتملة (${r.readinessIncomplete.length})',
              names: r.readinessIncomplete,
              color: AppColors.warning,
              icon: Icons.pending_outlined,
              emptyText: 'لا مراقبات غير مكتملة.',
            ),
            const SizedBox(height: 8),
            _ReadinessGroup(
              title: 'مكتملة (${r.readinessComplete.length})',
              names: r.readinessComplete,
              color: palette.onPrimary,
              icon: Icons.done_rounded,
              emptyText: 'لا مراقبات مكتملة بعد.',
            ),
          ],
        ],
      ),
    );
  }
}

class _ReadinessGroup extends StatelessWidget {
  const _ReadinessGroup({
    required this.title,
    required this.names,
    required this.color,
    required this.icon,
    required this.emptyText,
  });

  final String title;
  final List<String> names;
  final Color color;
  final IconData icon;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: AppFontSize.caption,
            fontWeight: FontWeight.w700,
            color: palette.text,
          ),
        ),
        const SizedBox(height: 5),
        if (names.isEmpty)
          Text(emptyText,
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted))
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final name in names)
                DiagTag(label: name, color: color, icon: icon),
            ],
          ),
      ],
    );
  }
}

// ============================================================
// الأعطال مجمّعة حسب النظام
// ============================================================

class _FaultsBySystemCard extends StatelessWidget {
  const _FaultsBySystemCard({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final r = result;
    final groups = <VehicleSystemId, Map<String, List<ScannedDtc>>>{};
    for (final dtc in r.dtcs) {
      groups
          .putIfAbsent(DiagnosticScanService.systemForCode(dtc.code),
              () => <String, List<ScannedDtc>>{})
          .putIfAbsent(dtc.code, () => <ScannedDtc>[])
          .add(dtc);
    }
    final total = r.allCodes.length;

    String emptyText() {
      if (r.completeness == ScanCompleteness.failed ||
          !_stepRead(r, 'dtc_stored')) {
        return 'تعذرت قراءة الأكواد في هذا الفحص — لا يمكن الحكم على وجود '
            'أعطال.';
      }
      if (r.legacyFirmware) {
        return 'لم يُبلغ الجهاز عن أكواد مخزّنة في ذاكرته. فيرموير v1 لا يقرأ '
            'الأكواد المعلّقة أو الدائمة.';
      }
      return 'لم تُبلغ وحدات التحكم المستجيبة عن أكواد مخزّنة أو معلّقة أو '
          'دائمة. هذا لا يشمل الأنظمة غير المدعومة أو غير المقروءة.';
    }

    return DiagCard(
      title: 'الأعطال حسب النظام',
      subtitle: total == 0
          ? 'لا أكواد مُبلَّغ عنها'
          : '$total كود فريد — اضغط على الكود لعرض تفاصيله',
      icon: Icons.report_gmailerrorred_rounded,
      iconColor: total > 0 ? AppColors.error : null,
      child: groups.isEmpty
          ? Text(
              emptyText(),
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: palette.textMuted,
                  height: 1.45),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final system in VehicleSystemId.values)
                  if (groups[system] != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6, top: 2),
                      child: Row(
                        children: [
                          Icon(VehicleSystemsList.systemIcon(system),
                              size: 16, color: palette.onPrimary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              system.label,
                              style: TextStyle(
                                fontSize: AppFontSize.caption,
                                fontWeight: FontWeight.w800,
                                color: palette.text,
                              ),
                            ),
                          ),
                          Text(
                            '${groups[system]!.length} كود',
                            style: TextStyle(
                                fontSize: AppFontSize.micro,
                                color: palette.textMuted),
                          ),
                        ],
                      ),
                    ),
                    for (final entry in groups[system]!.entries)
                      MotionEntrance(
                        key: ValueKey('dtc-${entry.key}'),
                        child: _ScannedFaultTile(
                          code: entry.key,
                          entries: entry.value,
                          ecus: r.ecus,
                        ),
                      ),
                    const SizedBox(height: 4),
                  ],
              ],
            ),
    );
  }
}

class _ScannedFaultTile extends StatelessWidget {
  const _ScannedFaultTile({
    required this.code,
    required this.entries,
    required this.ecus,
  });

  final String code;
  final List<ScannedDtc> entries;
  final List<DiscoveredEcu> ecus;

  String _ecuLabel(String ecuId) {
    if (ecuId.isEmpty) return 'ECU غير محدد';
    final ecu = ecus
        .where((item) => item.id.toUpperCase() == ecuId.toUpperCase())
        .firstOrNull;
    final name = ecu?.name;
    return name == null || name.isEmpty ? 'ECU $ecuId' : 'ECU $ecuId ($name)';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final analysis = c.dtcAnalysis;
    final mapper = DTCAnalysisResponseMapper(en: FaultStrings.of(context).en);

    Widget footer(FaultObservation item) {
      final fault = analysis?.faultForObservation(item);
      final sources = <String>{
        for (final entry in item.entries)
          if (entry.sourceMode.isNotEmpty) _sourceLabel(entry.sourceMode),
      };
      final pct = fault?.severityPercentage;
      final text = fault != null && !fault.failed
          ? fault.severity?.isNotEmpty == true
              ? 'الخطورة حسب الخدمة: ${fault.severity}'
                  '${pct == null ? '' : ' (${pct.toStringAsFixed(0)}%)'}'
              : 'لم تُرجع الخدمة خطورة لهذا الكود.'
          : fault?.failed == true
              ? 'تعذر تحليل هذا الكود.'
              : null;
      return Text(
        [
          _ecuLabel(item.ecuId),
          ...sources,
          if (text != null) text,
        ].join(' • '),
        style: TextStyle(fontSize: AppFontSize.micro, color: palette.textMuted),
      );
    }

    // الكود نفسه من وحدتين = بطاقتان (لا تُدمج الملاحظات).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in FaultObservation.group(entries, ecus: ecus))
          DiagnosticFaultCard(
            insight: mapper.map(
              item,
              analysis: analysis,
              loading: c.dtcAnalysisLoading,
              unavailable: c.dtcAnalysisError != null,
            ),
            embedded: true,
            showDetails: false,
            margin: const EdgeInsets.only(bottom: 8),
            footer: footer(item),
            onTap: () => _push(
                context, FaultDetailsScreen(code: code, ecuId: item.ecuId)),
          ),
      ],
    );
  }
}

// ============================================================
// إطارات التجميد
// ============================================================

Widget _stepStatusText(
  BuildContext context,
  ComprehensiveScanResult r,
  String id,
  String readButEmpty,
) {
  final palette = Palette.of(context);
  final step = _stepById(r, id);
  final String text;
  if (step == null) {
    text = 'لم تُنفَّذ هذه الخطوة في هذا الفحص.';
  } else if (step.status == ScanStepStatus.ok ||
      step.status == ScanStepStatus.empty) {
    text = readButEmpty;
  } else {
    text = '${step.status.label}'
        '${step.detail.isNotEmpty ? ': ${step.detail}' : ''}';
  }
  return Text(
    text,
    style: TextStyle(
        fontSize: AppFontSize.caption, color: palette.textMuted, height: 1.45),
  );
}

class _FreezeFramesCard extends StatelessWidget {
  const _FreezeFramesCard({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final frames = result.freezeFrames;
    return DiagCard(
      title: 'إطارات التجميد (Mode 02)',
      subtitle: 'القيم التي سجّلتها ECU لحظة تخزين الكود.',
      icon: Icons.camera_roll_rounded,
      child: frames.isEmpty
          ? _stepStatusText(context, result, 'freeze_frame',
              'لم تُخزّن وحدة التحكم إطار تجميد.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final frame in frames) _FreezeFrameTile(frame: frame),
              ],
            ),
    );
  }
}

class _FreezeFrameTile extends StatelessWidget {
  const _FreezeFrameTile({required this.frame});

  final FreezeFrameRecord frame;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'الإطار ${frame.frame}',
                style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w800,
                  color: palette.text,
                ),
              ),
              if (frame.triggerDtc != null && frame.triggerDtc!.isNotEmpty)
                DtcCodeBadge(code: frame.triggerDtc!, compact: true)
              else
                DiagTag(label: 'كود الإطار غير محدد', color: palette.textMuted),
              DiagTag(
                label:
                    frame.ecuId.isEmpty ? 'ECU غير محدد' : 'ECU ${frame.ecuId}',
                color: palette.onPrimary,
                icon: Icons.developer_board_rounded,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (frame.values.isEmpty)
            Text(
              'لا قيم مفكوكة في هذا الإطار.',
              style: TextStyle(
                  fontSize: AppFontSize.micro, color: palette.textMuted),
            )
          else
            Table(
              columnWidths: const {
                0: FlexColumnWidth(3),
                1: FlexColumnWidth(2),
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                for (final value in frame.values)
                  TableRow(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                            color: palette.border.withValues(alpha: 0.6)),
                      ),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Text(
                          value.label.isNotEmpty
                              ? value.label
                              : 'PID ${_hex2(value.pid)}',
                          style: TextStyle(
                              fontSize: AppFontSize.micro, color: palette.text),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Text(
                          '${formatDiagNumber(value.value)} ${value.unit}'
                              .trim(),
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: AppFontSize.caption,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'monospace',
                            color: palette.text,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

// ============================================================
// نتائج Mode 06
// ============================================================

class _Mode06Card extends StatelessWidget {
  const _Mode06Card({required this.result});

  final ComprehensiveScanResult result;

  static int? _int(Object? value) => value is num ? value.toInt() : null;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final tests = result.monitorTests.toList()
      ..sort((a, b) {
        final pa = a['passed'] == true ? 1 : 0;
        final pb = b['passed'] == true ? 1 : 0;
        return pa.compareTo(pb);
      });
    final failed = tests.where((t) => t['passed'] == false).length;

    return DiagCard(
      title: 'نتائج اختبارات المراقبة (Mode 06)',
      subtitle:
          tests.isEmpty ? null : '${tests.length} اختبار • $failed خارج الحدود',
      icon: Icons.analytics_outlined,
      iconColor: failed > 0 ? AppColors.warning : null,
      child: tests.isEmpty
          ? _stepStatusText(context, result, 'mode06',
              'لم تُبلغ وحدة التحكم عن نتائج اختبارات.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final test in tests) _monitorRow(context, palette, test),
                const SizedBox(height: 4),
                Text(
                  'الحدود من السيارة نفسها. القيمة «الخام» رقم لا نعرف وحدته، '
                  'لكن مقارنته بحدوده صحيحة.',
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted),
                ),
              ],
            ),
    );
  }

  Widget _monitorRow(
      BuildContext context, Palette palette, Map<String, dynamic> test) {
    final mid = _int(test['mid']);
    final tid = _int(test['tid']);
    final value = _int(test['value']);
    final min = _int(test['min']);
    final max = _int(test['max']);
    final unitId = _int(test['unitScalingId']);
    final text = value == null || min == null || max == null || unitId == null
        ? null
        : MonitorTestText(unitId: unitId, value: value, min: min, max: max);
    final notCompleted = text?.notCompleted ?? false;
    final passed = test['passed'] == true;
    final known = test['passed'] is bool && !notCompleted;
    final name = mid == null || tid == null
        ? null
        : monitorTestName(mid, tid) ?? 'اختبار خاص بالشركة المصنّعة';
    final color = !known
        ? palette.textMuted
        : passed
            ? palette.onPrimary
            : palette.error;
    final ecu = '${test['ecuId'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(
            color: passed || !known
                ? palette.border
                : palette.error.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  mid == null
                      ? 'مراقب غير معروف'
                      : MonitorTestResult.monitorName(mid),
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              DiagTag(
                label: notCompleted
                    ? 'لم يكتمل'
                    : !known
                        ? 'غير محدد'
                        : passed
                            ? 'ضمن الحدود'
                            : 'خارج الحدود',
                color: color,
                icon: !known
                    ? Icons.remove_rounded
                    : passed
                        ? Icons.done_rounded
                        : Icons.close_rounded,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            text == null
                ? 'القيمة غير متاحة'
                : notCompleted
                    ? 'لم تُكمل السيارة هذا الاختبار بعد آخر مسح للأكواد.'
                    : 'القيمة ${text.valueText} • المسموح ${text.limitsText}'
                        '${text.hasUnit ? '' : ' (خام، وحدة ${_hex2(unitId!)})'}',
            style:
                TextStyle(fontSize: AppFontSize.caption, color: palette.text),
          ),
          const SizedBox(height: 2),
          Text(
            '${name == null ? '' : '$name • '}'
            'TID ${tid == null ? '?' : _hex2(tid)}'
            '${ecu.isEmpty ? '' : ' • ECU $ecu'}',
            style: TextStyle(
                fontSize: AppFontSize.micro, color: palette.textMuted),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// وحدات التحكم المكتشفة
// ============================================================

class _EcusCard extends StatelessWidget {
  const _EcusCard({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final ecus = result.ecus;
    return DiagCard(
      title: 'وحدات التحكم المستجيبة (ECU)',
      subtitle: ecus.isEmpty ? null : '${ecus.length} وحدة استجابت',
      icon: Icons.developer_board_rounded,
      child: ecus.isEmpty
          ? _stepStatusText(context, result, 'ecu_discovery',
              'لم تستجب أي وحدة عبر العناوين القياسية.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final ecu in ecus)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(kRadiusSmall),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DiagInfoRow(
                          label: 'المعرّف',
                          value: ecu.requestId == null
                              ? ecu.id
                              : '${ecu.id}  (طلب ${ecu.requestId})',
                          ltr: true,
                          labelWidth: 96,
                        ),
                        DiagInfoRow(
                          label: 'الاسم',
                          value: ecu.name?.isNotEmpty == true
                              ? ecu.name!
                              : 'لم تُبلغ الوحدة عن اسمها',
                          labelWidth: 96,
                        ),
                        DiagInfoRow(
                          label: 'الدور',
                          value: ecu.role.isNotEmpty
                              ? ecu.role
                              : ObdFrameParser.typicalRole(ecu.id),
                          labelWidth: 96,
                        ),
                        DiagInfoRow(
                          label: 'أوضاع استجابت',
                          value: ecu.respondedModes.isEmpty
                              ? 'لا شيء'
                              : (ecu.respondedModes.toList()..sort())
                                  .join('، '),
                          labelWidth: 96,
                        ),
                        DiagInfoRow(
                          label: 'PIDs مدعومة',
                          value: '${ecu.supportedPidCount}',
                          labelWidth: 96,
                        ),
                        if (ecu.calibrationIds.isNotEmpty)
                          DiagInfoRow(
                            label: 'نسخة البرنامج',
                            value: ecu.calibrationIds.join('\n'),
                            ltr: true,
                            labelWidth: 96,
                          ),
                        if (ecu.cvns.isNotEmpty)
                          DiagInfoRow(
                            label: 'رقم التحقق',
                            value: ecu.cvns.join('\n'),
                            ltr: true,
                            labelWidth: 96,
                          ),
                        if (ecu.udsResult != null)
                          DiagInfoRow(
                            label: 'نتيجة UDS',
                            value: ecu.udsResult!,
                            labelWidth: 96,
                          )
                        else if (result.enhancedAttempted)
                          DiagInfoRow(
                            label: 'نتيجة UDS',
                            value: 'لم تُجرَّب على هذه الوحدة',
                            valueColor: palette.textMuted,
                            labelWidth: 96,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

// ============================================================
// العداد والمسافات
// ============================================================

class _DistancesCard extends StatelessWidget {
  const _DistancesCard({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final r = result;
    String km(num? value) => value == null
        ? 'غير مقروء'
        : '${formatDiagNumber(value, decimals: 1)} كم';
    final unread = palette.textMuted;
    return DiagCard(
      title: 'عداد المسافة والمسافات',
      subtitle: 'المسافة منذ مسح الأكواد ليست قراءة عداد المسافة.',
      icon: Icons.route_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DiagInfoRow(
            label: 'عداد المسافة',
            value: r.odometer == null ? 'لم تُبلغ عنه ECU' : km(r.odometer!.km),
            valueColor: r.odometer == null ? unread : null,
            note: r.odometer == null
                ? 'PID A6 غير مدعوم أو لم يُقرأ في هذا الفحص.'
                : 'المصدر: ${r.odometer!.source.label}',
          ),
          DiagInfoRow(
            label: 'المسافة منذ مسح الأكواد',
            value: km(r.distanceSinceClearKm),
            valueColor: r.distanceSinceClearKm == null ? unread : null,
            note: 'ليست عداد المسافة: هي المسافة المقطوعة منذ آخر مسح '
                'لذاكرة الأعطال (PID 31).',
          ),
          DiagInfoRow(
            label: 'المسافة مع مصباح العطل',
            value: km(r.distanceWithMilKm),
            valueColor: r.distanceWithMilKm == null ? unread : null,
            note: 'PID 21',
          ),
          DiagInfoRow(
            label: 'الوقت منذ مسح الأكواد',
            value: r.minutesSinceClear == null
                ? 'غير مقروء'
                : '${formatDiagNumber(r.minutesSinceClear!)} دقيقة',
            valueColor: r.minutesSinceClear == null ? unread : null,
            note: 'PID 4E',
          ),
          DiagInfoRow(
            label: 'دورات الإحماء منذ المسح',
            value: r.warmUpsSinceClear == null
                ? 'غير مقروء'
                : formatDiagNumber(r.warmUpsSinceClear!),
            valueColor: r.warmUpsSinceClear == null ? unread : null,
            note: 'PID 30',
          ),
          DiagInfoRow(
            label: 'جهد البطارية',
            value: r.adapterVoltage == null
                ? 'غير مقروء'
                : '${r.adapterVoltage!.toStringAsFixed(2)} V',
            valueColor: r.adapterVoltage == null ? unread : null,
            note: 'مقاس بجهاز Freematics نفسه، وليس من وحدة التحكم.',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// سجل خطوات الفحص
// ============================================================

class _StepsLogCard extends StatelessWidget {
  const _StepsLogCard({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final steps = result.steps;
    final failed = steps.where((s) => s.status == ScanStepStatus.failed).length;
    final ok = steps.where((s) => s.status == ScanStepStatus.ok).length;
    return DiagCard(
      title: 'سجل خطوات الفحص',
      subtitle: '${steps.length} خطوة • نجح $ok • فشل $failed',
      icon: Icons.list_alt_rounded,
      child: steps.isEmpty
          ? Text(
              'لا خطوات مسجّلة.',
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: Palette.of(context).textMuted),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final step in steps) _StepTile(step: step)],
            ),
    );
  }
}

class _StepTile extends StatefulWidget {
  const _StepTile({required this.step});

  final ScanStepResult step;

  @override
  State<_StepTile> createState() => _StepTileState();
}

class _StepTileState extends State<_StepTile> {
  bool _showRaw = false;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final step = widget.step;
    final raw = step.raw?.trim() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DiagTag(
                label: step.status.label,
                color: _stepStatusColor(step.status, palette),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  step.label,
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                  ),
                ),
              ),
              if (step.durationMs != null)
                Text(
                  '${step.durationMs} ms',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted),
                ),
            ],
          ),
          if (step.detail.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              step.detail,
              style: TextStyle(
                  fontSize: AppFontSize.micro,
                  color: palette.textMuted,
                  height: 1.4),
            ),
          ],
          if (step.command != null && step.command!.isNotEmpty) ...[
            const SizedBox(height: 4),
            DiagInfoRow(
              label: 'الأمر',
              value: step.command!,
              ltr: true,
              labelWidth: 50,
            ),
          ],
          if (raw.isNotEmpty) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () => setState(() => _showRaw = !_showRaw),
                icon: Icon(
                  _showRaw
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 16,
                ),
                label: Text(
                  _showRaw ? 'إخفاء الرد الخام' : 'عرض الرد الخام',
                  style: const TextStyle(fontSize: AppFontSize.micro),
                ),
              ),
            ),
            if (_showRaw)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: palette.border),
                ),
                child: SelectableText(
                  raw,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: AppFontSize.micro,
                    color: palette.text,
                    height: 1.4,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// الإجراءات: تحليل الأكواد
// ============================================================

class _AnalysisActionCard extends StatelessWidget {
  const _AnalysisActionCard({required this.result});

  final ComprehensiveScanResult result;

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final codes = result.allCodes;
    final analysis = c.dtcAnalysis;
    final loading = c.dtcAnalysisLoading;
    final explained = analysis == null
        ? 0
        : codes.where((code) {
            final fault = analysis.faultForCode(code);
            return fault != null && !fault.failed;
          }).length;
    final enabled = codes.isNotEmpty && !loading && !c.comprehensiveScanning;

    return DiagCard(
      title: 'تحليل الأكواد عبر الخادم',
      subtitle: 'يرسل أكواد هذا الفحص إلى خدمة التحليل لجلب الشرح '
          'والخطورة والتوصيات.',
      icon: Icons.insights_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (codes.isEmpty)
            Text(
              'لا أكواد في هذا الفحص لتحليلها.',
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted),
            )
          else if (loading)
            Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'جارٍ تحليل ${codes.length} كود...',
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.textMuted),
                  ),
                ),
              ],
            )
          else if (c.dtcAnalysisError != null)
            AiLimitGate(
              controller: c.aiUsage,
              use: AiUse.analyses,
              refusal: c.dtcAnalysisRefusal,
              child: Text(
                c.dtcAnalysisError!,
                style: TextStyle(
                    fontSize: AppFontSize.caption,
                    color: palette.warning,
                    height: 1.45),
              ),
            )
          else if (analysis != null)
            Text(
              'شُرح $explained من ${codes.length} كود'
              '${analysis.title.isNotEmpty ? ' — ${analysis.title}' : ''}',
              style:
                  TextStyle(fontSize: AppFontSize.caption, color: palette.text),
            )
          else
            Text(
              'لم يُطلب التحليل بعد لهذه الأكواد.',
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted),
            ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed:
                enabled ? () => c.analyzeDtcCodes(codes, force: true) : null,
            icon: const Icon(Icons.auto_awesome_rounded, size: 19),
            label: Text(analysis == null && c.dtcAnalysisError == null
                ? 'طلب تحليل الأكواد'
                : 'إعادة تحليل الأكواد'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// الإجراءات: حفظ الجلسة على الخادم
// ============================================================

class _SaveSessionCard extends StatelessWidget {
  const _SaveSessionCard({required this.result});

  final ComprehensiveScanResult result;

  /// سبب منع الحفظ — المتحكم يحفظ أحدث جلسة «مكتملة» للمركبة، لذا نتأكد
  /// أنها جلسة هذا الفحص بالذات كي لا تُرفع جلسة أقدم بالخطأ.
  String? _blockReason(AppController c) {
    final vehicle = c.vehicleDetails;
    if (vehicle == null) return 'اختر مركبة مسجّلة أولاً.';
    if (c.vinMismatch) return 'رقم الهيكل المقروء لا يطابق المركبة المختارة.';
    final sessionId = c.lastScanSessionId;
    final session = sessionId == null
        ? null
        : c.healthScans.where((scan) => scan.id == sessionId).firstOrNull;
    if (session == null) {
      return 'لم تُحفظ جلسة هذا الفحص في سجل المركبة بعد.';
    }
    if (session.status == ScanStatus.failed) {
      return 'لا تُحفظ جلسة فاشلة على الخادم.';
    }
    return null;
  }

  Future<void> _save(BuildContext context) async {
    final c = context.controller;
    final ok =
        await c.saveLatestHealthScanToServer(scanId: c.lastScanSessionId);
    if (!context.mounted) return;
    await showResultSheet(
      context,
      title: 'حفظ جلسة الفحص على الخادم',
      success: ok,
      summary: ok
          ? 'تأكد حفظ جلسة الفحص على الخادم ومطابقتها لرقم هيكل المركبة.'
          : (c.healthRemoteError ?? 'تعذر حفظ الجلسة على الخادم.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final reason = _blockReason(c);
    final saving = c.healthRemoteSaving;
    return DiagCard(
      title: 'حفظ الجلسة على الخادم',
      subtitle: 'يرفع جلسة هذا الفحص وقراءاتها إلى سجل المركبة على الخادم '
          'ويتحقق من الحفظ.',
      icon: Icons.cloud_upload_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (c.healthRemoteError != null && !saving) ...[
            Text(
              c.healthRemoteError!,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: palette.error,
                  height: 1.45),
            ),
            const SizedBox(height: 8),
          ],
          if (reason != null) ...[
            Text(
              reason,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: palette.textMuted,
                  height: 1.45),
            ),
            const SizedBox(height: 8),
          ],
          ElevatedButton.icon(
            onPressed: reason == null && !saving ? () => _save(context) : null,
            icon: saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_done_outlined, size: 19),
            label: Text(saving ? 'جارٍ الحفظ...' : 'حفظ الجلسة على الخادم'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// الإجراءات: تقرير PDF (نفس مسار شاشة الأعطال)
// ============================================================

class _ReportCard extends StatelessWidget {
  const _ReportCard();

  Future<void> _export(BuildContext context) async {
    final controller = context.controller;
    var bytes = await controller.generateReportPdf();
    if (!context.mounted) return;
    if (bytes == null && controller.reportAnalysisIncomplete) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('بعض شروحات الأعطال غير متاحة'),
          content: const Text(
              'يمكنك إعادة المحاولة أو إنشاء التقرير بالبيانات المتاحة مع توضيح الشروحات المفقودة.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('إعادة المحاولة لاحقاً')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('المتابعة بالمتاح')),
          ],
        ),
      );
      if (!context.mounted) return;
      if (proceed != true) return;
      bytes = await controller.generateReportPdf(allowIncomplete: true);
      if (!context.mounted) return;
    }
    if (bytes == null) {
      await showResultSheet(
        context,
        title: 'تصدير تقرير PDF',
        success: false,
        summary:
            controller.reportError ?? 'تعذر توليد التقرير — راجع رسالة الخطأ.',
      );
      return;
    }

    final filename = 'DriveScope-report-'
        '${DateTime.now().toIso8601String().split('T').first}.pdf';
    final shared = await Printing.sharePdf(
      bytes: bytes,
      filename: filename,
      subject: 'تقرير تشخيص المركبة',
    );
    if (!context.mounted) return;
    await showResultSheet(
      context,
      title: 'تصدير تقرير PDF',
      success: shared,
      summary: shared
          ? 'تولّد التقرير ووصلت نافذة المشاركة — اختر تطبيقاً لحفظه '
              'أو إرساله.'
          : 'أُغلق نموذج المشاركة دون حفظ — أعد المحاولة.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final enabled = c.hasReadDtc &&
        c.vehicleDetails != null &&
        !c.busy &&
        !c.reportGenerating &&
        !c.comprehensiveScanning;
    return DiagCard(
      title: 'تقرير تشخيص PDF',
      subtitle: 'يجمع معلومات المركبة وVIN، وقت الفحص، الأكواد، إطار التجميد، '
          'MIL والجاهزية، والبيانات المقروءة وشرح الأعطال.',
      icon: Icons.picture_as_pdf_rounded,
      child: ElevatedButton.icon(
        onPressed: enabled ? () => _export(context) : null,
        icon: c.reportGenerating
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.ios_share_rounded, size: 19),
        label:
            Text(c.hasReadDtc ? 'تصدير التقرير ومشاركته' : 'أجرِ فحصاً أولاً'),
      ),
    );
  }
}

// ============================================================
// الإجراءات: مسح الأكواد (تأكيد على خطوتين)
// ============================================================

class _ClearCodesCard extends StatelessWidget {
  const _ClearCodesCard();

  static const List<String> _consequences = <String>[
    'يمسح ذاكرة الأعطال في وحدات التحكم: الأكواد المخزّنة والمعلّقة '
        'وبيانات إطار التجميد.',
    'يعيد ضبط مراقبات الجاهزية (Readiness) إلى «غير مكتملة»، وقد تحتاج '
        'المركبة عدة دورات قيادة قبل اكتمالها من جديد.',
    'لا يصلح أي عطل: إن بقي السبب ستعود الأكواد ويضيء مصباح العطل مجدداً.',
    'الأكواد الدائمة (Mode 0A) لا تُمسح بهذا الأمر؛ تزول فقط بعد أن تتحقق '
        'وحدة التحكم من زوال العطل.',
    'سجل الأعطال في التطبيق يبقى محفوظاً ويُسجَّل حدث المسح فيه.',
    'يُمنع المسح أثناء حركة المركبة — أوقف المركبة تماماً قبل المتابعة.',
  ];

  Future<bool> _confirmStepOne(BuildContext context) async {
    final palette = Palette.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('مسح أكواد الأعطال؟'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in _consequences)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Icon(Icons.circle,
                            size: 6, color: palette.textMuted),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(line,
                            style: const TextStyle(
                                fontSize: AppFontSize.bodySmall, height: 1.5)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('متابعة'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<bool> _confirmStepTwo(BuildContext context, String vehicleName) async {
    var acknowledged = false;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('تأكيد نهائي'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'سيُرسَل أمر المسح (DTCCLR) الآن إلى $vehicleName. لا يمكن '
                'استعادة ذاكرة الأعطال وإطار التجميد بعد المسح.',
                style: const TextStyle(
                    fontSize: AppFontSize.bodySmall, height: 1.5),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: acknowledged,
                onChanged: (value) =>
                    setDialogState(() => acknowledged = value ?? false),
                title: const Text(
                  'أفهم أن المسح لا يصلح العطل وأن مراقبات الجاهزية ستُعاد.',
                  style: TextStyle(fontSize: AppFontSize.bodySmall),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: acknowledged
                  ? () => Navigator.of(dialogContext).pop(true)
                  : null,
              child: Text(
                'امسح الأكواد الآن',
                style: TextStyle(
                    color: acknowledged ? Palette.of(context).error : null),
              ),
            ),
          ],
        ),
      ),
    );
    return result == true;
  }

  Future<void> _clear(BuildContext context) async {
    final c = context.controller;
    final vehicleName = c.vehicleDetails?.name.isNotEmpty == true
        ? c.vehicleDetails!.name
        : 'المركبة المختارة';
    if (!await _confirmStepOne(context)) return;
    if (!context.mounted) return;
    if (!await _confirmStepTwo(context, vehicleName)) return;
    if (!context.mounted) return;

    final outcome = await c.clearFaultCodes();
    if (!context.mounted) return;
    final codes = c.dtcCodes.join('، ');
    await showResultSheet(
      context,
      title: 'مسح أكواد الأعطال',
      success: outcome == DtcClearOutcome.cleared,
      summary: switch (outcome) {
        DtcClearOutcome.cleared when codes.isEmpty =>
          'تم المسح. أعاد التطبيق القراءة ولم يجد أكواداً. المسح لا يعني '
              'الإصلاح: قد يعود الكود بعد القيادة إن بقي العطل.',
        DtcClearOutcome.cleared =>
          'تم المسح. بقيت أكواد دائمة: $codes. لا يحذفها أي جهاز، والسيارة '
              'تزيلها بنفسها بعد أن تتأكد من زوال العطل.',
        DtcClearOutcome.stillPresent =>
          'ما زالت هذه الأكواد موجودة بعد المسح: $codes. إما أن السيارة رفضت '
              'المسح أو أن العطل عاد فوراً. أطفئ المحرك واترك المفتاح على وضع '
              'التشغيل ثم أعد المحاولة، فإن بقيت فالعطل يحتاج إصلاحاً.',
        DtcClearOutcome.unverified =>
          'أُرسل أمر المسح، وتعذر التأكد من نتيجته. الأكواد المعروضة من آخر '
              'قراءة قبل المسح. أعد فحص الأكواد لمعرفة النتيجة.',
        null => c.error ?? 'فشل مسح الأكواد — لم تُمسح ذاكرة الأعطال.',
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.controller;
    final palette = Palette.of(context);
    final speed = c.liveSpeed;
    final moving = speed != null && speed > 0;
    final String? reason = !c.connected
        ? 'اتصل بجهاز التشخيص أولاً.'
        : !c.canDiagnose
            ? 'اختر مركبة مسجّلة مطابقة قبل المسح كي يُسجَّل الحدث في سجلها.'
            : c.clearingCodes
                ? 'جارٍ المسح ثم قراءة الأكواد من جديد للتأكد…'
                : moving
                    ? 'المركبة تتحرك (${formatDiagNumber(speed)} km/h) — المسح ممنوع.'
                    : c.comprehensiveScanning || c.busy
                        ? 'عملية أخرى جارية على الجهاز.'
                        : null;

    return DiagCard(
      title: 'مسح أكواد الأعطال',
      subtitle: 'يمسح ذاكرة الأعطال ومراقبات الجاهزية بعد تأكيد على خطوتين. '
          'لا يصلح أي عطل.',
      icon: Icons.delete_forever_rounded,
      iconColor: AppColors.error,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (reason != null) ...[
            Text(
              reason,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: palette.textMuted,
                  height: 1.45),
            ),
            const SizedBox(height: 8),
          ],
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.error,
              foregroundColor: palette.onError,
            ),
            onPressed: reason == null ? () => _clear(context) : null,
            icon: const Icon(Icons.delete_sweep_rounded, size: 20),
            label: const Text('مسح الأكواد'),
          ),
        ],
      ),
    );
  }
}
