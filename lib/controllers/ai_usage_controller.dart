import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/ai_usage.dart';
import '../services/health_backend_api.dart';

/// رصيد الذكاء الاصطناعي لهذا الحساب.
///
/// يُبنى مع `AppController` لحساب واحد ويُستبدل معه، فلا ينتقل رصيد بين
/// حسابين. الخادم الأقدم يرد 404: يبقى [usage] فارغاً ولا يظهر شيء ولا خطأ.
class AiUsageController extends ChangeNotifier {
  AiUsageController({
    required this.api,
    required this.enabled,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final HealthBackendApi api;

  /// هل توجد جلسة دخول لهذا الحساب.
  final bool Function() enabled;
  final DateTime Function() _clock;

  AiUsage? _usage;
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;

  DateTime get now => _clock();

  /// null = غير معروف: خادم أقدم، أو لا اتصال، أو مرّ موعد التجدد.
  AiUsage? get usage =>
      _usage == null || _usage!.expiredAt(now) ? null : _usage;

  /// الأرقام المحفوظة تخص يوماً انتهى ويلزم جلبها من جديد.
  bool get expired => _usage != null && usage == null;

  /// يجلب الأرقام. طلب يصل أثناء الجلب يعيده مرة أخرى: الرد الجاري قد يسبق
  /// آخر استخدام.
  Future<void> refresh() {
    if (_disposed || !enabled()) return Future<void>.value();
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  /// بعد استخدام ناجح. لا يسأل خادماً لم يرد بالأرقام من قبل.
  void used() {
    if (_usage != null) unawaited(refresh());
  }

  /// هل رفض الخادم [use] بسبب حد يومي؟ false = سبب آخر، كالحد القصير.
  bool blocked(AiUse use, AiRefusal? refusal) {
    final usage = this.usage;
    if (usage == null || refusal == null || usage.meter(use) == null) {
      return false;
    }
    return !usage.available ||
        (refusal == AiRefusal.limit && usage.meter(use)!.exhausted);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _load();
    } while (_again && !_disposed && enabled());
  }

  Future<void> _load() async {
    try {
      final data = await api.request('GET', 'ai/usage',
          timeout: const Duration(seconds: 8), idempotent: false);
      _usage = AiUsage.fromJson(data);
    } on HealthApiException catch (error) {
      // انقطاع عابر لا يمحو آخر أرقام معروفة.
      if (error.kind == HealthApiErrorKind.endpointUnavailable ||
          error.kind == HealthApiErrorKind.unauthorized) {
        _usage = null;
      }
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
