/// تصنيف محلي لأكواد الأعطال (DTC) — بلا شبكة.
///
/// يجمع مكانين كانا منفصلين:
/// - **النظام المتأثر** لكل كود ([dtcSystemFor]) — نُقل حرفياً من
///   `HealthAnalysisEngine` (الذي صار يستدعيه) حتى لا تتكرر القاعدة.
/// - **إلحاح التنبيه** ([DtcAlertClassifier]): هل يستدعي الكود تنبيهاً حرجاً
///   فورياً على الجهاز؟ التنبيهات الحرجة يجب ألا تنتظر تحليل الخادم أو
///   Gemini؛ نتيجة الخادم تأتي لاحقاً وقد تُصعّد التصنيف لكنها لا تؤخره.
///
/// الجدول محافظ ومقصور على أكواد SAE J2012 العامة المعروفة؛ أكواد الشركات
/// المصنّعة (P1xxx…) تأخذ تصنيفاً عاماً حسب الحرف الأول فقط ولا يُختلق لها
/// وصف. الوصف والتوصية هنا إرشاد أولي وليسا تشخيصاً نهائياً.
library;

import '../models/vehicle_health.dart';
import '../models/vehicle_notification.dart';

final RegExp _transmissionPattern = RegExp(r'^P(07|08|09|17|27|28)');
final RegExp _misfirePattern = RegExp(r'^P03([0-9A-F]{2})$');

const Set<String> _coolingCodes = <String>{
  'P0128',
  'P0116',
  'P0117',
  'P0118',
  'P0217',
  'P2181',
  'P2183',
  'P2184',
  'P2185',
};

/// النظام المتأثر بالكود (نفس قاعدة محرك تحليل الصحة).
HealthSystem dtcSystemFor(String code) {
  final value = code.toUpperCase();
  if (value.startsWith('C')) return HealthSystem.brakes;
  if (value.startsWith('U')) return HealthSystem.electrical;
  if (value.startsWith('B')) return HealthSystem.body;
  if (value.startsWith('P')) {
    if (_transmissionPattern.hasMatch(value)) {
      return HealthSystem.transmission;
    }
    if (isCoolingDtc(value)) return HealthSystem.cooling;
    if (value.startsWith('P04') || value.startsWith('P2A')) {
      return HealthSystem.emissions;
    }
    return HealthSystem.engine;
  }
  return HealthSystem.sensors;
}

bool isCoolingDtc(String code) => _coolingCodes.contains(code.toUpperCase());

final RegExp _genericDtc = RegExp(r'^[PCBU][0-3][0-9A-F]{3}$');

/// كود خاص بالشركة الصانعة (SAE J2012): معناه يختلف بين الشركات، فلا يُعرض له
/// وصف عام. P1xxx وP30xx–P33xx، وC/B/U من 1xxx و2xxx.
bool isManufacturerSpecificDtc(String code) {
  final value = code.trim().toUpperCase();
  if (!_genericDtc.hasMatch(value)) return false;
  if (value.startsWith('P')) return RegExp(r'^P(1|3[0-3])').hasMatch(value);
  return value[1] == '1' || value[1] == '2';
}

/// P03xx: أكواد الاشتعال الخاطئ (Misfire).
bool isMisfireDtc(String code) => _misfirePattern.hasMatch(code.toUpperCase());

/// أكواد تصف الحالة نفسها التي ترصدها قاعدة حساس (مفتاح الحالة
/// `conditionKey` في `LiveAlertEvaluator`). يُستخدم في الاتجاهين:
/// - منع التنبيه المكرر حين يصف الكود وشذوذ الحساس الحدث نفسه؛
/// - إرفاق الأكواد ذات الصلة بسجل الشذوذ وإشعاره.
/// يُقتصر على علاقات مباشرة موثّقة في تعريفات SAE للأكواد.
const Map<String, Set<String>> kDtcSensorConditions = <String, Set<String>>{
  'P0217': {'coolant', 'coolant_rise'},
  'P0116': {'coolant_sensor'},
  'P0117': {'coolant_sensor'},
  'P0118': {'coolant_sensor'},
  'P0128': {'thermostat'},
  'P0562': {'charging_low', 'battery_resting'},
  'P0563': {'voltage_high'},
  'P0171': {'fuel_trim_lean'},
  'P0174': {'fuel_trim_lean'},
  'P0172': {'fuel_trim_rich'},
  'P0175': {'fuel_trim_rich'},
  'P0100': {'maf_relation', 'frozen:maf_gps'},
  'P0101': {'maf_relation', 'frozen:maf_gps'},
  'P0102': {'maf_relation', 'frozen:maf_gps'},
  'P0103': {'maf_relation', 'frozen:maf_gps'},
  'P0105': {'map_relation', 'frozen:map_kpa'},
  'P0106': {'map_relation', 'frozen:map_kpa'},
  'P0107': {'map_relation', 'frozen:map_kpa'},
  'P0108': {'map_relation', 'frozen:map_kpa'},
  'P0087': {'fuel_pressure', 'fuel_pressure_unstable'},
  'P0088': {'fuel_pressure_unstable'},
  'P0507': {'idle_high'},
  'P0300': {'idle_unstable'},
};

/// مفاتيح حالات الأكواد ذات الصلة بحالة حساس (`dtc:<code>`).
List<String> dtcConditionKeysFor(String sensorConditionKey) => <String>[
      for (final entry in kDtcSensorConditions.entries)
        if (entry.value.contains(sensorConditionKey)) 'dtc:${entry.key}',
    ];

/// أكواد نشطة من [activeCodes] تصف حالة الحساس [sensorConditionKey].
List<String> relatedDtcsFor(
        String sensorConditionKey, Iterable<String> activeCodes) =>
    <String>[
      for (final code in activeCodes)
        if (kDtcSensorConditions[code.toUpperCase()]
                ?.contains(sensorConditionKey) ??
            false)
          code.toUpperCase(),
    ];

/// تقييم محلي لكود واحد لأغراض التنبيه.
class LocalDtcAssessment {
  const LocalDtcAssessment({
    required this.code,
    required this.severity,
    required this.system,
    required this.systemLabel,
    required this.recommendation,
    this.description,
  });

  final String code;
  final NotificationSeverity severity;
  final HealthSystem system;

  /// وصف أدق من [HealthSystem.label] حين يُعرف (مثل "نظام تزييت المحرك").
  final String systemLabel;

  /// العنوان العام للكود حسب SAE إن كان ضمن الجدول المعروف، وإلا null.
  final String? description;
  final String recommendation;

  bool get isCritical => severity == NotificationSeverity.critical;

  /// العطل نفسه بدرجة أشد عرفناها من تحليل الخادم.
  LocalDtcAssessment raisedTo(
    NotificationSeverity severity, {
    String? description,
    String? recommendation,
  }) =>
      LocalDtcAssessment(
        code: code,
        severity: severity,
        system: system,
        systemLabel: systemLabel,
        description: this.description ?? description,
        recommendation: recommendation ?? this.recommendation,
      );
}

class _Rule {
  const _Rule(
      this.severity, this.systemLabel, this.description, this.recommendation);
  final NotificationSeverity severity;
  final String systemLabel;
  final String description;
  final String recommendation;
}

const String _stopSafely = 'أوقف المركبة في مكان آمن وأطفئ المحرك في أقرب '
    'فرصة، ولا تواصل القيادة قبل الفحص.';

const String _notConfirmed = 'لم يتأكد العطل بعد. افحصه قريباً، وإن ظهر ضوء '
    'أحمر أو ارتفعت الحرارة، فأوقف المركبة في مكان آمن وأطفئ المحرك.';

/// أكواد عامة معروفة بإلحاح محدد. كل ما عداها يأخذ قاعدة الحرف الأول.
const Map<String, _Rule> _known = <String, _Rule>{
  'P0217': _Rule(
    NotificationSeverity.critical,
    'نظام تبريد المحرك',
    'حالة ارتفاع حرارة المحرك (Engine Coolant Over Temperature)',
    '$_stopSafely لا تفتح غطاء المبرّد والمحرك ساخن؛ افحص مستوى سائل '
        'التبريد والمروحة بعد أن يبرد.',
  ),
  'P0218': _Rule(
    NotificationSeverity.critical,
    'ناقل الحركة',
    'ارتفاع حرارة زيت ناقل الحركة (Transmission Fluid Over Temperature)',
    '$_stopSafely دع ناقل الحركة يبرد ثم افحص مستوى زيته وحالته.',
  ),
  'P0524': _Rule(
    NotificationSeverity.critical,
    'نظام تزييت المحرك',
    'ضغط زيت المحرك منخفض جداً (Engine Oil Pressure Too Low)',
    'أطفئ المحرك فوراً في مكان آمن — التشغيل بضغط زيت منخفض قد يتلف '
        'المحرك. افحص مستوى الزيت ولا تشغّل المحرك قبل الفحص.',
  ),
  'P0520': _Rule(
    NotificationSeverity.high,
    'نظام تزييت المحرك',
    'دائرة حساس/مفتاح ضغط زيت المحرك',
    'إنذار ضغط الزيت قد لا يكون موثوقاً الآن. افحص مستوى الزيت قبل '
        'القيادة لمسافات طويلة واطلب فحص الحساس.',
  ),
  'P0521': _Rule(
    NotificationSeverity.high,
    'نظام تزييت المحرك',
    'نطاق/أداء حساس ضغط زيت المحرك',
    'افحص مستوى الزيت واطلب فحص الحساس؛ الإنذار قد لا يكون موثوقاً.',
  ),
  'P0522': _Rule(
    NotificationSeverity.high,
    'نظام تزييت المحرك',
    'جهد منخفض في دائرة حساس ضغط زيت المحرك',
    'افحص مستوى الزيت واطلب فحص الحساس وتوصيلاته.',
  ),
  'P0523': _Rule(
    NotificationSeverity.high,
    'نظام تزييت المحرك',
    'جهد مرتفع في دائرة حساس ضغط زيت المحرك',
    'افحص مستوى الزيت واطلب فحص الحساس وتوصيلاته.',
  ),
  'P0300': _Rule(
    NotificationSeverity.high,
    'الإشعال واحتراق المحرك',
    'اشتعال خاطئ عشوائي/متعدد الأسطوانات (Random/Multiple Misfire)',
    'خفّف الحمل وتجنب التسارع الحاد؛ الاشتعال الخاطئ المستمر قد يتلف '
        'المحوّل الحفاز. إن وميض ضوء المحرك فأوقف المركبة واطلب فحصاً.',
  ),
  'P0087': _Rule(
    NotificationSeverity.high,
    'نظام الوقود',
    'ضغط مجرى/نظام الوقود منخفض جداً',
    'قد يضعف أداء المحرك أو يتوقف. اطلب فحص مضخة وفلتر الوقود قريباً.',
  ),
  'P0088': _Rule(
    NotificationSeverity.high,
    'نظام الوقود',
    'ضغط مجرى/نظام الوقود مرتفع جداً',
    'اطلب فحص منظّم ضغط الوقود قريباً.',
  ),
  'P0562': _Rule(
    NotificationSeverity.high,
    'نظام الشحن والكهرباء',
    'جهد النظام منخفض (System Voltage Low)',
    'قد تفرغ البطارية أو تتوقف المركبة. افحص البطارية والمولد والتوصيلات.',
  ),
  'P0563': _Rule(
    NotificationSeverity.high,
    'نظام الشحن والكهرباء',
    'جهد النظام مرتفع (System Voltage High)',
    'الشحن الزائد قد يتلف البطارية والإلكترونيات. افحص منظّم الشحن.',
  ),
  'P0335': _Rule(
    NotificationSeverity.high,
    'حساسات توقيت المحرك',
    'دائرة حساس موضع عمود المرفق (Crankshaft Position Sensor)',
    'قد يتوقف المحرك فجأة أو يتعذر تشغيله. اطلب فحصاً قريباً.',
  ),
  'P0340': _Rule(
    NotificationSeverity.high,
    'حساسات توقيت المحرك',
    'دائرة حساس موضع عمود الكامات (Camshaft Position Sensor)',
    'قد يضعف الأداء أو يتعذر التشغيل. اطلب فحصاً قريباً.',
  ),
  'P0606': _Rule(
    NotificationSeverity.high,
    'وحدة التحكم بالمحرك',
    'خطأ في معالج وحدة التحكم (ECM/PCM Processor)',
    'اطلب فحص وحدة التحكم لدى مختص.',
  ),
  'P0730': _Rule(
    NotificationSeverity.high,
    'ناقل الحركة',
    'نسبة ترس غير صحيحة (Incorrect Gear Ratio)',
    'تجنب القيادة العنيفة واطلب فحص ناقل الحركة ومستوى زيته.',
  ),
  'P0116': _Rule(
    NotificationSeverity.medium,
    'نظام تبريد المحرك',
    'نطاق/أداء حساس حرارة سائل التبريد',
    'مؤشر الحرارة قد لا يكون دقيقاً؛ راقب أي علامات سخونة واطلب فحص '
        'الحساس.',
  ),
  'P0117': _Rule(
    NotificationSeverity.medium,
    'نظام تبريد المحرك',
    'جهد منخفض في دائرة حساس حرارة سائل التبريد',
    'مؤشر الحرارة قد لا يكون دقيقاً؛ اطلب فحص الحساس وتوصيلاته.',
  ),
  'P0118': _Rule(
    NotificationSeverity.medium,
    'نظام تبريد المحرك',
    'جهد مرتفع في دائرة حساس حرارة سائل التبريد',
    'مؤشر الحرارة قد لا يكون دقيقاً؛ اطلب فحص الحساس وتوصيلاته.',
  ),
  'P0128': _Rule(
    NotificationSeverity.low,
    'نظام تبريد المحرك',
    'حرارة سائل التبريد أقل من حرارة منظّم الحرارة (Thermostat)',
    'غالباً منظّم حرارة عالق مفتوحاً؛ يؤثر على الاستهلاك والتدفئة. افحصه '
        'في الصيانة القادمة.',
  ),
  'P0171': _Rule(
    NotificationSeverity.medium,
    'نظام الوقود والهواء',
    'خليط فقير — البنك 1 (System Too Lean)',
    'افحص تسريبات الهواء وحساس تدفق الهواء MAF وضغط الوقود.',
  ),
  'P0174': _Rule(
    NotificationSeverity.medium,
    'نظام الوقود والهواء',
    'خليط فقير — البنك 2 (System Too Lean)',
    'افحص تسريبات الهواء وحساس تدفق الهواء MAF وضغط الوقود.',
  ),
  'P0172': _Rule(
    NotificationSeverity.medium,
    'نظام الوقود والهواء',
    'خليط غني — البنك 1 (System Too Rich)',
    'افحص البخاخات وحساس الأكسجين وحساس تدفق الهواء.',
  ),
  'P0175': _Rule(
    NotificationSeverity.medium,
    'نظام الوقود والهواء',
    'خليط غني — البنك 2 (System Too Rich)',
    'افحص البخاخات وحساس الأكسجين وحساس تدفق الهواء.',
  ),
  'P0420': _Rule(
    NotificationSeverity.low,
    'نظام الانبعاثات',
    'كفاءة المحوّل الحفاز أقل من الحد — البنك 1',
    'لا يمنع القيادة عادةً؛ افحص المحوّل الحفاز وحساسات الأكسجين.',
  ),
  'P0430': _Rule(
    NotificationSeverity.low,
    'نظام الانبعاثات',
    'كفاءة المحوّل الحفاز أقل من الحد — البنك 2',
    'لا يمنع القيادة عادةً؛ افحص المحوّل الحفاز وحساسات الأكسجين.',
  ),
  'U0100': _Rule(
    NotificationSeverity.high,
    'شبكة الاتصال بين الوحدات',
    'فقدان الاتصال بوحدة التحكم بالمحرك (ECM/PCM)',
    'قد تتعطل وظائف متعددة. اطلب فحص شبكة CAN ووحدة المحرك.',
  ),
  'U0101': _Rule(
    NotificationSeverity.high,
    'شبكة الاتصال بين الوحدات',
    'فقدان الاتصال بوحدة التحكم بناقل الحركة (TCM)',
    'قد يعمل ناقل الحركة في وضع الطوارئ. اطلب فحصاً قريباً.',
  ),
  'U0121': _Rule(
    NotificationSeverity.high,
    'المكابح ونظام ABS',
    'فقدان الاتصال بوحدة المكابح المانعة للانغلاق (ABS)',
    'قد يكون نظام ABS معطلاً؛ القيادة بحذر واطلب فحص المكابح.',
  ),
  'U0151': _Rule(
    NotificationSeverity.high,
    'الوسائد الهوائية (SRS)',
    'فقدان الاتصال بوحدة الوسائد الهوائية',
    'قد لا تعمل الوسائد الهوائية عند الحاجة. اطلب فحص نظام SRS عاجلاً.',
  ),
};

class DtcAlertClassifier {
  const DtcAlertClassifier._();

  static String _normalize(String code) => code.trim().toUpperCase();

  /// تقييم كود بحالته. المعلّق أقل إلحاحاً بدرجة لأنه لم يتأكد بعد، والحرج
  /// الذي لم يتأكد (معلّق أو تاريخي…) يصبح «مرتفعاً» ولا يُهمل.
  static LocalDtcAssessment assess(String code, {DtcState? state}) {
    final value = _normalize(code);
    final system = dtcSystemFor(value);
    final rule = _known[value] ?? _familyRule(value, system);
    var severity = rule.severity;
    final unconfirmedCritical = severity == NotificationSeverity.critical &&
        state != null &&
        !state.isConfirmed;
    if (state == DtcState.pending || unconfirmedCritical) {
      severity = _downgrade(severity);
    }
    return LocalDtcAssessment(
      code: value,
      severity: severity,
      system: system,
      systemLabel: rule.systemLabel,
      description: _known.containsKey(value) || _isFamilyDescribed(value)
          ? rule.description
          : null,
      recommendation: unconfirmedCritical ? _notConfirmed : rule.recommendation,
    );
  }

  static bool _isFamilyDescribed(String code) =>
      isMisfireDtc(code) || _isAirbagDeployment(code) || _isWheelSpeed(code);

  static bool _isAirbagDeployment(String code) =>
      RegExp(r'^B00[0-9][0-9A-F]$').hasMatch(code);

  /// C0035–C0050: حساسات سرعة العجلات (ABS) حسب SAE.
  static bool _isWheelSpeed(String code) {
    final match = RegExp(r'^C00([0-9]{2})$').firstMatch(code);
    if (match == null) return false;
    final n = int.parse(match.group(1)!);
    return n >= 35 && n <= 50;
  }

  static _Rule _familyRule(String code, HealthSystem system) {
    if (isMisfireDtc(code)) {
      final cylinder = int.tryParse(code.substring(3));
      return _Rule(
        NotificationSeverity.high,
        'الإشعال واحتراق المحرك',
        cylinder != null && cylinder > 0 && cylinder <= 12
            ? 'اشتعال خاطئ في الأسطوانة $cylinder (Misfire)'
            : 'اشتعال خاطئ (Misfire)',
        'خفّف الحمل وتجنب التسارع الحاد؛ الاشتعال الخاطئ المستمر قد يتلف '
            'المحوّل الحفاز. افحص البوجيهات وملفات الإشعال.',
      );
    }
    if (_isAirbagDeployment(code)) {
      return const _Rule(
        NotificationSeverity.high,
        'الوسائد الهوائية (SRS)',
        'دائرة تفعيل في نظام الوسائد الهوائية',
        'قد لا تعمل الوسائد الهوائية عند الحاجة. اطلب فحص نظام SRS عاجلاً.',
      );
    }
    if (_isWheelSpeed(code)) {
      return const _Rule(
        NotificationSeverity.high,
        'المكابح ونظام ABS',
        'دائرة حساس سرعة عجلة (ABS)',
        'قد يتعطل نظام ABS أو التحكم بالثبات؛ القيادة بحذر واطلب فحص '
            'المكابح.',
      );
    }
    final prefix = code.isEmpty ? '' : code[0];
    switch (prefix) {
      case 'C':
        return const _Rule(
          NotificationSeverity.medium,
          'الهيكل والمكابح والتوجيه',
          '',
          'عطل في أنظمة الهيكل (المكابح/التوجيه/التعليق). اطلب فحصاً لدى '
              'مختص قبل الرحلات الطويلة.',
        );
      case 'U':
        return const _Rule(
          NotificationSeverity.medium,
          'شبكة الاتصال بين الوحدات',
          '',
          'عطل اتصال بين وحدات التحكم؛ قد تتأثر وظائف متعددة. اطلب فحص '
              'الشبكة.',
        );
      case 'B':
        return const _Rule(
          NotificationSeverity.low,
          'أنظمة الهيكل',
          '',
          'عطل في أنظمة الهيكل (الأبواب/الإضاءة/الراحة). افحصه في الصيانة '
              'القادمة.',
        );
      default:
        final label = switch (system) {
          HealthSystem.transmission => 'ناقل الحركة',
          HealthSystem.cooling => 'نظام تبريد المحرك',
          HealthSystem.emissions => 'نظام الانبعاثات',
          _ => 'المحرك ومجموعة نقل الحركة',
        };
        return _Rule(
          system == HealthSystem.emissions
              ? NotificationSeverity.low
              : NotificationSeverity.medium,
          label,
          '',
          'راجع تفاصيل الكود والتحليل المفصّل، واطلب فحصاً إن استمر.',
        );
    }
  }

  static NotificationSeverity _downgrade(NotificationSeverity severity) {
    switch (severity) {
      case NotificationSeverity.critical:
        return NotificationSeverity.high;
      case NotificationSeverity.high:
        return NotificationSeverity.medium;
      case NotificationSeverity.medium:
      case NotificationSeverity.low:
        return NotificationSeverity.low;
      case NotificationSeverity.info:
        return NotificationSeverity.info;
    }
  }
}
