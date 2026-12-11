import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إعدادات رسالة العودة — المكان الوحيد لتغيير المدد.
abstract final class WelcomeBackPolicy {
  /// أقل مدة غياب تظهر بعدها رسالة العودة.
  static const Duration inactivityThreshold = Duration(hours: 48);

  /// غياب طويل: رسالة مراجعة البيانات والصيانة.
  static const Duration longAbsence = Duration(days: 7);

  /// أقل فاصل بين حفظين لوقت النشاط أثناء الاستخدام.
  static const Duration persistEvery = Duration(minutes: 1);
}

/// عودة واحدة بعد غياب مؤهل.
@immutable
class WelcomeBackReturn {
  const WelcomeBackReturn({
    required this.lastActiveAt,
    required this.inactiveFor,
    required this.variation,
  });

  final DateTime lastActiveAt;
  final Duration inactiveFor;

  /// رقم متزايد محفوظ: يختار صياغة مختلفة في كل عودة.
  final int variation;
}

/// يتتبع آخر نشاط فعلي للمستخدم (فتح التطبيق، لمس الشاشة، مغادرته).
///
/// المراقبة في الخلفية لا تستدعي أياً من هذه الدوال، فلا تُحسب نشاطاً. وقت
/// النشاط محفوظ بين مرات التشغيل، ويُحدَّث لحظة رصد العودة: فلا تتكرر
/// الرسالة لنفس فترة الغياب حتى لو أُعيد تشغيل التطبيق.
class UserLastActiveTracker extends ChangeNotifier {
  UserLastActiveTracker({
    DateTime Function()? clock,
    Future<SharedPreferences> Function()? preferencesLoader,
    this.threshold = WelcomeBackPolicy.inactivityThreshold,
  })  : _clock = clock ?? DateTime.now,
        _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  final DateTime Function() _clock;
  final Future<SharedPreferences> Function() _preferencesLoader;
  final Duration threshold;

  static const String lastActiveKey = 'user_activity_v1.last_active';
  static const String variationKey = 'user_activity_v1.welcome_variation';

  DateTime? _lastActive;
  DateTime? _persistedAt;
  bool _loaded = false;
  bool _disposed = false;
  WelcomeBackReturn? _pending;
  Future<void> _queue = Future<void>.value();

  DateTime? get lastActiveAt => _lastActive;

  /// عودة تنتظر العرض (null = لا رسالة).
  WelcomeBackReturn? get pendingReturn => _pending;

  /// هل ظهرت بطاقة العودة الحالية فعلاً؟ (لا يعاد تشغيل حركة ظهورها).
  bool presented = false;

  /// التطبيق أمام المستخدم الآن: تُحسب مدة الغياب ثم يبدأ العدّ من جديد.
  Future<void> onForeground() => _run((prefs) async {
        final now = _clock().toUtc();
        final last = _lastActive;
        if (last != null) {
          final inactive = now.difference(last);
          // ساعة الجهاز رجعت للخلف: لا استنتاج.
          if (!inactive.isNegative && inactive >= threshold) {
            final variation = (prefs.getInt(variationKey) ?? -1) + 1;
            await prefs.setInt(variationKey, variation);
            presented = false;
            _pending = WelcomeBackReturn(
              lastActiveAt: last,
              inactiveFor: inactive,
              variation: variation,
            );
          }
        }
        await _mark(prefs, now);
        _notify();
      });

  /// غادر المستخدم التطبيق.
  Future<void> onBackground() =>
      _run((prefs) => _mark(prefs, _clock().toUtc()));

  /// لمسة من المستخدم. الحفظ على فترات حتى لا تُكتب كل لمسة.
  void recordInteraction() {
    final now = _clock().toUtc();
    final persisted = _persistedAt;
    if (!_loaded) return;
    _lastActive = now;
    if (persisted != null &&
        now.difference(persisted).abs() < WelcomeBackPolicy.persistEvery) {
      return;
    }
    _persistedAt = now;
    unawaited(_run((prefs) => _mark(prefs, now)));
  }

  /// يعيد قراءة الوقت المحفوظ (محاكاة الغياب في أداة المعاينة والاختبار).
  @visibleForTesting
  void debugReload() => _loaded = false;

  void dismissReturn() {
    if (_pending == null) return;
    _pending = null;
    presented = false;
    _notify();
  }

  Future<void> _mark(SharedPreferences prefs, DateTime now) async {
    _lastActive = now;
    _persistedAt = now;
    await prefs.setString(lastActiveKey, now.toIso8601String());
  }

  Future<void> _run(Future<void> Function(SharedPreferences prefs) action) {
    final run = _queue.then((_) async {
      if (_disposed) return;
      try {
        final prefs = await _preferencesLoader();
        if (!_loaded) {
          _lastActive =
              DateTime.tryParse(prefs.getString(lastActiveKey) ?? '')?.toUtc();
          _loaded = true;
        }
        await action(prefs);
      } catch (error) {
        debugPrint('UserLastActiveTracker: $error');
      }
    });
    _queue = run;
    return run;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
