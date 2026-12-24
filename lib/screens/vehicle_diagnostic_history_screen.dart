import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../data/remote_health_repository.dart';
import '../models.dart';
import '../models/dtc_analysis.dart';
import '../models/fault_insight.dart';
import '../models/vehicle_health.dart';
import '../services/dtc_analysis_response_mapper.dart';
import '../services/dtc_analysis_service.dart';
import '../services/report_service.dart';
import '../services/record_ai_analysis.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';
import '../widgets/diagnostic_fault_card.dart';
import 'ai_analysis_screen.dart';
import 'diagnostic_common.dart';
import 'scan_comparison_screen.dart';
import 'vehicle_assistant_screen.dart';

/// Remote history is public on the currently documented backend.
class VehicleDiagnosticHistoryScreen extends StatefulWidget {
  const VehicleDiagnosticHistoryScreen(
      {super.key, required this.vehicle, required this.repository});
  final VehicleDetailsRecord vehicle;
  final RemoteHealthRecordRepository repository;

  @override
  State<VehicleDiagnosticHistoryScreen> createState() =>
      _VehicleDiagnosticHistoryScreenState();
}

class _VehicleDiagnosticHistoryScreenState
    extends State<VehicleDiagnosticHistoryScreen> {
  List<Map<String, dynamic>> _records = [];
  bool _loading = false;
  bool _more = true;
  String? _error;
  String get _vehicleId => 'vehicle:${widget.vehicle.id.trim()}';

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _records = [];
        _more = true;
      }
    });
    try {
      final records = await widget.repository
          .getScanPage(_vehicleId, offset: _records.length);
      if (!mounted) return;
      setState(() {
        _records = [..._records, ...records];
        _more = records.length == 20;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('سجل تشخيص المركبة'), actions: [
          // §11: سجل صحة المركبة ← المساعد مع آخر الجلسات المحفوظة.
          if (AppScope.maybeOf(context)?.assistantVehicleId == _vehicleId)
            AskAssistantButton(
              source: 'vehicle_health_history',
              compact: true,
              attachments: (c, language) => [
                for (final record in _records.take(5))
                  if (record['id'] is String)
                    c.assistantSessionAttachment(
                        record['id'] as String, language),
              ],
              promptAr: 'قارن بين آخر جلسات الفحص: هل تحسنت حالة مركبتي أم '
                  'ظهرت مشكلات جديدة؟',
              promptEn: 'Compare my latest scan sessions: has my vehicle '
                  'improved or have new problems appeared?',
            ),
          IconButton(
              tooltip: 'تحديث السجل',
              onPressed: _loading ? null : () => _load(reset: true),
              icon: const Icon(Icons.refresh)),
        ]),
        body: RefreshIndicator(
          onRefresh: () => _load(reset: true),
          child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: kScreenPadding,
              children: [
                DiagCard(
                  title: widget.vehicle.name,
                  subtitle: [
                    widget.vehicle.make,
                    widget.vehicle.model,
                    widget.vehicle.year?.toString(),
                  ].whereType<String>().join(' • '),
                  icon: Icons.directions_car_filled_rounded,
                  child: DiagInfoRow(
                      label: 'رقم الهيكل (VIN)',
                      value: widget.vehicle.vin,
                      ltr: true),
                ),
                const DiagNotice(
                  icon: Icons.public_rounded,
                  color: AppColors.warning,
                  message: 'السجل البعيد عام حالياً ولا يتمتع بخصوصية حساب.',
                ),
                const SizedBox(height: AppSpace.md),
                // المقارنة تقرأ الفحوص المحفوظة في الهاتف للمركبة الحالية.
                if (AppScope.maybeOf(context)?.assistantVehicleId == _vehicleId)
                  const CompareScansButton(),
                // المقارنة بين الجلسات موجودة في «التحليل الذكي للجلسات»
                // (اختيار متعدد + جدول مقارنة) — نصل إليها بدل تكرارها.
                if (_records.length >= 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.md),
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => AiAnalysisScreen(
                                    initialSelection: [
                                      for (final record in _records.take(2))
                                        if (record['id'] is String)
                                          record['id'] as String,
                                    ],
                                  ))),
                      icon: const Icon(Icons.compare_arrows_rounded),
                      label: const Text('مقارنة الجلسات وتحليلها'),
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.md),
                    child: ErrorBanner(
                      message: 'تعذر تحميل السجل: $_error',
                      // فشل «عرض المزيد» يعيد المحاولة للصفحة نفسها دون مسح
                      // ما حُمِّل سابقاً.
                      onRetry: _loading
                          ? null
                          : () => _load(reset: _records.isEmpty),
                    ),
                  ),
                if (!_loading && _error == null && _records.isEmpty)
                  EmptyState.kind(
                    StateKind.empty,
                    title: 'لا توجد جلسات محفوظة على الخادم',
                    message: 'احفظ جلسة فحص على الخادم من شاشة الصحة لتظهر '
                        'هنا مع تفاصيلها وتحليلها.',
                  ),
                ..._records.map((record) => MotionEntrance(
                    key: ValueKey(record['id']),
                    child: _SessionCard(
                      record: record,
                      onTap: record['id'] is! String
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => DiagnosticRecordDetailsScreen(
                                    vehicleId: _vehicleId,
                                    scanId: record['id'] as String,
                                    repository: widget.repository),
                              )),
                    ))),
                if (_loading) ...[
                  Semantics(
                      label: 'جارٍ تحميل السجل',
                      child: const MotionSkeleton(height: 72)),
                  const SizedBox(height: 8),
                  const MotionSkeleton(height: 72),
                ],
                if (!_loading && _error == null && _more && _records.isNotEmpty)
                  OutlinedButton(
                      onPressed: _load, child: const Text('عرض المزيد')),
              ]),
        ),
      );
}

/// بطاقة جلسة في الخط الزمني: الوقت بصيغة مقروءة + عدد الأكواد بأيقونة.
class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.record, this.onTap});

  final Map<String, dynamic> record;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final codes =
        record['dtcCodes'] is List ? (record['dtcCodes'] as List).length : 0;
    final started = DateTime.tryParse('${record['startedAt'] ?? ''}');
    final tone = codes > 0 ? StatusTone.warning : StatusTone.healthy;
    final mode = '${record['mode'] ?? ''}';
    final status = '${record['status'] ?? ''}';
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.sm + 2),
      child: ListTile(
        minVerticalPadding: AppSpace.md,
        leading: Icon(tone.icon, color: tone.color(palette)),
        title: Text(
          started == null
              ? '$mode • $status'
              : formatRecordTime(started.toLocal()),
          style: TextStyle(
              fontSize: AppFontSize.bodySmall,
              fontWeight: FontWeight.w700,
              color: palette.text),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: AppSpace.xs),
          child: Wrap(
            spacing: AppSpace.sm - 2,
            runSpacing: AppSpace.xs,
            children: [
              DiagTag(
                label: codes == 0 ? 'لا أكواد' : '$codes كود',
                color: tone.color(palette),
                icon: Icons.qr_code_2_rounded,
              ),
              if (mode.isNotEmpty || status.isNotEmpty)
                DiagTag(
                  label: [mode, status].where((v) => v.isNotEmpty).join(' • '),
                  color: palette.textMuted,
                ),
            ],
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

class DiagnosticRecordDetailsScreen extends StatefulWidget {
  const DiagnosticRecordDetailsScreen(
      {super.key,
      required this.vehicleId,
      required this.scanId,
      required this.repository,
      this.aiService = const UnavailableRecordAiAnalysisService()});
  final String vehicleId;
  final String scanId;
  final RemoteHealthRecordRepository repository;
  final RecordAiAnalysisService aiService;
  @override
  State<DiagnosticRecordDetailsScreen> createState() =>
      _DiagnosticRecordDetailsScreenState();
}

class _DiagnosticRecordDetailsScreenState
    extends State<DiagnosticRecordDetailsScreen> {
  Map<String, dynamic>? _record;
  String? _error;
  bool _busy = false;

  /// خدمة الحساب الحالي، أو الافتراضية خارج شجرة التطبيق.
  DtcAnalysisService get _analysisService =>
      context
          .getInheritedWidgetOfExactType<AppScope>()
          ?.controller
          .dtcAnalysisService ??
      DtcAnalysisService();
  bool _aiLoading = false;
  String? _aiError;
  RecordAiAnalysis? _aiAnalysis;

  bool get _arabic => Localizations.localeOf(context).languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data =
          await widget.repository.getScanData(widget.vehicleId, widget.scanId);
      if (!mounted) return;
      if (data == null ||
          data['id'] != widget.scanId ||
          data['vehicleId'] != widget.vehicleId) {
        throw StateError('السجل غير موجود أو لا يطابق المركبة.');
      }
      final saved = widget.aiService.savedAnalysis(data);
      if (saved != null &&
          (saved.vehicleId != widget.vehicleId ||
              saved.recordId != widget.scanId)) {
        throw StateError('Saved analysis does not match the selected record.');
      }
      setState(() {
        _record = data;
        _aiAnalysis = saved;
        _aiError = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _analyzeRecordWithAi() async {
    final record = _record;
    if (record == null || _busy || _aiLoading) return;
    setState(() {
      _aiLoading = true;
      _aiError = null;
    });
    try {
      final request = RecordAiAnalysisRequest(
          vehicleId: widget.vehicleId,
          recordId: widget.scanId,
          language: _arabic ? 'ar' : 'en',
          record: record);
      final result = await widget.aiService.analyze(request);
      if (result.vehicleId != widget.vehicleId ||
          result.recordId != widget.scanId ||
          result.sections.isEmpty) {
        throw StateError('Invalid or mismatched AI analysis response.');
      }
      if (mounted) setState(() => _aiAnalysis = result);
    } on RecordAiUnavailableException {
      if (mounted) {
        setState(() => _aiError = _arabic
            ? 'تحليل السجل بالذكاء الاصطناعي غير متاح حالياً؛ يلزم ربط خدمة الخلفية أولاً.'
            : 'AI record analysis is unavailable until the backend integration is configured.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _aiError = _arabic
            ? 'تعذر تحليل السجل. يرجى المحاولة مرة أخرى.'
            : 'Unable to analyze this record. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _aiLoading = false);
    }
  }

  Future<void> _analyze() async {
    final current = _record;
    if (current == null || _busy) return;
    final codes =
        (current['dtcCodes'] is List ? current['dtcCodes'] as List : const [])
            .whereType<String>()
            .toList();
    if (codes.isEmpty) {
      setState(() => _error = 'لا توجد أكواد محفوظة لتحليلها.');
      return;
    }
    final version = current['updatedAt'];
    if (version is! String || version.isEmpty) {
      setState(() => _error = 'لا يتوفر إصدار السجل المطلوب لحفظ التحليل.');
      return;
    }
    final service = _analysisService;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final analysis = await service.analyzeCodes(codes);
      final updated = await widget.repository.updateScanAnalysis(
          widget.vehicleId, widget.scanId, version, analysis.toJson());
      if (!mounted) return;
      if (updated['id'] != widget.scanId ||
          updated['vehicleId'] != widget.vehicleId) {
        throw StateError('استجابة تحليل غير مطابقة للسجل.');
      }
      setState(() => _record = updated);
    } catch (error) {
      if (mounted) {
        setState(() =>
            _error = 'تعذر حفظ التحليل؛ حدّث السجل عند حدوث تعارض: $error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pdf({required bool share}) async {
    final data = _record;
    if (data == null || _busy) return;
    if (data['startedAt'] is! String ||
        DateTime.tryParse(data['startedAt'] as String) == null) {
      setState(
          () => _error = 'وقت الفحص المحفوظ غير صالح؛ تعذر إنشاء تقرير موثوق.');
      return;
    }
    final scan = DiagnosticScanSession.fromJson(data);
    final snapshot = data['vehicleSnapshot'] is Map
        ? data['vehicleSnapshot'] as Map
        : const {};
    final readings = data['sensorReadings'] is List
        ? data['sensorReadings'] as List
        : const [];
    final metrics = <String, String>{};
    for (final item in readings.whereType<Map>()) {
      if (item['key'] != null && item['value'] is num) {
        metrics['${item['key']}'] = '${item['value']} ${item['unit'] ?? ''}';
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final allCodes = {...scan.dtcCodes, ...scan.freezeFrameCodes}.toList();
      var reportAnalysis = scan.dtcAnalysis == null
          ? null
          : DtcAnalysisResult.fromJson(scan.dtcAnalysis!);
      final missing = allCodes.where((code) {
        final fault = reportAnalysis?.faultForCode(code);
        return fault == null || fault.failed;
      }).toList();
      String? analysisError;
      if (missing.isNotEmpty) {
        try {
          reportAnalysis = await _analysisService
              .completeCodes(allCodes, reportAnalysis);
        } catch (error) {
          analysisError = '$error';
        }
        if (!mounted) return;
        if (analysisError != null ||
            allCodes.any((code) {
              final fault = reportAnalysis?.faultForCode(code);
              return fault == null || fault.failed;
            })) {
          final proceed = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                    title: const Text('بعض شروحات الأعطال غير متاحة'),
                    content: Text(
                        'يمكنك المحاولة مجدداً أو إنشاء التقرير بالبيانات المتاحة. ${analysisError ?? ''}'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('إلغاء وإعادة المحاولة')),
                      FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('المتابعة بالمتاح'))
                    ],
                  ));
          if (!mounted || proceed != true) return;
        }
      }
      final bytes = await DiagnosticReportService().build(DiagnosticReportData(
        vehicleLabel: snapshot['vehicle_name']?.toString(),
        vin: scan.vin,
        scannedAt: scan.completedAt ?? scan.startedAt,
        dtcCodes: allCodes,
        freezeFrameCodes: scan.freezeFrameCodes,
        milStatus: null,
        recordedMilOn: scan.milOn,
        recordedDtcCount: scan.dtcCount,
        recordedReadiness: data['readinessIncomplete'] is List
            ? scan.readinessIncomplete
            : null,
        liveMetrics: metrics,
        analysis: reportAnalysis,
        supplementalData: {'السجل التشخيصي المحفوظ': data},
      ));
      if (share) {
        await Printing.sharePdf(
            bytes: bytes, filename: 'diagnostic-report.pdf');
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes);
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر إنشاء التقرير: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// خلاصة عطل من تحليل محفوظ (قديم أو جديد) — بلا طلب شبكة.
  FaultInsight _savedInsight(Map<dynamic, dynamic> raw) {
    final fault = DtcFault.fromJson(Map<String, dynamic>.from(raw));
    return DTCAnalysisResponseMapper(en: FaultStrings.of(context).en).mapFault(
      FaultObservation(code: fault.code),
      fault: fault.failed ? null : fault,
      source: fault.invalidCode
          ? FaultInsightSource.invalidCode
          : fault.failed
              ? FaultInsightSource.unavailable
              : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _record;
    final analysis = data?['dtcAnalysis'];
    return Scaffold(
        appBar: AppBar(title: const Text('تفاصيل التقرير التشخيصي'), actions: [
          // §11: تفاصيل جلسة الفحص ← المساعد مع هذه الجلسة.
          if (AppScope.maybeOf(context)?.assistantVehicleId == widget.vehicleId)
            AskAssistantButton(
              source: 'diagnostic_session_details',
              compact: true,
              attachments: (c, language) =>
                  [c.assistantSessionAttachment(widget.scanId, language)],
              promptAr: 'اشرح نتيجة جلسة الفحص هذه باستخدام سجل مركبتي.',
              promptEn: 'Explain this scan session using my vehicle history.',
            ),
          IconButton(
              tooltip: 'تحديث',
              onPressed: _busy || _aiLoading ? null : _load,
              icon: const Icon(Icons.refresh)),
        ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_busy) ...[
            const LinearProgressIndicator(),
            if (data == null) const MotionSkeleton(height: 90),
          ],
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (data != null) ...[
            Text('الجلسة: ${data['id']}'),
            Text('الوقت: ${data['startedAt'] ?? 'غير متاح'}'),
            Text('الحالة: ${data['status'] ?? 'غير متاح'}'),
            Text('VIN: ${data['vin'] ?? 'غير متاح'}'),
            for (final field in [
              'vehicleSnapshot',
              'dtcCodes',
              'freezeFrameCodes',
              'sensorReadings',
              'modules',
              'rawRecords',
              'unavailable'
            ])
              if (data[field] != null)
                ExpansionTile(title: Text(field), children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text('${data[field]}'),
                    ),
                  ),
                ]),
            const SizedBox(height: 12),
            Text('التحليل التشخيصي',
                style: Theme.of(context).textTheme.titleMedium),
            if (analysis is Map) ...[
              Text('${analysis['title'] ?? ''}'),
              Text('${analysis['description'] ?? ''}'),
              if (analysis['faults'] is List)
                ...(analysis['faults'] as List)
                    .whereType<Map>()
                    .map((fault) => Card(
                            child: ExpansionTile(
                          title: Text(
                              '${fault['code'] ?? ''} • ${fault['title'] ?? fault['error'] ?? ''}'),
                          subtitle: Text('${fault['severity'] ?? ''}'),
                          children: [
                            // الخلاصة أولاً، ثم كل الحقول المحفوظة كما هي.
                            DiagnosticFaultCard(
                              insight: _savedInsight(fault),
                              embedded: true,
                              showDetails: false,
                              margin: const EdgeInsets.all(AppSpace.sm),
                            ),
                            for (final key in [
                              'description',
                              'meaning',
                              'possibleCauses',
                              'possibleSymptoms',
                              'diagnosticSteps',
                              'solutions',
                              'error'
                            ])
                              if (fault[key] != null)
                                ListTile(
                                    title: Text(key),
                                    subtitle: Text('${fault[key]}'))
                          ],
                        ))),
            ] else
              const Text('لا يوجد تحليل محفوظ لهذه الجلسة.'),
            OutlinedButton(
                onPressed: _busy || _aiLoading ? null : _analyze,
                child: Text(analysis == null
                    ? 'تحليل أكواد الأعطال'
                    : 'إعادة تحليل أكواد الأعطال')),
            OutlinedButton(
                onPressed:
                    _busy || _aiLoading ? null : () => _pdf(share: false),
                child: const Text('طباعة تقرير PDF')),
            OutlinedButton(
                onPressed: _busy || _aiLoading ? null : () => _pdf(share: true),
                child: const Text('مشاركة أو حفظ PDF')),
            const SizedBox(height: 20),
            Text(
                _arabic ? 'التحليل الذكي لسجل الفحص' : 'AI Diagnostic Analysis',
                style: Theme.of(context).textTheme.titleMedium),
            Text(_arabic
                ? 'يمكنك تحليل سجل الفحص باستخدام الذكاء الاصطناعي لتحديد الأسباب المحتملة للأعطال والعلاقة بينها والحصول على توصيات للفحص والإصلاح.'
                : 'Analyze this diagnostic record using artificial intelligence to identify potential root causes, relationships between detected faults, and recommended diagnostic procedures.'),
            const SizedBox(height: 8),
            if (_aiLoading) ...[
              const LinearProgressIndicator(),
              Text(_arabic
                  ? 'جاري تحليل سجل الفحص وتحديد الأسباب المحتملة للأعطال، يرجى الانتظار...'
                  : 'Analyzing your diagnostic record. Please wait...'),
            ],
            if (_aiError != null)
              Text(_aiError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (_aiAnalysis != null) ...[
              Text(_arabic
                  ? 'تحليل مولّد بالذكاء الاصطناعي؛ الأسباب المقترحة تحتاج إلى التحقق.'
                  : 'AI-generated analysis; suggested causes require verification.'),
              for (final section in _aiAnalysis!.sections)
                MotionEntrance(
                    child: Card(
                        child: ExpansionTile(
                            title: Text(section.title),
                            initiallyExpanded: true,
                            children: [
                      for (final item in section.content)
                        Padding(
                            padding: const EdgeInsets.all(12),
                            child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(item,
                                    textDirection: _arabic
                                        ? TextDirection.rtl
                                        : TextDirection.ltr)))
                    ]))),
            ],
            OutlinedButton.icon(
                onPressed: _busy || _aiLoading ? null : _analyzeRecordWithAi,
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(_aiAnalysis == null
                    ? (_arabic
                        ? 'تحليل السجل بالذكاء الاصطناعي'
                        : 'Analyze Record with AI')
                    : (_arabic
                        ? 'إعادة التحليل بالذكاء الاصطناعي'
                        : 'Regenerate Analysis'))),
          ],
        ]));
  }
}
