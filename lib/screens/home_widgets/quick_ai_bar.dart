import 'package:flutter/material.dart';

import '../../controllers/app_scope.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_motion.dart';
import '../history_screen.dart';
import '../main_shell.dart' show openAssistantTab;
import '../vehicle_assistant_screen.dart';

// ============================================================
// QuickAIConversationBar — شريط «اسأل عن سيارتك…» الثابت أعلى شريط التنقل
// ============================================================
//
// مدخل للمساعد الذكي الموجود (لا واجهة محادثة ولا خدمة مكررة): الضغط يبدأ
// محادثة جديدة للمركبة المختارة عبر [VehicleAssistantController.prepare] ثم
// يفتح [AssistantConversationScreen] نفسها مع تركيز حقل الكتابة. لا حقل
// كتابة في الرئيسية نفسها، فلا لوحة مفاتيح تزاحم المحتوى أو الدوّار.
// المعرّفات موثّقة في UI_COMPONENT_REGISTRY.md.

class _Strings {
  const _Strings._(this.en);

  final bool en;

  static _Strings of(BuildContext context) =>
      _Strings._(Localizations.maybeLocaleOf(context)?.languageCode == 'en');

  String get placeholder =>
      en ? 'Ask about your vehicle...' : 'اسأل عن سيارتك...';
  String get semantics => en
      ? 'Ask about your vehicle. Opens the AI Vehicle Assistant'
      : 'اسأل عن سيارتك. يفتح المساعد الذكي للمركبة';
  String get start => en ? 'Start conversation' : 'بدء المحادثة';
  String get history => en ? 'History' : 'السجل';
}

/// يفتح المساعد الذكي الموجود من الشريط: محادثة جديدة للمركبة المختارة مع
/// تركيز الكتابة، أو تبويب المساعد (حالة «اختر مركبة») إن لم تُختر مركبة.
/// السجل والمحادثات السابقة تبقى كما هي.
Future<void> openQuickAIConversation(BuildContext context) async {
  final assistant = context.controller.assistant;
  if (!assistant.hasVehicle) {
    openAssistantTab(context);
    return;
  }
  assistant.prepare(source: 'home_quick_bar');
  await Navigator.of(context).push(_QuickAIRoute(
    reduced: AppMotion.reduced(context),
    builder: (_) => const AssistantConversationScreen(autofocus: true),
  ));
}

/// انتقال الشريط إلى المحادثة: الشاشة تنبثق من أسفل (حيث الشريط) بتلاشٍ
/// وانزلاق قصير وتحجيم خفيف — نفس منحنيات التطبيق، وبلا حركة عند تقليلها.
class _QuickAIRoute<T> extends PageRouteBuilder<T> {
  _QuickAIRoute({required bool reduced, required WidgetBuilder builder})
      : super(
          transitionDuration: reduced ? Duration.zero : AppMotion.page,
          reverseTransitionDuration: reduced ? Duration.zero : AppMotion.short,
          pageBuilder: (context, _, __) => builder(context),
          transitionsBuilder: (context, animation, _, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: AppMotion.standard,
              reverseCurve: AppMotion.exit,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, .06),
                  end: Offset.zero,
                ).animate(curved),
                child: ScaleTransition(
                  alignment: Alignment.bottomCenter,
                  scale: Tween<double>(begin: .97, end: 1).animate(curved),
                  child: child,
                ),
              ),
            );
          },
        );
}

/// QuickAIConversationBar — الشريط الثابت (Scaffold.bottomNavigationBar في
/// الرئيسية: فوق شريط التنقل مباشرة، ولا يغطي المحتوى لأن جسم الصفحة
/// يتقلص بقدره، ويحترم المنطقة الآمنة على الشاشات العريضة بلا شريط سفلي).
class QuickAIConversationBar extends StatelessWidget {
  const QuickAIConversationBar({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final s = _Strings.of(context);
    void open() {
      AppHaptics.selection(context);
      openQuickAIConversation(context);
    }

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.screen, AppSpace.xs, AppSpace.screen, AppSpace.sm),
          child: Semantics(
            button: true,
            label: s.semantics,
            excludeSemantics: true,
            onTap: open,
            child: MotionPress(
              scale: .98,
              child: Material(
                key: const ValueKey('quick-ai-conversation-bar'),
                color: palette.card,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: palette.onPrimary
                        .withValues(alpha: palette.isDark ? .35 : .28),
                  ),
                ),
                shadowColor: Colors.black,
                elevation: palette.isDark ? 0 : 3,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: open,
                  child: SizedBox(
                    height: 52,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                          AppSpace.sm, 0, AppSpace.xs + 2, 0),
                      child: Row(
                        children: [
                          const QuickAIConversationIcon(),
                          const SizedBox(width: AppSpace.sm + 2),
                          Expanded(
                            child: QuickAIConversationInput(
                                placeholder: s.placeholder),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          QuickAIConversationButton(
                              tooltip: s.start, onPressed: open),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// QuickAIConversationIcon — أيقونة الذكاء (Sparkles) بلون الهوية.
class QuickAIConversationIcon extends StatelessWidget {
  const QuickAIConversationIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: palette.tint(palette.onPrimary, .12),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.auto_awesome_rounded,
          size: AppSizes.iconMd, color: palette.onPrimary),
    );
  }
}

/// QuickAIConversationInput — مظهر حقل الكتابة (نص إرشادي). الكتابة نفسها
/// تتم في محادثة المساعد الموجودة حتى لا تُفقد الرسالة أو تتكرر.
class QuickAIConversationInput extends StatelessWidget {
  const QuickAIConversationInput({super.key, required this.placeholder});

  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Text(
      placeholder,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: AppFontSize.body,
        fontWeight: FontWeight.w500,
        color: palette.textMuted,
      ),
    );
  }
}

/// QuickAIConversationButton — زر بدء المحادثة (سهم للأعلى كأزرار الإرسال).
class QuickAIConversationButton extends StatelessWidget {
  const QuickAIConversationButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return MotionPress(
      scale: .9,
      child: IconButton(
        key: const ValueKey('quick-ai-conversation-button'),
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(38),
          minimumSize: const Size.square(38),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.padded,
          backgroundColor:
              palette.isDark ? AppColors.oliveLight : AppColors.primary,
          foregroundColor: palette.isDark ? AppColors.oliveDark : Colors.white,
        ),
        icon: const Icon(Icons.arrow_upward_rounded, size: AppSizes.iconMd),
      ),
    );
  }
}

// ============================================================
// HeaderHistoryButton — السجل في شريط التطبيق
// ============================================================

/// HeaderHistoryButton — يفتح شاشة السجل الموجودة ([HistoryScreen]) كمسار
/// عادي (رجوع طبيعي). نُقل من شريط التنقل السفلي إلى الترويسة.
class HeaderHistoryButton extends StatelessWidget {
  const HeaderHistoryButton({super.key});

  @override
  Widget build(BuildContext context) {
    final s = _Strings.of(context);
    return MotionPress(
      scale: .9,
      child: IconButton(
        key: const ValueKey('header-history-button'),
        tooltip: s.history,
        icon: const Icon(Icons.history_rounded),
        onPressed: () {
          AppHaptics.selection(context);
          Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const HistoryScreen()));
        },
      ),
    );
  }
}
