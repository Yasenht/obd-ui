/// واجهة المساعد الذكي للمركبة (§13): الصفحة الرئيسية للمساعد وشاشة
/// المحادثة.
///
/// كل ما يُعرض يأتي من الخادم (الردود، المصادر، الإجراءات، الاقتراحات) أو من
/// سجلات المركبة الفعلية على الجهاز (الملخص والمرفقات والاقتراحات المحلية).
/// لا ردود محاكاة ولا بيانات مفترضة.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../controllers/app_controller.dart';
import '../controllers/app_controller_assistant.dart';
import '../controllers/app_scope.dart';
import '../models/ai_usage.dart';
import '../models/backend_analysis.dart';
import '../services/report_service.dart';
import '../services/vehicle_assistant_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/ai_usage.dart';
import '../widgets/app_motion.dart';
import '../widgets/assistant_components.dart';
import '../widgets/assistant_markdown.dart';
import '../widgets/ai_assistant_response_renderer.dart';
import '../widgets/drive_lock.dart';
import '../widgets/common.dart';
import 'assistant_navigation.dart';
import 'diagnostic_common.dart';
import '../widgets/vehicle_image_card.dart';

/// يفتح المساعد للمركبة النشطة. مع [attachments] أو [prompt] يفتح محادثة
/// جديدة جاهزة (المرفقات ظاهرة وقابلة للحذف قبل الإرسال — لا إرسال تلقائي).
Future<void> openVehicleAssistant(
  BuildContext context, {
  String? source,
  List<AssistantAttachment?> attachments = const <AssistantAttachment?>[],
  String? prompt,
}) {
  final controller = context.controller;
  final assistant = controller.assistant;
  final ready = attachments.whereType<AssistantAttachment>().toList();
  final navigator = Navigator.of(context);
  if (ready.isNotEmpty || (prompt != null && prompt.trim().isNotEmpty)) {
    assistant.prepare(source: source, attachments: ready, prompt: prompt);
    return navigator.push(MaterialPageRoute<void>(
        builder: (_) => const AssistantConversationScreen()));
  }
  return navigator.push(MaterialPageRoute<void>(
      builder: (_) => VehicleAssistantScreen(source: source)));
}

/// يبني مرفقات السياق لحظة الضغط (بيانات حديثة، بلغة الواجهة).
typedef AssistantAttachmentsBuilder = List<AssistantAttachment?> Function(
    AppController controller, String language);

/// زر «اسأل AI» الموحّد للشاشات الأخرى (§11).
///
/// النص الظاهر واحد في كل مكان؛ [hint] يصف لقارئ الشاشة وعند الضغط المطوّل ما
/// سيُسأل عنه في هذه الشاشة.
class AskAssistantButton extends StatelessWidget {
  const AskAssistantButton({
    super.key,
    required this.source,
    this.attachments,
    this.promptAr,
    this.promptEn,
    this.hint,
    this.compact = false,
  });

  /// معرّف الشاشة المصدر (يُرسل كـ `context.source`).
  final String source;
  final AssistantAttachmentsBuilder? attachments;
  final String? promptAr;
  final String? promptEn;
  final String? hint;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final text = s.askAi;
    void open() {
      final controller = context.controller;
      openVehicleAssistant(
        context,
        source: source,
        attachments: attachments?.call(controller, s.language) ??
            const <AssistantAttachment?>[],
        prompt: s.en ? (promptEn ?? promptAr) : promptAr,
      );
    }

    if (compact) {
      return IconButton(
        tooltip: hint ?? text,
        icon: const Icon(Icons.psychology_alt_rounded),
        onPressed: open,
      );
    }
    final button = OutlinedButton.icon(
      onPressed: open,
      icon: const Icon(Icons.psychology_alt_rounded, size: 18),
      label: Text(text),
    );
    final description = hint;
    return description == null
        ? button
        : Tooltip(message: description, child: button);
  }
}

// ============================================================
// الصفحة الرئيسية للمساعد (§13.1)
// ============================================================

/// أي مساعد تستخدمه الشاشات تحته: مساعد الأسطول، أو مساعد المركبة الحالية.
class AssistantScope extends InheritedWidget {
  const AssistantScope(
      {super.key, required this.assistant, required super.child});

  final VehicleAssistantController assistant;

  @override
  bool updateShouldNotify(AssistantScope oldWidget) =>
      assistant != oldWidget.assistant;
}

/// مساعد الأسطول إن كانت الشاشة له، وإلا مساعد المركبة الحالية.
VehicleAssistantController assistantOf(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<AssistantScope>()?.assistant ??
    context.controller.assistant;

bool _isFleet(BuildContext context) =>
    context.getInheritedWidgetOfExactType<AssistantScope>() != null;

class VehicleAssistantScreen extends StatefulWidget {
  const VehicleAssistantScreen(
      {super.key, this.source, this.fleetId, this.fleetName});

  final String? source;

  /// أسئلة عن الأسطول كله بدل المركبة الحالية.
  final String? fleetId;
  final String? fleetName;

  @override
  State<VehicleAssistantScreen> createState() => _VehicleAssistantScreenState();
}

class _VehicleAssistantScreenState extends State<VehicleAssistantScreen> {
  final TextEditingController _search = TextEditingController();
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.fleetId case final id?) {
      context.controller.fleetAssistant
          .setVehicle('fleet:$id', label: widget.fleetName);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final controller = context.controller;
    final s = AssistantStrings.of(context);
    final assistant = _assistant;
    if (!assistant.hasVehicle) return;
    await Future.wait<void>(<Future<void>>[
      assistant.loadConversations(),
      assistant.loadSuggestions(
        language: s.language,
        local: widget.fleetId == null
            ? controller.assistantLocalSuggestions(s.language)
            : <AssistantSuggestion>[
                for (final question in s.fleetQuestions)
                  AssistantSuggestion(
                      text: question,
                      origin: AssistantSuggestionOrigin.general),
              ],
        source: widget.source ?? 'assistant_home',
      ),
    ]);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  VehicleAssistantController get _assistant => widget.fleetId == null
      ? context.controller.assistant
      : context.controller.fleetAssistant;

  /// شاشة المحادثة مسار جديد، فيُمرَّر إليها مساعد الأسطول صراحة.
  void _pushConversation() {
    final fleet = widget.fleetId == null ? null : _assistant;
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => fleet == null
            ? const AssistantConversationScreen()
            : AssistantScope(
                assistant: fleet, child: const AssistantConversationScreen())));
  }

  void _openConversation(String id) {
    unawaited(_assistant.openConversation(id));
    _pushConversation();
  }

  void _newConversation({AssistantSuggestion? suggestion}) {
    _assistant.prepare(
      source: widget.source ?? 'assistant_home',
      attachments: suggestion?.attachments ?? const <AssistantAttachment>[],
      prompt: suggestion?.text,
    );
    _pushConversation();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final s = AssistantStrings.of(context);
    final fleetId = widget.fleetId;
    final screen = Scaffold(
      appBar: AppBar(title: Text(widget.fleetName ?? s.title)),
      body: ListenableBuilder(
        listenable: _assistant,
        builder: (context, _) {
          final assistant = _assistant;
          if (!assistant.hasVehicle) {
            return EmptyState(
              icon: Icons.directions_car_outlined,
              title: s.vehicleNotSelectedTitle,
              message: s.vehicleNotSelectedMessage,
            );
          }
          if (controller.driveLocked) return const DriveLockPanel();
          final overview =
              fleetId == null ? controller.assistantOverview() : null;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: kScreenPadding,
              children: [
                if (overview != null)
                  MotionEntrance(child: _OverviewCard(overview: overview)),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton.icon(
                    onPressed: _newConversation,
                    icon: const Icon(Icons.add_comment_rounded),
                    label: Text(s.newConversation),
                  ),
                ),
                AiUsageLine(
                  controller: controller.aiUsage,
                  use: fleetId == null ? AiUse.assistant : AiUse.fleetAssistant,
                ),
                MotionEntrance(
                  index: 1,
                  child: _SuggestionsCard(
                    assistant: assistant,
                    onSelected: (item) => _newConversation(suggestion: item),
                  ),
                ),
                MotionEntrance(
                  index: 2,
                  child: _ConversationsCard(
                    assistant: assistant,
                    search: _search,
                    onOpen: _openConversation,
                    onRetry: _refresh,
                  ),
                ),
                DiagNotice(
                  message: s.disclaimer,
                  icon: Icons.health_and_safety_outlined,
                  color: AppColors.warning,
                ),
              ],
            ),
          );
        },
      ),
    );
    return fleetId == null
        ? screen
        : AssistantScope(assistant: _assistant, child: screen);
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.overview});

  final AssistantVehicleOverview overview;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final palette = Palette.of(context);
    final model = <String>[
      if (overview.year != null) '${overview.year}',
      if (overview.make != null) overview.make!,
      if (overview.model != null) overview.model!,
    ].join(' ');
    return DiagCard(
      title: s.assistantName,
      subtitle: overview.label,
      icon: Icons.psychology_alt_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VehicleImageCard(
            vehicleId: overview.vehicleId,
            make: overview.make,
            model: overview.model,
            year: overview.year,
            height: 120,
          ),
          const SizedBox(height: 10),
          if (model.isNotEmpty)
            DiagInfoRow(label: s.en ? 'Model' : 'الطراز', value: model),
          if (overview.specs != null &&
              overview.specs!.summary(english: s.en).isNotEmpty)
            DiagInfoRow(
              label: s.en ? 'Specs' : 'المواصفات',
              value: overview.specs!.summary(english: s.en),
            ),
          DiagInfoRow(
            label: s.healthScore,
            value: overview.healthScore == null
                ? s.notAvailable
                : '${overview.healthScore!.round()}/100 '
                    '(${overview.healthScoreFromServer ? s.serverScore : s.localScore})',
          ),
          DiagInfoRow(
            label: s.activeFaults,
            value: overview.activeFaults == null
                ? s.faultsNotRead
                : '${overview.activeFaults}',
            valueColor:
                (overview.activeFaults ?? 0) > 0 ? AppColors.error : null,
          ),
          DiagInfoRow(
            label: s.obdDevice,
            value: overview.deviceConnected
                ? '${s.connected} • ${overview.ecuResponding ? s.ecuResponding : s.ecuNotResponding}'
                : s.disconnected,
            valueColor: overview.deviceConnected
                ? AppColors.success
                : palette.textMuted,
          ),
          DiagInfoRow(
            label: s.liveData,
            value: overview.liveAvailable ? s.available : s.unavailable,
          ),
          DiagInfoRow(
            label: s.lastScan,
            value: overview.lastScanAt == null
                ? s.never
                : assistantTime(overview.lastScanAt!),
          ),
        ],
      ),
    );
  }
}

class _SuggestionsCard extends StatelessWidget {
  const _SuggestionsCard({required this.assistant, required this.onSelected});

  final VehicleAssistantController assistant;
  final ValueChanged<AssistantSuggestion> onSelected;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final items = assistant.suggestions;
    return DiagCard(
      title: s.suggestedQuestions,
      subtitle: assistant.suggestionsFromServer
          ? s.suggestionsServer
          : s.suggestionsLocal,
      icon: Icons.tips_and_updates_outlined,
      trailing: assistant.suggestionsLoading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : null,
      child: _SuggestionChips(items: items, onSelected: onSelected),
    );
  }
}

class _SuggestionChips extends StatelessWidget {
  const _SuggestionChips({required this.items, required this.onSelected});

  final List<AssistantSuggestion> items;
  final ValueChanged<AssistantSuggestion> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          ActionChip(
            avatar: Icon(
              item.origin == AssistantSuggestionOrigin.general
                  ? Icons.help_outline_rounded
                  : Icons.directions_car_rounded,
              size: 16,
              color: palette.onPrimary,
            ),
            label: Text(item.text,
                style: TextStyle(
                    fontSize: AppFontSize.caption, color: palette.text)),
            tooltip: item.reason,
            onPressed: () => onSelected(item),
          ),
      ],
    );
  }
}

class _ConversationsCard extends StatelessWidget {
  const _ConversationsCard({
    required this.assistant,
    required this.search,
    required this.onOpen,
    required this.onRetry,
  });

  final VehicleAssistantController assistant;
  final TextEditingController search;
  final ValueChanged<String> onOpen;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final palette = Palette.of(context);
    final issue = assistant.conversationsIssue;
    final items = assistant.conversations;
    Widget body;
    if (assistant.conversationsLoading && items.isEmpty) {
      body = const Column(children: [
        MotionSkeleton(height: 54),
        SizedBox(height: 8),
        MotionSkeleton(height: 54),
      ]);
    } else if (issue != null && items.isEmpty) {
      body = _IssueView(issue: issue, onRetry: onRetry);
    } else if (items.isEmpty) {
      body = EmptyState(
        compact: true,
        icon: Icons.forum_outlined,
        title: s.noConversations,
        message: s.noConversationsHint,
      );
    } else {
      body = Column(
        children: [
          for (final item in items)
            _ConversationTile(
              conversation: item,
              onOpen: () => onOpen(item.id),
            ),
          if (assistant.conversationsHasMore)
            TextButton(
              onPressed: assistant.conversationsLoading
                  ? null
                  : assistant.loadMoreConversations,
              child: Text(s.loadMore),
            ),
        ],
      );
    }
    return DiagCard(
      title: s.previousConversations,
      icon: Icons.forum_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              hintText: s.searchHint,
            ),
            onChanged: assistant.setSearchQuery,
            onSubmitted: (value) => assistant.loadConversations(query: value),
          ),
          if (assistant.searchLocalOnly && assistant.searchQuery.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(s.searchLocalOnly,
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted)),
            ),
          if (issue != null && items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ErrorBanner(message: issue.message),
            ),
          const SizedBox(height: 10),
          body,
        ],
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.conversation, required this.onOpen});

  final AssistantConversation conversation;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final palette = Palette.of(context);
    final time = conversation.sortTime;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading:
          Icon(Icons.chat_bubble_outline_rounded, color: palette.onPrimary),
      title: Text(
        conversation.title.isEmpty ? s.newConversation : conversation.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontWeight: FontWeight.w700, color: palette.text),
      ),
      subtitle: Text(
        <String>[
          if (conversation.lastMessagePreview != null)
            conversation.lastMessagePreview!,
          if (time != null) assistantTime(time),
        ].join(' • '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style:
            TextStyle(fontSize: AppFontSize.caption, color: palette.textMuted),
      ),
      trailing: _ConversationMenu(conversation: conversation),
      onTap: onOpen,
    );
  }
}

/// إعادة التسمية والحذف (بتأكيد صريح — §6.1).
class _ConversationMenu extends StatelessWidget {
  const _ConversationMenu({required this.conversation});

  final AssistantConversation conversation;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    return PopupMenuButton<String>(
      tooltip: s.en ? 'More' : 'المزيد',
      onSelected: (value) {
        if (value == 'rename') {
          unawaited(renameAssistantConversation(context, conversation));
        } else if (value == 'delete') {
          unawaited(deleteAssistantConversation(context, conversation));
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: 'rename', child: Text(s.rename)),
        PopupMenuItem(value: 'delete', child: Text(s.delete)),
      ],
    );
  }
}

Future<void> renameAssistantConversation(
    BuildContext context, AssistantConversation conversation) async {
  final s = AssistantStrings.of(context);
  final assistant = assistantOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final field = TextEditingController(text: conversation.title);
  final title = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(s.renameTitle),
      content: TextField(
        controller: field,
        autofocus: true,
        maxLength: 120,
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
        FilledButton(
            onPressed: () => Navigator.pop(context, field.text),
            child: Text(s.save)),
      ],
    ),
  );
  field.dispose();
  if (title == null || title.trim().isEmpty) return;
  final ok = await assistant.renameConversation(conversation.id, title);
  if (!ok) {
    messenger.showSnackBar(SnackBar(
        content: Text(assistant.actionIssue?.message ?? s.failedAnswer)));
  }
}

Future<bool> deleteAssistantConversation(
    BuildContext context, AssistantConversation conversation) async {
  final s = AssistantStrings.of(context);
  final assistant = assistantOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(s.deleteTitle),
      content: Text(s.deleteBody),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel)),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Palette.of(context).error,
              foregroundColor: Palette.of(context).onError),
          onPressed: () => Navigator.pop(context, true),
          child: Text(s.delete),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  final ok = await assistant.deleteConversation(conversation.id);
  if (!ok) {
    messenger.showSnackBar(SnackBar(
        content: Text(assistant.actionIssue?.message ?? s.failedAnswer)));
  }
  return ok;
}

class _IssueView extends StatelessWidget {
  const _IssueView({required this.issue, this.onRetry});

  final AssistantIssue issue;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final unavailable = issue.kind == AssistantIssueKind.backendUnavailable;
    // الرسالة الأولى مفهومة؛ نص الخادم التقني (رموز HTTP مثلاً) لا يُعرض
    // كرسالة أساسية.
    final friendly = FriendlyError.from(issue.message);
    final message = unavailable
        ? s.backendUnavailableHint()
        : (friendly.details == null ? issue.message : friendly.message);
    return Semantics(
      liveRegion: true,
      child: DiagNotice(
        title: s.issueTitle(issue.kind),
        message: message,
        icon: switch (issue.kind) {
          AssistantIssueKind.offline => Icons.cloud_off_rounded,
          AssistantIssueKind.backendUnavailable => Icons.cloud_queue_rounded,
          AssistantIssueKind.timeout => Icons.timer_off_outlined,
          AssistantIssueKind.unauthorized => Icons.lock_outline_rounded,
          _ => Icons.error_outline_rounded,
        },
        color: unavailable ? AppColors.warning : AppColors.error,
        action: onRetry == null
            ? null
            : TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(s.en ? 'Try again' : 'إعادة المحاولة'),
              ),
      ),
    );
  }
}

// ============================================================
// شاشة المحادثة (§13.2)
// ============================================================

class AssistantConversationScreen extends StatefulWidget {
  const AssistantConversationScreen({super.key, this.autofocus = false});

  /// تركيز حقل الكتابة بعد اكتمال انتقال الفتح (من QuickAIConversationBar).
  final bool autofocus;

  @override
  State<AssistantConversationScreen> createState() =>
      _AssistantConversationScreenState();
}

class _AssistantConversationScreenState
    extends State<AssistantConversationScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode();
  VehicleAssistantController? _assistant;
  int _lastCount = 0;
  int _lastLength = 0;
  Object? _lastTailId;
  bool _liveNoticeDismissed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final assistant = assistantOf(context);
    if (!identical(assistant, _assistant)) {
      _assistant?.removeListener(_onChange);
      _assistant = assistant;
      assistant.addListener(_onChange);
      final prefill = assistant.takePrefill();
      if (prefill != null) _input.text = prefill;
      if (widget.autofocus) _focusAfterTransition();
    }
  }

  /// لوحة المفاتيح بعد انتهاء حركة الفتح (لا تتزاحم الحركتان).
  void _focusAfterTransition() {
    final animation = ModalRoute.of(context)?.animation;
    void focus() {
      if (mounted) _focus.requestFocus();
    }

    if (animation == null || animation.isCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => focus());
      return;
    }
    void listener(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      animation.removeStatusListener(listener);
      focus();
    }

    animation.addStatusListener(listener);
  }

  @override
  void dispose() {
    _assistant?.removeListener(_onChange);
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// تمرير تلقائي للأسفل عند رسالة جديدة أو نص متدفق — فقط إن كان
  /// المستخدم قريباً من الأسفل (لا نقاطع قراءته لرسائل أقدم).
  void _onChange() {
    final assistant = _assistant;
    if (assistant == null || !mounted) return;
    final messages = assistant.messages;
    final length = messages.isEmpty ? 0 : messages.last.content.length;
    final tailId = messages.isEmpty ? null : messages.last.id;
    final grew = messages.length != _lastCount || length != _lastLength;
    // رسالة جديدة في الأسفل فقط: تحميل رسائل أقدم يضيف في الأعلى ويُبقي
    // آخر رسالة كما هي، فلا يقفز المستخدم إلى الأسفل أثناء قراءة السجل.
    final newMessage = messages.length > _lastCount && tailId != _lastTailId;
    _lastCount = messages.length;
    _lastLength = length;
    _lastTailId = tailId;
    if (!grew) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final nearBottom = position.maxScrollExtent - position.pixels < 160;
      if (!(newMessage || nearBottom)) return;
      // نص متدفق يتبع القراءة فوراً (بلا تراكم حركات)، والرسالة الجديدة
      // تنزلق بلطف — وفوراً عند تقليل الحركة.
      if (newMessage && !AppMotion.reduced(context)) {
        _scroll.animateTo(position.maxScrollExtent,
            duration: AppMotion.page, curve: AppMotion.standard);
      } else {
        _scroll.jumpTo(position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final controller = context.controller;
    final s = AssistantStrings.of(context);
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    final assistant = assistantOf(context);
    final reason = _isFleet(context) ||
            assistant.attachments.any(
                (item) => item.type == AssistantAttachmentType.liveSnapshot)
        ? null
        : controller.assistantLiveUnavailableReason(s.language);
    await assistant.send(text,
        language: s.language, liveUnavailableReason: reason);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.controller;
    final s = AssistantStrings.of(context);
    final assistant = assistantOf(context);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return ListenableBuilder(
      listenable: assistant,
      builder: (context, _) {
        final conversation = assistant.activeConversation;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              conversation == null || conversation.title.isEmpty
                  ? s.newConversation
                  : conversation.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: s.newConversation,
                icon: const Icon(Icons.add_comment_outlined),
                onPressed: assistant.sending
                    ? null
                    : () {
                        assistant.startNewConversation();
                        _input.clear();
                      },
              ),
              if (conversation != null)
                PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'rename') {
                      await renameAssistantConversation(context, conversation);
                    } else if (value == 'delete') {
                      final deleted = await deleteAssistantConversation(
                          context, conversation);
                      if (deleted && context.mounted) Navigator.pop(context);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(value: 'rename', child: Text(s.rename)),
                    PopupMenuItem(value: 'delete', child: Text(s.delete)),
                  ],
                ),
            ],
          ),
          body: !assistant.hasVehicle
              ? EmptyState(
                  icon: Icons.directions_car_outlined,
                  title: s.vehicleNotSelectedTitle,
                  message: s.vehicleNotSelectedMessage,
                )
              : controller.driveLocked
                  ? const DriveLockPanel()
                  : LayoutBuilder(
                      builder: (context, box) => Column(
                        children: [
                          // مع لوحة المفاتيح على شاشة صغيرة: التنبيهات تُمرَّر
                          // ولا تدفع مربع الكتابة خارج الشاشة.
                          ConstrainedBox(
                            constraints: BoxConstraints(
                                maxHeight: math.max(
                                    0,
                                    math.min(box.maxHeight * 0.4,
                                        box.maxHeight - 300))),
                            child: SingleChildScrollView(
                                child: _buildNotices(controller, assistant, s)),
                          ),
                          Expanded(
                              child: _buildMessages(controller, assistant, s)),
                          AiUsageComposerNotice(
                              controller: controller.aiUsage,
                              use: _use,
                              compact: typing),
                          _Composer(
                            assistant: assistant,
                            input: _input,
                            focus: _focus,
                            onSend: _send,
                          ),
                        ],
                      ),
                    ),
        );
      },
    );
  }

  AiUse get _use => _isFleet(context) ? AiUse.fleetAssistant : AiUse.assistant;

  Widget _buildNotices(AppController controller,
      VehicleAssistantController assistant, AssistantStrings s) {
    final notices = <Widget>[];
    final liveReason = _isFleet(context)
        ? null
        : controller.assistantLiveUnavailableReason(s.language);
    if (liveReason != null && !_liveNoticeDismissed) {
      notices.add(Row(
        children: [
          Expanded(
            child: DiagNotice(
              title: s.liveUnavailableTitle,
              message: liveReason,
              icon: Icons.sensors_off_rounded,
            ),
          ),
          IconButton(
            tooltip: s.en ? 'Dismiss' : 'إخفاء',
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () => setState(() => _liveNoticeDismissed = true),
          ),
        ],
      ));
    }
    final issue = assistant.sendIssue;
    if (issue != null) {
      final failed = assistant.lastFailedRequestId;
      // انتهاء الحد يقوله السطر فوق مربع الكتابة، فلا يتكرر هنا.
      notices.add(AiUsageBuilder(
          controller: controller.aiUsage,
          builder: (context, _) => controller.aiUsage
                  .blocked(_use, issue.refusal)
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _IssueView(issue: issue),
                    Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        if (failed != null)
                          TextButton.icon(
                            onPressed: assistant.sending
                                ? null
                                : () => assistant.retry(failed),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(s.retry),
                          ),
                        TextButton(
                          onPressed: assistant.clearSendIssue,
                          child: Text(s.en ? 'Dismiss' : 'إخفاء'),
                        ),
                      ],
                    ),
                  ],
                )));
    }
    if (notices.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        children: [
          for (final notice in notices)
            Padding(padding: const EdgeInsets.only(bottom: 6), child: notice),
        ],
      ),
    );
  }

  Widget _buildMessages(AppController controller,
      VehicleAssistantController assistant, AssistantStrings s) {
    final messages = assistant.messages;
    if (assistant.conversationNotFound) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: s.conversationNotFound,
        message: s.conversationNotFoundMessage,
        action: FilledButton(
          onPressed: assistant.startNewConversation,
          child: Text(s.newConversation),
        ),
      );
    }
    if (assistant.messagesLoading && messages.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          MotionSkeleton(height: 60),
          SizedBox(height: 10),
          MotionSkeleton(height: 120),
        ],
      );
    }
    final issue = assistant.messagesIssue;
    if (messages.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (issue != null)
            _IssueView(
              issue: issue,
              onRetry: () {
                final id = assistant.activeConversation?.id;
                if (id != null) assistant.openConversation(id);
              },
            ),
          EmptyState(
            icon: Icons.psychology_alt_rounded,
            title: s.emptyConversationTitle,
            message: s.emptyConversationMessage,
          ),
          if (assistant.suggestions.isNotEmpty)
            _SuggestionChips(
              items: assistant.suggestions.take(6).toList(),
              onSelected: (item) {
                for (final attachment in item.attachments) {
                  assistant.addAttachment(attachment);
                }
                _input.text = item.text;
                _focus.requestFocus();
              },
            ),
          const SizedBox(height: 12),
          DiagNotice(
            message: s.disclaimer,
            icon: Icons.health_and_safety_outlined,
            color: AppColors.warning,
          ),
        ],
      );
    }
    final lastAssistant =
        messages.lastIndexWhere((item) => item.isAssistant && !item.local);
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      itemCount: messages.length + (assistant.messagesHasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (assistant.messagesHasMore) {
          if (index == 0) {
            return Center(
              child: TextButton(
                onPressed: assistant.messagesLoading
                    ? null
                    : assistant.loadOlderMessages,
                child: Text(s.en ? 'Load older messages' : 'تحميل رسائل أقدم'),
              ),
            );
          }
          index -= 1;
        }
        final message = messages[index];
        // الحركة لآخر رسالتين فقط (الوافدة حديثاً)، لا عند التمرير في السجل.
        final recent = index >= messages.length - 2;
        Widget bubble;
        if (message.isUser) {
          bubble = _UserBubble(message: message, assistant: assistant);
        } else {
          bubble = Semantics(
            // يُعلن الرد عند اكتماله لقارئ الشاشة.
            liveRegion: index == lastAssistant &&
                message.status == AssistantMessageStatus.completed,
            child: _AssistantBubble(
              message: message,
              assistant: assistant,
              isLast: index == lastAssistant,
              question: _questionFor(messages, index),
              onFollowUp: (text) {
                _input.text = text;
                _focus.requestFocus();
              },
            ),
          );
        }
        if (!recent) return bubble;
        return MotionEntrance(
            key: ValueKey('msg-${message.id}'), child: bubble);
      },
    );
  }

  static String? _questionFor(List<AssistantMessage> messages, int index) {
    for (var i = index - 1; i >= 0; i--) {
      if (messages[i].isUser) return messages[i].content;
    }
    return null;
  }
}

// ============================================================
// الفقاعات
// ============================================================

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.message, required this.assistant});

  final AssistantMessage message;
  final VehicleAssistantController assistant;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = AssistantStrings.of(context);
    final failed = message.status == AssistantMessageStatus.failed ||
        message.status == AssistantMessageStatus.cancelled;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.85),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
          decoration: BoxDecoration(
            color: palette.onPrimary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(kRadius),
            border: failed
                ? Border.all(color: palette.error.withValues(alpha: 0.5))
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message.content,
                textDirection: AssistantMarkdown.directionOf(message.content,
                    fallback: Directionality.of(context)),
                style: TextStyle(
                    fontSize: AppFontSize.body,
                    color: palette.text,
                    height: 1.5),
              ),
              if (message.attachments.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final ref in message.attachments)
                      DiagTag(
                        label: ref.label,
                        color: palette.onPrimary,
                        icon: assistantAttachmentIcon(ref.type),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    switch (message.status) {
                      AssistantMessageStatus.sending => s.sending,
                      AssistantMessageStatus.failed => s.failedToSend,
                      AssistantMessageStatus.cancelled => s.cancelled,
                      _ => message.createdAt == null
                          ? ''
                          : assistantTime(message.createdAt!),
                    },
                    style: TextStyle(
                      fontSize: AppFontSize.micro,
                      color: failed ? palette.error : palette.textMuted,
                    ),
                  ),
                  if (failed && assistant.canRetry(message.requestId)) ...[
                    TextButton(
                      style: TextButton.styleFrom(),
                      onPressed: () => assistant.retry(message.requestId!),
                      child: Text(s.retry),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssistantBubble extends StatelessWidget {
  const _AssistantBubble({
    required this.message,
    required this.assistant,
    required this.isLast,
    required this.onFollowUp,
    this.question,
  });

  final AssistantMessage message;
  final VehicleAssistantController assistant;
  final bool isLast;
  final String? question;
  final ValueChanged<String> onFollowUp;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = AssistantStrings.of(context);
    final waiting = message.status == AssistantMessageStatus.pending ||
        (message.status == AssistantMessageStatus.streaming &&
            message.content.isEmpty);
    final insufficient =
        message.dataSufficiency == AssistantDataSufficiency.insufficient ||
            message.dataSufficiency == AssistantDataSufficiency.none;
    final done = message.status == AssistantMessageStatus.completed;
    final finished =
        done || message.status == AssistantMessageStatus.incomplete;
    final mode = AIResponseDetailMode.forQuestion(question);
    final children = <Widget>[
      Row(
        children: [
          Icon(Icons.psychology_alt_rounded,
              size: 18, color: palette.onPrimary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              s.assistantName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w800,
                  color: palette.onPrimary),
            ),
          ),
          if (message.createdAt != null)
            Flexible(
              child: Text(assistantTime(message.createdAt!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                      fontSize: AppFontSize.micro, color: palette.textMuted)),
            ),
        ],
      ),
      const SizedBox(height: 8),
    ];

    final notices = <Widget>[];
    if (message.status == AssistantMessageStatus.failed ||
        message.status == AssistantMessageStatus.incomplete ||
        message.status == AssistantMessageStatus.cancelled) {
      notices.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: DiagNotice(
          title: switch (message.status) {
            AssistantMessageStatus.incomplete => s.incomplete,
            AssistantMessageStatus.cancelled => s.cancelled,
            _ => s.failedAnswer,
          },
          message: message.errorMessage ?? '',
          icon: Icons.error_outline_rounded,
          color: message.status == AssistantMessageStatus.cancelled
              ? palette.textMuted
              : AppColors.error,
        ),
      ));
    }

    // كل ما يتبع الإجابة: مطوي حتى يطلبه المستخدم.
    final more = <Widget>[];
    if (finished) {
      if (message.suggestedActions.isNotEmpty) {
        more.add(_ActionsBlock(actions: message.suggestedActions));
      }
      // سؤال متابعة واحد ظاهر (والبقية ضمن التفاصيل)، وطلب التفصيل صريح.
      final followUps = <Widget>[
        for (final text in message.followUpQuestions.take(1))
          _followUpChip(text),
        if (isLast && done && mode == AIResponseDetailMode.concise)
          ActionChip(
            avatar: const Icon(Icons.notes_rounded, size: 16),
            label: Text(s.askDetail,
                style: const TextStyle(fontSize: AppFontSize.caption)),
            onPressed: () => onFollowUp(s.askDetailPrompt),
          ),
      ];
      if (followUps.isNotEmpty) {
        more.add(Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 6, runSpacing: 6, children: followUps),
        ));
      }
      more.add(const SizedBox(height: 8));
      more.add(AssistantMetaChips(message: message));
      more.add(_Toolbar(
        message: message,
        assistant: assistant,
        canRegenerate: isLast && !message.local,
        question: question,
      ));
    }

    if (waiting) {
      children.addAll([
        const LinearProgressIndicator(minHeight: 3),
        const SizedBox(height: 6),
        Text(
          s.phase(assistant.phase ?? AssistantRequestPhase.analyzing),
          style: TextStyle(
              fontSize: AppFontSize.caption, color: palette.textMuted),
        ),
      ]);
    } else {
      children.add(AIAssistantResponseRenderer(
        message: message,
        mode: mode,
        essential: <Widget>[
          if (finished) ..._essential(context, insufficient),
          if (finished) ...notices,
        ],
        details: finished ? _details(context) : const [],
        more: more,
      ));
      if (message.status == AssistantMessageStatus.streaming) {
        children.addAll([
          const SizedBox(height: 4),
          Row(children: [
            const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                assistant.phase == null
                    ? s.phase(AssistantRequestPhase.generating)
                    : s.phase(assistant.phase!),
                style: TextStyle(
                    fontSize: AppFontSize.micro, color: palette.textMuted),
              ),
            ),
          ]),
        ]);
      }
    }

    if (!finished) children.addAll(notices);

    // Material (لا Container ملوّن) حتى تظهر تأثيرات ListTile/ExpansionTile.
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadius),
          side: BorderSide(color: palette.border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }

  Widget _followUpChip(String text) => ActionChip(
        label:
            Text(text, style: const TextStyle(fontSize: AppFontSize.caption)),
        onPressed: () => onFollowUp(text),
      );

  static const int _visibleMaintenance = 3;

  Widget _maintenanceCard(
          BuildContext context, AssistantMaintenanceCard card) =>
      AssistantMaintenanceCardView(
        card: card,
        onOpen: () => openAssistantSource(
            context,
            AssistantSource(
                rawType: 'maintenance',
                type: AssistantSourceType.maintenanceRecord,
                id: card.id)),
      );

  /// ما يظهر دائماً مع الخلاصة: نقص البيانات، الأعطال (كلها)، وأقرب الصيانات.
  List<Widget> _essential(BuildContext context, bool insufficient) {
    final s = AssistantStrings.of(context);
    final cards = <Widget>[
      for (final card in message.dtcCards)
        AssistantDtcCardView(
          card: card,
          onOpen: () => openAssistantSource(
              context,
              AssistantSource(
                  rawType: 'dtc',
                  type: AssistantSourceType.dtc,
                  code: card.code)),
        ),
      for (final card in message.maintenanceCards.take(_visibleMaintenance))
        _maintenanceCard(context, card),
    ];
    return <Widget>[
      if (insufficient)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: DiagNotice(
            title: s.en ? 'Insufficient data' : 'البيانات غير كافية',
            message: s.en
                ? 'Tap "Show more" for limitations and recommended tests.'
                : 'اضغط «إظهار المزيد» لمعرفة الحدود والفحوصات المقترحة.',
            icon: Icons.data_array_rounded,
            color: AppColors.warning,
          ),
        ),
      if (cards.isNotEmpty) ...[const SizedBox(height: 8), ...cards],
    ];
  }

  /// كل ما سوى الخلاصة — محفوظ كاملاً خلف «التفاصيل والأدلة».
  List<Widget> _details(BuildContext context) {
    final palette = Palette.of(context);
    final s = AssistantStrings.of(context);
    final components = <Widget>[
      for (final card in message.maintenanceCards.skip(_visibleMaintenance))
        _maintenanceCard(context, card),
      for (final card in message.sensorCards)
        AssistantSensorCardView(
          card: card,
          onOpen: () => showAssistantSensorChart(context, card.key),
        ),
      for (final chart in message.charts) AssistantChartView(chart: chart),
      if (message.healthSummary != null)
        AssistantHealthSummaryView(
          summary: message.healthSummary!,
          onOpen: () => openAssistantSource(
              context,
              const AssistantSource(
                  rawType: 'health_score',
                  type: AssistantSourceType.healthScore)),
        ),
    ];
    return <Widget>[
      if (message.sections.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final section in message.sections)
          AssistantSectionView(section: section),
      ],
      if (components.isNotEmpty) ...[const SizedBox(height: 8), ...components],
      if (message.recommendedTests.isNotEmpty)
        _ListBlock(
            title: s.recommendedTests,
            icon: Icons.checklist_rounded,
            items: message.recommendedTests),
      if (message.limitations.isNotEmpty)
        _ListBlock(
            title: s.limitations,
            icon: Icons.info_outline_rounded,
            items: message.limitations),
      if (message.sources.isNotEmpty)
        _SourcesBlock(message: message, controller: context.controller),
      if (message.followUpQuestions.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.followUps,
                  style: TextStyle(
                      fontSize: AppFontSize.caption,
                      fontWeight: FontWeight.w800,
                      color: palette.textMuted)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final text in message.followUpQuestions.skip(1))
                    _followUpChip(text),
                ],
              ),
            ],
          ),
        ),
    ];
  }
}

class _ListBlock extends StatelessWidget {
  const _ListBlock(
      {required this.title, required this.icon, required this.items});

  final String title;
  final IconData icon;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(icon, size: 15, color: palette.textMuted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontSize: AppFontSize.caption,
                      fontWeight: FontWeight.w800,
                      color: palette.textMuted)),
            ),
          ]),
          const SizedBox(height: 2),
          AssistantMarkdown(items.map((item) => '- $item').join('\n'),
              fontSize: AppFontSize.bodySmall),
        ],
      ),
    );
  }
}

class _SourcesBlock extends StatelessWidget {
  const _SourcesBlock({required this.message, required this.controller});

  final AssistantMessage message;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          initiallyExpanded: message.sources.length <= 3,
          leading: Icon(Icons.fact_check_outlined, color: palette.onPrimary),
          title: Text(
            '${s.sources} (${message.sources.length})',
            style: TextStyle(
                fontSize: AppFontSize.bodySmall,
                fontWeight: FontWeight.w800,
                color: palette.text),
          ),
          children: [
            for (final source in message.sources)
              Builder(builder: (context) {
                final blocked =
                    assistantSourceBlockReason(controller, source, en: s.en);
                return AssistantSourceTile(
                  source: source,
                  blockedReason: blocked,
                  onOpen: blocked == null
                      ? () => openAssistantSource(context, source)
                      : null,
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _ActionsBlock extends StatelessWidget {
  const _ActionsBlock({required this.actions});

  final List<AssistantAction> actions;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.actions,
              style: TextStyle(
                  fontSize: AppFontSize.caption,
                  fontWeight: FontWeight.w800,
                  color: palette.textMuted)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final action in actions)
                action.supported
                    ? OutlinedButton.icon(
                        onPressed: () => runAssistantAction(context, action),
                        icon: Icon(
                          action.type!.requiresConfirmation
                              ? Icons.touch_app_rounded
                              : Icons.open_in_new_rounded,
                          size: 16,
                        ),
                        label: Text(action.label,
                            style:
                                const TextStyle(fontSize: AppFontSize.caption)),
                      )
                    : Tooltip(
                        message: s.unsupportedAction,
                        child: DiagTag(
                          label: '${action.label} — ${s.unsupportedAction}',
                          color: palette.textMuted,
                          icon: Icons.block_rounded,
                        ),
                      ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.message,
    required this.assistant,
    required this.canRegenerate,
    this.question,
  });

  final AssistantMessage message;
  final VehicleAssistantController assistant;
  final bool canRegenerate;
  final String? question;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final palette = Palette.of(context);
    final feedback = message.feedback;
    final canFeedback =
        !message.local && message.status == AssistantMessageStatus.completed;
    return Row(
      children: [
        IconButton(
          tooltip: s.copy,
          icon: const Icon(Icons.copy_rounded, size: 18),
          onPressed: message.content.isEmpty
              ? null
              : () {
                  Clipboard.setData(ClipboardData(text: message.content));
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(s.copied)));
                },
        ),
        IconButton(
          tooltip: s.share,
          icon: const Icon(Icons.share_rounded, size: 18),
          onPressed: message.content.isEmpty
              ? null
              : () =>
                  shareAssistantAnswer(context, message, question: question),
        ),
        if (canRegenerate)
          IconButton(
            tooltip: s.regenerate,
            icon: const Icon(Icons.autorenew_rounded, size: 18),
            onPressed: assistant.sending
                ? null
                : () => assistant.regenerate(message.id, language: s.language),
          ),
        const Spacer(),
        if (canFeedback) ...[
          IconButton(
            tooltip: s.feedbackHelpful,
            icon: Icon(
              feedback == AssistantFeedbackType.helpful
                  ? Icons.thumb_up_alt_rounded
                  : Icons.thumb_up_alt_outlined,
              size: 18,
              color: feedback == AssistantFeedbackType.helpful
                  ? palette.success
                  : palette.textMuted,
            ),
            onPressed: () async {
              final ok = await assistant.submitFeedback(
                  message.id, AssistantFeedbackType.helpful);
              if (context.mounted) _feedbackResult(context, ok);
            },
          ),
          IconButton(
            tooltip: s.feedbackNotHelpful,
            icon: Icon(
              feedback != null && feedback != AssistantFeedbackType.helpful
                  ? Icons.thumb_down_alt_rounded
                  : Icons.thumb_down_alt_outlined,
              size: 18,
              color:
                  feedback != null && feedback != AssistantFeedbackType.helpful
                      ? palette.error
                      : palette.textMuted,
            ),
            onPressed: () => _negativeFeedback(context),
          ),
        ],
      ],
    );
  }

  void _feedbackResult(BuildContext context, bool ok) {
    final s = AssistantStrings.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(ok
              ? s.feedbackThanks
              : (assistant.actionIssue?.message ?? s.failedAnswer))));
  }

  Future<void> _negativeFeedback(BuildContext context) async {
    final s = AssistantStrings.of(context);
    final result = await showModalBottomSheet<(AssistantFeedbackType, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _FeedbackSheet(strings: s),
    );
    if (result == null || !context.mounted) return;
    final ok = await assistant.submitFeedback(message.id, result.$1,
        comment: result.$2.trim().isEmpty ? null : result.$2);
    if (context.mounted) _feedbackResult(context, ok);
  }
}

class _FeedbackSheet extends StatefulWidget {
  const _FeedbackSheet({required this.strings});

  final AssistantStrings strings;

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  AssistantFeedbackType _type = AssistantFeedbackType.notHelpful;
  final TextEditingController _comment = TextEditingController();

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final options = <(AssistantFeedbackType, String)>[
      (AssistantFeedbackType.notHelpful, s.feedbackNotHelpful),
      (AssistantFeedbackType.incorrect, s.feedbackIncorrect),
      (AssistantFeedbackType.missingInformation, s.feedbackMissing),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.feedbackTitle,
              style: const TextStyle(
                  fontSize: AppFontSize.title, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options)
                ChoiceChip(
                  label: Text(option.$2),
                  selected: _type == option.$1,
                  onSelected: (_) => setState(() => _type = option.$1),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _comment,
            maxLength: 1000,
            maxLines: 3,
            decoration: InputDecoration(hintText: s.feedbackComment),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (_type, _comment.text)),
            child: Text(s.feedbackSend),
          ),
        ],
      ),
    );
  }
}

/// مشاركة الرد كملف PDF عبر خدمة التقارير الموجودة.
Future<void> shareAssistantAnswer(
    BuildContext context, AssistantMessage message,
    {String? question}) async {
  final controller = context.controller;
  final s = AssistantStrings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final paragraphs = <String>[
    if (question != null) '${s.en ? 'Question' : 'السؤال'}: $question',
    assistantPlainText(message.content),
    for (final section in message.sections)
      '${s.infoKind(section.kind)}: ${assistantPlainText(section.text)}',
    if (message.limitations.isNotEmpty)
      '${s.limitations}: ${message.limitations.join('؛ ')}',
    if (message.sources.isNotEmpty)
      '${s.sources}: ${message.sources.map((src) => '${s.sourceType(src.type)} ${src.label ?? src.code ?? src.id ?? ''}'.trim()).join('؛ ')}',
    if (message.createdAt != null) assistantTime(message.createdAt!),
    s.disclaimer,
  ];
  final bytes = await controller.generateSectionReport(
    options: ReportOptions.forType(ReportType.aiAnalysis),
    sections: <ReportSection>[
      ReportSection(title: s.reportTitle, paragraphs: paragraphs)
    ],
    referenceTime: message.createdAt,
  );
  if (bytes == null) {
    messenger.showSnackBar(
        SnackBar(content: Text(controller.reportError ?? s.failedAnswer)));
    return;
  }
  await Printing.sharePdf(
    bytes: bytes,
    filename: 'assistant-answer-'
        '${(message.createdAt ?? DateTime.now()).toIso8601String().split('T').first}.pdf',
    subject: s.reportTitle,
  );
}

// ============================================================
// مربع الكتابة والمرفقات (§13.3)
// ============================================================

class _Composer extends StatelessWidget {
  const _Composer({
    required this.assistant,
    required this.input,
    required this.focus,
    required this.onSend,
  });

  final VehicleAssistantController assistant;
  final TextEditingController input;
  final FocusNode focus;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final s = AssistantStrings.of(context);
    final palette = Palette.of(context);
    final attachments = assistant.attachments;
    final sending = assistant.sending;
    return Material(
      color: palette.card,
      elevation: 4,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // كل المرفقات ظاهرة قبل الإرسال (التفاف، بحد أقصى للارتفاع).
              if (attachments.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 108),
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final item in attachments)
                          AssistantAttachmentChip(
                            attachment: item,
                            onRemove: sending
                                ? null
                                : () => assistant.removeAttachment(item.key),
                          ),
                      ],
                    ),
                  ),
                ),
              if (assistant.attachmentIssue != null)
                Text(assistant.attachmentIssue!,
                    style: TextStyle(
                        fontSize: AppFontSize.micro, color: palette.error)),
              // أثناء الإرسال يقولها الزر نفسه.
              if (sending &&
                  assistant.phase != null &&
                  !AssistantSendButton.isDelivering(assistant.phase))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(s.phase(assistant.phase!),
                      style: TextStyle(
                          fontSize: AppFontSize.micro,
                          color: palette.textMuted)),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // سجلات الأسطول يجمعها الخادم من السيارات المسموحة.
                  if (!_isFleet(context))
                    IconButton(
                      tooltip: s.attach,
                      icon: const Icon(Icons.attach_file_rounded),
                      onPressed: sending
                          ? null
                          : () => showAssistantAttachSheet(context),
                    ),
                  Expanded(
                    child: TextField(
                      controller: input,
                      focusNode: focus,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: AssistantMessageRequest.maxMessageLength,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hintText: s.composerHint,
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AssistantSendButton(
                    sending: sending,
                    phase: assistant.phase,
                    onSend: onSend,
                    onStop: assistant.cancel,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// قائمة السجلات المتاحة للإرفاق (من بيانات المركبة الفعلية فقط).
Future<void> showAssistantAttachSheet(BuildContext context) {
  final controller = context.controller;
  final s = AssistantStrings.of(context);
  final language = s.language;
  final live = controller.assistantLiveSnapshot(language);
  final session = controller.assistantLiveSnapshot(language,
      mode: AssistantLiveSnapshotMode.session);
  final liveReason = controller.assistantLiveUnavailableReason(language);
  final groups = <AssistantAttachmentType, List<AssistantAttachment>>{
    AssistantAttachmentType.liveSnapshot: <AssistantAttachment>[
      if (live != null) live,
      if (session != null) session,
    ],
    AssistantAttachmentType.dtc:
        controller.assistantActiveDtcAttachments(language),
    AssistantAttachmentType.diagnosticSession:
        controller.assistantSessionAttachments(language),
    AssistantAttachmentType.diagnosticReport: <AssistantAttachment>[
      if (controller.assistantCurrentReportAttachment(language)
          case final AssistantAttachment a)
        a,
    ],
    AssistantAttachmentType.freezeFrame:
        controller.assistantFreezeFrameAttachments(language),
    AssistantAttachmentType.sensor:
        controller.assistantSensorHistoryAttachments(language),
    AssistantAttachmentType.liveRecording:
        controller.assistantRecordingAttachments(language),
    AssistantAttachmentType.maintenanceRecord:
        controller.assistantMaintenanceAttachments(language),
    AssistantAttachmentType.maintenancePlanItem:
        controller.assistantMaintenanceItemAttachments(language),
    AssistantAttachmentType.baselineReport: <AssistantAttachment>[
      if (controller.assistantBaselineAttachment(language)
          case final AssistantAttachment a)
        a,
    ],
    AssistantAttachmentType.healthScore: <AssistantAttachment>[
      if (controller.assistantHealthScoreAttachment(language)
          case final AssistantAttachment a)
        a,
    ],
    AssistantAttachmentType.aiAnalysis:
        controller.assistantAnalysisAttachments(language),
    AssistantAttachmentType.trip: controller.assistantTripAttachments(language),
    AssistantAttachmentType.notification:
        controller.assistantNotificationAttachments(language),
  };
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListenableBuilder(
        listenable: controller.assistant,
        builder: (context, _) {
          final palette = Palette.of(context);
          final attached =
              controller.assistant.attachments.map((item) => item.key).toSet();
          return ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Text(s.attachTitle,
                  style: TextStyle(
                      fontSize: AppFontSize.title,
                      fontWeight: FontWeight.w800,
                      color: palette.text)),
              const SizedBox(height: 4),
              Text(s.attachHint,
                  style: TextStyle(
                      fontSize: AppFontSize.caption, color: palette.textMuted)),
              const SizedBox(height: 8),
              for (final entry in groups.entries)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  leading: Icon(assistantAttachmentIcon(entry.key),
                      color: palette.onPrimary),
                  title: Text(
                      '${s.attachmentType(entry.key)} (${entry.value.length})'),
                  children: [
                    if (entry.key == AssistantAttachmentType.liveSnapshot &&
                        entry.value.isEmpty &&
                        liveReason != null)
                      DiagNotice(
                          message: liveReason, icon: Icons.sensors_off_rounded),
                    if (entry.value.isEmpty &&
                        entry.key != AssistantAttachmentType.liveSnapshot)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(s.nothingToAttach,
                            style: TextStyle(color: palette.textMuted)),
                      ),
                    for (final item in entry.value)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: attached.contains(item.key),
                        title: Text(
                          item.type == AssistantAttachmentType.liveSnapshot
                              ? (item.snapshot?.mode ==
                                      AssistantLiveSnapshotMode.session
                                  ? s.liveSessionSummary
                                  : s.liveSnapshotNow)
                              : item.label,
                          style:
                              const TextStyle(fontSize: AppFontSize.bodySmall),
                        ),
                        subtitle: Text(
                          <String>[
                            if (item.subtitle != null) item.subtitle!,
                            if (item.type ==
                                AssistantAttachmentType.liveSnapshot)
                              item.label,
                            s.syncStatus(item.syncStatus),
                          ].join(' • '),
                          style: const TextStyle(fontSize: AppFontSize.micro),
                        ),
                        onChanged: (value) {
                          if (value == true) {
                            final issue =
                                controller.assistant.addAttachment(item);
                            if (issue != null) {
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(content: Text(issue)));
                            }
                          } else {
                            controller.assistant.removeAttachment(item.key);
                          }
                        },
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    ),
  );
}
