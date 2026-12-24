import 'package:flutter/material.dart';

import '../models/backend_analysis.dart';
import '../models/vehicle_health.dart';
import '../services/ai_response_condenser.dart';
import '../theme/app_colors.dart';
import 'app_motion.dart';
import 'assistant_components.dart';
import 'assistant_markdown.dart';

/// `AIAssistantResponseRenderer`: الإجابة المختصرة أولاً، وكل التفاصيل
/// (بقية النص، الأقسام، الأدلة، الحدود…) خلف زر واحد واضح — بلا حذف.
///
/// - [essential]: ما يظهر دائماً (بطاقات الأعطال، تنبيه نقص البيانات،
///   الإجراءات المقترحة).
/// - [details]: ما يظهر عند الطلب.
/// - [more]: ما يتبع الإجابة (إجراءات، متابعة، مؤشرات، أدوات). إن وُجد يُطوى
///   هو و«التفاصيل والأدلة» معاً خلف «إظهار المزيد».
/// - الحرج والطلب الصريح للتفصيل يُفتحان تلقائياً.
class AIAssistantResponseRenderer extends StatelessWidget {
  const AIAssistantResponseRenderer({
    super.key,
    required this.message,
    this.mode = AIResponseDetailMode.concise,
    this.essential = const <Widget>[],
    this.details = const <Widget>[],
    this.more = const <Widget>[],
  });

  final AssistantMessage message;
  final AIResponseDetailMode mode;
  final List<Widget> essential;
  final List<Widget> details;
  final List<Widget> more;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final response = AIResponseCondenser.split(
      message.content,
      mode: mode,
      shownCodes: message.dtcCards.map((card) => card.code),
    );
    final hidden = <Widget>[
      if (response.hasRest) AssistantMarkdown(response.rest),
      ...details,
    ];
    final open = mode == AIResponseDetailMode.detailed ||
        message.severity == FindingSeverity.critical;
    final follow = <Widget>[
      if (hidden.isNotEmpty) ...[
        const SizedBox(height: AppSpace.xs),
        _expandable(
          context,
          'details',
          title: s.moreDetails,
          icon: Icons.unfold_more_rounded,
          open: open,
          children: hidden,
        ),
      ],
      ...more,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (response.lead.isNotEmpty) AssistantMarkdown(response.lead),
        ...essential,
        if (more.isEmpty)
          ...follow
        else
          _expandable(
            context,
            'more',
            title: s.showMore,
            expandedTitle: s.showLess,
            open: open,
            children: follow,
          ),
      ],
    );
  }

  /// اختيار المستخدم يبقى عند التمرير بعيداً عن الرسالة والعودة إليها (القائمة
  /// تبني الرسائل عند ظهورها فقط).
  Widget _expandable(
    BuildContext context,
    String name, {
    required String title,
    required bool open,
    required List<Widget> children,
    String? expandedTitle,
    IconData? icon,
  }) {
    // الخطورة ضمن المفتاح: رد صار حرجاً يُفتح تلقائياً.
    final key =
        ValueKey<String>('ai-$name-${message.id}-${message.severity?.name}');
    final storage = PageStorage.maybeOf(context);
    final saved = storage?.readState(context, identifier: key);
    return MotionExpandable(
      key: key,
      title: title,
      expandedTitle: expandedTitle,
      icon: icon,
      initiallyExpanded: saved is bool ? saved : open,
      onExpansionChanged: (value) =>
          storage?.writeState(context, value, identifier: key),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
