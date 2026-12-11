/// علاقات **محتملة** بين أعطال ظهرت في الفحص نفسه.
///
/// قواعد قليلة محافظة موثّقة (لا يُستنتج ارتباط من مجرد الظهور معاً). كل نتيجة
/// صيغتها احتمالية وتنتهي بخطوة تحقق، والبطاقات المنفصلة تبقى كما هي.
library;

import '../models/fault_insight.dart';
import 'concise_text.dart';
import 'dtc_classifier.dart';

class RelatedFaultsAnalyzer {
  const RelatedFaultsAnalyzer._();

  static const int maxGroups = 2;

  /// [server]: علاقات الخادم — تُقبل فقط إن كانت كل أكوادها موجودة فعلاً.
  static List<RelatedFaultGroup> analyze(
    Iterable<FaultObservation> observations, {
    Iterable<RelatedFaultGroup> server = const <RelatedFaultGroup>[],
    bool en = false,
  }) {
    final items = observations.toList();
    final codes = <String>{for (final item in items) item.code.toUpperCase()};
    final groups = <RelatedFaultGroup>[
      for (final group in server)
        if (group.codes.length > 1 && group.codes.every(codes.contains))
          RelatedFaultGroup(
            codes: group.codes,
            summary: conciseText(group.summary, maxSentences: 1, maxChars: 140),
            nextAction: group.nextAction == null
                ? null
                : conciseText(group.nextAction!,
                    maxSentences: 1, maxChars: 120),
            fromServer: true,
          ),
    ];
    for (final group in _local(codes, en)) {
      // لا نكرر ما غطّاه الخادم.
      if (groups.any((item) => item.codes.toSet().containsAll(group.codes))) {
        continue;
      }
      groups.add(group);
    }
    return groups.take(maxGroups).toList(growable: false);
  }

  static Iterable<RelatedFaultGroup> _local(Set<String> codes, bool en) sync* {
    Set<String> any(bool Function(String) test) => codes.where(test).toSet();
    String t(String ar, String english) => en ? english : ar;

    final network = any((c) => c.startsWith('U0') && c.length == 5);
    final lowVoltage = any((c) => c == 'P0562');
    final lean = any((c) => c == 'P0171' || c == 'P0174');
    final rich = any((c) => c == 'P0172' || c == 'P0175');
    final misfire = any(isMisfireDtc);
    final catalyst = any((c) => c == 'P0420' || c == 'P0430');
    final timing = any((c) => RegExp(r'^P03(3[5-9]|4[0-9])$').hasMatch(c));
    final crank = any((c) => RegExp(r'^P033[5-9]$').hasMatch(c));
    final coolantSensor =
        any((c) => c == 'P0116' || c == 'P0117' || c == 'P0118');

    RelatedFaultGroup group(Set<String> members, String summary, String next) =>
        RelatedFaultGroup(
          codes: members.toList()..sort(),
          summary: summary,
          nextAction: next,
        );

    if (lowVoltage.isNotEmpty && network.isNotEmpty) {
      yield group(
        {...lowVoltage, ...network},
        t('قد يكون انخفاض الجهد هو سبب أعطال الاتصال.',
            'Low voltage may be causing the communication faults.'),
        t('افحص البطارية والشحن والتأريض أولاً.',
            'Check the battery, charging and grounds first.'),
      );
    } else if (network.length > 1) {
      yield group(
        network,
        t('قد تشترك أعطال الاتصال في تغذية أو شبكة CAN واحدة.',
            'The communication faults may share one power feed or CAN line.'),
        t('افحص البطارية والتأريض قبل أي وحدة.',
            'Check the battery and grounds before any module.'),
      );
    }
    if (misfire.isNotEmpty && lean.isNotEmpty) {
      yield group(
        {...misfire, ...lean},
        t('قد يكون الخليط الفقير هو سبب الاشتعال الخاطئ.',
            'The lean mixture may be causing the misfire.'),
        t('ابدأ بالبحث عن تسريب هواء وقياس ضغط الوقود.',
            'Start with an air-leak check and a fuel pressure test.'),
      );
    } else if (misfire.length > 1) {
      yield group(
        misfire,
        t('قد يشترك الاشتعال الخاطئ في سبب واحد: الإشعال أو الوقود.',
            'The misfires may share one cause: ignition or fuel.'),
        t('افحص البوجيهات وضغط الوقود قبل الأسطوانات كلٌّ على حدة.',
            'Check plugs and fuel pressure before each cylinder.'),
      );
    }
    if (misfire.isNotEmpty && catalyst.isNotEmpty) {
      yield group(
        {...misfire, ...catalyst},
        t('قد يكون الاشتعال الخاطئ هو ما أثّر على المحوّل الحفاز.',
            'The misfire may be what affected the catalytic converter.'),
        t('أصلح الاشتعال الخاطئ أولاً ثم أعد الفحص.',
            'Fix the misfire first, then rescan.'),
      );
    }
    if (misfire.isEmpty && lean.length > 1) {
      yield group(
        lean,
        t('قد يشترك فقر الخليط في البنكين في سبب واحد.',
            'Both banks running lean may share one cause.'),
        t('افحص حساس MAF وتسريب السحب وضغط الوقود.',
            'Check the MAF sensor, intake leaks and fuel pressure.'),
      );
    }
    if (rich.length > 1) {
      yield group(
        rich,
        t('قد يشترك غنى الخليط في البنكين في سبب واحد.',
            'Both banks running rich may share one cause.'),
        t('افحص حساس MAF وضغط الوقود.',
            'Check the MAF sensor and fuel pressure.'),
      );
    }
    if (crank.isNotEmpty && timing.length > crank.length) {
      yield group(
        timing,
        t('قد تشترك أعطال حساسي التوقيت في أسلاك أو توقيت المحرك.',
            'The timing sensor faults may share wiring or engine timing.'),
        t('افحص الأسلاك المشتركة ثم توقيت المحرك.',
            'Check shared wiring, then engine timing.'),
      );
    }
    if (codes.contains('P0128') && coolantSensor.isNotEmpty) {
      yield group(
        {'P0128', ...coolantSensor},
        t('قد تكون قراءة حساس الحرارة هي سبب العطلين.',
            'The temperature sensor reading may explain both faults.'),
        t('افحص الحساس قبل تغيير منظّم الحرارة.',
            'Test the sensor before changing the thermostat.'),
      );
    }
  }
}
