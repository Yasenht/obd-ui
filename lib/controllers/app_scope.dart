import 'package:flutter/material.dart';

import 'app_controller.dart';

/// مزوّد حالة التطبيق فوق الشجرة — تغليف بسيط حول InheritedNotifier
/// (بدون حزم خارجية) بحيث يعيد البناء عند أي تغيير في [AppController].
class AppScope extends InheritedNotifier<Listenable> {
  const AppScope({
    super.key,
    required this.controller,
    required super.child,
  })  : revision = 0,
        super(notifier: controller);

  /// نطاق [VisibleAppScope]: المتحكم نفسه بإشعارات قابلة للإيقاف.
  const AppScope._gated({
    required this.controller,
    required Listenable? updates,
    required this.revision,
    required super.child,
  }) : super(notifier: updates);

  final AppController controller;

  /// يزيد عند عودة جزء كان مخفياً: يُبنى بالقيم الحالية.
  final int revision;

  @override
  bool updateShouldNotify(covariant AppScope oldWidget) =>
      controller != oldWidget.controller ||
      revision != oldWidget.revision ||
      super.updateShouldNotify(oldWidget);

  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope غير موجود في الشجرة فوق هذا السياق.');
    return scope!.controller;
  }

  /// مثل [of] لكن null بدل الخطأ إن لم يوجد AppScope (شاشات تُستخدم أيضاً
  /// خارج شجرة التطبيق، مثل بعض الاختبارات).
  static AppController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()?.controller;
}

/// جزء من التطبيق لا يُعاد بناؤه مع كل تحديث وهو مخفي (تبويب آخر، أو شاشة
/// فوقه)، ويُبنى بالقيم الحالية فور ظهوره. المرجع هو [TickerMode].
class VisibleAppScope extends StatefulWidget {
  const VisibleAppScope({super.key, required this.child});

  final Widget child;

  @override
  State<VisibleAppScope> createState() => _VisibleAppScopeState();
}

class _VisibleAppScopeState extends State<VisibleAppScope> {
  bool? _visible;
  int _revision = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && _visible == false) _revision++;
    _visible = visible;
  }

  @override
  Widget build(BuildContext context) {
    // بلا اعتماد على النطاق الأعلى: وإلا أُعيد بناء هذا الجزء مع كل تحديث.
    final controller =
        context.getInheritedWidgetOfExactType<AppScope>()!.controller;
    return AppScope._gated(
      controller: controller,
      updates: _visible! ? controller : null,
      revision: _revision,
      child: widget.child,
    );
  }
}

extension AppContextX on BuildContext {
  /// وصول مختصر: `context.controller.someState`.
  AppController get controller => AppScope.of(this);
}
