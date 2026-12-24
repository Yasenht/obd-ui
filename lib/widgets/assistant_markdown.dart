/// عارض Markdown خفيف لردود المساعد الذكي (لا توجد حزمة Markdown في
/// المشروع؛ هذا العارض لا يضيف اعتماداً).
///
/// يدعم: العناوين (#..###)، القوائم النقطية والمرقّمة، الجداول، كتل الكود،
/// الاقتباس، الفاصل، والنص الغامق/المائل/الكود المضمن. الروابط تُعرض نصاً
/// فقط (لا تُفتح). لا HTML ولا تنفيذ لأي محتوى — كل ما يصل يُعرض كنص.
///
/// الاتجاه: لكل كتلة اتجاهها حسب أول حرف قوي (عربي → RTL، لاتيني → LTR)،
/// وأكواد الأعطال (P0300) والأرقام تُعزل باتجاه LTR داخل النص العربي حتى
/// لا يُقلب ترتيبها.
library;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class AssistantMarkdown extends StatefulWidget {
  const AssistantMarkdown(this.data, {super.key, this.fontSize = 13.5});

  final String data;
  final double fontSize;

  static final RegExp _dtc = RegExp(r'\b[PCBU][0-3][0-9A-F]{3}\b');
  static final RegExp _ordered = RegExp(r'^\s*(\d{1,3})[.)]\s+(.*)$');
  static final RegExp _bullet = RegExp(r'^\s*[-*•]\s+(.*)$');
  static final RegExp _heading = RegExp(r'^(#{1,6})\s+(.*)$');
  static final RegExp _rule = RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$');
  static final RegExp _tableSeparator =
      RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$');

  /// اتجاه النص حسب أول حرف قوي.
  static TextDirection directionOf(String text,
      {TextDirection fallback = TextDirection.rtl}) {
    for (final rune in text.runes) {
      if ((rune >= 0x0600 && rune <= 0x06FF) ||
          (rune >= 0x0750 && rune <= 0x077F) ||
          (rune >= 0xFB50 && rune <= 0xFDFF) ||
          (rune >= 0xFE70 && rune <= 0xFEFF)) {
        return TextDirection.rtl;
      }
      if ((rune >= 0x41 && rune <= 0x5A) || (rune >= 0x61 && rune <= 0x7A)) {
        return TextDirection.ltr;
      }
    }
    return fallback;
  }

  @override
  State<AssistantMarkdown> createState() => _AssistantMarkdownState();

  Widget _content(BuildContext context) {
    final palette = Palette.of(context);
    final base = TextStyle(
      fontSize: fontSize,
      height: 1.6,
      color: palette.text,
    );
    final fallback = Directionality.of(context);
    final blocks = _parse(data);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final block in blocks)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _buildBlock(context, block, base, palette, fallback),
          ),
      ],
    );
  }

  Widget _buildBlock(BuildContext context, _Block block, TextStyle base,
      Palette palette, TextDirection fallback) {
    switch (block.kind) {
      case _BlockKind.heading:
        final size = switch (block.level) {
          1 => fontSize + 4,
          2 => fontSize + 2.5,
          _ => fontSize + 1,
        };
        return _text(
            block.lines.first,
            base.copyWith(fontSize: size, fontWeight: FontWeight.w800),
            fallback);
      case _BlockKind.paragraph:
        return _text(block.lines.join('\n'), base, fallback);
      case _BlockKind.bullets:
      case _BlockKind.ordered:
        final direction =
            directionOf(block.lines.join(' '), fallback: fallback);
        return Directionality(
          textDirection: direction,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < block.lines.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text(
                          block.kind == _BlockKind.ordered
                              ? '${block.numbers[i]}.'
                              : '•',
                          style: base.copyWith(
                              fontWeight: FontWeight.w800,
                              color: palette.onPrimary),
                        ),
                      ),
                      Expanded(child: _text(block.lines[i], base, direction)),
                    ],
                  ),
                ),
            ],
          ),
        );
      case _BlockKind.table:
        return _table(block, base, palette, fallback);
      case _BlockKind.code:
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: palette.border),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                block.lines.join('\n'),
                style: base.copyWith(
                    fontFamily: 'monospace', fontSize: fontSize - 1.5),
              ),
            ),
          ),
        );
      case _BlockKind.quote:
        return Container(
          padding: const EdgeInsetsDirectional.only(start: 10),
          decoration: BoxDecoration(
            border: BorderDirectional(
                start: BorderSide(color: palette.onPrimary, width: 3)),
          ),
          child: _text(block.lines.join('\n'),
              base.copyWith(color: palette.textMuted), fallback),
        );
      case _BlockKind.rule:
        return Divider(color: palette.border, height: 12);
    }
  }

  Widget _text(String text, TextStyle style, TextDirection fallback) {
    final direction = directionOf(text, fallback: fallback);
    return Text.rich(
      TextSpan(children: _inline(text, style)),
      textDirection: direction,
      textAlign: TextAlign.start,
    );
  }

  Widget _table(
      _Block block, TextStyle base, Palette palette, TextDirection fallback) {
    final rows = block.rows;
    final columns = rows.fold<int>(
        0, (count, row) => row.length > count ? row.length : count);
    final direction =
        directionOf(rows.expand((row) => row).join(' '), fallback: fallback);
    return Directionality(
      textDirection: direction,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(color: palette.border, width: 1),
          children: [
            for (var r = 0; r < rows.length; r++)
              TableRow(
                decoration: r == 0
                    ? BoxDecoration(
                        color: palette.onPrimary.withValues(alpha: 0.08))
                    : null,
                children: [
                  for (var c = 0; c < columns; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: _text(
                          c < rows[r].length ? rows[r][c] : '',
                          base.copyWith(
                            fontSize: fontSize - 1,
                            fontWeight:
                                r == 0 ? FontWeight.w800 : FontWeight.w500,
                          ),
                          direction,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// تنسيق مضمن: **غامق**، *مائل*، `كود`، [نص](رابط) → نص، أكواد الأعطال.
  List<InlineSpan> _inline(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    // الصور ![نص](رابط) تُعرض كوصف نصي (لا تُحمّل). المائل بالشرطة السفلية
    // لا يُطبَّق داخل الكلمات (snake_case مثل fuel_trim_long).
    final pattern = RegExp(
        r'(!\[[^\]]*\]\([^)]*\)|\*\*[^*]+\*\*|__[^_]+__|`[^`]+`|\[[^\]]+\]\([^)]*\)|\*[^*\s][^*]*\*|(?<![\w\u0600-\u06FF])_[^_\s][^_]*_(?![\w\u0600-\u06FF]))');
    var index = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > index) {
        spans.addAll(_plain(text.substring(index, match.start), style));
      }
      final token = match.group(0)!;
      if (token.startsWith('![')) {
        final alt = token.substring(2, token.indexOf(']')).trim();
        spans.addAll(_plain(alt.isEmpty ? '[صورة]' : '[صورة: $alt]',
            style.copyWith(fontStyle: FontStyle.italic)));
      } else if (token.startsWith('**') || token.startsWith('__')) {
        spans.addAll(_plain(token.substring(2, token.length - 2),
            style.copyWith(fontWeight: FontWeight.w800)));
      } else if (token.startsWith('`')) {
        spans.add(TextSpan(
          text: '\u2066${token.substring(1, token.length - 1)}\u2069',
          style: style.copyWith(
            fontFamily: 'monospace',
            fontSize: (style.fontSize ?? fontSize) - 1,
            backgroundColor:
                (style.color ?? Colors.grey).withValues(alpha: 0.10),
          ),
        ));
      } else if (token.startsWith('[')) {
        // الروابط غير قابلة للفتح من داخل التطبيق: تُعرض نصاً عادياً بلا
        // خط سفلي حتى لا توحي بأنها قابلة للضغط.
        final label = token.substring(1, token.indexOf(']'));
        spans
            .addAll(_plain(label, style.copyWith(fontWeight: FontWeight.w600)));
      } else {
        spans.addAll(_plain(token.substring(1, token.length - 1),
            style.copyWith(fontStyle: FontStyle.italic)));
      }
      index = match.end;
    }
    if (index < text.length) spans.addAll(_plain(text.substring(index), style));
    return spans;
  }

  /// نص عادي مع عزل أكواد الأعطال باتجاه LTR وتمييزها.
  List<InlineSpan> _plain(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    var index = 0;
    for (final match in _dtc.allMatches(text)) {
      if (match.start > index) {
        spans.add(
            TextSpan(text: text.substring(index, match.start), style: style));
      }
      spans.add(TextSpan(
        text: '\u2066${match.group(0)}\u2069',
        style: style.copyWith(
          fontFamily: 'monospace',
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ));
      index = match.end;
    }
    if (index < text.length) {
      spans.add(TextSpan(text: text.substring(index), style: style));
    }
    return spans;
  }

  // ------------------------------------------------------------ parsing

  static List<_Block> _parse(String source) {
    final lines = source.replaceAll('\r\n', '\n').split('\n');
    final blocks = <_Block>[];
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        i++;
        continue;
      }
      if (line.trimLeft().startsWith('```')) {
        final code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trimLeft().startsWith('```')) {
          code.add(lines[i]);
          i++;
        }
        i++; // سطر الإغلاق (إن وُجد)
        blocks.add(_Block(_BlockKind.code, code));
        continue;
      }
      final heading = _heading.firstMatch(line);
      if (heading != null) {
        blocks.add(_Block(
            _BlockKind.heading, <String>[heading.group(2)!.trim()],
            level: heading.group(1)!.length));
        i++;
        continue;
      }
      if (_rule.hasMatch(line)) {
        blocks.add(const _Block(_BlockKind.rule, <String>[]));
        i++;
        continue;
      }
      if (line.contains('|') &&
          i + 1 < lines.length &&
          _tableSeparator.hasMatch(lines[i + 1])) {
        final rows = <List<String>>[_cells(line)];
        i += 2;
        while (i < lines.length &&
            lines[i].contains('|') &&
            lines[i].trim().isNotEmpty) {
          rows.add(_cells(lines[i]));
          i++;
        }
        blocks.add(_Block(_BlockKind.table, const <String>[], rows: rows));
        continue;
      }
      if (_bullet.hasMatch(line)) {
        final items = <String>[];
        while (i < lines.length && _bullet.hasMatch(lines[i])) {
          items.add(_bullet.firstMatch(lines[i])!.group(1)!.trim());
          i++;
        }
        blocks.add(_Block(_BlockKind.bullets, items));
        continue;
      }
      if (_ordered.hasMatch(line)) {
        final items = <String>[];
        final numbers = <int>[];
        while (i < lines.length && _ordered.hasMatch(lines[i])) {
          final match = _ordered.firstMatch(lines[i])!;
          numbers.add(int.parse(match.group(1)!));
          items.add(match.group(2)!.trim());
          i++;
        }
        blocks.add(_Block(_BlockKind.ordered, items, numbers: numbers));
        continue;
      }
      if (line.trimLeft().startsWith('>')) {
        final quote = <String>[];
        while (i < lines.length && lines[i].trimLeft().startsWith('>')) {
          quote.add(lines[i].trimLeft().substring(1).trim());
          i++;
        }
        blocks.add(_Block(_BlockKind.quote, quote));
        continue;
      }
      final paragraph = <String>[];
      while (i < lines.length &&
          lines[i].trim().isNotEmpty &&
          !_heading.hasMatch(lines[i]) &&
          !_bullet.hasMatch(lines[i]) &&
          !_ordered.hasMatch(lines[i]) &&
          !lines[i].trimLeft().startsWith('```') &&
          !lines[i].trimLeft().startsWith('>') &&
          !(lines[i].contains('|') &&
              i + 1 < lines.length &&
              _tableSeparator.hasMatch(lines[i + 1]))) {
        paragraph.add(lines[i].trim());
        i++;
      }
      if (paragraph.isEmpty) {
        // سطر لم يطابق أي نمط ولم يُستهلك: يُعرض كما هو.
        paragraph.add(line.trim());
        i++;
      }
      blocks.add(_Block(_BlockKind.paragraph, paragraph));
    }
    return blocks;
  }

  static List<String> _cells(String line) {
    var text = line.trim();
    if (text.startsWith('|')) text = text.substring(1);
    if (text.endsWith('|')) text = text.substring(0, text.length - 1);
    return text.split('|').map((cell) => cell.trim()).toList();
  }
}

enum _BlockKind {
  heading,
  paragraph,
  bullets,
  ordered,
  table,
  code,
  quote,
  rule
}

class _Block {
  const _Block(
    this.kind,
    this.lines, {
    this.level = 0,
    this.rows = const <List<String>>[],
    this.numbers = const <int>[],
  });

  final _BlockKind kind;
  final List<String> lines;
  final int level;
  final List<List<String>> rows;
  final List<int> numbers;
}

/// نص عادي من Markdown (للمشاركة/التقارير): يحذف رموز التنسيق ويُبقي النص.
String assistantPlainText(String markdown) {
  final lines = <String>[];
  for (final raw in markdown.replaceAll('\r\n', '\n').split('\n')) {
    var line = raw.trimRight();
    if (RegExp(r'^\s*\|?\s*:?-{2,}').hasMatch(line) &&
        !line.contains(RegExp(r'[A-Za-z\u0600-\u06FF0-9]'))) {
      continue; // فاصل جدول
    }
    if (line.trimLeft().startsWith('```')) continue;
    line = line
        .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
        .replaceFirst(RegExp(r'^\s*[-*•]\s+'), '• ')
        .replaceFirst(RegExp(r'^\s*>\s?'), '')
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1)!)
        .replaceAll(RegExp(r'\*\*|__|`'), '');
    if (line.trimLeft().startsWith('|')) {
      line = line
          .split('|')
          .map((cell) => cell.trim())
          .where((cell) => cell.isNotEmpty)
          .join(' | ');
    }
    lines.add(line);
  }
  return lines.join('\n').trim();
}

/// يبقي المحتوى المبني ما لم يتغير نصه أو المظهر: كل جزء يصل من رد جارٍ يعيد
/// بناء المحادثة كلها، ولا داعي لإعادة تحليل الردود السابقة معه.
class _AssistantMarkdownState extends State<AssistantMarkdown> {
  Widget? _built;

  @override
  void didUpdateWidget(AssistantMarkdown old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data || old.fontSize != widget.fontSize) {
      _built = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _built = null;
  }

  @override
  Widget build(BuildContext context) => _built ??= widget._content(context);
}
