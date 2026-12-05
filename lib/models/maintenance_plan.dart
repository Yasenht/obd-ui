/// نماذج خطة الصيانة الدورية (مركز الصيانة).
///
/// - [MaintenanceCategory]: فئات بنود الصيانة مع فترات **افتراضية عامة**
///   (نقطة بداية فقط — ليست جدول الشركة المصنّعة ويجب تعديلها بحسبه).
/// - [MaintenancePlanItem]: بند في خطة مركبة واحدة (الفترة + آخر صيانة).
/// - [MaintenanceDueStatus]: نتيجة حساب الاستحقاق لبند واحد.
///
/// سجل الصيانة الفعلي (ما نُفِّذ) يبقى في `MaintenanceRecord` الموجود في
/// `vehicle_health.dart` — هذا الملف لا يعرّف سجلاً ثانياً.
///
/// تواريخ آخر صيانة تُعامل كتاريخ تقويمي (يوم) وتُحفظ كمنتصف ليل UTC
/// لذلك اليوم حتى لا ينزاح اليوم عند تغيّر المنطقة الزمنية.
library;

import 'package:intl/intl.dart';

import 'odometer.dart';

/// فئات بنود الصيانة.
///
/// [suggestedIntervalKm] و[suggestedIntervalMonths] قيم عامة شائعة كنقطة
/// بداية، وليست مرجعاً: الواجهة تنبّه دائماً إلى تعديلها حسب دليل
/// الشركة المصنّعة وظروف القيادة.
enum MaintenanceCategory {
  engineOil('زيت المحرك', 5000, 6),
  oilFilter('فلتر الزيت', 5000, 6),
  airFilter('فلتر هواء المحرك', 20000, 24),
  fuelFilter('فلتر الوقود', 40000, 48),
  cabinAirFilter('فلتر هواء المقصورة (المكيّف)', 15000, 12),
  transmissionFluid('زيت ناقل الحركة', 60000, 60),
  sparkPlugs('شمعات الإشعال (البواجي)', 40000, 48),
  coolant('سائل التبريد', 40000, 24),
  brakeFluid('زيت الفرامل', 40000, 24),
  brakeService('فحص الفرامل (الفحمات والأقراص)', 20000, 12),
  battery('فحص البطارية', null, 12),
  tireReplacement('استبدال الإطارات', 50000, 60),
  tireRotation('تدوير الإطارات', 10000, 12),
  belts('السيور (سير الملحقات/التوقيت)', 60000, 60),
  custom('بند مخصّص', null, null);

  const MaintenanceCategory(
    this.label,
    this.suggestedIntervalKm,
    this.suggestedIntervalMonths,
  );

  /// الاسم العربي للفئة.
  final String label;

  /// فترة عامة مقترحة بالكيلومتر (قد تكون null).
  final double? suggestedIntervalKm;

  /// فترة عامة مقترحة بالأشهر (قد تكون null).
  final int? suggestedIntervalMonths;

  /// الفئات التي تُضاف كمجموعة افتراضية عامة (كل شيء عدا المخصّص).
  static List<MaintenanceCategory> get defaultSet => values
      .where((category) => category != MaintenanceCategory.custom)
      .toList(growable: false);

  static MaintenanceCategory fromName(Object? raw) {
    final name = raw?.toString();
    for (final value in values) {
      if (value.name == name) return value;
    }
    return MaintenanceCategory.custom;
  }
}

/// نص تنبيه موحّد بأن الفترات الافتراضية عامة.
const String kGenericIntervalsDisclaimer =
    'الفترات المقترحة قيم عامة شائعة كنقطة بداية فقط، وليست جدول الشركة '
    'المصنّعة لمركبتك. عدّلها حسب دليل المالك وظروف القيادة '
    '(حرارة عالية، غبار، مسافات قصيرة، قطر).';

const Object _keep = Object();

double? _asPositiveDouble(Object? value) {
  final parsed = value is num
      ? value.toDouble()
      : value is String
          ? double.tryParse(value.trim())
          : null;
  if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
  return parsed;
}

double? _asNonNegativeDouble(Object? value) {
  final parsed = value is num
      ? value.toDouble()
      : value is String
          ? double.tryParse(value.trim())
          : null;
  if (parsed == null || !parsed.isFinite || parsed < 0) return null;
  return parsed;
}

int? _asPositiveInt(Object? value) {
  final parsed = value is num
      ? (value.isFinite ? value.round() : null)
      : value is String
          ? int.tryParse(value.trim())
          : null;
  if (parsed == null || parsed <= 0) return null;
  return parsed;
}

DateTime? _asDate(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is String && value.trim().isNotEmpty) {
    return DateTime.tryParse(value.trim())?.toUtc();
  }
  return null;
}

/// يحوّل أي [DateTime] إلى تاريخ تقويمي (منتصف ليل UTC) باستخدام حقول
/// اليوم كما هي (المحلية للتوقيت المحلي، وUTC لتوقيت UTC).
DateTime maintenanceCalendarDate(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

/// تنسيق مسافة بالكيلومتر بأرقام لاتينية وفواصل آلاف (مثل 105,000).
String formatMaintenanceKm(double km) =>
    NumberFormat('#,##0', 'en_US').format(km.round());

/// بند واحد في خطة صيانة مركبة.
class MaintenancePlanItem {
  const MaintenancePlanItem({
    required this.id,
    required this.vehicleId,
    required this.category,
    this.customTitle = '',
    this.intervalKm,
    this.intervalMonths,
    this.lastServiceKm,
    this.lastServiceAt,
    this.lastServiceOdometerSource,
    this.notes = '',
    this.enabled = true,
  });

  final String id;

  /// بصيغة `vehicle:<serverId>`.
  final String vehicleId;
  final MaintenanceCategory category;

  /// عنوان البند المخصّص (يُستخدم مع [MaintenanceCategory.custom]).
  final String customTitle;
  final double? intervalKm;
  final int? intervalMonths;
  final double? lastServiceKm;

  /// تاريخ تقويمي (منتصف ليل UTC لليوم المعني).
  final DateTime? lastServiceAt;

  /// مصدر قراءة العداد عند آخر صيانة (ECU / يدوي / تقدير)، إن عُرف.
  final OdometerSource? lastServiceOdometerSource;
  final String notes;
  final bool enabled;

  String get title {
    final custom = customTitle.trim();
    if (category == MaintenanceCategory.custom) {
      return custom.isEmpty ? category.label : custom;
    }
    return category.label;
  }

  bool get hasInterval => intervalKm != null || intervalMonths != null;

  /// نسخة معدّلة. الحقول الاختيارية تقبل `null` صراحةً لمسح القيمة؛
  /// عدم تمريرها يُبقي القيمة الحالية.
  MaintenancePlanItem copyWith({
    String? id,
    String? vehicleId,
    MaintenanceCategory? category,
    String? customTitle,
    Object? intervalKm = _keep,
    Object? intervalMonths = _keep,
    Object? lastServiceKm = _keep,
    Object? lastServiceAt = _keep,
    Object? lastServiceOdometerSource = _keep,
    String? notes,
    bool? enabled,
  }) {
    return MaintenancePlanItem(
      id: id ?? this.id,
      vehicleId: vehicleId ?? this.vehicleId,
      category: category ?? this.category,
      customTitle: customTitle ?? this.customTitle,
      intervalKm: identical(intervalKm, _keep)
          ? this.intervalKm
          : (intervalKm as num?)?.toDouble(),
      intervalMonths: identical(intervalMonths, _keep)
          ? this.intervalMonths
          : (intervalMonths as num?)?.toInt(),
      lastServiceKm: identical(lastServiceKm, _keep)
          ? this.lastServiceKm
          : (lastServiceKm as num?)?.toDouble(),
      lastServiceAt: identical(lastServiceAt, _keep)
          ? this.lastServiceAt
          : lastServiceAt as DateTime?,
      lastServiceOdometerSource: identical(lastServiceOdometerSource, _keep)
          ? this.lastServiceOdometerSource
          : lastServiceOdometerSource as OdometerSource?,
      notes: notes ?? this.notes,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'vehicleId': vehicleId,
        'category': category.name,
        if (customTitle.trim().isNotEmpty) 'customTitle': customTitle.trim(),
        'intervalKm': intervalKm,
        'intervalMonths': intervalMonths,
        'lastServiceKm': lastServiceKm,
        'lastServiceAt': lastServiceAt?.toUtc().toIso8601String(),
        'lastServiceOdometerSource': lastServiceOdometerSource?.name,
        if (notes.trim().isNotEmpty) 'notes': notes.trim(),
        'enabled': enabled,
      };

  /// قراءة متسامحة: تعيد null فقط إذا لم يكن المدخل خريطة أو غاب المعرّف.
  /// القيم غير الصالحة (سالبة، نصوص غير رقمية) تُهمل بدل اختراع بديل.
  static MaintenancePlanItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    final sourceName = raw['lastServiceOdometerSource']?.toString();
    OdometerSource? source;
    for (final value in OdometerSource.values) {
      if (value.name == sourceName) source = value;
    }
    final enabled = raw['enabled'];
    return MaintenancePlanItem(
      id: id,
      vehicleId: raw['vehicleId']?.toString().trim() ?? '',
      category: MaintenanceCategory.fromName(raw['category']),
      customTitle: raw['customTitle']?.toString().trim() ?? '',
      intervalKm: _asPositiveDouble(raw['intervalKm']),
      intervalMonths: _asPositiveInt(raw['intervalMonths']),
      lastServiceKm: _asNonNegativeDouble(raw['lastServiceKm']),
      lastServiceAt: _asDate(raw['lastServiceAt']),
      lastServiceOdometerSource: source,
      notes: raw['notes']?.toString() ?? '',
      enabled: enabled is bool ? enabled : enabled?.toString() != 'false',
    );
  }
}

/// حالة استحقاق بند صيانة.
enum MaintenanceDueState {
  ok('ضمن الفترة'),
  upcoming('يقترب موعده'),
  dueNow('مستحق الآن'),
  overdue('متأخر'),
  unknown('بيانات غير كافية');

  const MaintenanceDueState(this.label);

  final String label;

  /// ترتيب العرض: الأكثر إلحاحاً أولاً، وغير المعروف أخيراً.
  int get sortOrder {
    switch (this) {
      case MaintenanceDueState.overdue:
        return 0;
      case MaintenanceDueState.dueNow:
        return 1;
      case MaintenanceDueState.upcoming:
        return 2;
      case MaintenanceDueState.ok:
        return 3;
      case MaintenanceDueState.unknown:
        return 4;
    }
  }

  /// شدة الحالة للمقارنة بين أساس المسافة وأساس الزمن.
  int get severity {
    switch (this) {
      case MaintenanceDueState.unknown:
        return -1;
      case MaintenanceDueState.ok:
        return 0;
      case MaintenanceDueState.upcoming:
        return 1;
      case MaintenanceDueState.dueNow:
        return 2;
      case MaintenanceDueState.overdue:
        return 3;
    }
  }

  bool get needsAttention =>
      this == MaintenanceDueState.upcoming ||
      this == MaintenanceDueState.dueNow ||
      this == MaintenanceDueState.overdue;
}

/// الأساس الذي حدّد الحالة النهائية.
enum MaintenanceDueBasis { distance, time }

/// نتيجة حساب الاستحقاق لبند واحد.
///
/// القيم التي لا يمكن حسابها تبقى null، و[reasons] تشرح السبب بالعربية.
class MaintenanceDueStatus {
  const MaintenanceDueStatus({
    required this.item,
    required this.state,
    this.basis,
    this.nextDueKm,
    this.remainingKm,
    this.nextDueDate,
    this.remainingDays,
    this.progress,
    this.remainingFraction,
    this.estimatedDueDate,
    this.reasons = const <String>[],
  });

  final MaintenancePlanItem item;
  final MaintenanceDueState state;

  /// الأساس (مسافة/زمن) الأقرب للاستحقاق والذي حدّد [state].
  final MaintenanceDueBasis? basis;

  /// عداد الاستحقاق = عداد آخر صيانة + الفترة.
  final double? nextDueKm;

  /// المتبقي بالكيلومتر (سالب عند التأخر).
  final double? remainingKm;

  /// تاريخ الاستحقاق الزمني (تاريخ تقويمي UTC).
  final DateTime? nextDueDate;

  /// المتبقي بالأيام (سالب عند التأخر).
  final int? remainingDays;

  /// نسبة استهلاك الفترة 0..1 حسب [basis]، أو null.
  final double? progress;

  /// المتبقي كنسبة من الفترة حسب [basis] (سالب عند التأخر) — للترتيب.
  final double? remainingFraction;

  /// تاريخ تقديري لبلوغ [nextDueKm] من متوسط المسافة اليومية الفعلي.
  final DateTime? estimatedDueDate;
  final List<String> reasons;
}
