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
/// - الحرج والطلب الصريح للتفصيل يُفتحان تلقائياً.
class AIAssistantResponseRenderer extends StatelessWidget {
  const AIAssistantResponseRenderer({
    super.key,
    required this.message,
    this.mode = AIResponseDetailMode.concise,
    this.essential = const <Widget>[],
    this.details = const <Widget>[],
  });

  final AssistantMessage message;
  final AIResponseDetailMode mode;
  final List<Widget> essential;
  final List<Widget> details;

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (response.lead.isNotEmpty) AssistantMarkdown(response.lead),
        ...essential,
        if (hidden.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs),
          MotionExpandable(
            // الخطورة ضمن المفتاح: رد صار حرجاً يُفتح تلقائياً.
            key: ValueKey('ai-details-${message.id}-${message.severity?.name}'),
            title: s.moreDetails,
            icon: Icons.unfold_more_rounded,
            initiallyExpanded: mode == AIResponseDetailMode.detailed ||
                message.severity == FindingSeverity.critical,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: hidden,
            ),
          ),
        ],
      ],
    );
  }
}
