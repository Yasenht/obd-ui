import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../controllers/app_scope.dart';
import '../services/report_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_motion.dart';
import '../widgets/common.dart';

/// معاينة تقرير PDF داخل التطبيق (طباعة/مشاركة/حفظ عبر [PdfPreview]).
///
/// تفتح صفحة المعاينة فوراً بحالة تقدّم، ثم تستدعي [build]. إن أعاد null
/// تُعرض رسالة `controller.reportError` (أو رسالة عامة) مع زر إعادة المحاولة —
/// لا يُعرض مستند فارغ أو مختلق أبداً.
Future<void> openPdfPreview(
  BuildContext context, {
  required String title,
  required Future<Uint8List?> Function() build,
  String? fileName,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => ReportPreviewPage(
        title: title,
        build: build,
        fileName: fileName,
      ),
    ),
  );
}

/// اسم ملف افتراضي: `DriveScope-<type>-<yyyy-mm-dd>.pdf`.
String defaultReportFileName(String slug) {
  final now = DateTime.now();
  final date = '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  return 'DriveScope-$slug-$date.pdf';
}

class ReportPreviewPage extends StatefulWidget {
  const ReportPreviewPage({
    super.key,
    required this.title,
    required this.build,
    this.fileName,
  });

  final String title;
  final Future<Uint8List?> Function() build;
  final String? fileName;

  @override
  State<ReportPreviewPage> createState() => _ReportPreviewPageState();
}

class _ReportPreviewPageState extends State<ReportPreviewPage> {
  bool _loading = true;
  Uint8List? _bytes;
  String? _error;

  @override
  void initState() {
    super.initState();
    // التوليد يُخطر المتحكم فوراً (reportGenerating) — لا يجوز ذلك أثناء
    // بناء الصفحة، لذا يبدأ بعد أول إطار.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_run());
    });
  }

  Future<void> _run() async {
    final controller = context.controller;
    setState(() {
      _loading = true;
      _error = null;
      _bytes = null;
    });
    Uint8List? bytes;
    String? failure;
    try {
      bytes = await widget.build();
    } catch (error) {
      failure = 'تعذر توليد التقرير: $error';
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _bytes = bytes;
      _error = bytes == null
          ? (failure ??
              controller.reportError ??
              'تعذر توليد التقرير — لا توجد بيانات كافية أو أُلغي الطلب.')
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final bytes = _bytes;
    Widget body;
    if (_loading) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScanPulse(
                icon: Icons.picture_as_pdf_rounded,
                color: palette.onPrimary,
                semanticsLabel: 'جارٍ توليد التقرير',
              ),
              const SizedBox(height: 16),
              Text(
                'جارٍ توليد التقرير…',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: palette.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'يُبنى التقرير من البيانات المسجّلة فعلاً فقط.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.textMuted),
              ),
            ],
          ),
        ),
      );
    } else if (bytes == null) {
      body = ListView(
        padding: kScreenPadding,
        children: [
          Card(
            child: EmptyState(
              icon: Icons.picture_as_pdf_outlined,
              title: 'تعذر إنشاء التقرير',
              message:
                  FriendlyError.from(_error ?? 'تعذر توليد التقرير.').message,
              action: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => unawaited(_run()),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('إعادة المحاولة'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text('رجوع'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      body = PdfPreview(
        build: (_) async => bytes,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        pdfFileName: widget.fileName ?? defaultReportFileName('report'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: body,
    );
  }
}

// ============================================================
// ورقة خيارات التقرير (الخصوصية + ما يُضمَّن)
// ============================================================

enum _IncludeOption {
  summary,
  systems,
  freezeFrames,
  liveData,
  explanations,
  history,
  recommendations,
}

List<_IncludeOption> _includeOptionsFor(ReportType type) {
  switch (type) {
    case ReportType.quick:
      return const [
        _IncludeOption.summary,
        _IncludeOption.liveData,
        _IncludeOption.recommendations,
      ];
    case ReportType.comprehensive:
      return _IncludeOption.values;
    case ReportType.dtc:
      return const [
        _IncludeOption.summary,
        _IncludeOption.freezeFrames,
        _IncludeOption.explanations,
        _IncludeOption.recommendations,
      ];
    case ReportType.vehicleHealth:
      return const [
        _IncludeOption.summary,
        _IncludeOption.systems,
        _IncludeOption.liveData,
        _IncludeOption.history,
        _IncludeOption.recommendations,
      ];
    case ReportType.aiAnalysis:
      return const [_IncludeOption.summary, _IncludeOption.recommendations];
    case ReportType.multiSession:
      return const [_IncludeOption.history];
    case ReportType.maintenance:
    case ReportType.baseline:
    case ReportType.prePostRepair:
      return const [];
  }
}

String _includeLabel(_IncludeOption option, ReportType type) {
  switch (option) {
    case _IncludeOption.summary:
      return type == ReportType.aiAnalysis ? 'ملخص التحليل' : 'ملخص الفحص';
    case _IncludeOption.systems:
      return 'حالة الأنظمة';
    case _IncludeOption.freezeFrames:
      return 'إطارات التجميد';
    case _IncludeOption.liveData:
      return 'القراءات الحية وقت الفحص';
    case _IncludeOption.explanations:
      return 'شروحات الأعطال';
    case _IncludeOption.history:
      return type == ReportType.multiSession
          ? 'دورة حياة الأكواد (سجل التطبيق)'
          : 'السجل المحفوظ (جلسات، صيانة، تقييم)';
    case _IncludeOption.recommendations:
      return type == ReportType.aiAnalysis
          ? 'أولويات الإصلاح والفحوص الموصى بها'
          : 'التوصيات';
  }
}

bool _includeValue(ReportOptions options, _IncludeOption option) {
  switch (option) {
    case _IncludeOption.summary:
      return options.includeSummary;
    case _IncludeOption.systems:
      return options.includeSystems;
    case _IncludeOption.freezeFrames:
      return options.includeFreezeFrames;
    case _IncludeOption.liveData:
      return options.includeLiveData;
    case _IncludeOption.explanations:
      return options.includeExplanations;
    case _IncludeOption.history:
      return options.includeHistory;
    case _IncludeOption.recommendations:
      return options.includeRecommendations;
  }
}

ReportOptions _withInclude(
    ReportOptions options, _IncludeOption option, bool value) {
  switch (option) {
    case _IncludeOption.summary:
      return options.copyWith(includeSummary: value);
    case _IncludeOption.systems:
      return options.copyWith(includeSystems: value);
    case _IncludeOption.freezeFrames:
      return options.copyWith(includeFreezeFrames: value);
    case _IncludeOption.liveData:
      return options.copyWith(includeLiveData: value);
    case _IncludeOption.explanations:
      return options.copyWith(includeExplanations: value);
    case _IncludeOption.history:
      return options.copyWith(includeHistory: value);
    case _IncludeOption.recommendations:
      return options.copyWith(includeRecommendations: value);
  }
}

/// الخيارات الافتراضية لنوع التقرير في الواجهة (مقارنة الجلسات تضمّن دورة
/// حياة الأكواد افتراضياً لأنها جوهر المقارنة).
ReportOptions defaultReportOptions(ReportType type) {
  final options = ReportOptions.forType(type);
  return type == ReportType.multiSession
      ? options.copyWith(includeHistory: true)
      : options;
}

/// ورقة خيارات التقرير: إخفاء VIN/اسم المركبة وما يُضمَّن حسب النوع.
/// تعيد null عند الإلغاء.
Future<ReportOptions?> showReportOptionsSheet(
  BuildContext context,
  ReportType type, {
  ReportOptions? initial,
}) {
  var options = initial ?? defaultReportOptions(type);
  final includes = _includeOptionsFor(type);
  return showModalBottomSheet<ReportOptions>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final palette = Palette.of(sheetContext);
      return StatefulBuilder(
        builder: (context, setSheetState) {
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                children: [
                  Text(
                    type.label,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppFontSize.title,
                      color: palette.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'اختر ما يظهر في التقرير قبل المعاينة.',
                    style: TextStyle(
                        fontSize: AppFontSize.caption,
                        color: palette.textMuted),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'الخصوصية',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: AppFontSize.bodySmall,
                      color: palette.onPrimary,
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: options.maskVin,
                    title: const Text('إخفاء رقم الهيكل (VIN) جزئياً'),
                    subtitle: const Text('يظهر أول 3 وآخر 4 محارف فقط.'),
                    onChanged: (value) => setSheetState(
                        () => options = options.copyWith(maskVin: value)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: options.hideVehicleName,
                    title: const Text('إخفاء اسم المركبة'),
                    onChanged: (value) => setSheetState(() =>
                        options = options.copyWith(hideVehicleName: value)),
                  ),
                  if (includes.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'المحتوى',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: AppFontSize.bodySmall,
                        color: palette.onPrimary,
                      ),
                    ),
                    for (final option in includes)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _includeValue(options, option),
                        title: Text(_includeLabel(option, type)),
                        onChanged: (value) => setSheetState(() =>
                            options = _withInclude(options, option, value)),
                      ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'محتوى هذا التقرير يُبنى من بياناته المسجّلة كاملة.',
                        style: TextStyle(
                            fontSize: AppFontSize.caption,
                            color: palette.textMuted),
                      ),
                    ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.of(context).pop(options),
                      icon: const Icon(Icons.picture_as_pdf_rounded, size: 19),
                      label: const Text('إنشاء ومعاينة'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
