/// نماذج المراقبة التلقائية للمركبة: الحالة المعروضة والتفضيلات.
library;

import '../services/local_alert_rules.dart' show AlertThresholds;
import 'vehicle_notification.dart';

/// حالة المراقبة كما تُعرض للمستخدم. تُشتق دائماً من وقائع فعلية (اتصال،
/// آخر نشاط ناجح، حالة التطبيق) — لا تُعلن "نشطة" إن توقفت فعلياً.
enum MonitoringStatus {
  active,
  paused,
  vehicleDisconnected,
  bluetoothDisconnected,
  backgroundUnavailable,
}

extension MonitoringStatusX on MonitoringStatus {
  String get label {
    switch (this) {
      case MonitoringStatus.active:
        return 'المراقبة نشطة';
      case MonitoringStatus.paused:
        return 'المراقبة متوقفة مؤقتاً';
      case MonitoringStatus.vehicleDisconnected:
        return 'المركبة غير متصلة';
      case MonitoringStatus.bluetoothDisconnected:
        return 'البلوتوث غير متصل';
      case MonitoringStatus.backgroundUnavailable:
        return 'المراقبة في الخلفية غير متاحة';
    }
  }

  bool get isActive => this == MonitoringStatus.active;
}

/// أسباب الإيقاف المؤقت (للنص التفصيلي).
enum MonitoringPauseReason {
  disabledByUser,
  noRegisteredVehicle,
  vehicleUnsupported,
  vinMismatch,
  stalled,
}

extension MonitoringPauseReasonX on MonitoringPauseReason {
  String get detail {
    switch (this) {
      case MonitoringPauseReason.disabledByUser:
        return 'أوقفت الفحص التلقائي ومراقبة الحساسات من الإعدادات.';
      case MonitoringPauseReason.noRegisteredVehicle:
        return 'اختر مركبة مسجّلة لبدء المراقبة.';
      case MonitoringPauseReason.vehicleUnsupported:
        return 'المركبة المختارة لا تدعم OBD-II.';
      case MonitoringPauseReason.vinMismatch:
        return 'رقم الهيكل المقروء لا يطابق المركبة المختارة.';
      case MonitoringPauseReason.stalled:
        return 'لم تكتمل أي دورة مراقبة مؤخراً — ربما علّق النظام التطبيق '
            'أو انشغل الجهاز.';
    }
  }
}

/// الوقائع التي تُشتق منها الحالة.
class MonitoringInputs {
  const MonitoringInputs({
    required this.enabled,
    required this.bluetoothOn,
    required this.deviceConnected,
    required this.hasRegisteredVehicle,
    required this.vehicleSupported,
    required this.vinMatches,
    required this.ecuResponding,
    required this.appInBackground,
    required this.backgroundCapable,
    required this.now,
    this.lastActivityAt,
    this.monitoringSince,
    this.staleAfter = const Duration(seconds: 150),
  });

  final bool enabled;
  final bool bluetoothOn;
  final bool deviceConnected;
  final bool hasRegisteredVehicle;
  final bool vehicleSupported;
  final bool vinMatches;

  /// false فقط حين يُبلغ الجهاز صراحةً أن ECU لا تستجيب أو أنه في الاستعداد.
  final bool ecuResponding;
  final bool appInBackground;

  /// المنصة تستطيع إبقاء المراقبة في الخلفية فعلاً (خدمة أمامية على
  /// Android تعمل الآن). على iOS: false.
  final bool backgroundCapable;
  final DateTime now;

  /// آخر دورة مراقبة ناجحة (فحص أعطال أو قراءة حساسات).
  final DateTime? lastActivityAt;

  /// بداية المراقبة الحالية (لتجنب "متوقفة" قبل أول دورة).
  final DateTime? monitoringSince;
  final Duration staleAfter;
}

class MonitoringStatusResult {
  const MonitoringStatusResult(this.status, [this.pauseReason]);

  final MonitoringStatus status;
  final MonitoringPauseReason? pauseReason;

  String get detail {
    switch (status) {
      case MonitoringStatus.active:
        return 'فحص الأعطال كل 60 ثانية ومراقبة الحساسات الحرجة يعملان.';
      case MonitoringStatus.paused:
        return pauseReason?.detail ?? 'المراقبة متوقفة مؤقتاً.';
      case MonitoringStatus.vehicleDisconnected:
        return 'جهاز OBD متصل لكن المركبة لا تستجيب (المحرك/المفتاح متوقف '
            'غالباً). ستُستأنف المراقبة تلقائياً عند عودة الاستجابة.';
      case MonitoringStatus.bluetoothDisconnected:
        return 'لا اتصال بلوتوث بجهاز OBD. ستُستأنف المراقبة عند إعادة الاتصال.';
      case MonitoringStatus.backgroundUnavailable:
        return 'التطبيق في الخلفية والنظام لا يسمح بالمراقبة فيها حالياً؛ '
            'ستُستأنف عند فتح التطبيق.';
    }
  }
}

/// اشتقاق الحالة. الترتيب مقصود: تفضيل المستخدم ← البلوتوث ← المركبة ←
/// الخلفية ← حداثة آخر نشاط.
MonitoringStatusResult deriveMonitoringStatus(MonitoringInputs i) {
  if (!i.enabled) {
    return const MonitoringStatusResult(
        MonitoringStatus.paused, MonitoringPauseReason.disabledByUser);
  }
  if (!i.bluetoothOn || !i.deviceConnected) {
    return const MonitoringStatusResult(MonitoringStatus.bluetoothDisconnected);
  }
  if (!i.hasRegisteredVehicle) {
    return const MonitoringStatusResult(
        MonitoringStatus.paused, MonitoringPauseReason.noRegisteredVehicle);
  }
  if (!i.vehicleSupported) {
    return const MonitoringStatusResult(
        MonitoringStatus.paused, MonitoringPauseReason.vehicleUnsupported);
  }
  if (!i.vinMatches) {
    return const MonitoringStatusResult(
        MonitoringStatus.paused, MonitoringPauseReason.vinMismatch);
  }
  if (!i.ecuResponding) {
    return const MonitoringStatusResult(MonitoringStatus.vehicleDisconnected);
  }
  if (i.appInBackground && !i.backgroundCapable) {
    return const MonitoringStatusResult(MonitoringStatus.backgroundUnavailable);
  }
  final reference = i.lastActivityAt ?? i.monitoringSince;
  if (reference != null && i.now.difference(reference) > i.staleAfter) {
    return const MonitoringStatusResult(
        MonitoringStatus.paused, MonitoringPauseReason.stalled);
  }
  return const MonitoringStatusResult(MonitoringStatus.active);
}

/// خيارات تذكير التصعيد للتنبيهات المرتفعة/الحرجة غير المُقرّ بها.
const List<Duration?> kReminderOptions = <Duration?>[
  null,
  Duration(minutes: 5),
  Duration(minutes: 10),
  Duration(minutes: 15),
  Duration(minutes: 30),
];

/// مصدر الحدود الفعّالة لمركبة.
enum ThresholdSource { defaults, ai, server, user }

extension ThresholdSourceX on ThresholdSource {
  /// اسم المصدر في تفاصيل الشذوذ (`rangeSource`).
  String get rangeSource => switch (this) {
        ThresholdSource.defaults => 'generic',
        ThresholdSource.ai => 'ai',
        ThresholdSource.server => 'manufacturer',
        ThresholdSource.user => 'user',
      };

  String get label {
    switch (this) {
      case ThresholdSource.defaults:
        return 'حدود أمان عامة';
      case ThresholdSource.ai:
        return 'حدود مقترحة بالذكاء الاصطناعي لمركبتك (ليست مواصفات المصنّع)';
      case ThresholdSource.server:
        return 'حدود خاصة بالمركبة من الخادم';
      case ThresholdSource.user:
        return 'حدود ضبطتها أنت';
    }
  }
}

/// تفضيلات المراقبة والتسليم. أنواع التنبيهات نفسها تُفعَّل/تُعطَّل في
/// `NotificationCenter` (لا تكرار لذلك هنا).
class MonitoringPreferences {
  const MonitoringPreferences({
    this.autoDtcScan = true,
    this.sensorMonitoring = true,
    this.backgroundMonitoring = true,
    this.systemNotifications = true,
    this.sound = true,
    this.vibration = true,
    this.minSystemSeverity = NotificationSeverity.medium,
    this.reminderInterval = const Duration(minutes: 10),
    this.vehicleThresholds = const <String, Map<String, dynamic>>{},
  });

  /// فحص الأعطال التلقائي كل 60 ثانية.
  final bool autoDtcScan;

  /// قراءة الحساسات الحرجة دورياً خارج شاشة البيانات الحية.
  final bool sensorMonitoring;

  /// متابعة المراقبة والتطبيق في الخلفية (خدمة أمامية على Android).
  final bool backgroundMonitoring;

  /// إشعارات نظام التشغيل (إضافة إلى مركز الإشعارات داخل التطبيق).
  final bool systemNotifications;
  final bool sound;
  final bool vibration;

  /// أدنى خطورة تُرسل كإشعار نظام (الأدنى يبقى داخل التطبيق فقط).
  final NotificationSeverity minSystemSeverity;

  /// تذكير بالتنبيهات المرتفعة/الحرجة القائمة غير المُقرّ بها؛ null = معطّل.
  final Duration? reminderInterval;

  /// حدود يضبطها المستخدم لكل مركبة (`vehicle:<id>` → JSON الحدود).
  final Map<String, Map<String, dynamic>> vehicleThresholds;

  bool get anyMonitoring => autoDtcScan || sensorMonitoring;

  MonitoringPreferences copyWith({
    bool? autoDtcScan,
    bool? sensorMonitoring,
    bool? backgroundMonitoring,
    bool? systemNotifications,
    bool? sound,
    bool? vibration,
    NotificationSeverity? minSystemSeverity,
    Duration? reminderInterval,
    bool clearReminder = false,
    Map<String, Map<String, dynamic>>? vehicleThresholds,
  }) {
    return MonitoringPreferences(
      autoDtcScan: autoDtcScan ?? this.autoDtcScan,
      sensorMonitoring: sensorMonitoring ?? this.sensorMonitoring,
      backgroundMonitoring: backgroundMonitoring ?? this.backgroundMonitoring,
      systemNotifications: systemNotifications ?? this.systemNotifications,
      sound: sound ?? this.sound,
      vibration: vibration ?? this.vibration,
      minSystemSeverity: minSystemSeverity ?? this.minSystemSeverity,
      reminderInterval:
          clearReminder ? null : (reminderInterval ?? this.reminderInterval),
      vehicleThresholds: vehicleThresholds ?? this.vehicleThresholds,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'autoDtcScan': autoDtcScan,
        'sensorMonitoring': sensorMonitoring,
        'backgroundMonitoring': backgroundMonitoring,
        'systemNotifications': systemNotifications,
        'sound': sound,
        'vibration': vibration,
        'minSystemSeverity': minSystemSeverity.name,
        'reminderMinutes': reminderInterval?.inMinutes,
        'vehicleThresholds': vehicleThresholds,
      };

  static MonitoringPreferences fromJson(Object? raw) {
    const defaults = MonitoringPreferences();
    if (raw is! Map) return defaults;
    bool flag(String key, bool fallback) {
      final value = raw[key];
      return value is bool ? value : fallback;
    }

    final minutes = raw['reminderMinutes'];
    final reminder = raw.containsKey('reminderMinutes')
        ? (minutes is int && minutes > 0 ? Duration(minutes: minutes) : null)
        : defaults.reminderInterval;
    final thresholds = <String, Map<String, dynamic>>{};
    final rawThresholds = raw['vehicleThresholds'];
    if (rawThresholds is Map) {
      for (final entry in rawThresholds.entries) {
        if (entry.value is Map) {
          thresholds['${entry.key}'] =
              Map<String, dynamic>.from(entry.value as Map);
        }
      }
    }
    final severity = NotificationSeverityX.tryParse(raw['minSystemSeverity']);
    return MonitoringPreferences(
      autoDtcScan: flag('autoDtcScan', defaults.autoDtcScan),
      sensorMonitoring: flag('sensorMonitoring', defaults.sensorMonitoring),
      backgroundMonitoring:
          flag('backgroundMonitoring', defaults.backgroundMonitoring),
      systemNotifications:
          flag('systemNotifications', defaults.systemNotifications),
      sound: flag('sound', defaults.sound),
      vibration: flag('vibration', defaults.vibration),
      minSystemSeverity: severity ?? defaults.minSystemSeverity,
      reminderInterval: reminder,
      vehicleThresholds: thresholds,
    );
  }

  /// الحدود الفعّالة لمركبة: ما ضبطه المستخدم ← ما وفره الخادم ← العامة.
  static (AlertThresholds, ThresholdSource) effectiveThresholds(
    Map<String, dynamic>? user,
    Map<String, dynamic>? server, {
    Map<String, dynamic>? ai,
  }) {
    final fromAi = ai == null || ai.isEmpty
        ? const AlertThresholds()
        : AlertThresholds.fromAiSuggestion(ai);
    final fromServer = server == null
        ? fromAi
        : AlertThresholds.fromJson(server, base: fromAi);
    if (user != null && user.isNotEmpty) {
      return (
        AlertThresholds.fromJson(user, base: fromServer),
        ThresholdSource.user
      );
    }
    if (server != null && server.isNotEmpty) {
      return (fromServer, ThresholdSource.server);
    }
    if (ai != null && ai.isNotEmpty) return (fromAi, ThresholdSource.ai);
    return (const AlertThresholds(), ThresholdSource.defaults);
  }
}
