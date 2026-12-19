/// نموذج التنبيهات والإشعارات داخل التطبيق (مواصفة §13).
///
/// كل تنبيه يُولَّد فقط من مدخلات حقيقية: قراءات حية، نتائج فحص أعطال،
/// حالات صيانة، أحداث اتصال، أو حمولة واردة من الخادم. لا يوجد هنا أي
/// منطق يختلق قيماً.
///
/// يميّز النموذج صراحةً بين التنبيهات التي تُكتشف محلياً على الجهاز
/// ([NotificationOrigin.local]) وتلك التي تتطلب تحليلاً من الخادم
/// ([NotificationOrigin.backend]) — انظر [VehicleNotificationTypeX.detection].
library;

import 'sensor_anomaly.dart';

/// مستويات الخطورة (مواصفة §6.2) من الأشد إلى الأخف.
enum NotificationSeverity { critical, high, medium, low, info }

extension NotificationSeverityX on NotificationSeverity {
  String get label {
    switch (this) {
      case NotificationSeverity.critical:
        return 'حرج';
      case NotificationSeverity.high:
        return 'مرتفع';
      case NotificationSeverity.medium:
        return 'متوسط';
      case NotificationSeverity.low:
        return 'منخفض';
      case NotificationSeverity.info:
        return 'معلومات';
    }
  }

  /// ترتيب رقمي (الأعلى = الأشد) للفرز والمقارنة.
  int get rank {
    switch (this) {
      case NotificationSeverity.critical:
        return 4;
      case NotificationSeverity.high:
        return 3;
      case NotificationSeverity.medium:
        return 2;
      case NotificationSeverity.low:
        return 1;
      case NotificationSeverity.info:
        return 0;
    }
  }

  static NotificationSeverity? tryParse(Object? raw) =>
      _matchEnum(NotificationSeverity.values, raw);
}

/// مصدر اكتشاف التنبيه.
enum NotificationOrigin {
  /// اكتُشف على الجهاز من بيانات المحوّل/ECU مباشرة.
  local,

  /// يتطلب تحليلاً على الخادم (خط أساس، اتجاهات، درجة صحة).
  backend,
}

extension NotificationOriginX on NotificationOrigin {
  /// نص الشريحة المعروضة على بطاقة التنبيه.
  String get label {
    switch (this) {
      case NotificationOrigin.local:
        return 'محلي';
      case NotificationOrigin.backend:
        return 'يتطلب تحليل الخادم';
    }
  }

  /// وصف طريقة الاكتشاف في شاشة التفضيلات.
  String get detectionLabel {
    switch (this) {
      case NotificationOrigin.local:
        return 'يُكتشف محلياً على الجهاز';
      case NotificationOrigin.backend:
        return 'يتطلب تحليل الخادم';
    }
  }

  static NotificationOrigin? tryParse(Object? raw) =>
      _matchEnum(NotificationOrigin.values, raw);
}

enum VehicleNotificationType {
  newFault,
  recurringFault,
  criticalFault,
  highCoolantTemp,
  lowBatteryVoltage,
  highBatteryVoltage,
  chargingSystemSuspected,
  abnormalReading,
  maintenanceUpcoming,
  maintenanceOverdue,
  deviceDisconnected,
  vehicleCommunicationLost,
  healthScoreDropped,
  baselineDeviation,
  lowFuel,
  highOilTemp,
  faultStatusChanged,

  /// من الخادم فقط، لمتابعي الأسطول. التطبيق لا يولّده لصاحب الرحلة.
  tripCompleted,
}

extension VehicleNotificationTypeX on VehicleNotificationType {
  String get label {
    switch (this) {
      case VehicleNotificationType.newFault:
        return 'عطل جديد';
      case VehicleNotificationType.recurringFault:
        return 'عطل متكرر';
      case VehicleNotificationType.criticalFault:
        return 'عطل حرج';
      case VehicleNotificationType.highCoolantTemp:
        return 'ارتفاع حرارة سائل التبريد';
      case VehicleNotificationType.lowBatteryVoltage:
        return 'انخفاض جهد البطارية';
      case VehicleNotificationType.highBatteryVoltage:
        return 'ارتفاع الجهد الكهربائي';
      case VehicleNotificationType.chargingSystemSuspected:
        return 'اشتباه في نظام الشحن';
      case VehicleNotificationType.abnormalReading:
        return 'قراءة غير طبيعية';
      case VehicleNotificationType.maintenanceUpcoming:
        return 'صيانة قادمة';
      case VehicleNotificationType.maintenanceOverdue:
        return 'صيانة متأخرة';
      case VehicleNotificationType.deviceDisconnected:
        return 'انقطاع جهاز OBD';
      case VehicleNotificationType.vehicleCommunicationLost:
        return 'فقدان الاتصال بالمركبة';
      case VehicleNotificationType.healthScoreDropped:
        return 'انخفاض درجة الصحة';
      case VehicleNotificationType.baselineDeviation:
        return 'انحراف عن خط الأساس';
      case VehicleNotificationType.lowFuel:
        return 'انخفاض مستوى الوقود';
      case VehicleNotificationType.highOilTemp:
        return 'ارتفاع حرارة زيت المحرك';
      case VehicleNotificationType.faultStatusChanged:
        return 'تغيّر حالة عطل';
      case VehicleNotificationType.tripCompleted:
        return 'انتهاء رحلة';
    }
  }

  /// وصف مختصر لما يرصده هذا النوع (يُعرض في تفضيلات التنبيهات).
  String get description {
    switch (this) {
      case VehicleNotificationType.newFault:
        return 'كود عطل يظهر لأول مرة في فحص المركبة.';
      case VehicleNotificationType.recurringFault:
        return 'كود عطل سُجّل سابقاً ثم عاد للظهور.';
      case VehicleNotificationType.criticalFault:
        return 'كود عطل مصنّف حرجاً في نتيجة الفحص.';
      case VehicleNotificationType.highCoolantTemp:
        return 'حرارة سائل التبريد فوق حد أمان عام لعدة قراءات متتالية.';
      case VehicleNotificationType.lowBatteryVoltage:
        return 'جهد منخفض والمحرك متوقف، لعدة قراءات متتالية.';
      case VehicleNotificationType.highBatteryVoltage:
        return 'جهد مرتفع أثناء دوران المحرك، لعدة قراءات متتالية.';
      case VehicleNotificationType.chargingSystemSuspected:
        return 'جهد منخفض أثناء دوران المحرك قد يشير لضعف الشحن.';
      case VehicleNotificationType.abnormalReading:
        return 'قراءة حساس رُصدت كغير طبيعية من بيانات فعلية.';
      case VehicleNotificationType.maintenanceUpcoming:
        return 'اقتراب موعد بند صيانة بالمسافة أو بالأيام.';
      case VehicleNotificationType.maintenanceOverdue:
        return 'تجاوز موعد بند صيانة.';
      case VehicleNotificationType.deviceDisconnected:
        return 'انقطاع غير متوقع لاتصال البلوتوث مع المحوّل.';
      case VehicleNotificationType.vehicleCommunicationLost:
        return 'المحوّل متصل لكن المركبة توقفت عن الاستجابة.';
      case VehicleNotificationType.healthScoreDropped:
        return 'انخفاض ملحوظ في درجة صحة المركبة وفق تحليل الخادم.';
      case VehicleNotificationType.baselineDeviation:
        return 'انحراف قراءة عن خط الأساس الخاص بهذه المركبة.';
      case VehicleNotificationType.lowFuel:
        return 'مستوى الوقود عند الحد المنخفض أو الحرج الذي تضبطه، أو هبوط '
            'غير طبيعي مؤكد بعدة قراءات.';
      case VehicleNotificationType.highOilTemp:
        return 'حرارة زيت المحرك فوق حد عام لعدة قراءات متتالية (حين تدعم '
            'المركبة هذا الحساس).';
      case VehicleNotificationType.faultStatusChanged:
        return 'كود عطل انتقل من معلّق إلى مؤكد أو دائم في الفحص التلقائي.';
      case VehicleNotificationType.tripCompleted:
        return 'رحلة انتهت لسيارة في أسطولك.';
    }
  }

  /// المصدر الطبيعي لاكتشاف هذا النوع.
  ///
  /// درجة الصحة والانحراف عن خط الأساس يحتاجان تحليل سجل المركبة على
  /// الخادم؛ بقية الأنواع تُكتشف محلياً من بيانات المحوّل/ECU.
  NotificationOrigin get detection {
    switch (this) {
      case VehicleNotificationType.healthScoreDropped:
      case VehicleNotificationType.baselineDeviation:
      case VehicleNotificationType.tripCompleted:
        return NotificationOrigin.backend;
      case VehicleNotificationType.lowFuel:
      case VehicleNotificationType.highOilTemp:
      case VehicleNotificationType.faultStatusChanged:
      case VehicleNotificationType.newFault:
      case VehicleNotificationType.recurringFault:
      case VehicleNotificationType.criticalFault:
      case VehicleNotificationType.highCoolantTemp:
      case VehicleNotificationType.lowBatteryVoltage:
      case VehicleNotificationType.highBatteryVoltage:
      case VehicleNotificationType.chargingSystemSuspected:
      case VehicleNotificationType.abnormalReading:
      case VehicleNotificationType.maintenanceUpcoming:
      case VehicleNotificationType.maintenanceOverdue:
      case VehicleNotificationType.deviceDisconnected:
      case VehicleNotificationType.vehicleCommunicationLost:
        return NotificationOrigin.local;
    }
  }

  /// الخطورة الافتراضية عند غيابها من حمولة واردة.
  NotificationSeverity get defaultSeverity {
    switch (this) {
      case VehicleNotificationType.criticalFault:
        return NotificationSeverity.critical;
      case VehicleNotificationType.recurringFault:
      case VehicleNotificationType.highCoolantTemp:
      case VehicleNotificationType.highBatteryVoltage:
      case VehicleNotificationType.chargingSystemSuspected:
      case VehicleNotificationType.highOilTemp:
        return NotificationSeverity.high;
      case VehicleNotificationType.newFault:
      case VehicleNotificationType.lowBatteryVoltage:
      case VehicleNotificationType.abnormalReading:
      case VehicleNotificationType.maintenanceOverdue:
      case VehicleNotificationType.vehicleCommunicationLost:
      case VehicleNotificationType.healthScoreDropped:
      case VehicleNotificationType.baselineDeviation:
      case VehicleNotificationType.lowFuel:
      case VehicleNotificationType.faultStatusChanged:
        return NotificationSeverity.medium;
      case VehicleNotificationType.maintenanceUpcoming:
      case VehicleNotificationType.deviceDisconnected:
        return NotificationSeverity.low;
      case VehicleNotificationType.tripCompleted:
        return NotificationSeverity.info;
    }
  }

  /// فئة التنبيه لتصفية مركز الإشعارات.
  NotificationCategory get category {
    switch (this) {
      case VehicleNotificationType.newFault:
      case VehicleNotificationType.recurringFault:
      case VehicleNotificationType.criticalFault:
      case VehicleNotificationType.faultStatusChanged:
        return NotificationCategory.faults;
      case VehicleNotificationType.highCoolantTemp:
      case VehicleNotificationType.highOilTemp:
      case VehicleNotificationType.abnormalReading:
      case VehicleNotificationType.baselineDeviation:
        return NotificationCategory.engine;
      case VehicleNotificationType.lowBatteryVoltage:
      case VehicleNotificationType.highBatteryVoltage:
      case VehicleNotificationType.chargingSystemSuspected:
        return NotificationCategory.electrical;
      case VehicleNotificationType.lowFuel:
        return NotificationCategory.fuel;
      case VehicleNotificationType.maintenanceUpcoming:
      case VehicleNotificationType.maintenanceOverdue:
        return NotificationCategory.maintenance;
      case VehicleNotificationType.deviceDisconnected:
      case VehicleNotificationType.vehicleCommunicationLost:
      case VehicleNotificationType.tripCompleted:
        return NotificationCategory.connection;
      case VehicleNotificationType.healthScoreDropped:
        return NotificationCategory.health;
    }
  }

  /// يقبل اسم الـ enum أو صيغة snake_case/kebab-case من الخادم.
  static VehicleNotificationType? tryParse(Object? raw) =>
      _matchEnum(VehicleNotificationType.values, raw);
}

/// فئات التصفية في مركز الإشعارات.
enum NotificationCategory {
  faults,
  engine,
  electrical,
  fuel,
  maintenance,
  connection,
  health,
}

extension NotificationCategoryX on NotificationCategory {
  String get label {
    switch (this) {
      case NotificationCategory.faults:
        return 'الأعطال';
      case NotificationCategory.engine:
        return 'المحرك والحساسات';
      case NotificationCategory.electrical:
        return 'الكهرباء والشحن';
      case NotificationCategory.fuel:
        return 'الوقود';
      case NotificationCategory.maintenance:
        return 'الصيانة';
      case NotificationCategory.connection:
        return 'الاتصال';
      case NotificationCategory.health:
        return 'صحة المركبة';
    }
  }
}

/// نوع الوجهة التي يفتحها التنبيه عند النقر.
enum NotificationLinkKind {
  fault,
  sensor,
  session,
  maintenance,
  device,
  baseline,
  healthScore,
}

extension NotificationLinkKindX on NotificationLinkKind {
  /// نص الإجراء المعروض على بطاقة التنبيه.
  String get actionLabel {
    switch (this) {
      case NotificationLinkKind.fault:
        return 'عرض العطل';
      case NotificationLinkKind.sensor:
        return 'عرض القراءة';
      case NotificationLinkKind.session:
        return 'عرض جلسة الفحص';
      case NotificationLinkKind.maintenance:
        return 'عرض الصيانة';
      case NotificationLinkKind.device:
        return 'إدارة الاتصال';
      case NotificationLinkKind.baseline:
        return 'عرض خط الأساس';
      case NotificationLinkKind.healthScore:
        return 'عرض صحة المركبة';
    }
  }
}

/// رابط مباشر إلى المشكلة المرتبطة بالتنبيه.
///
/// [ref] معرّف داخل نوع الوجهة: كود العطل (P0301)، مفتاح الحساس
/// (`coolant_c`)، معرّف الجلسة، معرّف بند الصيانة، اسم الجهاز...
class NotificationLink {
  const NotificationLink({required this.kind, required this.ref});

  final NotificationLinkKind kind;
  final String ref;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'kind': kind.name,
        'ref': ref,
      };

  static NotificationLink? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = _matchEnum(NotificationLinkKind.values, raw['kind']);
    if (kind == null) return null;
    final ref = raw['ref'];
    return NotificationLink(kind: kind, ref: ref == null ? '' : '$ref');
  }

  @override
  bool operator ==(Object other) =>
      other is NotificationLink && other.kind == kind && other.ref == ref;

  @override
  int get hashCode => Object.hash(kind, ref);

  @override
  String toString() => 'NotificationLink(${kind.name}, $ref)';
}

class VehicleNotification {
  const VehicleNotification({
    required this.id,
    required this.vehicleId,
    required this.type,
    required this.severity,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.dedupeKey,
    required this.origin,
    this.read = false,
    this.link,
    this.conditionKey,
    this.dtcCode,
    this.system,
    this.recommendation,
    this.sensorValue,
    this.sensorUnit,
    this.odometerKm,
    this.acknowledgedAt,
    this.resolvedAt,
    this.resolutionNote,
    this.anomaly,
    this.relatedConditionKeys = const <String>[],
  });

  final String id;

  /// `null` لتنبيهات مستوى الجهاز غير المرتبطة بمركبة محددة
  /// (مثل انقطاع المحوّل قبل التعرّف على المركبة).
  final String? vehicleId;
  final VehicleNotificationType type;
  final NotificationSeverity severity;
  final String title;
  final String body;

  /// وقت رصد الحدث (UTC).
  final DateTime createdAt;
  final bool read;

  /// مفتاح ثابت لمنع التكرار (مثل `fault:new:P0301`، `sensor:coolant_high`).
  final String dedupeKey;
  final NotificationOrigin origin;
  final NotificationLink? link;

  /// مفتاح "الحالة" التي يصفها التنبيه (مثل `coolant` أو `dtc:P0217`).
  ///
  /// تنبيهات الحالة نفسها لا تتكرر ما دامت الحالة قائمة غير محلولة إلا عند
  /// تصاعد الخطورة؛ وبعد التعافي المؤكد يُسمح بتنبيه جديد إن عادت.
  final String? conditionKey;

  /// كود العطل المرتبط (إن وُجد).
  final String? dtcCode;

  /// النظام المتأثر في المركبة (مثل "نظام التبريد").
  final String? system;

  /// الإجراء الموصى به عند توفره.
  final String? recommendation;

  /// القراءة التي أطلقت التنبيه (للحساسات) ووحدتها.
  final num? sensorValue;
  final String? sensorUnit;

  /// قراءة العداد المعروفة وقت الرصد (إن وُجدت).
  final double? odometerKm;

  /// وقت إقرار المستخدم بالتنبيه (للتنبيهات الحرجة الثابتة).
  final DateTime? acknowledgedAt;

  /// وقت زوال الحالة المؤكد (تعافي الحساس أو اختفاء الكود).
  final DateTime? resolvedAt;
  final String? resolutionNote;

  /// تفاصيل شذوذ الحساس (لتنبيهات القراءات الحية فقط).
  final SensorAnomalyDetails? anomaly;

  /// حالات أخرى تصف الحدث نفسه (مثل كود P0217 وحرارة التبريد الحرجة):
  /// لا يُنبَّه للثانية ما دامت الأولى قائمة بخطورة مساوية أو أعلى.
  final List<String> relatedConditionKeys;

  bool get isResolved => resolvedAt != null;
  bool get isAcknowledged => acknowledgedAt != null;

  /// تنبيه حرج يبقى ظاهراً حتى يُحل أو يُقرّ به المستخدم.
  bool get isActiveCritical =>
      severity == NotificationSeverity.critical &&
      !isResolved &&
      !isAcknowledged;

  VehicleNotification copyWith({
    bool? read,
    NotificationOrigin? origin,
    NotificationSeverity? severity,
    DateTime? acknowledgedAt,
    DateTime? resolvedAt,
    String? resolutionNote,
    SensorAnomalyDetails? anomaly,
    List<String>? relatedConditionKeys,
  }) {
    return VehicleNotification(
      id: id,
      vehicleId: vehicleId,
      type: type,
      severity: severity ?? this.severity,
      title: title,
      body: body,
      createdAt: createdAt,
      read: read ?? this.read,
      dedupeKey: dedupeKey,
      origin: origin ?? this.origin,
      link: link,
      conditionKey: conditionKey,
      dtcCode: dtcCode,
      system: system,
      recommendation: recommendation,
      sensorValue: sensorValue,
      sensorUnit: sensorUnit,
      odometerKm: odometerKm,
      acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      resolutionNote: resolutionNote ?? this.resolutionNote,
      anomaly: anomaly ?? this.anomaly,
      relatedConditionKeys: relatedConditionKeys ?? this.relatedConditionKeys,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'vehicleId': vehicleId,
        'type': type.name,
        'severity': severity.name,
        'title': title,
        'body': body,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'read': read,
        'dedupeKey': dedupeKey,
        'origin': origin.name,
        if (link != null) 'link': link!.toJson(),
        if (conditionKey != null) 'conditionKey': conditionKey,
        if (dtcCode != null) 'dtcCode': dtcCode,
        if (system != null) 'system': system,
        if (recommendation != null) 'recommendation': recommendation,
        if (sensorValue != null) 'sensorValue': sensorValue,
        if (sensorUnit != null) 'sensorUnit': sensorUnit,
        if (odometerKm != null) 'odometerKm': odometerKm,
        if (acknowledgedAt != null)
          'acknowledgedAt': acknowledgedAt!.toUtc().toIso8601String(),
        if (resolvedAt != null)
          'resolvedAt': resolvedAt!.toUtc().toIso8601String(),
        if (resolutionNote != null) 'resolutionNote': resolutionNote,
        if (anomaly != null) 'anomaly': anomaly!.toJson(),
        if (relatedConditionKeys.isNotEmpty)
          'relatedConditionKeys': relatedConditionKeys,
      };

  /// تحليل متسامح يُستخدم للتخزين المحلي ولحمولات الخادم المستقبلية.
  ///
  /// يقبل مفاتيح camelCase وsnake_case. يعيد `null` فقط حين يتعذر تحديد
  /// نوع التنبيه، أو حين يغيب وقت الإنشاء ولم يُمرَّر [fallbackCreatedAt].
  /// الحقول الأخرى الغائبة تأخذ قيماً مشتقة من النوع (العنوان = اسم النوع،
  /// الخطورة = [VehicleNotificationTypeX.defaultSeverity]) — لا تُختلق
  /// قراءات أو أكواد.
  ///
  /// [forceOrigin] يفرض مصدراً (مثلاً `backend` لكل ما يرد من الخادم).
  static VehicleNotification? fromJson(
    Object? raw, {
    NotificationOrigin? forceOrigin,
    DateTime? fallbackCreatedAt,
  }) {
    if (raw is! Map) return null;
    final type = VehicleNotificationTypeX.tryParse(raw['type']);
    if (type == null) return null;

    final createdRaw =
        _first(raw, const ['createdAt', 'created_at', 'timestamp']);
    final parsedCreated = _parseTime(createdRaw);
    final createdAt = parsedCreated ?? fallbackCreatedAt?.toUtc();
    if (createdAt == null) return null;

    final origin = forceOrigin ??
        NotificationOriginX.tryParse(raw['origin']) ??
        type.detection;
    final vehicleRaw = _first(raw, const ['vehicleId', 'vehicle_id']);
    final vehicleId =
        vehicleRaw == null || '$vehicleRaw'.isEmpty ? null : '$vehicleRaw';
    final title = _string(raw['title']) ?? type.label;
    final body = _string(_first(raw, const ['body', 'message'])) ?? '';

    final idRaw = _string(_first(raw, const ['id', 'notification_id']));
    // معرّف مشتق ثابت حين يغيب: لا يعتمد على وقت الاستلام حتى لا تتكرر
    // الحمولة نفسها في كل مزامنة.
    final id = idRaw ??
        '${origin.name}:${type.name}:${vehicleId ?? '-'}:'
            '${parsedCreated?.toIso8601String() ?? ''}:'
            '${_stableHash('$title|$body')}';

    final readRaw = _first(raw, const ['read', 'is_read']);
    final valueRaw = _first(raw, const ['sensorValue', 'sensor_value']);
    final odometerRaw = _first(raw, const ['odometerKm', 'odometer_km']);
    return VehicleNotification(
      id: id,
      vehicleId: vehicleId,
      type: type,
      severity: NotificationSeverityX.tryParse(
            _first(raw, const ['severity', 'level']),
          ) ??
          type.defaultSeverity,
      title: title,
      body: body,
      createdAt: createdAt,
      read: readRaw == true || readRaw == 1 || readRaw == 'true',
      dedupeKey:
          _string(_first(raw, const ['dedupeKey', 'dedupe_key'])) ?? 'id:$id',
      origin: origin,
      link: NotificationLink.fromJson(raw['link']),
      conditionKey:
          _string(_first(raw, const ['conditionKey', 'condition_key'])),
      dtcCode: _string(_first(raw, const ['dtcCode', 'dtc_code'])),
      system: _string(raw['system']),
      recommendation:
          _string(_first(raw, const ['recommendation', 'recommended_action'])),
      sensorValue: valueRaw is num && valueRaw.isFinite ? valueRaw : null,
      sensorUnit: _string(_first(raw, const ['sensorUnit', 'sensor_unit'])),
      odometerKm: odometerRaw is num && odometerRaw.isFinite
          ? odometerRaw.toDouble()
          : null,
      acknowledgedAt:
          _parseTime(_first(raw, const ['acknowledgedAt', 'acknowledged_at'])),
      resolvedAt: _parseTime(_first(raw, const ['resolvedAt', 'resolved_at'])),
      resolutionNote:
          _string(_first(raw, const ['resolutionNote', 'resolution_note'])),
      anomaly: SensorAnomalyDetails.fromJson(raw['anomaly']),
      relatedConditionKeys: _stringList(_first(
          raw, const ['relatedConditionKeys', 'related_condition_keys'])),
    );
  }

  @override
  String toString() =>
      'VehicleNotification($id, ${type.name}, ${severity.name}, $dedupeKey)';
}

// ------------------------------------------------------------
// أدوات تحليل داخلية
// ------------------------------------------------------------

String _normalizeName(String value) =>
    value.replaceAll(RegExp(r'[_\-\s]'), '').toLowerCase();

T? _matchEnum<T extends Enum>(List<T> values, Object? raw) {
  if (raw == null) return null;
  final wanted = _normalizeName('$raw');
  if (wanted.isEmpty) return null;
  for (final value in values) {
    if (_normalizeName(value.name) == wanted) return value;
  }
  return null;
}

Object? _first(Map<dynamic, dynamic> raw, List<String> keys) {
  for (final key in keys) {
    final value = raw[key];
    if (value != null) return value;
  }
  return null;
}

String? _string(Object? raw) {
  if (raw == null) return null;
  final value = '$raw'.trim();
  return value.isEmpty ? null : value;
}

List<String> _stringList(Object? raw) => raw is List
    ? raw.whereType<String>().where((s) => s.isNotEmpty).toList(growable: false)
    : const <String>[];

DateTime? _parseTime(Object? raw) {
  if (raw == null) return null;
  if (raw is int) {
    return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
  }
  return DateTime.tryParse('$raw')?.toUtc();
}

/// FNV-1a 32-bit — ثابت عبر التشغيلات والمنصات (بخلاف String.hashCode).
String _stableHash(String input) {
  var hash = 0x811c9dc5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    // ضرب في 16777619 بإزاحات حتى يبقى صحيحاً على الويب أيضاً.
    hash = (hash +
            (hash << 1) +
            (hash << 4) +
            (hash << 7) +
            (hash << 8) +
            (hash << 24)) &
        0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}
