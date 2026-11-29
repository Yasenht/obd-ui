import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/dtc_analysis.dart';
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
  });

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
}

const double _pageContentWidth = 595.28 - 36 - 36; // 523.28pt
const double _cardInnerWidth = _pageContentWidth - 28; // بطاقة بحشو 14

class DiagnosticReportService {
  TtfParser? _regularMetrics;
  TtfParser? _boldMetrics;

  Future<Uint8List> build(DiagnosticReportData data) async {
    final regularBytes =
        await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final boldBytes = await rootBundle.load('assets/fonts/Amiri-Bold.ttf');
    final regular = pw.Font.ttf(regularBytes);
    final bold = pw.Font.ttf(boldBytes);
    _regularMetrics = TtfParser(regularBytes);
    _boldMetrics = TtfParser(boldBytes);

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      title: 'تقرير تشخيص المركبة — DriveScope',
      author: 'DriveScope',
    );

    doc.addPage(
      pw.MultiPage(
        maxPages: 1000,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 30, 36, 40),
        footer: (context) => _footer(context),
        build: (context) => [
          _header(data),
          pw.SizedBox(height: 14),
          _KeepTogether(_vehicleSection(data)),
          pw.SizedBox(height: 14),
          _KeepTogether(_statusSection(data)),
          pw.SizedBox(height: 14),
          ..._dtcSection(data),
          pw.SizedBox(height: 14),
          _KeepTogether(_freezeFrameSection(data)),
          pw.SizedBox(height: 14),
          _KeepTogether(_liveSection(data)),
          pw.SizedBox(height: 14),
          ..._faultsSections(data),
          ..._supplementalSections(data.supplementalData),
          pw.SizedBox(height: 14),
          ..._recommendationsSection(data),
          pw.SizedBox(height: 14),
          _KeepTogether(_disclaimer()),
        ],
      ),
    );

    return doc.save();
  }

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
          pw.Text(
            _t(_formatDateTime(data.scannedAt)),
            style: pw.TextStyle(fontSize: 10.5, color: PdfColors.white),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                _t('DriveScope — تقرير تشخيص المركبة'),
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 18,
                  color: PdfColors.white,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                _t('نتائج فحص OBD-II الفعلي عبر جهاز التشخيص'),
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
            <String>['المركبة', data.vehicleLabel ?? 'غير محددة'],
            <String>[
              'رقم الهيكل (VIN)',
              vin ?? 'غير متوفر — لم يُقرأ من الجهاز'
            ],
            <String>['تاريخ ووقت الفحص', _formatDateTime(data.scannedAt)],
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
        'المعاني بحسب الشركة الصانعة وطراز السيارة.',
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
