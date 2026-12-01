/// قواعد التنبيه المحلية (مواصفة §13).
///
/// هذه الدوال **تُنتج مرشّحات** تنبيه فقط ولا تنشرها؛ النشر ومنع التكرار
/// وحدّ المعدّل مسؤولية `NotificationCenter`. كل مرشّح مبني حصراً على
/// المدخلات الممرَّرة — لا قيم مفترضة.
///
/// ## تنبيه مهم بشأن العتبات
/// القيم في [AlertThresholds] **حدود أمان عامة** تصلح لمعظم المركبات
/// كحارس ضد الحالات الواضحة فقط. ليست "النطاق الطبيعي" الخاص بمركبة
/// المستخدم ولا يجوز عرضها على أنها كذلك؛ المقارنة بسلوك المركبة نفسها
/// (خط الأساس) تتطلب تحليل الخادم — انظر [LocalAlertRules.baselineDeviation].
library;

import '../models/live_sample.dart';
import '../models/vehicle_health.dart';
import '../models/vehicle_notification.dart';

/// حدود أمان عامة قابلة للضبط — **ليست نطاقات طبيعية خاصة بالمركبة**.
class AlertThresholds {
  const AlertThresholds({
    this.coolantHighC = 112,
    this.lowBatteryRestingV = 11.8,
    this.chargingLowRunningV = 13.0,
    this.highVoltageV = 15.2,
    this.runningRpmMin = 600,
    this.consecutiveSamplesRequired = 3,
  });

  /// حرارة سائل التبريد (°م) التي يُنبَّه عند بلوغها أو تجاوزها.
  /// حد عام: بعض المحركات تعمل طبيعياً قرب 105–110°م تحت الحمل.
  final double coolantHighC;

  /// جهد السكون الأدنى (فولت). يُطبَّق فقط حين تكون دورات المحرك غائبة
  /// عن اللقطة أو تساوي 0 (المحرك متوقف) — جهد البطارية أثناء الدوران
  /// يعكس المولد لا حالة البطارية.
  final double lowBatteryRestingV;

  /// الجهد الأدنى المتوقع أثناء الدوران (فولت) — يُطبَّق فقط حين
  /// rpm ≥ [runningRpmMin]. انخفاضه قد يشير لضعف نظام الشحن.
  final double chargingLowRunningV;

  /// الجهد الأعلى المقبول أثناء الدوران (فولت) — يُطبَّق فقط حين
  /// rpm ≥ [runningRpmMin].
  final double highVoltageV;

  /// دورات المحرك التي نعدّ عندها المحرك "دائراً" لقواعد الشحن.
  final double runningRpmMin;

  /// عدد اللقطات المتتالية المطلوبة قبل أي تنبيه حي — قراءة شاذة واحدة
  /// لا تُنتج تنبيهاً أبداً.
  final int consecutiveSamplesRequired;

  /// نص يُرفق بكل تنبيه حي وبواجهة التفضيلات.
  static const String genericNotice =
      'هذا حد أمان عام لمعظم المركبات وليس النطاق الطبيعي الخاص بمركبتك.';

  int get _required =>
      consecutiveSamplesRequired < 1 ? 1 : consecutiveSamplesRequired;
}

/// بند صيانة كما يحسبه مصدر حالة الصيانة في التطبيق.
typedef MaintenanceAlertItem = ({
  String itemId,
  String title,
  bool overdue,
  double? remainingKm,
  int? remainingDays,
});

int _idSequence = 0;

String _newId(String prefix, String? vehicleId, DateTime at) {
  _idSequence = (_idSequence + 1) & 0xFFFFFF;
  return '$prefix:${vehicleId ?? 'device'}:${at.microsecondsSinceEpoch}:'
      '$_idSequence';
}

String _fmt(num value, int digits) => value.toStringAsFixed(digits);

// ============================================================
// القواعد الحية (لقطة بعد لقطة)
// ============================================================

enum _LiveRule {
  coolantHigh,
  batteryLowResting,
  chargingLowRunning,
  voltageHigh
}

class _LiveState {
  final Map<_LiveRule, int> counters = <_LiveRule, int>{};
  DateTime? lastAt;
  String? lastVoltageKey;
}

/// مقيّم حيّ بحالة لكل مركبة: يعدّ اللقطات المتتالية التي تحقق كل قاعدة.
///
/// - لقطة لا تحتوي القيمة المطلوبة (لم تُقرأ) أو لا تحقق شرط القاعدة
///   تُصفّر عدّاد تلك القاعدة: "متتالية" تعني متتالية فعلاً.
/// - فجوة زمنية أكبر من [maxSampleGap] بين لقطتين تُصفّر كل العدّادات.
/// - تغيّر مصدر الجهد (battery_v ↔ control_voltage_v) يُصفّر قواعد الجهد،
///   لأن المصدرين ليسا متطابقين.
/// - بعد بلوغ العدد المطلوب يُعاد المرشّح مع كل لقطة ما دام الشرط قائماً؛
///   `NotificationCenter` يمنع التكرار بفترة التهدئة.
class LiveAlertEvaluator {
  LiveAlertEvaluator({
    this.thresholds = const AlertThresholds(),
    this.maxSampleGap = const Duration(seconds: 30),
  });

  final AlertThresholds thresholds;
  final Duration maxSampleGap;
  final Map<String, _LiveState> _states = <String, _LiveState>{};

  /// تصفير الحالة (عند إيقاف القراءة الحية أو تغيير المركبة).
  void reset([String? vehicleId]) {
    if (vehicleId == null) {
      _states.clear();
    } else {
      _states.remove(vehicleId);
    }
  }

  List<VehicleNotification> evaluate(String vehicleId, LiveSample sample) {
    final state = _states.putIfAbsent(vehicleId, _LiveState.new);
    final last = state.lastAt;
    if (last != null && sample.at.difference(last).abs() > maxSampleGap) {
      state.counters.clear();
    }
    state.lastAt = sample.at;

    final required = thresholds._required;
    final out = <VehicleNotification>[];
    final at = sample.at.toUtc();

    bool step(_LiveRule rule, bool conditionMet) {
      if (!conditionMet) {
        state.counters.remove(rule);
        return false;
      }
      final next = (state.counters[rule] ?? 0) + 1;
      state.counters[rule] = next > required ? required : next;
      return next >= required;
    }

    final rpm = sample[HealthSensorKeys.rpm];

    // ---- حرارة سائل التبريد ----
    final coolant = sample[HealthSensorKeys.coolant];
    if (step(_LiveRule.coolantHigh,
        coolant != null && coolant >= thresholds.coolantHighC)) {
      out.add(VehicleNotification(
        id: _newId('live-coolant', vehicleId, at),
        vehicleId: vehicleId,
        type: VehicleNotificationType.highCoolantTemp,
        severity: NotificationSeverity.high,
        title: VehicleNotificationType.highCoolantTemp.label,
        body: 'سجّل حساس حرارة سائل التبريد ${_fmt(coolant!, 0)}°م في '
            '$required قراءات متتالية، عند أو فوق حد الأمان العام '
            '${_fmt(thresholds.coolantHighC, 0)}°م. '
            '${AlertThresholds.genericNotice} '
            'إن استمر الارتفاع فأوقف المركبة في مكان آمن ودع المحرك يبرد '
            'قبل الفحص.',
        createdAt: at,
        dedupeKey: 'sensor:coolant_high',
        origin: NotificationOrigin.local,
        link: const NotificationLink(
          kind: NotificationLinkKind.sensor,
          ref: HealthSensorKeys.coolant,
        ),
      ));
    }

    // ---- الجهد: battery_v (قياس المحوّل) وإلا control_voltage_v (ECU) ----
    String? voltageKey;
    num? voltage;
    if (sample.has(HealthSensorKeys.battery)) {
      voltageKey = HealthSensorKeys.battery;
      voltage = sample[HealthSensorKeys.battery];
    } else if (sample.has(HealthSensorKeys.controlVoltage)) {
      voltageKey = HealthSensorKeys.controlVoltage;
      voltage = sample[HealthSensorKeys.controlVoltage];
    }
    if (voltageKey != null &&
        state.lastVoltageKey != null &&
        voltageKey != state.lastVoltageKey) {
      state.counters
        ..remove(_LiveRule.batteryLowResting)
        ..remove(_LiveRule.chargingLowRunning)
        ..remove(_LiveRule.voltageHigh);
    }
    if (voltageKey != null) state.lastVoltageKey = voltageKey;

    final engineResting = rpm == null || rpm == 0;
    final engineRunning = rpm != null && rpm >= thresholds.runningRpmMin;
    final link = voltageKey == null
        ? null
        : NotificationLink(kind: NotificationLinkKind.sensor, ref: voltageKey);
    final source = voltageKey == null ? '' : voltageSourceNote(voltageKey);

    if (step(
        _LiveRule.batteryLowResting,
        voltage != null &&
            engineResting &&
            voltage < thresholds.lowBatteryRestingV)) {
      final engineNote = rpm == null
          ? 'ودورات المحرك غير متاحة في هذه القراءات'
          : 'والمحرك متوقف (0 د/د)';
      out.add(VehicleNotification(
        id: _newId('live-battery-low', vehicleId, at),
        vehicleId: vehicleId,
        type: VehicleNotificationType.lowBatteryVoltage,
        severity: NotificationSeverity.medium,
        title: VehicleNotificationType.lowBatteryVoltage.label,
        body: 'بلغ الجهد ${_fmt(voltage!, 1)} فولت في $required قراءات '
            'متتالية $engineNote، وهو أقل من حد الأمان العام '
            '${_fmt(thresholds.lowBatteryRestingV, 1)} فولت. $source '
            '${AlertThresholds.genericNotice}',
        createdAt: at,
        dedupeKey: 'sensor:battery_low_resting',
        origin: NotificationOrigin.local,
        link: link,
      ));
    }

    if (step(
        _LiveRule.chargingLowRunning,
        voltage != null &&
            engineRunning &&
            voltage < thresholds.chargingLowRunningV)) {
      out.add(VehicleNotification(
        id: _newId('live-charging-low', vehicleId, at),
        vehicleId: vehicleId,
        type: VehicleNotificationType.chargingSystemSuspected,
        severity: NotificationSeverity.high,
        title: VehicleNotificationType.chargingSystemSuspected.label,
        body: 'أثناء دوران المحرك (${_fmt(rpm!, 0)} د/د) بقي الجهد '
            '${_fmt(voltage!, 1)} فولت في $required قراءات متتالية، أقل من '
            '${_fmt(thresholds.chargingLowRunningV, 1)} فولت المتوقع عادةً '
            'مع عمل المولد. قد يشير ذلك إلى ضعف في نظام الشحن (المولد أو '
            'المنظم أو التوصيلات) ويلزم فحص للتأكيد. $source '
            '${AlertThresholds.genericNotice}',
        createdAt: at,
        dedupeKey: 'charging:low_running',
        origin: NotificationOrigin.local,
        link: link,
      ));
    }

    if (step(
        _LiveRule.voltageHigh,
        voltage != null &&
            engineRunning &&
            voltage > thresholds.highVoltageV)) {
      out.add(VehicleNotification(
        id: _newId('live-voltage-high', vehicleId, at),
        vehicleId: vehicleId,
        type: VehicleNotificationType.highBatteryVoltage,
        severity: NotificationSeverity.high,
        title: VehicleNotificationType.highBatteryVoltage.label,
        body: 'أثناء دوران المحرك (${_fmt(rpm!, 0)} د/د) بلغ الجهد '
            '${_fmt(voltage!, 1)} فولت في $required قراءات متتالية، أعلى من '
            'حد الأمان العام ${_fmt(thresholds.highVoltageV, 1)} فولت. قد '
            'يشير ذلك إلى خلل في منظم الشحن ويلزم فحص للتأكيد. $source '
            '${AlertThresholds.genericNotice}',
        createdAt: at,
        dedupeKey: 'sensor:voltage_high',
        origin: NotificationOrigin.local,
        link: link,
      ));
    }

    return out;
  }

  /// جملة توضح مصدر قيمة الجهد — المصدران ليسا متطابقين.
  static String voltageSourceNote(String key) {
    if (key == HealthSensorKeys.controlVoltage) {
      return 'مصدر الجهد: جهد وحدة التحكم كما تُبلغ عنه ECU '
          '(control_voltage_v) — ليس قياساً مباشراً لأطراف البطارية وقد '
          'يختلف عنه.';
    }
    return 'مصدر الجهد: قياس جهاز OBD (المحوّل) على منفذ التشخيص '
        '(battery_v).';
  }
}

// ============================================================
// قواعد الأحداث (فحص أعطال، صيانة، اتصال، تحليل خادم)
// ============================================================

class LocalAlertRules {
  LocalAlertRules({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  DateTime _now() => _clock().toUtc();

  static String _normalizeCode(String code) => code.trim().toUpperCase();

  /// مرشّحات بعد اكتمال فحص أعطال.
  ///
  /// - الكود الوارد في [criticalCodes] يُنتج تنبيه `criticalFault` (خطورة
  ///   حرجة) فقط — دون تنبيه جديد/متكرر منفصل لنفس الكود — ويُذكر في نصه
  ///   إن كان جديداً أو متكرراً.
  /// - [descriptions] اختيارية (كود → وصف) من تحليل الأعطال الموجود.
  List<VehicleNotification> evaluateDtcScan({
    required String vehicleId,
    required String sessionId,
    Iterable<String> newCodes = const <String>[],
    Iterable<String> recurringCodes = const <String>[],
    Iterable<String> criticalCodes = const <String>[],
    Map<String, String> descriptions = const <String, String>{},
  }) {
    final now = _now();
    final news =
        newCodes.map(_normalizeCode).where((c) => c.isNotEmpty).toSet();
    final recurring = recurringCodes
        .map(_normalizeCode)
        .where((c) => c.isNotEmpty && !news.contains(c))
        .toSet();
    final critical =
        criticalCodes.map(_normalizeCode).where((c) => c.isNotEmpty).toSet();
    final normalizedDescriptions = <String, String>{
      for (final entry in descriptions.entries)
        _normalizeCode(entry.key): entry.value.trim(),
    };

    String describe(String code) {
      final text = normalizedDescriptions[code];
      return text == null || text.isEmpty ? '' : ' ($text)';
    }

    VehicleNotification build({
      required VehicleNotificationType type,
      required NotificationSeverity severity,
      required String code,
      required String kind,
      required String body,
    }) {
      return VehicleNotification(
        id: 'fault-$kind:$vehicleId:$sessionId:$code',
        vehicleId: vehicleId,
        type: type,
        severity: severity,
        title: '${type.label}: $code',
        body: body,
        createdAt: now,
        dedupeKey: 'fault:$kind:$code',
        origin: NotificationOrigin.local,
        link: NotificationLink(kind: NotificationLinkKind.fault, ref: code),
      );
    }

    final out = <VehicleNotification>[];
    for (final code in critical) {
      final history = news.contains(code)
          ? 'ظهر لأول مرة في هذا الفحص'
          : recurring.contains(code)
              ? 'عاد للظهور بعد تسجيله سابقاً'
              : 'ما زال مسجلاً في هذا الفحص';
      out.add(build(
        type: VehicleNotificationType.criticalFault,
        severity: NotificationSeverity.critical,
        code: code,
        kind: 'critical',
        body: 'صُنّف الكود $code${describe(code)} عطلاً حرجاً و$history. '
            'راجع تفاصيله في أقرب وقت.',
      ));
    }
    for (final code in news) {
      if (critical.contains(code)) continue;
      out.add(build(
        type: VehicleNotificationType.newFault,
        severity: NotificationSeverity.medium,
        code: code,
        kind: 'new',
        body: 'ظهر الكود $code${describe(code)} لأول مرة في فحص هذه '
            'المركبة.',
      ));
    }
    for (final code in recurring) {
      if (critical.contains(code)) continue;
      out.add(build(
        type: VehicleNotificationType.recurringFault,
        severity: NotificationSeverity.high,
        code: code,
        kind: 'recurring',
        body: 'عاد الكود $code${describe(code)} للظهور بعد أن سُجّل سابقاً '
            'في فحوصات هذه المركبة — قد تكون المشكلة لم تُحل بعد.',
      ));
    }
    return out;
  }

  /// مرشّحات صيانة من حالات البنود المحسوبة.
  ///
  /// المصدر المرجعي للحالة هو مخطط الصيانة: مرّر ناتج `dueSoonSummary()`
  /// من `maintenance_planner.dart` (نفس شكل [MaintenanceAlertItem]، ومفلتر
  /// مسبقاً بنوافذ المخطط). لا تُعاد هنا اشتقاق حالة "متأخر":
  /// - `overdue == true` → `maintenanceOverdue`.
  /// - متبقٍ ≤ 0 (كم أو أيام) دون علامة تأخر → "حان الموعد"
  ///   (`maintenanceUpcoming`، خطورة متوسطة، مفتاح `:due_now`).
  /// - غير ذلك → "يقترب الموعد" (`maintenanceUpcoming`، خطورة منخفضة).
  ///
  /// [upcomingKm]/[upcomingDays] اختياريان لتصفية إضافية فقط إن مُرِّرت
  /// بنود غير مفلترة؛ بند غير متأخر لا يحقق أياً منهما يُتجاهل حينها.
  List<VehicleNotification> evaluateMaintenance({
    required String vehicleId,
    required List<MaintenanceAlertItem> items,
    double? upcomingKm,
    int? upcomingDays,
  }) {
    final now = _now();
    final out = <VehicleNotification>[];
    for (final item in items) {
      final km = item.remainingKm;
      final days = item.remainingDays;
      final link = NotificationLink(
        kind: NotificationLinkKind.maintenance,
        ref: item.itemId,
      );
      if (item.overdue) {
        final details = <String>[
          if (km != null && km < 0) 'تجاوز بمقدار ${_fmt(-km, 0)} كم',
          if (days != null && days < 0) 'منذ ${-days} يوماً',
        ];
        out.add(VehicleNotification(
          id: _newId('maint-overdue-${item.itemId}', vehicleId, now),
          vehicleId: vehicleId,
          type: VehicleNotificationType.maintenanceOverdue,
          severity: NotificationSeverity.medium,
          title: 'صيانة متأخرة: ${item.title}',
          body: 'تجاوز موعد "${item.title}"'
              '${details.isEmpty ? '' : ' (${details.join('، ')})'}. '
              'يُنصح بإجرائها وتسجيلها في سجل الصيانة.',
          createdAt: now,
          dedupeKey: 'maint:${item.itemId}:overdue',
          origin: NotificationOrigin.local,
          link: link,
        ));
        continue;
      }
      if (upcomingKm != null || upcomingDays != null) {
        final kmSoon = km != null && upcomingKm != null && km <= upcomingKm;
        final daysSoon =
            days != null && upcomingDays != null && days <= upcomingDays;
        if (!kmSoon && !daysSoon) continue;
      }
      final dueNow = (km != null && km <= 0) || (days != null && days <= 0);
      final details = <String>[
        if (km != null)
          km > 0
              ? 'متبقٍ ${_fmt(km, 0)} كم'
              : km == 0
                  ? 'بلغ المسافة المحددة'
                  : 'تجاوز ${_fmt(-km, 0)} كم',
        if (days != null)
          days > 0
              ? 'متبقٍ $days يوماً'
              : days == 0
                  ? 'موعده اليوم'
                  : 'منذ ${-days} يوماً',
      ];
      final detailText = details.isEmpty ? '' : ' (${details.join('، ')})';
      out.add(VehicleNotification(
        id: _newId(
          'maint-${dueNow ? 'due' : 'upcoming'}-${item.itemId}',
          vehicleId,
          now,
        ),
        vehicleId: vehicleId,
        type: VehicleNotificationType.maintenanceUpcoming,
        severity:
            dueNow ? NotificationSeverity.medium : NotificationSeverity.low,
        title: dueNow
            ? 'حان موعد الصيانة: ${item.title}'
            : 'صيانة قادمة: ${item.title}',
        body: dueNow
            ? 'حان موعد "${item.title}"$detailText.'
            : 'يقترب موعد "${item.title}"$detailText.',
        createdAt: now,
        dedupeKey: 'maint:${item.itemId}:${dueNow ? 'due_now' : 'upcoming'}',
        origin: NotificationOrigin.local,
        link: link,
      ));
    }
    return out;
  }

  /// انقطاع المحوّل. يعيد `null` للفصل المقصود من المستخدم
  /// ([unexpected] = false) — لا يُنبَّه عليه أبداً.
  VehicleNotification? deviceDisconnected(
    String? vehicleId,
    String deviceName, {
    required bool unexpected,
  }) {
    if (!unexpected) return null;
    final now = _now();
    final name = deviceName.trim().isEmpty ? 'جهاز OBD' : deviceName.trim();
    return VehicleNotification(
      id: _newId('device-disconnected', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.deviceDisconnected,
      severity: NotificationSeverity.low,
      title: 'انقطع الاتصال بجهاز OBD',
      body: 'انقطع الاتصال بالجهاز "$name" بشكل غير متوقع. تأكد من تثبيت '
          'المحوّل في منفذ التشخيص وتفعيل البلوتوث ثم أعد الاتصال.',
      createdAt: now,
      dedupeKey: 'device:disconnected',
      origin: NotificationOrigin.local,
      link: NotificationLink(kind: NotificationLinkKind.device, ref: name),
    );
  }

  /// المحوّل متصل لكن ECU توقفت عن الاستجابة. [detail] يصف ما حدث فعلاً
  /// (مثل "NO DATA لثلاث محاولات").
  VehicleNotification vehicleCommunicationLost(
      String vehicleId, String detail) {
    final now = _now();
    final extra = detail.trim();
    return VehicleNotification(
      id: _newId('comm-lost', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.vehicleCommunicationLost,
      severity: NotificationSeverity.medium,
      title: VehicleNotificationType.vehicleCommunicationLost.label,
      body: 'المحوّل متصل لكن المركبة لم تعد تستجيب لطلبات OBD.'
          '${extra.isEmpty ? '' : ' $extra'} تأكد من أن مفتاح التشغيل في '
          'وضع التشغيل.',
      createdAt: now,
      dedupeKey: 'comm:lost',
      origin: NotificationOrigin.local,
      link: NotificationLink(kind: NotificationLinkKind.device, ref: vehicleId),
    );
  }

  /// قراءة غير طبيعية رصدها مكوّن آخر من بيانات فعلية (مثلاً كشف الشذوذ
  /// في محرك الصحة). [detail] يصف الدليل الفعلي.
  VehicleNotification abnormalReading(
    String vehicleId,
    String sensorKey,
    String label,
    String detail, {
    NotificationSeverity severity = NotificationSeverity.medium,
  }) {
    final now = _now();
    return VehicleNotification(
      id: _newId('abnormal-$sensorKey', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.abnormalReading,
      severity: severity,
      title: 'قراءة غير طبيعية: $label',
      body: detail.trim(),
      createdAt: now,
      dedupeKey: 'sensor:abnormal:$sensorKey',
      origin: NotificationOrigin.local,
      link: NotificationLink(kind: NotificationLinkKind.sensor, ref: sensorKey),
    );
  }

  /// انخفاض درجة الصحة — نوع يتطلب تحليل الخادم (origin = backend).
  /// مرّر فقط درجات ناتجة عن تحليل الخادم. يعيد `null` إن كان الانخفاض أقل
  /// من [minDrop] نقطة. الخطورة "مرتفع" عند انخفاض ≥ ضعف [minDrop].
  VehicleNotification? healthScoreDropped(
    String vehicleId,
    double previous,
    double current, {
    double minDrop = 10,
  }) {
    final drop = previous - current;
    if (!drop.isFinite || drop < minDrop) return null;
    final now = _now();
    return VehicleNotification(
      id: _newId('score-drop', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.healthScoreDropped,
      severity: drop >= minDrop * 2
          ? NotificationSeverity.high
          : NotificationSeverity.medium,
      title: 'انخفاض درجة صحة المركبة',
      body: 'انخفضت درجة صحة المركبة من ${_fmt(previous, 0)} إلى '
          '${_fmt(current, 0)} (−${_fmt(drop, 0)} نقطة) وفق تحليل الخادم.',
      createdAt: now,
      dedupeKey: 'score:dropped',
      origin: VehicleNotificationType.healthScoreDropped.detection,
      link: NotificationLink(
        kind: NotificationLinkKind.healthScore,
        ref: vehicleId,
      ),
    );
  }

  /// انحراف عن خط الأساس الخاص بالمركبة — يتطلب تحليل الخادم.
  /// [deviationPct] موجب أو سالب كما حسبه الخادم.
  VehicleNotification baselineDeviation(
    String vehicleId,
    String sensorKey,
    String label,
    double deviationPct,
    NotificationSeverity severity,
  ) {
    final now = _now();
    final direction = deviationPct >= 0 ? 'أعلى' : 'أقل';
    return VehicleNotification(
      id: _newId('baseline-$sensorKey', vehicleId, now),
      vehicleId: vehicleId,
      type: VehicleNotificationType.baselineDeviation,
      severity: severity,
      title: 'انحراف عن خط الأساس: $label',
      body: 'قراءات $label $direction من خط الأساس الخاص بهذه المركبة بنسبة '
          '${_fmt(deviationPct.abs(), 1)}% وفق تحليل الخادم.',
      createdAt: now,
      dedupeKey: 'baseline:$sensorKey',
      origin: NotificationOrigin.backend,
      link: NotificationLink(
        kind: NotificationLinkKind.baseline,
        ref: sensorKey,
      ),
    );
  }
}
