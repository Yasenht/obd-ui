import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/diagnostic_scan.dart';
import '../models/dtc_analysis.dart';
import '../models/vehicle_health.dart';
import '../obd_protocol.dart';
import 'arabic_shaper.dart';

class _KeepTogether extends pw.SingleChildWidget {
  _KeepTogether(pw.Widget child) : super(child: child);

  static const double _maxKeepHeight = 720;

  bool _spanning = false;

  @override
  void layout(
    pw.Context context,
    pw.BoxConstraints constraints, {
    bool parentUsesSize = false,
  }) {
    super.layout(context, constraints, parentUsesSize: parentUsesSize);
    final height = box?.height ?? 0;
    if (!_spanning) {
      if (height > _maxKeepHeight) _spanning = true;
    } else {
      final more = child is pw.SpanningWidget &&
          (child as pw.SpanningWidget).hasMoreWidgets;
      if (!more) _spanning = false;
    }
  }

  @override
  bool get canSpan => _spanning;

  @override
  void paint(pw.Context context) {
    super.paint(context);
    paintChild(context);
  }
}

class DiagnosticReportData {
  const DiagnosticReportData({
    required this.vehicleLabel,
    required this.vin,
    required this.scannedAt,
    required this.dtcCodes,
    required this.freezeFrameCodes,
    required this.milStatus,
    required this.liveMetrics,
    required this.analysis,
    this.recordedMilOn,
    this.recordedDtcCount,
    this.recordedReadiness,
    this.supplementalData = const <String, dynamic>{},
    this.reportId,
    this.deviceName,
    this.firmwareLabel,
    this.odometerKm,
    this.odometerSource,
    this.systems = const <SystemScanStatus>[],
    this.scannedDtcs = const <ScannedDtc>[],
    this.freezeFrames = const <FreezeFrameRecord>[],
    this.healthScoreLine,
    this.scanCompletenessLabel,
    this.extraSections = const <ReportSection>[],
    this.title,
    this.subtitle,
  });

  /// تقرير لا يخص مركبة واحدة (الأسطول): عنوانه هنا، وبلا قسم المركبة.
  final String? title;
  final String? subtitle;

  final String? vehicleLabel;

  final String? vin;

  final DateTime scannedAt;

  final List<String> dtcCodes;

  final List<String> freezeFrameCodes;

  final MilStatus? milStatus;
  final bool? recordedMilOn;
  final int? recordedDtcCount;
  final List<String>? recordedReadiness;

  final Map<String, String> liveMetrics;

  final DtcAnalysisResult? analysis;

  /// Original recorded health/session data; no live values are looked up here.
  final Map<String, dynamic> supplementalData;

  /// رقم تعريف التقرير (يُولَّد إن لم يُمرَّر).
  final String? reportId;
  final String? deviceName;
  final String? firmwareLabel;
  final double? odometerKm;

  /// 'ecu' | 'manual' | 'estimated' — يُطبع مع القيمة دائماً.
  final String? odometerSource;

  /// حالة كل نظام من الفحص الشامل (الأنظمة غير المفحوصة تُذكر صراحة).
  final List<SystemScanStatus> systems;

  /// الأكواد بحالتها (مخزّن/معلّق/دائم) ووحدة التحكم المبلّغة.
  final List<ScannedDtc> scannedDtcs;

  /// إطارات التجميد الحقيقية (Mode 02) بقيمها.
  final List<FreezeFrameRecord> freezeFrames;

  /// سطر تقييم الصحة (مع مصدره وثقته) إن توفر.
  final String? healthScoreLine;
  final String? scanCompletenessLabel;

  /// أقسام إضافية يجهزها المستدعي (تحليل ذكي، صيانة، خط أساس، مقارنة).
  final List<ReportSection> extraSections;
}

/// أنواع التقارير (§15.1).
enum ReportType {
  quick,
  comprehensive,
  dtc,
  aiAnalysis,
  multiSession,
  vehicleHealth,
  maintenance,
  baseline,
  prePostRepair,
}

extension ReportTypeX on ReportType {
  String get label {
    switch (this) {
      case ReportType.quick:
        return 'تقرير تشخيص سريع';
      case ReportType.comprehensive:
        return 'تقرير تشخيص شامل';
      case ReportType.dtc:
        return 'تقرير أكواد الأعطال';
      case ReportType.aiAnalysis:
        return 'تقرير التحليل الذكي';
      case ReportType.multiSession:
        return 'تقرير مقارنة جلسات متعددة';
      case ReportType.vehicleHealth:
        return 'تقرير صحة المركبة';
      case ReportType.maintenance:
        return 'تقرير الصيانة';
      case ReportType.baseline:
        return 'تقرير خط الأساس الصحي';
      case ReportType.prePostRepair:
        return 'تقرير مقارنة قبل/بعد الإصلاح';
    }
  }

  /// هل يعتمد التقرير على فحص أعطال سابق؟
  bool get needsScan =>
      this == ReportType.quick ||
      this == ReportType.comprehensive ||
      this == ReportType.dtc;
}

/// ما يُضمَّن في التقرير (§15.9 "Selection of Information to Include").
class ReportOptions {
  const ReportOptions({
    required this.type,
    this.maskVin = false,
    this.hideVehicleName = false,
    this.includeSummary = true,
    this.includeSystems = true,
    this.includeFreezeFrames = true,
    this.includeLiveData = true,
    this.includeExplanations = true,
    this.includeHistory = false,
    this.includeRecommendations = true,
  });

  factory ReportOptions.forType(ReportType type) {
    switch (type) {
      case ReportType.quick:
        return const ReportOptions(
          type: ReportType.quick,
          includeSystems: false,
          includeFreezeFrames: false,
          includeExplanations: false,
        );
      case ReportType.comprehensive:
        return const ReportOptions(
            type: ReportType.comprehensive, includeHistory: true);
      case ReportType.dtc:
        return const ReportOptions(
            type: ReportType.dtc, includeSystems: false, includeLiveData: false);
      case ReportType.vehicleHealth:
        return const ReportOptions(
          type: ReportType.vehicleHealth,
          includeFreezeFrames: false,
          includeExplanations: false,
          includeHistory: true,
        );
      case ReportType.aiAnalysis:
      case ReportType.multiSession:
      case ReportType.maintenance:
      case ReportType.baseline:
      case ReportType.prePostRepair:
        return ReportOptions(
          type: type,
          includeSystems: false,
          includeFreezeFrames: false,
          includeLiveData: false,
          includeExplanations: false,
        );
    }
  }

  final ReportType type;
  final bool maskVin;
  final bool hideVehicleName;
  final bool includeSummary;
  final bool includeSystems;
  final bool includeFreezeFrames;
  final bool includeLiveData;
  final bool includeExplanations;
  final bool includeHistory;
  final bool includeRecommendations;

  ReportOptions copyWith({
    bool? maskVin,
    bool? hideVehicleName,
    bool? includeSummary,
    bool? includeSystems,
    bool? includeFreezeFrames,
    bool? includeLiveData,
    bool? includeExplanations,
    bool? includeHistory,
    bool? includeRecommendations,
  }) =>
      ReportOptions(
        type: type,
        maskVin: maskVin ?? this.maskVin,
        hideVehicleName: hideVehicleName ?? this.hideVehicleName,
        includeSummary: includeSummary ?? this.includeSummary,
        includeSystems: includeSystems ?? this.includeSystems,
        includeFreezeFrames: includeFreezeFrames ?? this.includeFreezeFrames,
        includeLiveData: includeLiveData ?? this.includeLiveData,
        includeExplanations: includeExplanations ?? this.includeExplanations,
        includeHistory: includeHistory ?? this.includeHistory,
        includeRecommendations:
            includeRecommendations ?? this.includeRecommendations,
      );
}

/// قسم عام يجهزه المستدعي: فقرات و/أو جدول.
class ReportSection {
  const ReportSection({
    required this.title,
    this.paragraphs = const <String>[],
    this.headers = const <String>[],
    this.rows = const <List<String>>[],
  });

  final String title;
  final List<String> paragraphs;
  final List<String> headers;
  final List<List<String>> rows;
}

/// إخفاء VIN: الأحرف الثلاثة الأولى (WMI) وآخر 4 فقط.
String maskVinForReport(String vin) {
  final value = vin.trim();
  if (value.length < 8) return '•••';
  return '${value.substring(0, 3)}${'•' * (value.length - 7)}${value.substring(value.length - 4)}';
}

const double _pageContentWidth = 595.28 - 36 - 36; // 523.28pt
const double _cardInnerWidth = _pageContentWidth - 28; // بطاقة بحشو 14

class DiagnosticReportService {
  TtfParser? _regularMetrics;
  TtfParser? _boldMetrics;

  Future<Uint8List> build(
    DiagnosticReportData data, {
    ReportOptions options = const ReportOptions(
      type: ReportType.comprehensive,
      includeHistory: true,
    ),
  }) async {
    final regularBytes =
        await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final boldBytes = await rootBundle.load('assets/fonts/Amiri-Bold.ttf');
    final regular = pw.Font.ttf(regularBytes);
    final bold = pw.Font.ttf(boldBytes);
    _regularMetrics = TtfParser(regularBytes);
    _boldMetrics = TtfParser(boldBytes);
    _options = options;
    _reportId = data.reportId ??
        'DS-${DateTime.now().toUtc().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';
    _createdAt = DateTime.now();

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      title: '${options.type.label} — DriveScope',
      author: 'DriveScope',
    );

    final scanBased = options.type.needsScan ||
        options.type == ReportType.vehicleHealth ||
        data.dtcCodes.isNotEmpty;
    doc.addPage(
      pw.MultiPage(
        maxPages: 1000,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 30, 36, 40),
        footer: (context) => _footer(context),
        build: (context) => [
          _header(data),
          pw.SizedBox(height: 14),
          if (data.title == null) ...[
            _KeepTogether(_vehicleSection(data)),
            pw.SizedBox(height: 14),
          ],
          if (options.includeSummary && scanBased) ...[
            _KeepTogether(_summarySection(data)),
            pw.SizedBox(height: 14),
          ],
          if (scanBased) ...[
            _KeepTogether(_statusSection(data)),
            pw.SizedBox(height: 14),
            ..._dtcSection(data),
            pw.SizedBox(height: 14),
          ],
          if (options.includeSystems && data.systems.isNotEmpty) ...[
            ..._systemsSection(data),
            pw.SizedBox(height: 14),
          ],
          if (options.includeFreezeFrames && scanBased) ...[
            ..._freezeFrameSections(data),
            pw.SizedBox(height: 14),
          ],
          if (options.includeLiveData && scanBased) ...[
            _KeepTogether(_liveSection(data)),
            pw.SizedBox(height: 14),
          ],
          if (options.includeExplanations) ..._faultsSections(data),
          for (final section in data.extraSections) ...[
            ..._extraSection(section),
            pw.SizedBox(height: 14),
          ],
          if (options.includeHistory)
            ..._supplementalSections(data.supplementalData),
          if (options.includeRecommendations && scanBased) ...[
            pw.SizedBox(height: 14),
            ..._recommendationsSection(data),
          ],
          pw.SizedBox(height: 14),
          _KeepTogether(_disclaimer()),
        ],
      ),
    );

    return doc.save();
  }

  ReportOptions _options = const ReportOptions(type: ReportType.comprehensive);
  String _reportId = '';
  DateTime _createdAt = DateTime.now();

  String _t(String text) => shapeArabic(text);

  /// عرض نص مشكَّل بالنقاط (من مقاييس الخط نفسها التي
  /// يستخدمها محرك pdf) لاستخدامها في كسر الأسطر يدوياً.
  /// [TtfParser.advanceWidth] منسوب مسبقاً لوحدة الخط
  /// (جزء من وحدة em) فيُضرب في حجم الخط مباشرة.
  double _textWidth(String text,
      {required double fontSize, bool bold = false}) {
    final parser = bold ? _boldMetrics! : _regularMetrics!;
    var width = 0.0;
    for (final code in text.runes) {
      final glyph = parser.charToGlyphIndexMap[code];
      if (glyph == null) continue;
      final metrics = parser.glyphInfoMap[glyph];
      if (metrics == null) continue;
      width += metrics.advanceWidth * fontSize;
    }
    return width;
  }

  String _flow(
    String text, {
    required double maxWidth,
    required double fontSize,
    bool bold = false,
  }) {
    final spaceWidth = _textWidth(' ', fontSize: fontSize, bold: bold);
    final lines = <String>[];
    for (final paragraph in text.split('\n')) {
      var current = <String>[];
      var accumulated = 0.0; // مجموع الكلمات + فراغ بعد كل كلمة
      for (final word in paragraph.split(' ')) {
        final wordWidth = _textWidth(word, fontSize: fontSize, bold: bold);
        if (wordWidth > maxWidth) {
          if (current.isNotEmpty) {
            lines.add(_t(current.join(' ')));
            current = <String>[];
            accumulated = 0;
          }
          var segment = '';
          for (final rune in word.runes) {
            final character = String.fromCharCode(rune);
            if (segment.isNotEmpty &&
                _textWidth('$segment$character',
                        fontSize: fontSize, bold: bold) >
                    maxWidth) {
              lines.add(_t(segment));
              segment = '';
            }
            segment += character;
          }
          if (segment.isNotEmpty) {
            current.add(segment);
            accumulated = _textWidth(segment, fontSize: fontSize, bold: bold) +
                spaceWidth;
          }
          continue;
        }
        if (current.isNotEmpty && accumulated + wordWidth > maxWidth) {
          lines.add(_t(current.join(' ')));
          current = <String>[];
          accumulated = 0.0;
        }
        current.add(word);
        accumulated += wordWidth + spaceWidth;
      }
      lines.add(_t(current.join(' ')));
    }
    return lines.join('\n');
  }

  pw.Text _paragraph(
    String text, {
    double fontSize = 10.5,
    bool bold = false,
    PdfColor? color,
    double maxWidth = _cardInnerWidth,
  }) {
    return pw.Text(
      _flow(text, maxWidth: maxWidth, fontSize: fontSize, bold: bold),
      style: pw.TextStyle(
        fontSize: fontSize,
        fontWeight: bold ? pw.FontWeight.bold : null,
        color: color,
      ),
      textAlign: pw.TextAlign.right,
    );
  }

  pw.Widget _rtlTable({
    required List<String> headers,
    required List<List<String>> rows,
    required List<double> widths,
    required double headerFontSize,
    required double cellFontSize,
  }) {
    final columnCount = headers.length;
    String cell(String text, int logicalIndex) => _flow(
          text,
          maxWidth: widths[logicalIndex] - 10,
          fontSize: cellFontSize,
        );

    return pw.TableHelper.fromTextArray(
      headers: <String>[
        for (var i = columnCount - 1; i >= 0; i--) _t(headers[i]),
      ],
      data: <List<String>>[
        for (final row in rows)
          <String>[
            for (var i = columnCount - 1; i >= 0; i--) cell(row[i], i),
          ],
      ],
      columnWidths: <int, pw.TableColumnWidth>{
        for (var i = 0; i < columnCount; i++)
          (columnCount - 1 - i): pw.FixedColumnWidth(widths[i]),
      },
      headerStyle: pw.TextStyle(
          fontWeight: pw.FontWeight.bold, fontSize: headerFontSize),
      headerDecoration:
          const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF5F7FA)),
      cellStyle: pw.TextStyle(fontSize: cellFontSize),
      cellAlignment: pw.Alignment.centerRight,
      headerAlignment: pw.Alignment.centerRight,
      border: pw.TableBorder.all(
        color: const PdfColor.fromInt(0xFFDDE6ED),
        width: 0.6,
      ),
    );
  }

  pw.Widget _header(DiagnosticReportData data) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: const pw.BoxDecoration(
        color: PdfColor.fromInt(0xFF526D82),
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                _t(_formatDateTime(data.scannedAt)),
                style: pw.TextStyle(fontSize: 10.5, color: PdfColors.white),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                _reportId,
                style: pw.TextStyle(fontSize: 8.5, color: PdfColors.white),
              ),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                _t('DriveScope — ${data.title ?? _options.type.label}'),
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 18,
                  color: PdfColors.white,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                _t(data.subtitle ??
                    'نتائج فحص OBD-II الفعلي عبر جهاز التشخيص'),
                style: pw.TextStyle(fontSize: 10, color: PdfColors.white),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _sectionTitle(
    String title, {
    PdfColor color = const PdfColor.fromInt(0xFF526D82),
  }) {
    // RTL: الشريط الملون أقصى اليمين ثم العنوان يساره.
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.end,
      children: [
        pw.Text(
          _t(title),
          style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, fontSize: 13.5, color: color),
        ),
        pw.SizedBox(width: 8),
        pw.Container(width: 4, height: 16, color: color),
      ],
    );
  }

  pw.Widget _vehicleSection(DiagnosticReportData data) {
    final vin = data.vin;
    return _sectionCard(
      title: 'معلومات المركبة والفحص',
      children: [
        _rtlTable(
          headers: <String>['البند', 'القيمة'],
          widths: const <double>[170, 325],
          headerFontSize: 11,
          cellFontSize: 11,
          rows: <List<String>>[
            <String>[
              'المركبة',
              _options.hideVehicleName
                  ? 'مخفي بطلب المستخدم'
                  : data.vehicleLabel ?? 'غير محددة'
            ],
            <String>[
              'رقم الهيكل (VIN)',
              vin == null
                  ? 'غير متوفر — لم يُقرأ من الجهاز'
                  : _options.maskVin
                      ? '${maskVinForReport(vin)} (مخفي جزئياً)'
                      : vin
            ],
            <String>[
              'عداد المسافة',
              data.odometerKm == null
                  ? 'غير متوفر'
                  : '${data.odometerKm!.toStringAsFixed(0)} km — المصدر: ${_odometerSourceLabel(data.odometerSource)}'
            ],
            <String>['تاريخ ووقت الفحص', _formatDateTime(data.scannedAt)],
            <String>['تاريخ إنشاء التقرير', _formatDateTime(_createdAt)],
            <String>['رقم التقرير', _reportId],
            <String>['جهاز التشخيص', data.deviceName ?? 'غير متوفر'],
            <String>['إصدار الفيرموير', data.firmwareLabel ?? 'غير متوفر'],
          ],
        ),
      ],
    );
  }

  pw.Widget _statusSection(DiagnosticReportData data) {
    final status = data.milStatus;
    final incomplete = status?.incompleteTests ?? const <MilReadinessTest>[];

    return _sectionCard(
      title: 'حالة النظام وجاهزية الفحص',
      children: [
        _rtlTable(
          headers: <String>['البند', 'الحالة'],
          widths: const <double>[170, 325],
          headerFontSize: 11,
          cellFontSize: 10.5,
          rows: <List<String>>[
            <String>[
              'مصباح العطل (MIL)',
              status == null && data.recordedMilOn == null
                  ? 'غير متوفر — لم تُقرأ حالة 0101'
                  : ((status?.milOn ?? data.recordedMilOn!) ? 'مضاء' : 'مطفأ'),
            ],
            <String>[
              'عدد الأكواد المخزنة',
              status == null && data.recordedDtcCount == null
                  ? 'غير متوفر'
                  : '${status?.dtcCount ?? data.recordedDtcCount}',
            ],
            <String>[
              'جاهزية فحص الانبعاثات (I/M)',
              status == null && data.recordedReadiness != null
                  ? (data.recordedReadiness!.isEmpty
                      ? 'لا توجد اختبارات غير مكتملة في السجل'
                      : 'غير مكتمل: ${data.recordedReadiness!.join('، ')}')
                  : status == null || status.readiness.isEmpty
                      ? 'غير متوفر'
                      : (incomplete.isEmpty
                          ? 'كل الاختبارات مكتملة — جاهز للفحص الرسمي'
                          : 'غير مكتمل: ${incomplete.map((t) => t.name).join('، ')}'),
            ],
          ],
        ),
      ],
    );
  }

  List<pw.Widget> _dtcSection(DiagnosticReportData data) {
    final analysis = data.analysis;
    final rows = <List<String>>[];
    for (final code in data.dtcCodes) {
      final fault = analysis?.faultForCode(code);
      final title = fault?.title?.isNotEmpty == true
          ? fault!.title!
          : (fault?.nameEn?.isNotEmpty == true ? fault!.nameEn! : '—');
      final severity = fault?.severityPercentage;
      final severityText = severity == null ? '—' : '${severity.round()}%';
      rows.add(<String>[code, title, severityText]);
    }

    if (data.scannedDtcs.isNotEmpty) {
      return [
        _sectionTitle('أكواد الأعطال المكتشفة'),
        pw.SizedBox(height: 6),
        _rtlTable(
          headers: <String>['الكود', 'الوصف', 'الحالة', 'وحدة التحكم', 'الشدة'],
          widths: const <double>[60, 185, 90, 70, 90],
          headerFontSize: 10,
          cellFontSize: 9.5,
          rows: <List<String>>[
            for (final item in data.scannedDtcs)
              <String>[
                item.code,
                rows.firstWhere((row) => row[0] == item.code,
                    orElse: () => <String>[item.code, '—', '—'])[1],
                item.state.label,
                item.ecuId.isEmpty ? 'غير محدد' : item.ecuId,
                rows.firstWhere((row) => row[0] == item.code,
                    orElse: () => <String>[item.code, '—', '—'])[2],
              ],
          ],
        ),
      ];
    }
    return [
      _sectionTitle('أكواد الأعطال المكتشفة'),
      if (rows.isEmpty)
        ..._longText('لا توجد أكواد أعطال في بيانات هذا الفحص.')
      else
        for (final row in rows)
          ..._longText('${row[0]} | ${row[1]} | ${row[2]}'),
    ];
  }

  pw.Widget _freezeFrameSection(DiagnosticReportData data) {
    final codes = data.freezeFrameCodes;
    return _sectionCard(
      title: 'إطار التجميد (Freeze Frame — وضع 02)',
      children: [
        if (codes.isEmpty)
          _paragraph(
            'غير متوفر — لم تُقرأ بيانات إطار التجميد في هذا '
            'الفحص (تُقرأ بأمر 02 عند الحاجة).',
            color: PdfColors.grey700,
          )
        else
          _paragraph(
            'الأكواد المرتبطة بإطار التجميد المخزّن لحظة تسجيل العطل: '
            '${codes.join('، ')}',
          ),
      ],
    );
  }

  pw.Widget _liveSection(DiagnosticReportData data) {
    final metrics = data.liveMetrics;
    final rows = <List<String>>[
      for (final entry in metrics.entries) <String>[entry.key, entry.value],
    ];

    return _sectionCard(
      title: 'البيانات الحية المجموعة أثناء الفحص',
      children: [
        if (rows.isEmpty)
          _paragraph(
            'لا توجد قراءات حية محفوظة لحظة الفحص — فعّل '
            '«البيانات الحية» ثم أعد الفحص لتضمينها.',
            color: PdfColors.grey700,
          )
        else
          _rtlTable(
            headers: <String>['المؤشر', 'القيمة'],
            widths: const <double>[260, 235],
            headerFontSize: 11,
            cellFontSize: 10.5,
            rows: rows,
          ),
      ],
    );
  }

  String _odometerSourceLabel(String? source) {
    switch (source) {
      case 'ecu':
        return 'وحدة التحكم (ECU)';
      case 'manual':
        return 'إدخال يدوي';
      case 'estimated':
        return 'تقدير التطبيق';
      default:
        return 'غير معروف';
    }
  }

  pw.Widget _summarySection(DiagnosticReportData data) {
    final states = data.scannedDtcs;
    int countState(DtcState state) => states
        .where((item) => item.state == state)
        .map((item) => item.code)
        .toSet()
        .length;
    var critical = 0;
    for (final code in data.dtcCodes) {
      final fault = data.analysis?.faultForCode(code);
      final severity = (fault?.severity ?? '').toLowerCase();
      if (severity.contains('critical') ||
          severity.contains('حرج') ||
          (fault?.severityPercentage ?? 0) >= 85) {
        critical++;
      }
    }
    final scanned = data.systems
        .where((item) =>
            item.state == SystemScanState.noFaults ||
            item.state == SystemScanState.faultDetected ||
            item.state == SystemScanState.inspectionRequired)
        .length;
    final unavailable = data.systems
        .where((item) =>
            item.state == SystemScanState.unsupported ||
            item.state == SystemScanState.notScanned ||
            item.state == SystemScanState.communicationFailed)
        .map((item) => item.system.label)
        .toList();
    return _sectionCard(
      title: 'ملخص حالة المركبة',
      children: [
        _rtlTable(
          headers: <String>['البند', 'القيمة'],
          widths: const <double>[200, 295],
          headerFontSize: 11,
          cellFontSize: 10.5,
          rows: <List<String>>[
            <String>[
              'تقييم الصحة',
              data.healthScoreLine ?? 'غير متوفر — بيانات غير كافية'
            ],
            if (data.scanCompletenessLabel != null)
              <String>['اكتمال الفحص', data.scanCompletenessLabel!],
            <String>[
              'الأنظمة المفحوصة',
              data.systems.isEmpty
                  ? 'غير متوفر (لم يُنفَّذ فحص شامل)'
                  : '$scanned من ${data.systems.length}'
            ],
            <String>['عدد الأعطال المكتشفة', '${data.dtcCodes.length}'],
            <String>[
              'الأعطال الحرجة',
              data.analysis == null ? 'غير متوفر (لا تحليل)' : '$critical'
            ],
            <String>['الأعطال المعلّقة (Mode 07)', '${countState(DtcState.pending)}'],
            <String>['الأعطال الدائمة (Mode 0A)', '${countState(DtcState.permanent)}'],
            <String>[
              'التغطية التشخيصية',
              data.systems.isEmpty
                  ? 'غير متوفر'
                  : '${(scanned * 100 / data.systems.length).round()}%'
            ],
            <String>[
              'أنظمة غير مفحوصة/غير مدعومة',
              unavailable.isEmpty ? '—' : unavailable.join('، ')
            ],
          ],
        ),
      ],
    );
  }

  List<pw.Widget> _systemsSection(DiagnosticReportData data) {
    return [
      _sectionTitle('حالة أنظمة المركبة'),
      pw.SizedBox(height: 8),
      _rtlTable(
        headers: <String>['النظام', 'الحالة', 'الأكواد', 'التوضيح'],
        widths: const <double>[120, 90, 80, 205],
        headerFontSize: 10.5,
        cellFontSize: 9.5,
        rows: <List<String>>[
          for (final system in data.systems)
            <String>[
              system.system.label,
              system.state.label,
              system.codes.isEmpty ? '—' : system.codes.join('، '),
              system.reason.isEmpty ? '—' : system.reason,
            ],
        ],
      ),
      pw.SizedBox(height: 6),
      ..._longText('ملاحظة: "غير مدعوم" و"لم يُفحص" و"فشل الاتصال" لا تعني '
          'أن النظام سليم — تعني أن حالته غير معروفة من هذا الفحص.'),
    ];
  }

  List<pw.Widget> _freezeFrameSections(DiagnosticReportData data) {
    if (data.freezeFrames.isEmpty) {
      return [_KeepTogether(_freezeFrameSection(data))];
    }
    return [
      for (final frame in data.freezeFrames) ...[
        _sectionTitle('إطار التجميد — ${frame.triggerDtc ?? 'كود غير محدد'}'
            '${frame.ecuId.isEmpty ? '' : ' (ECU ${frame.ecuId})'}'),
        pw.SizedBox(height: 6),
        if (frame.values.isEmpty)
          ..._longText('لم تُقرأ قيم من هذا الإطار.')
        else
          _rtlTable(
            headers: <String>['القراءة لحظة العطل', 'القيمة'],
            widths: const <double>[300, 195],
            headerFontSize: 10.5,
            cellFontSize: 10,
            rows: <List<String>>[
              for (final value in frame.values)
                <String>[value.label, '${value.value} ${value.unit}'],
            ],
          ),
        pw.SizedBox(height: 10),
      ],
    ];
  }

  List<pw.Widget> _extraSection(ReportSection section) {
    return [
      _sectionTitle(section.title),
      pw.SizedBox(height: 6),
      for (final paragraph in section.paragraphs) ..._longText(paragraph),
      if (section.rows.isNotEmpty && section.headers.isNotEmpty)
        _rtlTable(
          headers: section.headers,
          widths: <double>[
            for (var i = 0; i < section.headers.length; i++)
              495 / section.headers.length,
          ],
          headerFontSize: 10,
          cellFontSize: 9.5,
          rows: section.rows,
        ),
    ];
  }

  /// بطاقة قسم موحدة (عنوان + محتوى).
  pw.Widget _sectionCard({
    required String title,
    required List<pw.Widget> children,
    PdfColor? fill,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: fill,
        border: fill == null
            ? pw.Border.all(color: const PdfColor.fromInt(0xFFDDE6ED))
            : null,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _sectionTitle(title),
          pw.SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  List<pw.Widget> _faultsSections(DiagnosticReportData data) {
    final analysis = data.analysis;
    if (data.dtcCodes.isEmpty) {
      return <pw.Widget>[];
    }

    final widgets = <pw.Widget>[];
    var faultsFound = false;

    for (final code in data.dtcCodes) {
      final fault = analysis?.faultForCode(code);
      if (fault == null || fault.failed) {
        widgets.add(_sectionTitle('شرح العطل: $code'));
        widgets.addAll(_longText(fault?.error ?? 'الشرح غير متاح لهذا الكود.'));
        continue;
      }
      faultsFound = true;

      widgets.add(_sectionTitle('شرح العطل: $code'));
      if (fault.title != null) {
        widgets.addAll(_longText('العنوان: ${fault.title}'));
      }
      if (fault.status != null) {
        widgets.addAll(_longText('الحالة: ${fault.status}'));
      }
      if (fault.system != null) {
        widgets.addAll(_longText('النظام: ${fault.system}'));
      }
      if (fault.category != null) {
        widgets.addAll(_longText('الفئة: ${fault.category}'));
      }
      if (fault.type != null) widgets.addAll(_longText('النوع: ${fault.type}'));
      if (fault.nameEn != null) {
        widgets.addAll(_longText('الاسم: ${fault.nameEn}'));
      }
      if (fault.description != null) {
        widgets.addAll(_longText('الوصف: ${fault.description}'));
      }
      if (fault.meaning != null) {
        widgets.addAll(_longText('المعنى: ${fault.meaning}'));
      }
      if (fault.severity != null) {
        widgets.addAll(_longText('الشدة: ${fault.severity}'));
      }
      if (fault.severityPercentage != null) {
        widgets.addAll(_longText('الشدة: ${fault.severityPercentage}%'));
      }
      if (fault.severityExplanation != null) {
        widgets.addAll(_longText('تفسير الشدة: ${fault.severityExplanation}'));
      }
      for (final group in <String, List<String>>{
        'الأسباب المحتملة': fault.possibleCauses,
        'الأعراض المحتملة': fault.possibleSymptoms,
        'خطوات الفحص': fault.diagnosticSteps,
        'الإصلاحات المقترحة': fault.solutions,
      }.entries) {
        if (group.value.isNotEmpty) widgets.addAll(_longText(group.key));
        for (final item in group.value) {
          widgets.addAll(_longText('• $item'));
        }
      }
      if (fault.confidence != null) {
        widgets.addAll(_longText('ثقة التحليل: ${fault.confidence}'));
      }
      widgets.add(pw.SizedBox(height: 12));
    }

    if (!faultsFound) {
      widgets.add(_explanationsUnavailable());
    }
    return widgets;
  }

  List<pw.Widget> _longText(String text) {
    final lines =
        _flow(text, maxWidth: _pageContentWidth - 16, fontSize: 10).split('\n');
    return [
      for (var start = 0; start < lines.length; start += 20)
        pw.Container(
            width: _pageContentWidth,
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Text(lines.skip(start).take(20).join('\n'),
                style: const pw.TextStyle(fontSize: 10),
                textAlign: pw.TextAlign.right))
    ];
  }

  List<pw.Widget> _supplementalSections(Map<String, dynamic> data) {
    final output = <pw.Widget>[];
    void add(String prefix, dynamic value) {
      if (value == null) return;
      if (value is Map) {
        for (final entry in value.entries) {
          add('$prefix / ${entry.key}', entry.value);
        }
      } else if (value is Iterable) {
        var index = 0;
        for (final item in value) {
          add('$prefix / ${++index}', item);
        }
      } else {
        output.addAll(_longText('$prefix: $value'));
      }
    }

    for (final entry in data.entries) {
      if (entry.value == null) continue;
      output.add(pw.SizedBox(height: 10));
      output.add(_sectionTitle(entry.key));
      add(entry.key, entry.value);
    }
    return output;
  }

  pw.Widget _explanationsUnavailable() {
    return _sectionCard(
      title: 'شرح الأعطال',
      children: [
        _paragraph(
          'شرح الأعطال غير متوفر — لم تصل استجابة خدمة '
          'التحليل لحظة توليد التقرير (تُجلب تلقائياً بعد كل فحص).',
          color: PdfColors.grey700,
        ),
      ],
    );
  }

  List<pw.Widget> _recommendationsSection(DiagnosticReportData data) {
    final analysis = data.analysis;
    final actions = <String>[];

    if (analysis != null && data.dtcCodes.isNotEmpty) {
      for (final code in data.dtcCodes) {
        final fault = analysis.faultForCode(code);
        if (fault == null || fault.failed) continue;
        actions.addAll(fault.solutions);
      }
    }

    final status = data.milStatus;
    if (status?.milOn == true) {
      actions.add('مصباح العطل مضاء: افحص الأكواد المسجلة ولا تتجاهل '
          'القيادة الطويلة بهذه الحالة.');
    }
    final incomplete = status?.incompleteTests ?? const <MilReadinessTest>[];
    if (incomplete.isNotEmpty) {
      actions.add('بعض اختبارات جاهزية الانبعاثات غير مكتملة: قُد المركبة '
          'دورات قيادة كاملة قبل فحص I/M الرسمي.');
    }
    if (data.dtcCodes.isEmpty) {
      actions.add('لا توجد أكواد أعطال: استمر بالفحص الدوري كل '
          'ما يعادل فترة عادية للاطمئنان.');
    }

    return [
      _sectionTitle('توصيات الفحص والإصلاح'),
      if (actions.isEmpty)
        ..._longText('لا توجد توصيات متاحة من بيانات هذا الفحص.')
      else
        for (final action in actions) ..._longText('• $action'),
    ];
  }

  pw.Widget _disclaimer() {
    return pw.Container(
      width: _pageContentWidth,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: const PdfColor.fromInt(0xFFC58A32)),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
      ),
      child: _paragraph(
        'تنبيه: هذا التقرير معلوماتي مُولَّد آلياً من قراءات جهاز OBD-II '
        'وتحليل ذكي؛ لا يغني عن التشخيص الفني المعتمد، وقد تختلف '
        'المعاني بحسب الشركة الصانعة وطراز السيارة. يعكس التقرير '
        'المعلومات المتاحة لحظة الفحص فقط؛ البنود الموسومة "غير متوفر" '
        'أو "غير مدعوم" لم تُقرأ ولا تعني السلامة، وتقييم الصحة مؤشر '
        'معلوماتي وليس شهادة بأن المركبة آمنة أو خالية من الأعطال.',
        fontSize: 9.5,
        color: PdfColors.grey800,
        maxWidth: _pageContentWidth - 20,
      ),
    );
  }

  pw.Widget _footer(pw.Context context) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColor.fromInt(0xFFDDE6ED), width: 0.6),
        ),
      ),
      // RTL: رقم الصفحة يسار السطر والعلامة يمينه.
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            _t('صفحة ${context.pageNumber} من ${context.pagesCount}'),
            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
          ),
          pw.Text(
            _t('DriveScope — تقرير تشخيص OBD-II'),
            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime at) {
    final y = at.year.toString().padLeft(4, '0');
    final m = at.month.toString().padLeft(2, '0');
    final d = at.day.toString().padLeft(2, '0');
    final hh = at.hour.toString().padLeft(2, '0');
    final mm = at.minute.toString().padLeft(2, '0');
    return '$y-$m-$d، الساعة $hh:$mm';
  }
}
