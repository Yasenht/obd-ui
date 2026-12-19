import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../controllers/app_controller.dart';
import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/backend_analysis.dart';
import '../models/diagnostic_scan.dart';
import '../models/odometer.dart';
import '../models/vehicle_health.dart';
import '../services/multi_session_aggregator.dart';
import '../services/report_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import 'diagnostic_common.dart';
import 'fault_details_screen.dart';
import 'report_preview.dart';
import 'vehicle_assistant_screen.dart';

/// التحليل الذكي لجلسات فحص متعددة (§8، §16.4، §16.5).
///
/// - التحليل يجري على الخادم فقط (نموذج الذكاء الاصطناعي خلفه)؛ هذه الشاشة
///   لا تستدعي أي نموذج مباشرة — تجمع الجلسات المسجّلة وتعرض ما أعاده الخادم.
/// - لا تُعرض أي قيمة لم تُسجَّل أو لم يُرسلها الخادم: الأقسام الغائبة
///   والفارغة تُذكر صراحة، و«المحتمل» يُميَّز بصرياً عن «المرجّح/المؤكد»،
///   والعلاقة بين الأعطال لا تُعرض كسببية ما لم يؤكدها الخادم.
class AiAnalysisScreen extends StatefulWidget {
  const AiAnalysisScreen({
    super.key,
    this.initialSelection = const <String>[],
    this.showResultsFirst = false,
  });

  /// معرّفات جلسات تُختار مسبقاً (ما لا يوجد منها في السجل يُتجاهل).
  final List<String> initialSelection;

  /// فتح تبويب النتيجة أولاً (مثلاً من مركز التقارير).
  final bool showResultsFirst;

  @override
  State<AiAnalysisScreen> createState() => _AiAnalysisScreenState();
}

// ============================================================
// تصنيفات مساعدة (مشتقة من البيانات المسجلة فقط)
// ============================================================

/// خطورة عطل كما أعلنها تحليل الخادم المحفوظ مع الجلسة.
enum _Severity { critical, high, medium, low, unknown }

extension on _Severity {
  String get label {
    switch (this) {
      case _Severity.critical:
        return 'حرجة';
      case _Severity.high:
        return 'مرتفعة';
      case _Severity.medium:
        return 'متوسطة';
      case _Severity.low:
        return 'منخفضة';
      case _Severity.unknown:
        return 'غير معروفة';
    }
  }

  Color color(Palette palette) {
    switch (this) {
      case _Severity.critical:
        return AppColors.error;
      case _Severity.high:
        return Color.lerp(AppColors.warning, AppColors.error, 0.55)!;
      case _Severity.medium:
        return AppColors.warning;
      case _Severity.low:
        return palette.onPrimary;
      case _Severity.unknown:
        return palette.textMuted;
    }
  }
}

_Severity _severityOf(Object? raw) {
  final text = '${raw ?? ''}'.trim().toLowerCase();
  if (text.isEmpty) return _Severity.unknown;
  if (text.contains('critical') || text.contains('حرج')) {
    return _Severity.critical;
  }
  if (text.contains('high') || text.contains('مرتفع') || text.contains('عال')) {
    return _Severity.high;
  }
  if (text.contains('medium') ||
      text.contains('moderate') ||
      text.contains('متوسط')) {
    return _Severity.medium;
  }
  if (text.contains('low') ||
      text.contains('minor') ||
      text.contains('منخفض') ||
      text.contains('بسيط')) {
    return _Severity.low;
  }
  return _Severity.unknown;
}

List<String> _normCodes(Iterable<String> codes) {
  final seen = <String>{};
  return <String>[
    for (final code in codes)
      if (code.trim().isNotEmpty && seen.add(code.trim().toUpperCase()))
        code.trim().toUpperCase(),
  ];
}

/// كل أكواد الجلسة (مخزّنة + معلّقة + دائمة).
List<String> _sessionCodes(DiagnosticScanSession s) =>
    _normCodes(<String>[...s.dtcCodes, ...s.pendingCodes, ...s.permanentCodes]);

/// أعطال تحليل الخادم المحفوظة مع الجلسة: كود → خريطة العطل.
Map<String, Map<String, dynamic>> _analysisFaults(DiagnosticScanSession s) {
  final faults = s.dtcAnalysis?['faults'];
  final result = <String, Map<String, dynamic>>{};
  if (faults is! List) return result;
  for (final fault in faults) {
    if (fault is! Map || fault['code'] == null) continue;
    if (fault['success'] == false) continue;
    result.putIfAbsent('${fault['code']}'.trim().toUpperCase(),
        () => Map<String, dynamic>.from(fault));
  }
  return result;
}

/// خطورة كل كود في الجلسة (الكود بلا تحليل = غير معروفة).
Set<_Severity> _sessionSeverities(DiagnosticScanSession s) {
  final faults = _analysisFaults(s);
  return <_Severity>{
    for (final code in _sessionCodes(s)) _severityOf(faults[code]?['severity']),
  };
}

const List<String> _familyLetters = <String>['P', 'C', 'B', 'U'];

String _familyLabel(String letter) {
  switch (letter) {
    case 'P':
      return 'نظام الدفع (P)';
    case 'C':
      return 'الشاسيه (C)';
    case 'B':
      return 'الهيكل والمقصورة (B)';
    case 'U':
      return 'شبكة الاتصال (U)';
  }
  return letter;
}

/// مفاتيح الأنظمة التي ظهرت فيها مشكلة في الجلسة: عائلة الكود (P/C/B/U)
/// وأنظمة الفحص الشامل التي حملت أكواداً أو احتاجت فحصاً.
Set<String> _sessionSystemKeys(DiagnosticScanSession s) {
  final keys = <String>{};
  for (final code in _sessionCodes(s)) {
    final letter = code.substring(0, 1);
    if (_familyLetters.contains(letter)) keys.add('family:$letter');
  }
  for (final status in _sessionSystems(s)) {
    if (status.codes.isNotEmpty ||
        status.state == SystemScanState.faultDetected ||
        status.state == SystemScanState.inspectionRequired) {
      keys.add('system:${status.system.name}');
    }
  }
  return keys;
}

List<SystemScanStatus> _sessionSystems(DiagnosticScanSession s) {
  final raw = s.details?['systems'];
  if (raw is! List) return const <SystemScanStatus>[];
  return <SystemScanStatus>[
    for (final item in raw)
      if (SystemScanStatus.fromJson(item) case final SystemScanStatus status)
        status,
  ];
}

String _systemKeyLabel(String key) {
  if (key.startsWith('family:')) return _familyLabel(key.substring(7));
  final name = key.startsWith('system:') ? key.substring(7) : key;
  return VehicleSystemId.values
          .where((item) => item.name == name)
          .firstOrNull
          ?.label ??
      name;
}

/// هل قُرئت الأكواد المخزّنة (Mode 03) في هذه الجلسة؟
bool _storedRead(DiagnosticScanSession s) =>
    s.status != ScanStatus.failed && s.mode != ScanMode.liveSnapshot;

/// هل قُرئت خطوة الفحص الشامل [stepId] فعلاً (ok/empty)؟ null إن لم تُسجَّل.
bool? _stepRead(DiagnosticScanSession s, String stepId) {
  final steps = s.details?['steps'];
  if (steps is! List) return null;
  for (final step in steps) {
    if (step is Map && step['id'] == stepId) {
      final status = step['status'];
      return status == ScanStepStatus.ok.name ||
          status == ScanStepStatus.empty.name;
    }
  }
  return null;
}

/// هل قُرئت الأكواد المعلّقة (Mode 07)/الدائمة (Mode 0A)؟ من وجود أكواد
/// فعلية، أو من خطوات الفحص الشامل المسجّلة، أو من فحص شامل أعلن صراحة أن
/// الفيرموير حديث. غير ذلك «غير مقروء» — لا يُعرض صفر لم يُقرأ.
bool _modeRead(DiagnosticScanSession s, List<String> codes, String stepId) {
  if (codes.isNotEmpty) return true;
  if (s.status == ScanStatus.failed || s.mode != ScanMode.comprehensive) {
    return false;
  }
  return _stepRead(s, stepId) ?? (s.details?['legacyFirmware'] == false);
}

bool _pendingRead(DiagnosticScanSession s) =>
    _modeRead(s, s.pendingCodes, 'dtc_pending');

bool _permanentRead(DiagnosticScanSession s) =>
    _modeRead(s, s.permanentCodes, 'dtc_permanent');

String _countText(bool read, int count) => read ? '$count' : 'غير مقروء';

class _Odo {
  const _Odo(this.km, this.source);
  final double? km;
  final String? source;
}

_Odo _odometerOf(DiagnosticScanSession s) {
  final km = s.odometerKm;
  if (km != null && km.isFinite && km >= 0) return _Odo(km, s.odometerSource);
  final raw = s.details?['odometer'];
  if (raw is Map && raw['km'] is num && (raw['km'] as num) >= 0) {
    return _Odo((raw['km'] as num).toDouble(), raw['source']?.toString());
  }
  return const _Odo(null, null);
}

String _odometerSourceLabel(String? source) {
  if (source == null || source.trim().isEmpty) return 'مصدر غير مسجّل';
  return OdometerSource.values
          .where((item) => item.name == source)
          .firstOrNull
          ?.label ??
      source;
}

String _odometerText(DiagnosticScanSession s) {
  final odo = _odometerOf(s);
  if (odo.km == null) return 'غير معروف';
  return '${odo.km!.toStringAsFixed(0)} km (${_odometerSourceLabel(odo.source)})';
}

String _dtcStateLabel(String raw) =>
    DtcState.values.where((item) => item.name == raw).firstOrNull?.label ?? raw;

String _percent(double? unit) =>
    unit == null ? 'غير محددة' : '${(unit * 100).round()}%';

final DateFormat _shortDateFormat = DateFormat('d MMM yyyy', 'ar');

String _shortDate(DateTime time) => _shortDateFormat.format(time.toLocal());

String _isoShort(Object? raw) {
  final parsed = raw is String ? DateTime.tryParse(raw) : null;
  return parsed == null ? '—' : _shortDate(parsed);
}

/// تاريخ ثابت للتقارير (لا يعتمد على بيانات لغة المنصة).
String _pdfDate(DateTime time) {
  final t = time.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

const Map<String, String> _sectionLabels = <String, String>{
  'summary': 'الملخص',
  'relatedFaults': 'الأعطال المترابطة',
  'rootCauses': 'الأسباب الجذرية',
  'recurringFaults': 'الأعطال المتكررة',
  'sensorDegradation': 'تدهور الحساسات',
  'repairPriorities': 'أولويات الإصلاح',
  'recommendedTests': 'الفحوص الموصى بها',
  'futureRisks': 'المخاطر المستقبلية',
  'limitations': 'القيود',
};

const String _appSafetyNote =
    'هذا التحليل أنشأه الخادم آلياً من بياناتك المسجّلة وقد يكون ناقصاً أو '
    'غير دقيق. ليس ضماناً لسلامة المركبة ولا بديلاً عن فحص فني مؤهل؛ تحقّق من '
    'أي سبب أو أولوية قبل تنفيذ إصلاح.';

// ============================================================
// الحالة
// ============================================================

class _PreviewState {
  const _PreviewState({required this.key, this.payload, this.error});
  final String key;
  final Map<String, dynamic>? payload;
  final String? error;
}

class _AiAnalysisScreenState extends State<AiAnalysisScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final Set<String> _selected = <String>{...widget.initialSelection};
  _SessionFilters _filters = const _SessionFilters();

  /// صفحة الجلسات المعروضة (من 0)، الأحدث أولاً.
  int _page = 0;
  bool _showCompare = false;
  _PreviewState? _preview;
  bool _initialized = false;
  bool _selectionPruned = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.showResultsFirst ? 1 : 0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final controller = context.controller;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!controller.healthLoaded && !controller.healthLoading) {
        unawaited(controller.loadHealthData());
      }
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  String? _vehicleKey(AppController controller) {
    final id = controller.vehicleDetails?.id.trim() ?? '';
    return id.isEmpty ? null : 'vehicle:$id';
  }

  List<DiagnosticScanSession> _sessions(AppController controller) {
    final key = _vehicleKey(controller);
    if (key == null) return const <DiagnosticScanSession>[];
    return controller.healthScans
        .where((scan) => scan.vehicleId.trim() == key)
        .toList(growable: false);
  }

  /// الاختيار الحالي مرتباً زمنياً (الأقدم أولاً) ومقصوراً على الجلسات الموجودة.
  List<DiagnosticScanSession> _selectedSessions(
      List<DiagnosticScanSession> all) {
    return all.where((s) => _selected.contains(s.id)).toList()
      ..sort((a, b) {
        final byTime = a.startedAt.compareTo(b.startedAt);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
  }

  String _selectionKey(List<DiagnosticScanSession> selected) =>
      (selected.map((s) => s.id).toList()..sort()).join(',');

  void _toggle(DiagnosticScanSession s) {
    setState(() {
      if (_selected.remove(s.id)) return;
      if (_selected.length >= kMultiSessionMaxSessions) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(SnackBar(
          content:
              Text('الحد الأقصى $kMultiSessionMaxSessions جلسة في تحليل واحد.'),
        ));
        return;
      }
      _selected.add(s.id);
    });
  }

  void _setFilters(_SessionFilters value) => setState(() {
        _filters = value;
        _page = 0;
      });

  Future<void> _openFilters(List<DiagnosticScanSession> sessions) {
    AppHaptics.selection(context);
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      builder: (_) => _FilterSheet(
        initial: _filters,
        sessions: sessions,
        onChanged: _setFilters,
      ),
    );
  }

  void _runPreview(
      AppController controller, List<DiagnosticScanSession> selected) {
    final key = _selectionKey(selected);
    try {
      final payload = controller
          .previewMultiSessionPayload(selected.map((s) => s.id).toList());
      setState(() => _preview = _PreviewState(key: key, payload: payload));
    } on ArgumentError catch (error) {
      setState(
          () => _preview = _PreviewState(key: key, error: '${error.message}'));
    } catch (error) {
      setState(() => _preview =
          _PreviewState(key: key, error: 'تعذر تجهيز المعاينة: $error'));
    }
  }

  Future<void> _submit(
      AppController controller, List<DiagnosticScanSession> selected) async {
    _tabs.animateTo(1);
    await controller
        .submitMultiSessionAnalysis(selected.map((s) => s.id).toList());
  }

  Future<void> _openDetails(DiagnosticScanSession session) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _SessionDetailsSheet(sessionId: session.id),
    );
  }

  Future<void> _analysisReport(
      AppController controller, MultiSessionAnalysisResult result) async {
    final options =
        await showReportOptionsSheet(context, ReportType.aiAnalysis);
    if (options == null || !mounted) return;
    final sessions = _sessions(controller)
        .where((s) => result.sessionIds.contains(s.id))
        .toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    await openPdfPreview(
      context,
      title: ReportType.aiAnalysis.label,
      fileName: defaultReportFileName('ai-analysis'),
      build: () => controller.generateSectionReport(
        options: options,
        sections:
            buildAiAnalysisReportSections(result, options, sessions: sessions),
        referenceTime: result.generatedAt?.toLocal(),
      ),
    );
  }

  Future<void> _comparisonReport(
      AppController controller, List<DiagnosticScanSession> selected) async {
    final options =
        await showReportOptionsSheet(context, ReportType.multiSession);
    if (options == null || !mounted) return;
    final last = selected.last;
    await openPdfPreview(
      context,
      title: ReportType.multiSession.label,
      fileName: defaultReportFileName('sessions-comparison'),
      build: () => controller.generateSectionReport(
        options: options,
        sections: buildMultiSessionComparisonSections(
            selected, controller.healthDtcRecords, options),
        referenceTime: (last.completedAt ?? last.startedAt).toLocal(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final sessions = _sessions(controller);

    // إسقاط اختيار مسبق لجلسات غير موجودة (مرة بعد تحميل السجل).
    if (!_selectionPruned &&
        controller.healthLoaded &&
        !controller.healthLoading) {
      _selectionPruned = true;
      final ids = sessions.map((s) => s.id).toSet();
      _selected.removeWhere((id) => !ids.contains(id));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('التحليل الذكي للجلسات'),
        actions: [
          IconButton(
            tooltip: 'تحديث سجل الجلسات',
            onPressed: controller.healthLoading
                ? null
                : () => unawaited(controller.loadHealthData()),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
        bottom: controller.hasRegisteredVehicle
            ? TabBar(
                controller: _tabs,
                tabs: [
                  Tab(text: 'الجلسات (${_selected.length})'),
                  const Tab(text: 'النتيجة'),
                  const Tab(text: 'السابقة'),
                ],
              )
            : null,
      ),
      body: !controller.hasRegisteredVehicle
          ? ListView(
              padding: kScreenPadding,
              children: const [
                Card(
                  child: EmptyState(
                    icon: Icons.directions_car_outlined,
                    title: 'لا توجد مركبة مسجّلة مختارة',
                    message: 'اختر مركبة مسجّلة (اسم + رقم هيكل VIN) لعرض '
                        'جلسات الفحص المحفوظة وتحليلها على الخادم.',
                  ),
                ),
              ],
            )
          : TabBarView(
              controller: _tabs,
              children: [
                _buildSelectionTab(controller, sessions),
                _buildResultTab(controller),
                _buildHistoryTab(controller),
              ],
            ),
    );
  }

  // ============================================================
  // تبويب اختيار الجلسات
  // ============================================================

  Widget _buildSelectionTab(
      AppController controller, List<DiagnosticScanSession> sessions) {
    final filtered = sessions.where(_filters.matches).toList(growable: false);
    final pages = (filtered.length / _sessionsPerPage).ceil();
    // حذف جلسة أو تبديل المركبة قد يقصّر القائمة تحت الصفحة الحالية.
    final page = _page.clamp(0, pages > 0 ? pages - 1 : 0);
    final shown = filtered
        .skip(page * _sessionsPerPage)
        .take(_sessionsPerPage)
        .toList(growable: false);
    final selected = _selectedSessions(sessions);
    final selectionKey = _selectionKey(selected);
    final preview = _preview?.key == selectionKey ? _preview : null;
    final enoughSelected = selected.length >= kMultiSessionMinSessions;

    return ListView(
      padding: kScreenPadding,
      children: [
        const SizedBox(height: 4),
        if (controller.healthLoading) ...[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 8),
        ],
        if (controller.healthError != null) ...[
          ErrorBanner(
            message: controller.healthError!,
            onRetry: controller.healthLoading
                ? null
                : () => controller.loadHealthData(),
          ),
          const SizedBox(height: 12),
        ],
        SectionHeader(
          title: 'جلسات الفحص المحفوظة',
          subtitle: _filters.count == 0
              ? '${sessions.length} جلسة'
              : '${filtered.length} من ${sessions.length} جلسة حسب الفلاتر',
          icon: Icons.history_rounded,
          action: _FilterButton(
            count: _filters.count,
            onPressed: sessions.isEmpty
                ? null
                : () => unawaited(_openFilters(sessions)),
          ),
        ),
        const SizedBox(height: 10),
        _SelectionBar(
          selectedCount: selected.length,
          onClear: selected.isEmpty
              ? null
              : () => setState(() {
                    _selected.clear();
                  }),
        ),
        const SizedBox(height: 10),
        if (sessions.isEmpty && controller.healthLoading)
          // أول تحميل: هياكل بطاقات الجلسات بدل مساحة فارغة.
          const SkeletonList(
              count: 3, itemHeight: 84, label: 'جارٍ تحميل جلسات الفحص')
        else if (sessions.isEmpty && !controller.healthLoading)
          const Card(
            child: EmptyState(
              icon: Icons.fact_check_outlined,
              title: 'لا توجد جلسات فحص محفوظة',
              message: 'نفّذ فحوصاً للمركبة أولاً؛ تُحفظ كل جلسة على الجهاز '
                  'ويمكن تحليل جلستين أو أكثر معاً.',
              compact: true,
            ),
          )
        else if (filtered.isEmpty && sessions.isNotEmpty)
          Card(
            child: EmptyState(
              icon: Icons.filter_alt_off_rounded,
              title: 'لا جلسات تطابق الفلاتر',
              message: 'غيّر التاريخ أو النظام أو الخطورة من زر الفلاتر.',
              compact: true,
              action: TextButton(
                onPressed: () => _setFilters(const _SessionFilters()),
                child: const Text('مسح الفلاتر'),
              ),
            ),
          )
        else ...[
          for (var i = 0; i < shown.length; i++)
            MotionEntrance(
              index: i,
              child: _SessionTile(
                session: shown[i],
                selected: _selected.contains(shown[i].id),
                onToggle: () => _toggle(shown[i]),
                onDetails: () => unawaited(_openDetails(shown[i])),
              ),
            ),
          if (pages > 1)
            _Pager(
              page: page,
              pages: pages,
              onPage: (value) => setState(() => _page = value),
            ),
        ],
        const SizedBox(height: 12),
        if (selected.isNotEmpty) ...[
          SectionHeader(
            title: 'مقارنة الجلسات المختارة',
            subtitle: 'ترتيب زمني من الأقدم إلى الأحدث',
            icon: Icons.compare_arrows_rounded,
            action: TextButton(
              onPressed: () => setState(() => _showCompare = !_showCompare),
              child: Text(_showCompare ? 'إخفاء' : 'عرض'),
            ),
          ),
          const SizedBox(height: 8),
          if (_showCompare) _CompareTable(sessions: selected),
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: enoughSelected && !controller.reportGenerating
                  ? () => unawaited(_comparisonReport(controller, selected))
                  : null,
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('تقرير مقارنة الجلسات'),
            ),
          ),
          const SizedBox(height: 14),
        ],
        SectionHeader(
          title: 'المعاينة والإرسال',
          subtitle: enoughSelected
              ? 'راجع ما سيُرسل قبل طلب التحليل'
              : 'اختر $kMultiSessionMinSessions جلسات على الأقل',
          icon: Icons.outbox_rounded,
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 46,
          child: ElevatedButton.icon(
            onPressed: selected.isEmpty
                ? null
                : () => _runPreview(controller, selected),
            icon: const Icon(Icons.visibility_rounded, size: 19),
            label: const Text('معاينة ما سيُرسل'),
          ),
        ),
        const SizedBox(height: 10),
        if (preview != null)
          _PreviewCard(
            preview: preview,
            running: controller.multiAnalysisRunning,
            onSubmit: () => unawaited(_submit(controller, selected)),
          ),
        if (controller.multiAnalysisRunning) ...[
          const SizedBox(height: 8),
          _RunningCard(
            text: controller.multiAnalysisStatusText,
            onCancel: controller.cancelMultiAnalysisPolling,
          ),
        ],
      ],
    );
  }

  // ============================================================
  // تبويب النتيجة
  // ============================================================

  Widget _buildResultTab(AppController controller) {
    final result = controller.multiAnalysisResult;
    final running = controller.multiAnalysisRunning;
    final error = controller.multiAnalysisError;
    final status = controller.multiAnalysisStatusText;
    return ListView(
      padding: kScreenPadding,
      children: [
        const SizedBox(height: 4),
        if (running) ...[
          _RunningCard(
            text: status,
            onCancel: controller.cancelMultiAnalysisPolling,
          ),
          const SizedBox(height: 12),
        ],
        if (!running && controller.multiAnalysisEndpointUnavailable) ...[
          const DiagNotice(
            icon: Icons.cloud_off_rounded,
            title: 'الخدمة غير متاحة على الخادم بعد',
            message: 'خدمة التحليل متعدد الجلسات لم تُنشر على الخادم حتى '
                'الآن. جلساتك محفوظة على الجهاز ويمكن طلب التحليل لاحقاً.',
          ),
          const SizedBox(height: 12),
        ] else if (!running && error != null) ...[
          ErrorBanner(message: error),
          const SizedBox(height: 12),
        ],
        if (!running && status != null) ...[
          DiagNotice(message: status, icon: Icons.info_outline_rounded),
          const SizedBox(height: 12),
        ],
        if (result == null && !running)
          Card(
            child: EmptyState(
              icon: Icons.psychology_alt_outlined,
              title: 'لا توجد نتيجة تحليل بعد',
              message: 'اختر جلستين على الأقل من تبويب «الجلسات»، راجع '
                  'المعاينة ثم أرسلها للتحليل على الخادم.',
              action: TextButton(
                onPressed: () => _tabs.animateTo(0),
                child: const Text('اختيار الجلسات'),
              ),
            ),
          )
        else if (result != null) ...[
          _AnalysisResultView(
            result: result,
            reportEnabled: !controller.reportGenerating &&
                !result.isPending &&
                !result.isFailed,
            onReport: () => unawaited(_analysisReport(controller, result)),
          ),
          // §11: نتيجة تحليل سابقة ← المساعد الذكي (متابعة بأسئلة).
          if (!result.isPending &&
              !result.isFailed &&
              (result.analysisId ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            AskAssistantButton(
              source: 'ai_analysis',
              hint: 'اسأل AI عن هذا التحليل',
              attachments: (c, language) {
                final vehicleId = c.assistantVehicleId;
                if (vehicleId == null) return const <AssistantAttachment?>[];
                return [
                  c
                      .assistantContextBuilder(language)
                      .analysisAttachment(vehicleId, result),
                ];
              },
              promptAr: 'اشرح نتيجة هذا التحليل: ما العلاقة بين الأعطال وما '
                  'الذي يجب فحصه أولاً؟',
              promptEn: 'Explain this analysis: how are the faults related '
                  'and what should be checked first?',
            ),
          ],
        ],
      ],
    );
  }

  // ============================================================
  // تبويب النتائج السابقة
  // ============================================================

  Widget _buildHistoryTab(AppController controller) {
    final history = controller.multiAnalysisHistory;
    final palette = Palette.of(context);
    return ListView(
      padding: kScreenPadding,
      children: [
        const SizedBox(height: 4),
        if (history.isEmpty)
          const Card(
            child: EmptyState(
              icon: Icons.history_toggle_off_rounded,
              title: 'لا توجد تحليلات سابقة',
              message: 'تُحفظ على الجهاز نسخة من كل نتيجة مكتملة يعيدها '
                  'الخادم لهذه المركبة (آخر 10 نتائج).',
            ),
          )
        else ...[
          Text(
            'نسخ محفوظة على الجهاز لنتائج أعادها الخادم سابقاً.',
            style: TextStyle(
                fontSize: AppFontSize.caption, color: palette.textMuted),
          ),
          const SizedBox(height: 10),
          for (final item in history)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(kRadius),
                onTap: () {
                  controller.showCachedMultiAnalysis(item);
                  _tabs.animateTo(1);
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.psychology_rounded, color: palette.onPrimary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.generatedAt == null
                                  ? 'وقت النتيجة غير مُعلن'
                                  : formatRecordTime(
                                      item.generatedAt!.toLocal()),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: AppFontSize.bodySmall,
                                color: palette.text,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                DiagTag(
                                  label: '${item.sessionIds.length} جلسة',
                                  color: palette.onPrimary,
                                ),
                                DiagTag(
                                  label: item.status.label,
                                  color: palette.textMuted,
                                ),
                                if (item.isPartial)
                                  const DiagTag(
                                    label: 'نتيجة جزئية',
                                    color: AppColors.warning,
                                  ),
                              ],
                            ),
                            if (item.summary != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                item.summary!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AppFontSize.caption,
                                  color: palette.textMuted,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          color: palette.textMuted),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

// ============================================================
// عناصر واجهة الاختيار
// ============================================================

/// الجلسات في كل صفحة من القائمة.
const int _sessionsPerPage = 5;

/// فلاتر قائمة الجلسات. القيمة الفارغة = بلا قيد.
@immutable
class _SessionFilters {
  const _SessionFilters({this.range, this.system = '', this.severity = ''});

  final DateTimeRange? range;
  final String system;
  final String severity;

  int get count =>
      (range == null ? 0 : 1) +
      (system.isEmpty ? 0 : 1) +
      (severity.isEmpty ? 0 : 1);

  bool matches(DiagnosticScanSession s) {
    if (range case final range?) {
      final local = s.startedAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      if (day.isBefore(range.start) || day.isAfter(range.end)) return false;
    }
    if (system.isNotEmpty && !_sessionSystemKeys(s).contains(system)) {
      return false;
    }
    return severity.isEmpty ||
        _sessionSeverities(s).any((item) => item.name == severity);
  }
}

/// أيقونة الفلاتر، وعليها عدد المفعّل منها حتى لا تُنسى قائمة مقصوصة.
class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.onPressed});

  final int count;

  /// null = لا جلسات بعد.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return IconButton(
      key: const ValueKey('session-filters'),
      tooltip: count == 0 ? 'فلاتر الجلسات' : 'فلاتر الجلسات، $count مفعّلة',
      onPressed: onPressed,
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        child: Icon(Icons.filter_list_rounded,
            color: onPressed == null
                ? null
                : count > 0
                    ? palette.onPrimary
                    : palette.text),
      ),
    );
  }
}

/// ورقة الفلاتر: كل تغيير يظهر في القائمة فوراً، والزر يذكر عدد النتائج.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.initial,
    required this.sessions,
    required this.onChanged,
  });

  final _SessionFilters initial;
  final List<DiagnosticScanSession> sessions;
  final ValueChanged<_SessionFilters> onChanged;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late _SessionFilters _filters = widget.initial;

  void _set({DateTimeRange? range, String? system, String? severity}) {
    _apply(_SessionFilters(
      range: range ?? _filters.range,
      system: system ?? _filters.system,
      severity: severity ?? _filters.severity,
    ));
  }

  void _apply(_SessionFilters value) {
    AppHaptics.selection(context);
    setState(() => _filters = value);
    widget.onChanged(value);
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    var first = DateTime(now.year - 5);
    for (final s in widget.sessions) {
      final local = s.startedAt.toLocal();
      if (local.isBefore(first)) first = DateTime(local.year);
    }
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _filters.range,
      helpText: 'نطاق تاريخ الجلسات',
      saveText: 'تطبيق',
    );
    if (!mounted || picked == null) return;
    _set(range: picked);
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final range = _filters.range;
    final systemKeys = <String>{
      for (final letter in _familyLetters) 'family:$letter',
      for (final s in widget.sessions) ..._sessionSystemKeys(s),
    };
    final found = widget.sessions.where(_filters.matches).length;

    Widget group(String title, List<Widget> chips) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: AppFontSize.bodySmall,
                      fontWeight: FontWeight.w800,
                      color: palette.text)),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.xs,
                  children: chips),
            ],
          ),
        );
    Widget chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) => onTap(),
        );

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
            child: SectionHeader(
              title: 'فلاتر الجلسات',
              icon: Icons.filter_list_rounded,
              action: _filters.count == 0
                  ? null
                  : TextButton(
                      onPressed: () => _apply(const _SessionFilters()),
                      child: const Text('مسح الفلاتر'),
                    ),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg, AppSpace.lg, AppSpace.lg, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  group('التاريخ', [
                    chip('كل التواريخ', range == null, () {
                      _apply(_SessionFilters(
                          system: _filters.system,
                          severity: _filters.severity));
                    }),
                    chip(
                        range == null
                            ? 'اختيار فترة'
                            : '${_shortDate(range.start)} – '
                                '${_shortDate(range.end)}',
                        range != null,
                        () => unawaited(_pickRange())),
                  ]),
                  group('النظام', [
                    chip('كل الأنظمة', _filters.system.isEmpty,
                        () => _set(system: '')),
                    for (final key in systemKeys)
                      chip(_systemKeyLabel(key), _filters.system == key,
                          () => _set(system: key)),
                  ]),
                  group('الخطورة', [
                    chip('كل الدرجات', _filters.severity.isEmpty,
                        () => _set(severity: '')),
                    for (final severity in _Severity.values)
                      chip(severity.label, _filters.severity == severity.name,
                          () => _set(severity: severity.name)),
                  ]),
                  Text(
                    'الخطورة من تحليل الخادم المحفوظ مع كل جلسة؛ الكود بلا '
                    'تحليل محفوظ يُعدّ «غير معروفة».',
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        height: 1.45,
                        color: palette.textMuted),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: FilledButton(
              key: const ValueKey('session-filters-show'),
              onPressed: () => Navigator.pop(context),
              child:
                  Text(found == 0 ? 'لا جلسات مطابقة' : 'عرض الجلسات ($found)'),
            ),
          ),
        ],
      ),
    );
  }
}

/// «السابق | صفحة 1 من 4 | التالي».
class _Pager extends StatelessWidget {
  const _Pager({required this.page, required this.pages, required this.onPage});

  /// من 0.
  final int page;
  final int pages;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    Widget step(String key, String tooltip, bool forward, int target) =>
        IconButton.outlined(
          key: ValueKey(key),
          tooltip: tooltip,
          onPressed: target < 0 || target >= pages
              ? null
              : () {
                  AppHaptics.selection(context);
                  onPage(target);
                },
          icon: Icon(forward == rtl
              ? Icons.chevron_left_rounded
              : Icons.chevron_right_rounded),
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        step('sessions-previous', 'الصفحة السابقة', false, page - 1),
        const SizedBox(width: AppSpace.lg),
        Semantics(
          liveRegion: true,
          child: Text(
            'صفحة ${page + 1} من $pages',
            style: TextStyle(
                fontSize: AppFontSize.bodySmall,
                fontWeight: FontWeight.w700,
                color: palette.text),
          ),
        ),
        const SizedBox(width: AppSpace.lg),
        step('sessions-next', 'الصفحة التالية', true, page + 1),
      ],
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({required this.selectedCount, this.onClear});

  final int selectedCount;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final enough = selectedCount >= kMultiSessionMinSessions;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: palette.onPrimary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(
            enough ? Icons.check_circle_rounded : Icons.checklist_rounded,
            size: 18,
            color: enough ? palette.onPrimary : palette.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'المختار: $selectedCount جلسة (الحد الأدنى '
              '$kMultiSessionMinSessions، الأقصى $kMultiSessionMaxSessions)',
              style: TextStyle(
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w600,
                color: palette.text,
              ),
            ),
          ),
          if (onClear != null)
            TextButton(onPressed: onClear, child: const Text('إلغاء الكل')),
        ],
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.selected,
    required this.onToggle,
    required this.onDetails,
  });

  final DiagnosticScanSession session;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = session;
    final storedRead = _storedRead(s);
    final severities = _sessionSeverities(s).toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    final statusColor = switch (s.status) {
      ScanStatus.completed => palette.onPrimary,
      ScanStatus.partial => AppColors.warning,
      ScanStatus.failed => AppColors.error,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: selected
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(kRadius),
              side: BorderSide(color: palette.onPrimary, width: 1.4),
            )
          : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                label:
                    selected ? 'إلغاء اختيار الجلسة' : 'اختيار الجلسة للتحليل',
                child: Checkbox(
                  value: selected,
                  onChanged: (_) {
                    AppHaptics.selection(context);
                    onToggle();
                  },
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatRecordTime(s.startedAt.toLocal()),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: AppFontSize.bodySmall,
                          color: palette.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s.mode.label,
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          DiagTag(label: s.status.label, color: statusColor),
                          DiagTag(
                            label:
                                'مخزّنة: ${_countText(storedRead, s.dtcCodes.length)}',
                            color: palette.onPrimary,
                          ),
                          DiagTag(
                            label:
                                'معلّقة: ${_countText(_pendingRead(s), s.pendingCodes.length)}',
                            color: palette.textMuted,
                          ),
                          DiagTag(
                            label:
                                'دائمة: ${_countText(_permanentRead(s), s.permanentCodes.length)}',
                            color: palette.textMuted,
                          ),
                          if (s.milOn == true)
                            const DiagTag(
                              label: 'MIL مضاء',
                              color: AppColors.warning,
                              icon: Icons.warning_amber_rounded,
                            ),
                          for (final severity in severities)
                            DiagTag(
                              label: 'خطورة ${severity.label}',
                              color: severity.color(palette),
                            ),
                        ],
                      ),
                      if (s.userNotes.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'ملاحظتك: ${s.userNotes.trim()}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'تفاصيل الجلسة',
                onPressed: onDetails,
                icon: const Icon(Icons.info_outline_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompareTable extends StatelessWidget {
  const _CompareTable({required this.sessions});

  final List<DiagnosticScanSession> sessions;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final cellStyle =
        TextStyle(fontSize: AppFontSize.caption, color: palette.text);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: DataTable(
          headingRowHeight: 40,
          dataRowMinHeight: 40,
          dataRowMaxHeight: 56,
          columnSpacing: 18,
          horizontalMargin: 12,
          headingTextStyle: TextStyle(
            fontSize: AppFontSize.caption,
            fontWeight: FontWeight.w800,
            color: palette.text,
          ),
          columns: const [
            DataColumn(label: Text('التاريخ')),
            DataColumn(label: Text('النوع')),
            DataColumn(label: Text('مخزّنة'), numeric: true),
            DataColumn(label: Text('معلّقة'), numeric: true),
            DataColumn(label: Text('دائمة'), numeric: true),
            DataColumn(label: Text('العدّاد')),
            DataColumn(label: Text('الفيرموير')),
          ],
          rows: [
            for (final s in sessions)
              DataRow(cells: [
                DataCell(Text(formatRecordTime(s.startedAt.toLocal()),
                    style: cellStyle)),
                DataCell(Text(s.mode.label, style: cellStyle)),
                DataCell(Text(_countText(_storedRead(s), s.dtcCodes.length),
                    style: cellStyle)),
                DataCell(Text(
                    _countText(_pendingRead(s), s.pendingCodes.length),
                    style: cellStyle)),
                DataCell(Text(
                    _countText(_permanentRead(s), s.permanentCodes.length),
                    style: cellStyle)),
                DataCell(Text(_odometerText(s), style: cellStyle)),
                DataCell(
                    Text(s.firmwareVersion ?? 'غير مسجّل', style: cellStyle)),
              ]),
          ],
        ),
      ),
    );
  }
}

/// شارة كود قابلة للنقر تفتح صفحة تفاصيل العطل.
class _CodeLink extends StatelessWidget {
  const _CodeLink(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'تفاصيل الكود $code',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => FaultDetailsScreen(code: code),
        )),
        child: IgnorePointer(child: DtcCodeBadge(code: code, compact: true)),
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.preview,
    required this.running,
    required this.onSubmit,
  });

  final _PreviewState preview;
  final bool running;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final payload = preview.payload;
    if (payload == null) {
      return DiagNotice(
        color: AppColors.warning,
        icon: Icons.block_rounded,
        title: 'لا يمكن الإرسال بهذا الاختيار',
        message: preview.error ?? 'الاختيار غير صالح.',
      );
    }
    final selection = (payload['selection'] as Map?) ?? const {};
    final timeline = <Map>[
      for (final item in (payload['timeline'] as List?) ?? const [])
        if (item is Map) item,
    ];
    final maintenance = (payload['maintenance'] as List?) ?? const [];
    final lifecycle = (payload['dtcLifecycle'] as List?) ?? const [];
    final span = selection['spanDays'];
    final odoSpan = selection['odometerSpanKm'];
    return DiagCard(
      title: 'ما سيُرسل إلى الخادم',
      subtitle: 'بيانات مسجّلة فقط — الاستنتاج مسؤولية الخادم',
      icon: Icons.fact_check_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DiagInfoRow(
            label: 'عدد الجلسات',
            value: '${selection['sessionCount'] ?? '—'} '
                '(الناجحة: ${selection['usableSessionCount'] ?? '—'})',
          ),
          DiagInfoRow(
            label: 'الفترة',
            value: '${_isoShort(selection['firstSessionAt'])} ← '
                '${_isoShort(selection['lastSessionAt'])}',
          ),
          DiagInfoRow(
            label: 'المدة',
            value: span is num ? '${formatDiagNumber(span)} يوم' : '—',
          ),
          DiagInfoRow(
            label: 'فرق العدّاد',
            value: odoSpan is num
                ? '${formatDiagNumber(odoSpan, decimals: 0)} km'
                : 'غير متاح (يلزم عدّادان معروفان)',
          ),
          DiagInfoRow(
            label: 'صيانة ضمن الفترة',
            value: '${maintenance.length} سجل',
          ),
          DiagInfoRow(
            label: 'دورة حياة الأكواد',
            value: '${lifecycle.length} سجل',
          ),
          const SizedBox(height: 6),
          Text(
            'الخط الزمني للأكواد (${timeline.length})',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: AppFontSize.bodySmall,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 6),
          if (timeline.isEmpty)
            Text(
              'لا أكواد أعطال في الجلسات المختارة.',
              style: TextStyle(
                  fontSize: AppFontSize.caption, color: palette.textMuted),
            )
          else
            _Truncated(
              key: ValueKey('timeline:${preview.key}'),
              children: [
                for (final entry in timeline)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _CodeLink('${entry['code']}'),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _timelineText(entry),
                            style: TextStyle(
                              fontSize: AppFontSize.caption,
                              color: palette.text,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 6),
          Text(
            'يُرسل أيضاً: بيانات المركبة (مع رقم الهيكل)، حالة الأنظمة '
            'وإطارات التجميد المسجّلة، العدّاد ومصدره، وملاحظاتك على الجلسات. '
            'لا تُرسل الردود الخام لوحدات التحكم.',
            style: TextStyle(
                fontSize: AppFontSize.micro,
                color: palette.textMuted,
                height: 1.45),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: running ? null : onSubmit,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: Text(running
                  ? 'جارٍ التحليل على الخادم…'
                  : 'إرسال للتحليل على الخادم'),
            ),
          ),
        ],
      ),
    );
  }

  static String _timelineText(Map entry) {
    final parts = <String>[
      'ظهر في ${entry['sessionsPresent'] ?? '—'} من '
          '${entry['sessionsObserved'] ?? '—'} جلسة قُرئت أكوادها',
      'من ${_isoShort(entry['firstSeenAt'])} إلى ${_isoShort(entry['lastSeenAt'])}',
    ];
    final states = entry['states'];
    if (states is List && states.isNotEmpty) {
      parts.add(
          'الحالات: ${states.map((s) => _dtcStateLabel('$s')).join('، ')}');
    }
    final reappearances = entry['reappearancesWithinSelection'];
    if (reappearances is num && reappearances > 0) {
      parts.add('عاد $reappearances مرة بعد غيابه');
    }
    if (entry['presentInLatestObservedSession'] == true) {
      parts.add('موجود في أحدث جلسة');
    }
    final title = entry['title'];
    if (title != null && '$title'.trim().isNotEmpty) parts.insert(0, '$title');
    return parts.join(' • ');
  }
}

/// أول [_shown] عناصر من قائمة طويلة، والباقي خلف «عرض المزيد».
class _Truncated extends StatelessWidget {
  const _Truncated({super.key, required this.children});

  static const int _shown = 3;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...children.take(_shown),
          if (children.length > _shown)
            MotionExpandable(
              title: 'عرض المزيد (${children.length - _shown})',
              expandedTitle: 'عرض أقل',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children.sublist(_shown),
              ),
            ),
        ],
      );
}

class _RunningCard extends StatelessWidget {
  const _RunningCard({required this.text, required this.onCancel});

  final String? text;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text ?? 'جارٍ التحليل على الخادم…',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: AppFontSize.bodySmall,
                      color: palette.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'قد يستغرق التحليل حتى 3 دقائق. إيقاف المتابعة لا يلغي الطلب على '
              'الخادم؛ يمكن استرجاع النتيجة لاحقاً بإعادة الإرسال.',
              style: TextStyle(
                  fontSize: AppFontSize.micro,
                  color: palette.textMuted,
                  height: 1.45),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: onCancel,
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: const Text('إيقاف المتابعة'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// تفاصيل الجلسة + ملاحظات المستخدم
// ============================================================

class _SessionDetailsSheet extends StatefulWidget {
  const _SessionDetailsSheet({required this.sessionId});

  final String sessionId;

  @override
  State<_SessionDetailsSheet> createState() => _SessionDetailsSheetState();
}

class _SessionDetailsSheetState extends State<_SessionDetailsSheet> {
  TextEditingController? _notes;
  bool _saving = false;

  @override
  void dispose() {
    _notes?.dispose();
    super.dispose();
  }

  Future<void> _save(AppController controller) async {
    setState(() => _saving = true);
    final ok = await controller.updateSessionNotes(
        widget.sessionId, _notes?.text ?? '');
    if (!mounted) return;
    setState(() => _saving = false);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(
      content: Text(ok
          ? 'حُفظت ملاحظات الجلسة.'
          : (controller.healthError ?? 'تعذر حفظ ملاحظات الجلسة.')),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final palette = Palette.of(context);
    final session = controller.healthScans
        .where((item) => item.id == widget.sessionId)
        .firstOrNull;
    if (session == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: 'الجلسة غير موجودة',
          message: 'ربما حُذفت أو تغيّرت المركبة المختارة.',
          compact: true,
        ),
      );
    }
    _notes ??= TextEditingController(text: session.userNotes);
    final faults = _analysisFaults(session);
    final systems = _sessionSystems(session);
    final codes = _sessionCodes(session);
    final records = <String, DtcRecord>{
      for (final record in controller.healthDtcRecords)
        record.code.trim().toUpperCase(): record,
    };

    Widget codeGroup(String title, List<String> list, bool read) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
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
            const SizedBox(height: 6),
            if (!read)
              Text('لم تُقرأ في هذه الجلسة.',
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted))
            else if (list.isEmpty)
              Text('لا أكواد.',
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted))
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final code in _normCodes(list)) _CodeLink(code)
                ],
              ),
          ],
        ),
      );
    }

    final groups = <(String, List<String>, bool)>[
      ('أكواد مخزّنة (Mode 03)', session.dtcCodes, _storedRead(session)),
      ('أكواد معلّقة (Mode 07)', session.pendingCodes, _pendingRead(session)),
      (
        'أكواد دائمة (Mode 0A)',
        session.permanentCodes,
        _permanentRead(session)
      ),
      ('أكواد إطار التجميد', session.freezeFrameCodes, true),
    ];

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scrollController) => ListView(
        controller: scrollController,
        padding: EdgeInsets.fromLTRB(
            16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 24),
        children: [
          Text(
            formatRecordTime(session.startedAt.toLocal()),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: AppFontSize.title,
              color: palette.text,
            ),
          ),
          Text(
            session.mode.label,
            style: TextStyle(
                fontSize: AppFontSize.caption, color: palette.textMuted),
          ),
          const SizedBox(height: 12),
          // المهم أولاً؛ وما عداه خلف «عرض المزيد».
          DiagInfoRow(label: 'الحالة', value: session.status.label),
          DiagInfoRow(
            label: 'لمبة MIL',
            value: formatDiagFlag(session.milOn, yes: 'مضاءة', no: 'مطفأة'),
          ),
          DiagInfoRow(label: 'العدّاد', value: _odometerText(session)),
          const SizedBox(height: 10),
          // المخزّنة دائماً (ولو لم تُقرأ)، وغيرها حين تحمل أكواداً فعلاً.
          for (final (index, (title, list, read)) in groups.indexed)
            if (index == 0 || list.isNotEmpty) codeGroup(title, list, read),
          MotionExpandable(
            key: const ValueKey('session-more'),
            title: 'عرض المزيد',
            expandedTitle: 'عرض أقل',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (session.completedAt != null)
                  DiagInfoRow(
                    label: 'انتهت',
                    value: formatRecordTime(session.completedAt!.toLocal()),
                  ),
                DiagInfoRow(
                  label: 'الفيرموير',
                  value: session.firmwareVersion ?? 'غير مسجّل',
                  ltr: session.firmwareVersion != null,
                ),
                if (session.protocol.isNotEmpty)
                  DiagInfoRow(
                      label: 'البروتوكول', value: session.protocol, ltr: true),
                DiagInfoRow(
                  label: 'تغطية البيانات',
                  value: '${(session.dataCoverage * 100).round()}%',
                ),
                const SizedBox(height: 10),
                for (final (index, (title, list, read)) in groups.indexed)
                  if (list.isEmpty && (index == 1 || index == 2))
                    codeGroup(title, list, read),
                if (faults.isNotEmpty) ...[
                  const Divider(height: 22),
                  Text(
                    'تحليل الخادم المحفوظ مع الجلسة',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppFontSize.bodySmall,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final entry in faults.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _CodeLink(entry.key),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              [
                                if (entry.value['title'] != null)
                                  '${entry.value['title']}',
                                'الخطورة: ${_severityOf(entry.value['severity']).label}',
                              ].join(' • '),
                              style: TextStyle(
                                  fontSize: AppFontSize.caption,
                                  color: palette.text,
                                  height: 1.45),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                if (systems.isNotEmpty) ...[
                  const Divider(height: 22),
                  Text(
                    'حالة الأنظمة في هذه الجلسة',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppFontSize.bodySmall,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final status in systems)
                    DiagInfoRow(
                      label: status.system.label,
                      value: status.state.label,
                      note: [
                        if (status.codes.isNotEmpty) status.codes.join('، '),
                        if (status.reason.isNotEmpty) status.reason,
                      ].join(' — '),
                    ),
                ],
                if (codes.isNotEmpty) ...[
                  const Divider(height: 22),
                  Text(
                    'دورة حياة الأكواد (سجل التطبيق)',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppFontSize.bodySmall,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'أول مشاهدة هي ما سجّله التطبيق، وليست بالضرورة تاريخ العطل '
                    'الحقيقي في وحدة التحكم.',
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.textMuted),
                  ),
                  const SizedBox(height: 8),
                  for (final code in codes)
                    _LifecycleRow(code: code, record: records[code]),
                ],
              ],
            ),
          ),
          const Divider(height: 22),
          Text(
            'ملاحظاتك على الجلسة',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: AppFontSize.bodySmall,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 5,
            maxLength: 1000,
            decoration: const InputDecoration(
              hintText: 'مثال: صوت غريب عند التسارع، بعد تغيير البطارية…',
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: ElevatedButton.icon(
              onPressed: _saving ? null : () => unawaited(_save(controller)),
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_rounded, size: 18),
              label: const Text('حفظ الملاحظات'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LifecycleRow extends StatelessWidget {
  const _LifecycleRow({required this.code, required this.record});

  final String code;
  final DtcRecord? record;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final r = record;
    final lines = r == null
        ? const <String>['لا يوجد سجل دورة حياة لهذا الكود بعد.']
        : <String>[
            'أول مشاهدة: ${formatRecordTime(r.firstSeenAt.toLocal())}'
                '${r.firstSeenOdometerKm == null ? '' : ' عند ${r.firstSeenOdometerKm!.toStringAsFixed(0)} km'}',
            'آخر مشاهدة: ${formatRecordTime(r.lastSeenAt.toLocal())}',
            'المشاهدات: ${r.occurrenceCount} • مرات العودة: ${r.reappearanceCount}'
                '${r.returnedAfterClear ? ' • عاد بعد المسح' : ''}',
            if (r.statesSeen.isNotEmpty)
              'الحالات: ${r.statesSeen.map(_dtcStateLabel).join('، ')}',
            r.activeInLatestScan
                ? 'ظاهر في آخر فحص ناجح'
                : 'غير ظاهر في آخر فحص ناجح',
          ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CodeLink(code),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              lines.join('\n'),
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: palette.text,
                  height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// عرض نتيجة الخادم
// ============================================================

class _AnalysisResultView extends StatelessWidget {
  const _AnalysisResultView({
    required this.result,
    required this.reportEnabled,
    required this.onReport,
  });

  final MultiSessionAnalysisResult result;
  final bool reportEnabled;
  final VoidCallback onReport;

  bool _missing(String key) => result.missingSections.contains(key);

  Widget _muted(BuildContext context, String text) => Text(
        text,
        style: TextStyle(
          fontSize: AppFontSize.caption,
          color: Palette.of(context).textMuted,
          height: 1.45,
        ),
      );

  /// بطاقة قسم: عنوانها فقط، ومحتواها خلف «عرض المزيد». القسم الغائب عن
  /// الاستجابة أو الفارغ يقول ذلك مباشرة بدل زر يفتح على لا شيء.
  Widget _section(
    BuildContext context,
    String key, {
    required String title,
    required IconData icon,
    required bool empty,
    required Widget Function() content,
    int? count,
    String? note,
    String? alert,
  }) {
    final Widget child;
    if (_missing(key)) {
      child = _muted(context, 'لم يُرسل الخادم هذا القسم.');
    } else if (empty) {
      child = _muted(context, 'لا عناصر في هذا القسم من الخادم.');
    } else {
      child = MotionExpandable(
        key: ValueKey('result-more:$key'),
        title: count == null ? 'عرض المزيد' : 'عرض المزيد ($count)',
        expandedTitle: 'عرض أقل',
        // ما يمسّ السلامة لا يختفي مع البطاقة المطوية.
        icon: alert == null ? null : Icons.warning_rounded,
        subtitle: alert,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (note != null) ...[
              _muted(context, note),
              const SizedBox(height: 10),
            ],
            content(),
          ],
        ),
      );
    }
    return DiagCard(title: title, icon: icon, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final r = result;
    if (r.isPending) {
      final controller = context.controller;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DiagNotice(
            icon: Icons.hourglass_top_rounded,
            title: r.status.label,
            message: 'لم يكتمل التحليل على الخادم بعد'
                '${r.analysisId == null ? '' : ' (المعرّف: ${r.analysisId})'}. '
                'لا تُعرض أي نتائج قبل اكتمالها.',
          ),
          if (r.analysisId != null && !controller.multiAnalysisRunning) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: controller.resumeMultiAnalysis,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('استئناف متابعة التحليل'),
            ),
          ],
        ],
      );
    }
    if (r.isFailed) {
      return ErrorBanner(
        message: 'أبلغ الخادم بفشل التحليل'
            '${r.errorMessage == null ? '.' : ': ${r.errorMessage}'}',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            child: MotionExpandable(
              key: const ValueKey('result-disclaimer'),
              title: 'إخلاء المسؤولية وملاحظة التطبيق',
              icon: Icons.gavel_rounded,
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DiagNotice(
                      icon: Icons.gavel_rounded,
                      title: 'إخلاء مسؤولية الخادم',
                      message: r.disclaimer ??
                          'لم يُرسل الخادم نص إخلاء مسؤولية مع هذه النتيجة.',
                    ),
                    const SizedBox(height: 8),
                    const DiagNotice(
                      color: AppColors.warning,
                      icon: Icons.health_and_safety_outlined,
                      title: 'ملاحظة التطبيق',
                      message: _appSafetyNote,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (r.isPartial) ...[
          DiagNotice(
            color: AppColors.warning,
            icon: Icons.rule_rounded,
            title: 'نتيجة جزئية',
            message: r.missingSections.isEmpty
                ? 'أعلن الخادم أن هذه النتيجة جزئية؛ بعض الأقسام قد تكون ناقصة.'
                : 'لم يُرسل الخادم كل الأقسام. الغائبة: '
                    '${r.missingSections.map((k) => _sectionLabels[k] ?? k).join('، ')}.',
          ),
          const SizedBox(height: 12),
        ],
        _section(
          context,
          'summary',
          title: 'ملخص التحليل',
          icon: Icons.psychology_rounded,
          empty: r.summary == null,
          note: [
            'من الخادم',
            if (r.generatedAt != null)
              formatRecordTime(r.generatedAt!.toLocal()),
          ].join(' • '),
          content: () => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                r.summary!,
                style: TextStyle(
                    fontSize: AppFontSize.bodySmall,
                    color: palette.text,
                    height: 1.6),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  DiagTag(
                    label: 'الثقة الإجمالية: ${_percent(r.overallConfidence)}',
                    color: palette.onPrimary,
                    icon: Icons.speed_rounded,
                  ),
                  DiagTag(
                    label: '${r.sessionIds.length} جلسة',
                    color: palette.textMuted,
                  ),
                  DiagTag(label: r.status.label, color: palette.textMuted),
                ],
              ),
            ],
          ),
        ),
        _section(
          context,
          'relatedFaults',
          title: 'الأعطال المترابطة',
          icon: Icons.hub_rounded,
          empty: r.relatedFaults.isEmpty,
          count: r.relatedFaults.length,
          note: 'ظهورها معاً لا يعني أن أحدها سبب الآخر',
          content: () {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final group in r.relatedFaults) _RelatedGroup(group),
              ],
            );
          },
        ),
        _section(
          context,
          'rootCauses',
          title: 'الأسباب الجذرية',
          icon: Icons.account_tree_rounded,
          empty: r.rootCauses.isEmpty,
          count: r.rootCauses.length,
          note: 'مرتبة حسب درجة الترجيح المعلنة من الخادم',
          content: () {
            return _RootCauses(r.rootCauses);
          },
        ),
        _section(
          context,
          'recurringFaults',
          title: 'الأعطال المتكررة',
          icon: Icons.repeat_rounded,
          empty: r.recurringFaults.isEmpty,
          count: r.recurringFaults.length,
          content: () {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in r.recurringFaults)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _CodeLink(item.code),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            [
                              'مرات الظهور: ${item.occurrences ?? 'غير محدد'}',
                              'أول ظهور: ${item.firstSeen == null ? '—' : _shortDate(item.firstSeen!)}'
                                  ' • آخر ظهور: ${item.lastSeen == null ? '—' : _shortDate(item.lastSeen!)}',
                              'عاد بعد الإصلاح: ${formatDiagFlag(item.returnedAfterRepair)}',
                            ].join('\n'),
                            style: TextStyle(
                                fontSize: AppFontSize.caption,
                                color: palette.text,
                                height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        _section(
          context,
          'sensorDegradation',
          title: 'تدهور الحساسات',
          icon: Icons.trending_down_rounded,
          empty: r.sensorDegradation.isEmpty,
          count: r.sensorDegradation.length,
          content: () {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in r.sensorDegradation)
                  _ItemBox(
                    title: item.label,
                    tags: [
                      DiagTag(
                        label: item.trend ?? 'اتجاه غير محدد',
                        color: palette.textMuted,
                      ),
                      DiagTag(
                        label: 'الثقة: ${_percent(item.confidence)}',
                        color: palette.onPrimary,
                      ),
                    ],
                    bullets: {'الأدلة': item.evidence},
                  ),
              ],
            );
          },
        ),
        _section(
          context,
          'repairPriorities',
          title: 'أولويات الإصلاح',
          icon: Icons.format_list_numbered_rounded,
          empty: r.repairPriorities.isEmpty,
          count: r.repairPriorities.length,
          note: '1 = الأعلى أولوية',
          alert: r.repairPriorities.any((item) => item.safetyCritical == true)
              ? 'يتضمن ما يتعلق بالسلامة'
              : null,
          content: () {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in r.repairPriorities) _PriorityRow(item),
              ],
            );
          },
        ),
        _section(
          context,
          'recommendedTests',
          title: 'الفحوص الموصى بها',
          icon: Icons.checklist_rounded,
          empty: r.recommendedTests.isEmpty,
          count: r.recommendedTests.length,
          content: () {
            return _Bullets(items: r.recommendedTests);
          },
        ),
        _section(
          context,
          'futureRisks',
          title: 'المخاطر المستقبلية',
          icon: Icons.upcoming_rounded,
          empty: r.futureRisks.isEmpty,
          count: r.futureRisks.length,
          note: 'توقعات من الخادم وليست أعطالاً قائمة',
          content: () {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in r.futureRisks)
                  _ItemBox(
                    title: item.risk,
                    tags: [
                      DiagTag(
                        label: 'الثقة: ${_percent(item.confidence)}',
                        color: palette.onPrimary,
                      ),
                    ],
                    bullets: {'الأدلة': item.evidence},
                  ),
              ],
            );
          },
        ),
        _section(
          context,
          'limitations',
          title: 'القيود',
          icon: Icons.report_gmailerrorred_rounded,
          empty: r.limitations.isEmpty,
          count: r.limitations.length,
          content: () {
            return _Bullets(items: r.limitations);
          },
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 46,
          child: ElevatedButton.icon(
            onPressed: reportEnabled ? onReport : null,
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 19),
            label: const Text('تقرير PDF للتحليل'),
          ),
        ),
      ],
    );
  }
}

class _RelatedGroup extends StatelessWidget {
  const _RelatedGroup(this.group);

  final RelatedFaultGroup group;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final confirmed = group.causalityConfirmed;
    return _ItemBox(
      accent: confirmed ? palette.onPrimary : palette.textMuted,
      dashedLook: !confirmed,
      leading: group.codes.isEmpty
          ? null
          : Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final code in group.codes) _CodeLink(code)],
            ),
      title: group.relationship,
      tags: [
        confirmed
            ? DiagTag(
                label: 'علاقة سببية مؤكدة من الخادم',
                color: palette.onPrimary,
                icon: Icons.verified_rounded,
              )
            : DiagTag(
                label: 'علاقة محتملة',
                color: palette.textMuted,
                icon: Icons.help_outline_rounded,
              ),
        DiagTag(
          label: 'الثقة: ${_percent(group.confidence)}',
          color: palette.onPrimary,
        ),
      ],
      bullets: {'الأدلة': group.evidence},
    );
  }
}

class _RootCauses extends StatelessWidget {
  const _RootCauses(this.causes);

  final List<RootCauseHypothesis> causes;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final groups = <CauseLikelihood?, List<RootCauseHypothesis>>{};
    for (final cause in causes) {
      groups.putIfAbsent(cause.likelihood, () => []).add(cause);
    }
    const order = <CauseLikelihood?>[
      CauseLikelihood.confirmed,
      CauseLikelihood.likely,
      CauseLikelihood.possible,
      null,
    ];
    final children = <Widget>[];
    for (final likelihood in order) {
      final items = groups[likelihood];
      if (items == null || items.isEmpty) continue;
      final (color, icon, label) = switch (likelihood) {
        CauseLikelihood.confirmed => (
            AppColors.error,
            Icons.verified_rounded,
            'سبب مؤكد (أعلنه الخادم)'
          ),
        CauseLikelihood.likely => (
            AppColors.warning,
            Icons.priority_high_rounded,
            'سبب مرجّح'
          ),
        CauseLikelihood.possible => (
            palette.textMuted,
            Icons.help_outline_rounded,
            'سبب محتمل — يحتاج تحقّقاً'
          ),
        null => (
            palette.textMuted,
            Icons.remove_circle_outline_rounded,
            'درجة الترجيح غير محددة من الخادم'
          ),
      };
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 2),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '$label (${items.length})',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: AppFontSize.caption,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ));
      for (final cause in items) {
        final tentative = likelihood != CauseLikelihood.confirmed &&
            likelihood != CauseLikelihood.likely;
        children.add(_ItemBox(
          accent: color,
          dashedLook: tentative,
          italicTitle: tentative,
          title: cause.cause,
          tags: [
            DiagTag(
              label: cause.likelihood?.label ?? 'ترجيح غير محدد',
              color: color,
              icon: icon,
            ),
            DiagTag(
              label: 'الثقة: ${_percent(cause.confidence)}',
              color: palette.onPrimary,
            ),
          ],
          bullets: {
            'الأدلة': cause.evidence,
            'فحوص للتحقق': cause.verificationTests,
          },
        ));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _PriorityRow extends StatelessWidget {
  const _PriorityRow(this.item);

  final RepairPriorityItem item;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final critical = item.safetyCritical == true;
    return _ItemBox(
      accent: critical ? AppColors.error : palette.onPrimary,
      leading: Row(
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: (critical ? AppColors.error : palette.onPrimary)
                .withValues(alpha: 0.12),
            child: Text(
              item.priority?.toString() ?? '—',
              style: TextStyle(
                fontSize: AppFontSize.caption,
                fontWeight: FontWeight.w800,
                color: critical ? AppColors.error : palette.onPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.action,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: AppFontSize.bodySmall,
                color: palette.text,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
      tags: [
        if (item.priority == null)
          DiagTag(label: 'أولوية غير محددة', color: palette.textMuted),
        if (critical)
          const DiagTag(
            label: 'متعلق بالسلامة',
            color: AppColors.error,
            icon: Icons.warning_rounded,
          )
        else if (item.safetyCritical == null)
          DiagTag(
            label: 'أثر السلامة غير معروف',
            color: palette.textMuted,
            icon: Icons.help_outline_rounded,
          ),
        for (final code in item.codes) _CodeLink(code),
      ],
      body: item.rationale,
    );
  }
}

/// صندوق عنصر موحّد: حدّ ملوّن، عنوان، شرائح، نص، وقوائم أدلة.
class _ItemBox extends StatelessWidget {
  const _ItemBox({
    this.title,
    this.leading,
    this.tags = const <Widget>[],
    this.body,
    this.bullets = const <String, List<String>>{},
    this.accent,
    this.dashedLook = false,
    this.italicTitle = false,
  });

  final String? title;
  final Widget? leading;
  final List<Widget> tags;
  final String? body;
  final Map<String, List<String>> bullets;
  final Color? accent;

  /// مظهر "مبدئي" (خلفية أفتح وحدّ رفيع) للعناصر المحتملة غير المؤكدة.
  final bool dashedLook;
  final bool italicTitle;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final color = accent ?? palette.onPrimary;
    // لون حدّ موحّد (شرط الزوايا المستديرة) مع عرض أكبر لجهة البداية.
    final edge = BorderSide(
      color: color.withValues(alpha: dashedLook ? 0.35 : 0.55),
      width: 0.8,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: dashedLook
            ? palette.surface.withValues(alpha: 0.5)
            : color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(kRadiusSmall),
        border: BorderDirectional(
          start: edge.copyWith(width: dashedLook ? 1.5 : 4),
          top: edge,
          end: edge,
          bottom: edge,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (leading != null) ...[leading!, const SizedBox(height: 6)],
          if (title != null && title!.trim().isNotEmpty) ...[
            Text(
              title!,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: AppFontSize.bodySmall,
                color: palette.text,
                fontStyle: italicTitle ? FontStyle.italic : null,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (tags.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: tags),
          if (body != null && body!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              body!,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  color: palette.text,
                  height: 1.5),
            ),
          ],
          for (final entry in bullets.entries)
            if (entry.value.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                entry.key,
                style: TextStyle(
                  fontSize: AppFontSize.micro,
                  fontWeight: FontWeight.w700,
                  color: palette.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              _Bullets(items: entry.value),
            ],
        ],
      ),
    );
  }
}

class _Bullets extends StatelessWidget {
  const _Bullets({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Icon(Icons.circle, size: 5, color: palette.textMuted),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item,
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.text,
                        height: 1.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ============================================================
// أقسام التقارير (PDF) — من بيانات فعلية فقط
// ============================================================

List<String> _sectionStatus(
    MultiSessionAnalysisResult r, String key, bool empty) {
  if (r.missingSections.contains(key)) {
    return const <String>['لم يُرسل الخادم هذا القسم.'];
  }
  if (empty) return const <String>['لا عناصر في هذا القسم من الخادم.'];
  return const <String>[];
}

/// أقسام تقرير التحليل الذكي من نتيجة الخادم كما هي.
List<ReportSection> buildAiAnalysisReportSections(
  MultiSessionAnalysisResult r,
  ReportOptions options, {
  List<DiagnosticScanSession> sessions = const <DiagnosticScanSession>[],
}) {
  String evidence(List<String> items) => items.isEmpty ? '—' : items.join('؛ ');
  final sections = <ReportSection>[
    ReportSection(
      title: 'نطاق التحليل',
      paragraphs: <String>[
        'أُجري التحليل على الخادم (نموذج ذكاء اصطناعي خلف الخادم)؛ التطبيق '
            'لا يستدعي أي نموذج مباشرة ويعرض النتيجة كما وصلت.',
        'حالة النتيجة: ${r.status.label}'
            '${r.generatedAt == null ? '' : ' • وقت النتيجة: ${_pdfDate(r.generatedAt!)}'}'
            ' • عدد الجلسات: ${r.sessionIds.length}',
        if (r.isPartial)
          r.missingSections.isEmpty
              ? 'نتيجة جزئية كما أعلن الخادم.'
              : 'نتيجة جزئية — أقسام غائبة: '
                  '${r.missingSections.map((k) => _sectionLabels[k] ?? k).join('، ')}.',
      ],
      headers: sessions.isEmpty
          ? const <String>[]
          : const <String>['الجلسة', 'النوع', 'الأكواد'],
      rows: <List<String>>[
        for (final s in sessions)
          <String>[
            _pdfDate(s.startedAt),
            s.mode.label,
            _sessionCodes(s).isEmpty ? '—' : _sessionCodes(s).join('، '),
          ],
      ],
    ),
    if (options.includeSummary)
      ReportSection(
        title: 'ملخص التحليل',
        paragraphs: <String>[
          ..._sectionStatus(r, 'summary', r.summary == null),
          if (r.summary != null) r.summary!,
          'الثقة الإجمالية: ${_percent(r.overallConfidence)}',
        ],
      ),
    ReportSection(
      title: 'الأعطال المترابطة',
      paragraphs: <String>[
        ..._sectionStatus(r, 'relatedFaults', r.relatedFaults.isEmpty),
        'العلاقة المحتملة لا تعني أن أحد الأعطال سبب الآخر؛ السببية تُذكر فقط '
            'إن أكدها الخادم صراحة.',
      ],
      headers: const <String>['الأكواد', 'العلاقة', 'النوع', 'الثقة', 'الأدلة'],
      rows: <List<String>>[
        for (final g in r.relatedFaults)
          <String>[
            g.codes.isEmpty ? '—' : g.codes.join('، '),
            g.relationship ?? '—',
            g.causalityConfirmed ? 'سببية مؤكدة من الخادم' : 'علاقة محتملة',
            _percent(g.confidence),
            evidence(g.evidence),
          ],
      ],
    ),
    ReportSection(
      title: 'الأسباب الجذرية',
      paragraphs: <String>[
        ..._sectionStatus(r, 'rootCauses', r.rootCauses.isEmpty),
        'السبب «المحتمل» فرضية تحتاج تحققاً، وليس تشخيصاً مؤكداً.',
      ],
      headers: const <String>[
        'السبب',
        'الترجيح',
        'الثقة',
        'الأدلة',
        'فحوص التحقق'
      ],
      rows: <List<String>>[
        for (final c in [...r.rootCauses]..sort((a, b) =>
            (b.likelihood?.index ?? -1).compareTo(a.likelihood?.index ?? -1)))
          <String>[
            c.cause,
            c.likelihood?.label ?? 'غير محدد',
            _percent(c.confidence),
            evidence(c.evidence),
            evidence(c.verificationTests),
          ],
      ],
    ),
    ReportSection(
      title: 'الأعطال المتكررة',
      paragraphs:
          _sectionStatus(r, 'recurringFaults', r.recurringFaults.isEmpty),
      headers: const <String>[
        'الكود',
        'مرات الظهور',
        'أول ظهور',
        'آخر ظهور',
        'عاد بعد الإصلاح'
      ],
      rows: <List<String>>[
        for (final item in r.recurringFaults)
          <String>[
            item.code,
            item.occurrences?.toString() ?? 'غير محدد',
            item.firstSeen == null ? '—' : _pdfDate(item.firstSeen!),
            item.lastSeen == null ? '—' : _pdfDate(item.lastSeen!),
            formatDiagFlag(item.returnedAfterRepair),
          ],
      ],
    ),
    ReportSection(
      title: 'تدهور الحساسات',
      paragraphs:
          _sectionStatus(r, 'sensorDegradation', r.sensorDegradation.isEmpty),
      headers: const <String>['الحساس', 'الاتجاه', 'الثقة', 'الأدلة'],
      rows: <List<String>>[
        for (final item in r.sensorDegradation)
          <String>[
            item.label,
            item.trend ?? 'غير محدد',
            _percent(item.confidence),
            evidence(item.evidence),
          ],
      ],
    ),
    if (options.includeRecommendations) ...[
      ReportSection(
        title: 'أولويات الإصلاح',
        paragraphs:
            _sectionStatus(r, 'repairPriorities', r.repairPriorities.isEmpty),
        headers: const <String>[
          'الأولوية',
          'الإجراء',
          'الأكواد',
          'السلامة',
          'المبرر'
        ],
        rows: <List<String>>[
          for (final item in r.repairPriorities)
            <String>[
              item.priority?.toString() ?? 'غير محددة',
              item.action,
              item.codes.isEmpty ? '—' : item.codes.join('، '),
              item.safetyCritical == null
                  ? 'غير معروف'
                  : (item.safetyCritical! ? 'متعلق بالسلامة' : 'لا'),
              item.rationale ?? '—',
            ],
        ],
      ),
      ReportSection(
        title: 'الفحوص الموصى بها',
        paragraphs: <String>[
          ..._sectionStatus(r, 'recommendedTests', r.recommendedTests.isEmpty),
          for (final test in r.recommendedTests) '• $test',
        ],
      ),
    ],
    ReportSection(
      title: 'المخاطر المستقبلية',
      paragraphs: _sectionStatus(r, 'futureRisks', r.futureRisks.isEmpty),
      headers: const <String>['الخطر', 'الثقة', 'الأدلة'],
      rows: <List<String>>[
        for (final item in r.futureRisks)
          <String>[
            item.risk,
            _percent(item.confidence),
            evidence(item.evidence)
          ],
      ],
    ),
    ReportSection(
      title: 'القيود',
      paragraphs: <String>[
        ..._sectionStatus(r, 'limitations', r.limitations.isEmpty),
        for (final item in r.limitations) '• $item',
      ],
    ),
    ReportSection(
      title: 'إخلاء المسؤولية',
      paragraphs: <String>[
        r.disclaimer ?? 'لم يُرسل الخادم نص إخلاء مسؤولية مع هذه النتيجة.',
        _appSafetyNote,
      ],
    ),
  ];
  return sections;
}

/// أقسام تقرير مقارنة جلسات مختارة (بيانات مسجلة فقط، بلا تحليل).
List<ReportSection> buildMultiSessionComparisonSections(
  List<DiagnosticScanSession> sessions,
  List<DtcRecord> dtcRecords,
  ReportOptions options,
) {
  if (sessions.isEmpty) return const <ReportSection>[];
  final ordered = [...sessions]..sort((a, b) {
      final byTime = a.startedAt.compareTo(b.startedAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  final first = ordered.first;
  final last = ordered.last;

  // ظهور كل كود عبر الجلسات المختارة.
  final presence = <String, List<DiagnosticScanSession>>{};
  final states = <String, Set<String>>{};
  for (final s in ordered) {
    void add(Iterable<String> codes, DtcState state) {
      for (final code in _normCodes(codes)) {
        presence.putIfAbsent(code, () => []);
        if (!presence[code]!.contains(s)) presence[code]!.add(s);
        states.putIfAbsent(code, () => <String>{}).add(state.label);
      }
    }

    add(s.dtcCodes, DtcState.stored);
    add(s.pendingCodes, DtcState.pending);
    add(s.permanentCodes, DtcState.permanent);
  }
  final observed = ordered.where(_storedRead).length;
  final codes = presence.keys.toList()..sort();
  final records = <String, DtcRecord>{
    for (final record in dtcRecords) record.code.trim().toUpperCase(): record,
  };
  final notes = ordered.where((s) => s.userNotes.trim().isNotEmpty).toList();

  return <ReportSection>[
    ReportSection(
      title: 'الجلسات المختارة (ترتيب زمني)',
      paragraphs: <String>[
        '${ordered.length} جلسة من ${_pdfDate(first.startedAt)} إلى '
            '${_pdfDate(last.completedAt ?? last.startedAt)}.',
        'مقارنة لبيانات مسجّلة فقط بلا تحليل. «غير مقروء» يعني أن الوضع لم '
            'يُقرأ في تلك الجلسة؛ غياب كود في جلسة لم تُقرأ أكوادها ليس دليلاً '
            'على زواله.',
      ],
      headers: const <String>[
        'التاريخ',
        'النوع والحالة',
        'مخزّنة/معلّقة/دائمة',
        'العدّاد',
        'الفيرموير'
      ],
      rows: <List<String>>[
        for (final s in ordered)
          <String>[
            _pdfDate(s.startedAt),
            '${s.mode.label} — ${s.status.label}',
            '${_countText(_storedRead(s), s.dtcCodes.length)} / '
                '${_countText(_pendingRead(s), s.pendingCodes.length)} / '
                '${_countText(_permanentRead(s), s.permanentCodes.length)}',
            _odometerText(s),
            s.firmwareVersion ?? 'غير مسجّل',
          ],
      ],
    ),
    ReportSection(
      title: 'الأكواد عبر الجلسات',
      paragraphs: codes.isEmpty
          ? const <String>['لا أكواد أعطال في الجلسات المختارة.']
          : const <String>[],
      headers: const <String>[
        'الكود',
        'ظهر في',
        'أول جلسة',
        'آخر جلسة',
        'الحالات'
      ],
      rows: <List<String>>[
        for (final code in codes)
          <String>[
            code,
            '${presence[code]!.length} من $observed',
            _pdfDate(presence[code]!.first.startedAt),
            _pdfDate(presence[code]!.last.startedAt),
            states[code]!.join('، '),
          ],
      ],
    ),
    if (options.includeHistory && codes.isNotEmpty)
      ReportSection(
        title: 'دورة حياة الأكواد (سجل التطبيق)',
        paragraphs: const <String>[
          'أول مشاهدة هي ما سجّله التطبيق، وليست بالضرورة تاريخ العطل الحقيقي '
              'في وحدة التحكم.',
        ],
        headers: const <String>[
          'الكود',
          'أول/آخر مشاهدة',
          'المشاهدات',
          'مرات العودة',
          'عاد بعد المسح'
        ],
        rows: <List<String>>[
          for (final code in codes)
            if (records[code] case final DtcRecord r)
              <String>[
                code,
                '${_pdfDate(r.firstSeenAt)}'
                    '${r.firstSeenOdometerKm == null ? '' : ' (${r.firstSeenOdometerKm!.toStringAsFixed(0)} km)'}'
                    ' / ${_pdfDate(r.lastSeenAt)}',
                '${r.occurrenceCount}',
                '${r.reappearanceCount}',
                r.returnedAfterClear ? 'نعم' : 'لا',
              ]
            else
              <String>[code, 'لا سجل', '—', '—', '—'],
        ],
      ),
    if (notes.isNotEmpty)
      ReportSection(
        title: 'ملاحظات المستخدم',
        headers: const <String>['الجلسة', 'الملاحظة'],
        rows: <List<String>>[
          for (final s in notes)
            <String>[_pdfDate(s.startedAt), s.userNotes.trim()],
        ],
      ),
  ];
}
