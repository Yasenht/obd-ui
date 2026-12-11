/// يقسم رد المساعد (Markdown) إلى **خلاصة** تظهر أولاً و**بقية** عند الطلب.
///
/// عرض فقط: النص الكامل محفوظ في الرسالة (النسخ والمشاركة والسجل كما هي).
/// لا يُخفى أبداً: تحذير سلامة، أو كود عطل لم يُذكر في الخلاصة.
library;

import '../models/backend_analysis.dart';

class CondensedResponse {
  const CondensedResponse(this.lead, this.rest);

  final String lead;

  /// فارغ = لا شيء مخفي.
  final String rest;

  bool get hasRest => rest.isNotEmpty;
}

class AIResponseCondenser {
  const AIResponseCondenser._();

  static const int maxSentences = 4;
  static const int maxBullets = 3;
  static const int maxChars = 480;

  /// بقية أقصر من هذا لا تستحق زراً.
  static const int _minRest = 60;

  static final RegExp _code = RegExp(r'\b[PCBU][0-3][0-9A-F]{3}\b');
  static final RegExp _bullet = RegExp(r'^\s{0,3}(?:[-*+•]|\d{1,2}[.)])\s+');
  static final RegExp _nested = RegExp(r'^\s{2,}\S');
  static final RegExp _sentenceEnd = RegExp(r'[.!?؟]+(?=\s|$)');

  /// عبارات سلامة تبقى ظاهرة دائماً.
  static final RegExp _safety = RegExp(
    r'أوقف\s+(?:المركبة|السيارة|المحرك|القيادة)|توقف\s+(?:فوراً|فورا|بأمان|عن القيادة)'
    r'|لا\s+(?:تقد|تقود|تشغ|تواصل|تفتح|تتابع)|أطفئ\s+المحرك|خطر|خطير|حريق|سلامتك'
    r'|المكابح|الوسائد\s+الهوائية|غير\s+آمن'
    r'|\bstop\s+(?:driving|the\s+(?:car|vehicle|engine)|safely)'
    r'|\bdo\s+not\s+(?:drive|start|open|continue)|\bdon.t\s+(?:drive|start)'
    r'|\bdanger|\bunsafe|\bfire\b|\bbrakes?\b|\bairbags?\b|\boverheat',
    caseSensitive: false,
  );

  static CondensedResponse split(
    String content, {
    AIResponseDetailMode mode = AIResponseDetailMode.concise,
    Iterable<String> shownCodes = const <String>[],
  }) {
    final text = content.trim();
    if (mode == AIResponseDetailMode.detailed || text.length <= maxChars / 2) {
      return CondensedResponse(text, '');
    }
    final blocks = _blocks(text);
    final lead = <String>[];
    final rest = <String>[];
    var sentences = 0;
    var bullets = 0;
    var chars = 0;
    var open = true;

    for (final block in blocks) {
      if (!open) {
        rest.add(block.text);
        continue;
      }
      switch (block.kind) {
        case _Kind.heading:
          lead.add(block.text);
        case _Kind.other:
          open = false;
          rest.add(block.text);
        case _Kind.list:
          final items = block.items;
          final room = maxBullets - bullets;
          final kept = <String>[];
          for (final item in items.take(room < 0 ? 0 : room)) {
            if (chars > 0 && chars + item.length > maxChars) break;
            kept.add(item);
            chars += item.length;
          }
          bullets += kept.length;
          if (kept.isNotEmpty) lead.add(kept.join('\n'));
          if (kept.length < items.length) {
            open = false;
            rest.add(items.skip(kept.length).join('\n'));
          }
        case _Kind.paragraph:
          final ends = _sentenceEnd.allMatches(block.text).toList();
          final count = ends.isEmpty ? 1 : ends.length;
          final fits = sentences + count <= maxSentences &&
              (chars == 0
                  ? block.text.length <= maxChars
                  : chars + block.text.length <= maxChars);
          if (fits) {
            lead.add(block.text);
            sentences += count;
            chars += block.text.length;
            continue;
          }
          open = false;
          // فقرة طويلة: جملها الأولى ضمن الحد، والباقي عند الطلب.
          final allowed = maxSentences - sentences;
          var cut = 0;
          for (final end in ends.take(allowed < 0 ? 0 : allowed)) {
            if (chars + end.end > maxChars && cut > 0) break;
            if (chars > 0 && chars + end.end > maxChars) break;
            cut = end.end;
          }
          if (cut == 0 && chars > 0) {
            rest.add(block.text);
          } else if (cut == 0 || cut >= block.text.length) {
            lead.add(block.text);
          } else {
            lead.add(block.text.substring(0, cut).trim());
            rest.add(block.text.substring(cut).trim());
          }
      }
    }

    // عنوان بلا محتوى تحته ينتقل مع محتواه.
    while (lead.isNotEmpty && lead.last.startsWith('#')) {
      rest.insert(0, lead.removeLast());
    }
    if (lead.isEmpty) return CondensedResponse(text, '');

    // ترقية ما لا يجوز إخفاؤه من البقية.
    final known = <String>{
      for (final code in shownCodes) code.toUpperCase(),
      ..._code.allMatches(lead.join(' ')).map((m) => m[0]!),
    };
    bool mustShow(String part) {
      final codes = _code.allMatches(part).map((m) => m[0]!).toSet();
      final fresh = codes.difference(known);
      if (fresh.isEmpty && !_safety.hasMatch(part)) return false;
      known.addAll(fresh);
      return true;
    }

    final hidden = <String>[];
    for (final part in rest) {
      final block = _blocks(part);
      if (block.length == 1 && block.first.kind == _Kind.list) {
        final shown = <String>[];
        final kept = <String>[];
        for (final item in block.first.items) {
          (mustShow(item) ? shown : kept).add(item);
        }
        if (shown.isNotEmpty) lead.add(shown.join('\n'));
        if (kept.isNotEmpty) hidden.add(kept.join('\n'));
      } else if (!part.startsWith('#') && mustShow(part)) {
        lead.add(part);
      } else {
        hidden.add(part);
      }
    }
    final tail = hidden.join('\n\n').trim();
    if (tail.length < _minRest) return CondensedResponse(text, '');
    return CondensedResponse(lead.join('\n\n'), tail);
  }

  static List<_Block> _blocks(String text) {
    final blocks = <_Block>[];
    final lines = text.split('\n');
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        i++;
        continue;
      }
      if (trimmed.startsWith('```')) {
        final start = i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          i++;
        }
        if (i < lines.length) i++;
        blocks.add(_Block(_Kind.other, lines.sublist(start, i).join('\n')));
        continue;
      }
      if (RegExp(r'^#{1,6}\s').hasMatch(trimmed)) {
        blocks.add(_Block(_Kind.heading, trimmed));
        i++;
        continue;
      }
      if (trimmed.startsWith('|')) {
        final start = i;
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          i++;
        }
        blocks.add(_Block(_Kind.other, lines.sublist(start, i).join('\n')));
        continue;
      }
      if (_bullet.hasMatch(line)) {
        final items = <String>[];
        while (i < lines.length && lines[i].trim().isNotEmpty) {
          if (_bullet.hasMatch(lines[i]) && !lines[i].startsWith('  ')) {
            items.add(lines[i]);
          } else if (items.isNotEmpty &&
              (_nested.hasMatch(lines[i]) || _bullet.hasMatch(lines[i]))) {
            items[items.length - 1] = '${items.last}\n${lines[i]}';
          } else if (items.isEmpty) {
            items.add(lines[i]);
          } else {
            break;
          }
          i++;
        }
        blocks.add(_Block(_Kind.list, items.join('\n'), items));
        continue;
      }
      final start = i;
      while (i < lines.length &&
          lines[i].trim().isNotEmpty &&
          !_bullet.hasMatch(lines[i]) &&
          !lines[i].trim().startsWith('|') &&
          !lines[i].trim().startsWith('#') &&
          !lines[i].trim().startsWith('```')) {
        i++;
      }
      blocks.add(
          _Block(_Kind.paragraph, lines.sublist(start, i).join('\n').trim()));
    }
    return blocks;
  }
}

enum _Kind { heading, paragraph, list, other }

class _Block {
  const _Block(this.kind, this.text, [this.items = const <String>[]]);
  final _Kind kind;
  final String text;
  final List<String> items;
}
