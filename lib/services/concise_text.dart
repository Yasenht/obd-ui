/// اختصار النصوص الطويلة للعرض الافتراضي — بلا فقدان: النص الكامل يبقى في
/// مصدره ويُعرض عند الطلب.
library;

/// نهاية جملة: علامة ترقيم يليها فراغ أو نهاية النص (لا تكسر 12.5).
final RegExp _sentenceEnd = RegExp(r'[.!?؟。]+(?=\s|$)');

/// مقدمات عامة لا تضيف معلومة («يشير هذا الكود إلى أن…»).
final RegExp _intro = RegExp(
  r'^(?:'
  r'(?:يشير|يدل|يعني)\s+(?:هذا\s+)?(?:الكود|العطل|الرمز)'
  r'(?:\s+[PCBU][0-9A-F]{4})?\s+(?:إلى|على)?\s*(?:أن\s+|أنّ\s+)?'
  r'|(?:هذا\s+)?(?:الكود|العطل|الرمز)(?:\s+[PCBU][0-9A-F]{4})?\s+'
  r'(?:يشير|يدل|يعني)\s+(?:إلى|على)?\s*(?:أن\s+|أنّ\s+)?'
  r'|(?:this|the)\s+(?:code|fault|dtc)(?:\s+[PCBU][0-9A-F]{4})?\s+'
  r'(?:indicates|means|suggests)\s+(?:that\s+)?'
  r')',
  caseSensitive: false,
  unicode: true,
);

String stripMarkdown(String value) => value
    .replaceAll(RegExp(r'[*_`#>]+'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// أول [maxSentences] جملة، بحد أقصى [maxChars] حرفاً عند حدود كلمة.
String conciseText(String value, {int maxSentences = 2, int maxChars = 160}) {
  final plain = stripMarkdown(value);
  final withoutIntro = plain.replaceFirst(_intro, '').trimLeft();
  // لا نُبقي بقية فارغة أو من كلمة واحدة.
  var text = withoutIntro.contains(' ') ? withoutIntro : plain;
  if (text != plain && text.isNotEmpty) {
    text = text[0].toUpperCase() + text.substring(1);
  }
  final ends = _sentenceEnd.allMatches(text).take(maxSentences).toList();
  if (ends.length == maxSentences) text = text.substring(0, ends.last.end);
  if (text.length <= maxChars) return text.trim();
  // جملة كاملة واحدة أفضل من جملتين مبتورتين.
  final first = _sentenceEnd.firstMatch(text);
  if (first != null && first.end <= maxChars) {
    return text.substring(0, first.end).trim();
  }
  final cut = text.lastIndexOf(' ', maxChars);
  return '${text.substring(0, cut > maxChars ~/ 2 ? cut : maxChars).trim()}…';
}
