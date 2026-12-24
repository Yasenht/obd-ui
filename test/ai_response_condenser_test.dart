// الرد المختصر للمساعد: ما يظهر أولاً وما يُحفظ خلف «التفاصيل».
import 'package:drive_scope/models/backend_analysis.dart';
import 'package:drive_scope/services/ai_response_condenser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String sentence(int i) =>
      'هذه هي الجملة رقم $i وفيها كلمات كافية لتكون جملة حقيقية طويلة نسبياً.';

  test('short answers are shown whole', () {
    final r = AIResponseCondenser.split('البطارية سليمة. لا إجراء مطلوب.');
    expect(r.lead, 'البطارية سليمة. لا إجراء مطلوب.');
    expect(r.hasRest, isFalse);
  });

  test('a long answer keeps at most four sentences; nothing is lost', () {
    final text = [for (var i = 1; i <= 9; i++) sentence(i)].join(' ');
    final r = AIResponseCondenser.split(text);
    expect('.'.allMatches(r.lead).length, 4);
    expect(r.hasRest, isTrue);
    expect('${r.lead} ${r.rest}', text);
  });

  test('bullets are limited to three', () {
    final text = [
      'الخلاصة في سطر واحد.',
      '',
      for (var i = 1; i <= 7; i++) '- ${sentence(i)}',
    ].join('\n');
    final r = AIResponseCondenser.split(text);
    expect('- '.allMatches(r.lead).length, 3);
    expect('- '.allMatches(r.rest).length, 4);
  });

  test('a heading is never left without its content', () {
    final text = [
      for (var i = 1; i <= 4; i++) sentence(i),
      '',
      '## التفاصيل',
      '',
      for (var i = 5; i <= 9; i++) sentence(i),
    ].join('\n');
    final r = AIResponseCondenser.split(text);
    expect(r.lead, isNot(contains('## ')));
    expect(r.rest, contains('## التفاصيل'));
  });

  test('every fault code of a multi-code answer stays visible', () {
    final text = [
      'وجدت خمسة أعطال في مركبتك.',
      '',
      for (final c in ['P0171', 'P0300', 'P0420', 'C0035', 'U0100'])
        '- $c: ${sentence(1)}',
      '',
      sentence(2),
      sentence(3),
    ].join('\n');
    final r = AIResponseCondenser.split(text);
    for (final c in ['P0171', 'P0300', 'P0420', 'C0035', 'U0100']) {
      expect(r.lead, contains(c));
    }
  });

  test('codes already shown as cards are not promoted again', () {
    final text = [
      for (var i = 1; i <= 5; i++) sentence(i),
      '',
      'شرح مطوّل عن P0171 ${sentence(7)}',
    ].join('\n');
    expect(AIResponseCondenser.split(text, shownCodes: ['P0171']).rest,
        contains('P0171'));
    expect(AIResponseCondenser.split(text).lead, contains('P0171'));
  });

  test('safety information is never hidden', () {
    for (final warning in [
      'أوقف المركبة فوراً ولا تواصل القيادة.',
      'Do not drive the vehicle until it is inspected.',
    ]) {
      final text = [
        for (var i = 1; i <= 6; i++) sentence(i),
        '',
        warning,
        '',
        for (var i = 7; i <= 9; i++) sentence(i),
      ].join('\n');
      final r = AIResponseCondenser.split(text);
      expect(r.lead, contains(warning));
      expect(r.hasRest, isTrue);
    }
  });

  test('tables and code blocks move behind details in long answers', () {
    final text = [
      sentence(1),
      '',
      '| الحساس | القيمة |',
      '|---|---|',
      for (var i = 0; i < 12; i++) '| LTFT $i | 12 % وقيمة إضافية |',
    ].join('\n');
    final r = AIResponseCondenser.split(text);
    expect(r.lead, sentence(1));
    expect(r.rest, startsWith('| الحساس'));
  });

  test('an explicit request for detail shows everything', () {
    final text = [for (var i = 1; i <= 9; i++) sentence(i)].join(' ');
    final r =
        AIResponseCondenser.split(text, mode: AIResponseDetailMode.detailed);
    expect(r.lead, text);
    expect(r.hasRest, isFalse);
  });

  test('an unpunctuated or table-only answer is shown, never blank', () {
    final words = List.filled(200, 'كلمة').join(' ');
    expect(AIResponseCondenser.split(words).lead, isNotEmpty);
    final table = [
      '| a | b |',
      '|---|---|',
      for (var i = 0; i < 60; i++) '| $i | x |'
    ].join('\n');
    expect(AIResponseCondenser.split(table).lead, table);
    expect(AIResponseCondenser.split('').lead, '');
  });

  group('detail mode', () {
    test('detected from the question', () {
      for (final q in [
        'اشرح العطل بالتفصيل',
        'أريد تفاصيل أكثر',
        'اشرح لي أكثر',
        'كيف أفحصه خطوة بخطوة؟',
        'Explain in detail',
        'give me more details please',
        'step-by-step guide',
      ]) {
        expect(
            AIResponseDetailMode.forQuestion(q), AIResponseDetailMode.detailed,
            reason: q);
      }
      for (final q in [
        'ما المشكلة؟',
        'متى موعد الصيانة؟',
        'Is it safe?',
        null
      ]) {
        expect(
            AIResponseDetailMode.forQuestion(q), AIResponseDetailMode.concise,
            reason: '$q');
      }
    });

    test('sent with the request, history and context unchanged', () {
      AssistantMessageRequest request(String text) => AssistantMessageRequest(
            vehicleId: 'vehicle:v1',
            conversationId: 'c',
            requestId: 'r',
            message: text,
            language: 'ar',
          );
      expect(request('ما المشكلة؟').toJson()['responseMode'], 'concise');
      expect(request('اشرح بالتفصيل').toJson()['responseMode'], 'detailed');
      expect(request('اشرح بالتفصيل').toJson()['message'], 'اشرح بالتفصيل');
    });

    test('per-code fields of a DTC card are read when present', () {
      final card = AssistantDtcCard.fromJson({
        'code': 'p0171',
        'likelyCause': 'تسريب هواء',
        'suspected_component': 'خرطوم السحب',
        'nextAction': 'افحص الخراطيم',
      })!;
      expect(card.likelyCause, 'تسريب هواء');
      expect(card.suspectedComponent, 'خرطوم السحب');
      expect(card.nextAction, 'افحص الخراطيم');
      expect(AssistantDtcCard.fromJson({'code': 'P0171'})!.nextAction, isNull);
    });
  });
}
